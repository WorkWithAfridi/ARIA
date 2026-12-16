# Stillwave

A Flutter music player UI using local mock data and the supplied Monochrome Glass designs.

## Run

    flutter pub get
    flutter run -d chrome

For web with fully local renderer resources:

    flutter build web --no-web-resources-cdn
    python -m http.server 8124 --directory build/web

Use a Flutter SDK compatible with the resolved dependencies. Native runners are included for Android, iOS, Windows, macOS and Linux; building each requires its platform toolchain.

## Local experience

The app includes onboarding, Home/discovery, categorized search and history, albums/artists, liked songs, playlist editing, the expanded player, a reorderable queue, equalizer and presets, audio devices, downloads/offline library and settings. Playback and downloads are simulated. No credentials, account, backend or streaming API is needed.

Preferences, likes, playlist contents, search history, completed downloads and EQ settings persist using shared_preferences. Artwork is cropped from the supplied artwork export. Inter and its license are bundled in assets/fonts.

Keyboard transport: Ctrl+Space toggles playback; Ctrl+Left/Right selects the previous/next track. Controls support Tab/directional focus and activation. Phones use bottom navigation; wider layouts use a rail, adaptive grids and columns. Foldable display features constrain content to a safe screen segment.

## Verify

    dart format lib test
    flutter analyze
    flutter test

To regenerate the phone visual-review captures:

    flutter test test/screen_audit_test.dart --dart-define=CAPTURE_UI=true

See UI_CHECKLIST.md for the complete PNG inventory, verification scope and platform limitations.

## Future API integration

Implement MusicRepository in lib/models.dart for remote catalog/search access. Replace MusicSession's mock transport methods in lib/state/session.dart with a real playback adapter, keeping shared UI subscriptions on immutable Cubit states. The supplied workspace contained no existing YouTube Music or audio services to preserve.
