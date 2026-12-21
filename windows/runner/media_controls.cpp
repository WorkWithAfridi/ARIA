#include "media_controls.h"

#include <systemmediatransportcontrolsinterop.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.Streams.h>

#include <chrono>

using namespace winrt;
using namespace winrt::Windows::Media;
using namespace winrt::Windows::Foundation;
using namespace winrt::Windows::Storage::Streams;

struct MediaControls::Impl {
  HWND window = nullptr;
  SystemMediaTransportControls controls{nullptr};
  event_token button_token{};
  event_token seek_token{};
  std::wstring artwork;
  std::wstring last_title, last_artist, last_album;
};

MediaControls::MediaControls(HWND window) : impl_(std::make_unique<Impl>()) {
  impl_->window = window;
  try {
    auto interop = get_activation_factory<SystemMediaTransportControls,
                                          ISystemMediaTransportControlsInterop>();
    check_hresult(interop->GetForWindow(
        window, guid_of<SystemMediaTransportControls>(),
        put_abi(impl_->controls)));
    HWND target = window;
    impl_->button_token = impl_->controls.ButtonPressed(
        [target](SystemMediaTransportControls const&,
                 SystemMediaTransportControlsButtonPressedEventArgs const&
                     args) {
          MediaAction action;
          switch (args.Button()) {
            case SystemMediaTransportControlsButton::Play:
              action = MediaAction::kPlay;
              break;
            case SystemMediaTransportControlsButton::Pause:
              action = MediaAction::kPause;
              break;
            case SystemMediaTransportControlsButton::Next:
              action = MediaAction::kNext;
              break;
            case SystemMediaTransportControlsButton::Previous:
              action = MediaAction::kPrevious;
              break;
            case SystemMediaTransportControlsButton::Stop:
              action = MediaAction::kStop;
              break;
            default:
              return;
          }
          // Handlers run on a thread-pool thread; hand off to the UI thread.
          PostMessage(target, kMediaButtonMessage,
                      static_cast<WPARAM>(action), 0);
        });
    impl_->seek_token = impl_->controls.PlaybackPositionChangeRequested(
        [target](SystemMediaTransportControls const&,
                 PlaybackPositionChangeRequestedEventArgs const& args) {
          auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(
                        args.RequestedPlaybackPosition())
                        .count();
          PostMessage(target, kMediaButtonMessage,
                      static_cast<WPARAM>(MediaAction::kSeek),
                      static_cast<LPARAM>(ms));
        });
    impl_->controls.IsEnabled(false);
  } catch (hresult_error const&) {
    impl_->controls = nullptr;
  }
}

MediaControls::~MediaControls() {
  if (impl_ && impl_->controls) {
    try {
      impl_->controls.ButtonPressed(impl_->button_token);
      impl_->controls.PlaybackPositionChangeRequested(impl_->seek_token);
      impl_->controls.IsEnabled(false);
    } catch (hresult_error const&) {
    }
  }
}

void MediaControls::Update(const MediaInfo& info) {
  auto& controls = impl_->controls;
  if (!controls) return;
  try {
    if (!info.has_track) {
      controls.PlaybackStatus(MediaPlaybackStatus::Closed);
      controls.IsEnabled(false);
      return;
    }
    controls.IsEnabled(true);
    controls.IsPlayEnabled(true);
    controls.IsPauseEnabled(true);
    controls.IsStopEnabled(false);
    controls.IsNextEnabled(info.can_next);
    controls.IsPreviousEnabled(info.can_previous);
    controls.PlaybackStatus(info.playing ? MediaPlaybackStatus::Playing
                                         : MediaPlaybackStatus::Paused);

    // Metadata only changes with the track; resending it makes the flyout
    // flicker, so skip it when nothing differs.
    if (info.title != impl_->last_title || info.artist != impl_->last_artist ||
        info.album != impl_->last_album || info.artwork != impl_->artwork) {
      impl_->last_title = info.title;
      impl_->last_artist = info.artist;
      impl_->last_album = info.album;
      impl_->artwork = info.artwork;
      auto updater = controls.DisplayUpdater();
      updater.Type(MediaPlaybackType::Music);
      auto music = updater.MusicProperties();
      music.Title(hstring(info.title));
      music.Artist(hstring(info.artist));
      music.AlbumTitle(hstring(info.album));
      if (!info.artwork.empty()) {
        updater.Thumbnail(RandomAccessStreamReference::CreateFromUri(
            Uri(hstring(info.artwork))));
      } else {
        updater.Thumbnail(nullptr);
      }
      updater.Update();
    }

    SystemMediaTransportControlsTimelineProperties timeline;
    timeline.StartTime(std::chrono::milliseconds(0));
    timeline.MinSeekTime(std::chrono::milliseconds(0));
    timeline.EndTime(std::chrono::milliseconds(info.duration_ms));
    timeline.MaxSeekTime(std::chrono::milliseconds(info.duration_ms));
    timeline.Position(std::chrono::milliseconds(info.position_ms));
    controls.UpdateTimelineProperties(timeline);
  } catch (hresult_error const&) {
    // The shell may reject artwork or metadata; playback is unaffected.
  }
}
