# Third-party notices

Stillwave is licensed under the GNU General Public License v3.0 (see [LICENSE](LICENSE)).
It builds on the open-source work below. Thank you to their authors.

## Code adapted into this repository

| Files | Origin | License |
| --- | --- | --- |
| `android/app/src/main/kotlin/com/workwithafridi/stillwave/provider/*.kt` (proof-of-origin token helpers) | Adapted from the Metrolist project, https://github.com/MetrolistGroup. Modified for Stillwave (package, naming, logging). | GPL-3.0 |

## Libraries

| Library | Used for | License |
| --- | --- | --- |
| [InnerTubeX](https://github.com/MetrolistGroup/innertubex) | Search, browse, recommendations and stream resolution on Android and in the Windows/macOS sidecar | GPL-3.0 |
| [QuackJS](https://github.com/MetrolistGroup/quackjs) | JavaScript runtime used by InnerTubeX for player configuration | See upstream |
| [AndroidX Media3](https://github.com/androidx/media) | Background playback, media session, notification | Apache-2.0 |
| [FFmpegKit (maintained fork)](https://github.com/ffmpegkit-maintained) | MP3 conversion for downloads | LGPL-3.0 |
| [Ktor](https://ktor.io), [OkHttp](https://square.github.io/okhttp/) | Networking on Android | Apache-2.0 |
| [flutter_bloc](https://pub.dev/packages/flutter_bloc) | Cubit-based view models | MIT |
| [just_audio](https://pub.dev/packages/just_audio), [media_kit](https://pub.dev/packages/media_kit) | Playback on non-Android platforms | MIT |
| [OpenJDK](https://openjdk.org) runtime ([Eclipse Temurin](https://adoptium.net) 21, trimmed with jlink) | Runs the provider sidecar inside the Windows and macOS packages | GPL-2.0 with Classpath Exception |
| [libmpv](https://mpv.io) and [FFmpeg](https://ffmpeg.org) (media_kit native libraries) | Audio playback, EQ and gapless on Windows and macOS | LGPL-2.1+ / GPL (per upstream build) |
| [youtube_explode_dart](https://pub.dev/packages/youtube_explode_dart) | Stream resolution outside Android | BSD-3-Clause |
| [cached_network_image](https://pub.dev/packages/cached_network_image), [flutter_svg](https://pub.dev/packages/flutter_svg), [shared_preferences](https://pub.dev/packages/shared_preferences), [http](https://pub.dev/packages/http) | Images, icons, persistence, HTTP | MIT / BSD-3-Clause |
| [LRCLIB](https://lrclib.net) | Synced lyrics lookup (web API) | Public API |

## Assets

| Asset | License |
| --- | --- |
| [Phosphor Icons](https://phosphoricons.com) (`assets/icons/phosphor/`) | MIT (see `assets/icons/phosphor/LICENSE.txt`) |
| Manrope, Space Grotesk, Inter (`assets/fonts/`) | SIL Open Font License 1.1 (license files beside the fonts) |

Stillwave is an independent project. It is not affiliated with or endorsed by YouTube, Google or any music service.
