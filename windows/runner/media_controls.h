#ifndef RUNNER_MEDIA_CONTROLS_H_
#define RUNNER_MEDIA_CONTROLS_H_

#include <windows.h>

#include <cstdint>
#include <memory>
#include <string>

// Posted to the window when a system media button or seek request arrives.
// wparam is a MediaAction, lparam is a position in milliseconds (seek only).
constexpr UINT kMediaButtonMessage = WM_APP + 2;

enum class MediaAction : int {
  kPlay = 1,
  kPause = 2,
  kNext = 3,
  kPrevious = 4,
  kStop = 5,
  kSeek = 6,
};

struct MediaInfo {
  bool has_track = false;
  std::wstring title, artist, album, artwork;
  bool playing = false;
  bool can_next = false;
  bool can_previous = false;
  int64_t position_ms = 0;
  int64_t duration_ms = 0;
};

// The Windows system media transport controls: the media flyout, hardware
// media keys, the lock screen and Bluetooth headset buttons. Updated on
// state changes only, never per playback tick.
class MediaControls {
 public:
  explicit MediaControls(HWND window);
  ~MediaControls();
  MediaControls(const MediaControls&) = delete;
  MediaControls& operator=(const MediaControls&) = delete;

  void Update(const MediaInfo& info);

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

#endif  // RUNNER_MEDIA_CONTROLS_H_
