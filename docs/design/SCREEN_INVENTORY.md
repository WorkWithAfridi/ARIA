# Screen inventory

Every screen, sheet and overlay found by source inspection (`grep "^class \|^Future\|^void show"` over
`lib/presentation`) and runtime capture (`test/screen_audit_test.dart`).
"Verified" names the evidence: **Audit** = rendered without exceptions or
overflow at small-phone 320×568, phone 390×844, foldable, tablet, desktop
1440×900 and TV 1920×1080 in both themes, with phone and desktop captures
reviewed (`flutter test test/screen_audit_test.dart --dart-define=CAPTURE_UI=true`);
**Tests** = covered by its widget tests; **Source** = reviewed in code only
(no runtime capture in this environment).

| Screen / component | Source | Before | Studio changes | Status | Verified |
| --- | --- | --- | --- | --- | --- |
| Splash | `intro/intro_view.dart` `SplashPage` | Artwork backdrop, wordmark | Theme type, monochrome surfaces | Migrated | Audit |
| Onboarding welcome / taste / building | `intro_view.dart` `IntroFlow` + steps | Accent icons and progress; four steps on a coloured cover wall | Two steps; monochrome cover wall on the welcome only (D13); Trending worldwide and Top in ‹country› chips; artist tiles show portraits or initials | Migrated | Audit (welcome), Tests (`onboarding_test`) |
| What's new | `intro_view.dart` `showWhatsNew` | Sheet | Sheet theme; v2 rows per platform flag (`whatsNewRows`) | Migrated | Source, Tests (`onboarding_test`) |
| Explore hint | `intro_view.dart` `ExploreHint` | Accent sparkle | Foreground | Inherits | Source |
| Shell (tabs, bar, rail) | `app/app.dart` `Shell`, `AppNavigation` | Blurred artwork behind every tab, accent indicator | Canvas shell, filled selected glyphs, ink indicator | Migrated | Audit |
| Home | `home/home_view.dart` `HomePage` | Artwork-coloured tiles and card, pink accents | Neutral quick picks, quiet curated wash, ink actions, 32 rhythm | Migrated | Audit, Tests |
| Home chips / chip content | `home_view.dart` `_HomeChipRow` | Accent fill | Inverting chips | Migrated | Audit |
| Search (empty, recent, results, top result) | `search/search_view.dart` `SearchPage` | Accent chips, tinted tiles | Theme chips, flat top result, neutral genre tiles with marker | Migrated | Audit (`search`, `search-results`, `search-empty`) |
| Mood / genre page | `search_view.dart` `MoodPage` | Accent | Inherits frame | Inherits | Tests |
| Library | `library/library_view.dart` `LibraryPage` | Accent chips | Theme chips, canvas | Migrated | Audit |
| Playlists list | `library_view.dart` `PlaylistList` | — | Theme | Inherits | Audit |
| Collection: Album / Playlist / Mix | `library_view.dart` `CollectionPage`, `CollectionHeader` | Current-track backdrop, uppercase badge, no phone Play | Own cover ambience, sentence-case kind, ink Play + tonal Shuffle, Wrap actions; local playlist menu adds *Play its vibe* | Migrated | Audit |
| Collection: Artist | same | Silhouette art | Circle, canvas | Migrated | Audit |
| Collection: Albums / Artists grids | same (`groups`) | — | Theme | Inherits | Audit |
| Favorites (Liked Songs), Recently played | same | Accent buttons | Theme buttons | Migrated | Audit, Tests |
| Downloads / Offline library | same | — | Theme, empty states | Inherits | Audit |
| On this device (local files) | `library/local_files_view.dart` `LocalFilesPage` | — | New: `DetailFrame` (section), access `EmptyView` with ink Allow access (desktop: Choose a folder), spinner while scanning, folder rows with a remove button (desktop), `bodySmall` count with lossless total, `TrackRow` list whose subtitle adds the quality (Hi-Res, Lossless, codec); Add a music folder (desktop) and Scan again icon buttons | New | Tests (`local_library_test`) |
| Import playlist dialog | `library/playlist_import_dialog.dart` `playlistImportDialog` | — | New: `AppDialog` (480), link `TextField` with leading icon and live source label, or a multi-line song list; `LinearProgressIndicator` (determinate while matching) + live-region count; review step with `CheckboxListTile` for uncertain matches and a muted Not found list; error text in the field; ink Import / Create playlist (n) | New | Tests (`playlist_import_test`) |
| Add tracks sheet | `library_view.dart` `_AddTracksSheet` | Raw 18 px title | `titleLarge` | Migrated | Source |
| Now Playing | `player/player_view.dart` `NowPlaying` | 250 art, pink play, white icons in light theme | 280 art (≤ 30 % of height), H2 title, monochrome waveform, ToggleGlyph, 72 ink play, theme icons; secondary icon row under the transport (Start radio, Lyrics, Sleep timer, Queue); tapping the lyrics preview opens full-screen lyrics | Migrated | Audit (+ `playback-failed`) |
| Lyrics mode | `player_view.dart` `LyricsPanel` | Titles 25 | Manrope 24/32 | Migrated | Source, Tests (`lyrics_position_test`) |
| Queue | `player_view.dart` `QueuePage` | Accent | Tonal actions, theme rows | Migrated | Audit |
| Player options / sleep timer sheets | `player_view.dart` | Sheet | Sheet theme; Lyrics timing opens full-screen lyrics with the timing bar open | Inherits | Source |
| Embedded mini player | `embed/embed_frame.dart` `EmbedMiniPlayer` | — | Web only, inside the portfolio (D17) | New | Tests (`embed_test`) |
| Mini player | `common_widgets.dart` `MiniPlayer` | Glass blur + artwork | Floating frosted glass over the page, spinning record cover, ink play (D8) | Migrated | Tests (`mini_player_gestures_test`) |
| Lyrics dock | `player_view.dart` `MiniPlaybackDock` | Container fill, accent progress | Elevated surface, theme progress | Migrated | Source |
| Track actions sheet / menu | `common_widgets.dart` `showTrackActions`, `showActionMenu` | Sheet/menu | Elevated surface, border | Migrated (theme) | Audit (`track-menu`) |
| Playlist name dialog / picker | `common_widgets.dart` | Dialog | `AppDialog` (480, list-plus badge on create, Enter submits) | Migrated | Tests |
| Confirm dialogs (delete playlist, remove downloads, delete file, delete preset, restore everything, restore backup) | `library_view.dart`, `common_widgets.dart`, `audio_view.dart`, `settings_view.dart` | Alert dialogs | `showConfirmDialog`: badge, message, tonal Cancel + ink action named for what it does; backup shows a summary block | Migrated | Tests (`app_dialog_test`, `library_test`) |
| Choose an artist dialog | `artist_picker.dart` `ArtistPickerDialog` | — | New: `AppDialog`, circular artist photos, Artist / Featured artist labels, leads first | New | Tests (`artist_picker_test`) |
| Settings | `settings/settings_view.dart` `SettingsPage` | Accent icons | Theme rows; Desktop group adds *Show what I'm listening to on Discord* (status subtitle) and *Hide song titles on Discord* when a Discord presence exists (`desktop_shortcuts.dart` `_discordSettings`) | Migrated | Audit, Tests (`discord_presence_test`) |
| Appearance | `settings_view.dart` `AppearancePage` | "Dynamic track colors" | Theme then Artwork, Studio names | Migrated | Audit, Tests |
| Playback preferences | `settings_view.dart` `PlaybackPreferences` | — | Theme | Inherits | Audit |
| Music sources | `settings/sources_view.dart` `SourcesPage` | — | New: `DetailFrame` (narrow), muted intro, Choose automatically `SettingsRow` + `CompactSwitch`, reorderable source rows (drag handle `dots-six-vertical`, Move up/down semantics actions, kind · status subtitle, switch or Set up), settings dialog (fields, Test, Save, live status), Reset order; player sheet and track menu "Try another source" sheet with match confidence and "Always use it for this song" | New | Tests (`provider_chain_test`) |
| Lyrics timing | `player_view.dart` `LyricsTimingBar`, `LyricsNudgeRow` | — | No settings page: per song only. In `LyricsPanel` a tonal button at the top of synced lyrics ("Lyrics early or late? Adjust timing", or the offset) opens the bar there, above the lines, where the mini player cannot cover it: a live value, Reset, Done and `LyricsNudgeRow` (four tonal buttons, −0.5 to +0.5 s, labelled earlier/later); while it is open each line is a button (tap-to-sync). The next song closes it | New | Tests (`lyrics_timing_test`) |
| Home screen widgets | `settings_view.dart` `WidgetsPage` | Accent containers in previews | Monochrome previews | Migrated | Audit |
| Your taste | `settings/taste_view.dart` `TastePage` | — | Theme rows, `ChoiceChip` mix picker (`QueueMixPicker`, also in the queue), figures as trailing values | New | Tests (`recommend/live_queue_test`), Audit |
| Hidden music | `settings_view.dart` `HiddenRecommendationsPage` | — | Theme | Inherits | Audit |
| Library backup | `settings_view.dart` `LibraryBackupPage` | — | Theme | Inherits | Audit |
| Status / system state | `settings_view.dart` `StatusPage`, `SystemStatePage`, `StatePanel` | — | Theme | Inherits | Audit (`no-internet`, `unsupported-audio`) |
| About & updates | `settings/update_view.dart` `UpdatesPage`, `UpdateSheet`, `UpdateNotice` | Accent | Foreground | Inherits | Tests (`update_test`) — needs an update service, not in demo |
| Equalizer | `audio/audio_view.dart` `EqualizerPage`, `eq_editor.dart` | Accent curves | Foreground curve, theme chips/sliders | Migrated (theme) | Audit |
| EQ presets / devices | `audio_view.dart` `PresetsPage`, `DevicesPage` | — | Theme | Inherits | Audit |
| Desktop EQ | `audio/eq_desktop.dart` | — | Compact | Compact | Tests (`eq_editor_test`) |
| AutoEQ search, import/export dialogs, save preset | `eq_editor.dart`, `audio_view.dart` | Dialogs | `AppDialog`: headphones / equalizer / sliders badges, monospace export block with Copy | Migrated | Tests (`equalizer_test`) |
| Explore | `explore/explore_view.dart` `ExplorePage` | Artwork feed | Unchanged artwork feed, theme chips/rail | Migrated (theme) | Audit, Tests |
| Explore actions sheet | `explore_view.dart` `_showExploreActions` | Sheet | Sheet theme | Inherits | Source |
| Desktop top bar, rail, panel, bar | `presentation/desktop/*` | Black circles, muted accents | Interactive circles, foreground states, ToggleGlyph | Compact | Tests (`desktop_*_test`) |
| Desktop dialogs (presets, playlist picker, output, shortcuts) | `compact_shell.dart`, `output_picker.dart`, `desktop_shortcuts.dart` | — | `AppDialog` at compact density; shortcuts drawn as keycaps | Compact | Tests (`desktop_compact_test`) |
| macOS title band | `app/app.dart` → `MacTitleBand` | — | Unchanged | Compact | Not runtime-verified here |

Screens added to the audit during this migration: Settings, Widgets, Hidden
music, Backup.
