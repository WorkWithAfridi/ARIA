# Search and Library: current state and improvement plan

Read this before changing `search_view.dart`, `search_view_model.dart`, `library_view.dart`, `library_feed.dart` or `LibraryViewModel`. `docs/HOME_RECOMMENDATIONS.md` covers Home, and its taste signals (`ListeningProfile`, hidden artists, related pages) are reused here.

## 1. How Search works today

**Flow.** `SearchPage` (`lib/presentation/views/search/search_view.dart`) → `SearchViewModel` (`lib/presentation/viewmodels/search_view_model.dart`) → `TypedMusicSearchRepository` (`searchItems`, `searchMore`, `searchSuggestions`) → `MetrolistPlatform` → `MetrolistBridge.kt` (`searchTyped`, `searchMore`, `suggestions`).

- **Typing** (≥ 2 characters, 300 ms debounce) loads suggestions: up to 8 query completions and up to 6 "related items" songs from YouTube Music's suggestion endpoint. A generation counter discards stale responses.
- **Submitting** remembers the query (12 recent searches, persisted as `recent`), then loads typed results. Short pages are filled to about 30 items through up to 3 continuations. Scrolling near the end loads more.
- **Category chips:** All, Songs, Albums, Artists, Playlists, Community Playlists, Profiles, Videos, Podcasts, Episodes. A category change re-runs the query.
- **"All"** is built in Kotlin by running **nine filtered searches in parallel** (one per `SearchFilter`) and concatenating them in fixed order: Songs, Videos, Albums, Artists, Playlists, … Continuations are bundled across all nine.
- **Empty state:** Recently played (8 rows), recent searches, and "Explore your sound" with hard-coded chips (`Adele`, `Daft Punk`, `Ambient music`, `Jazz`).
- **Offline:** filters `repository.tracks` by title/artist substring.
- **Results:** songs render as `TrackRow` (full track menu: play next, queue, playlist, artist, album, download). Albums, artists and playlists open `CollectionPage`. Local playlists match by name.

## 2. How Library works today

**Flow.** `LibraryPage` (`lib/presentation/views/library/library_view.dart`) → `MusicSession.libraryFeed` (`lib/app/session/library_feed.dart`) + a page-local `LibraryBrowseViewModel` (filter, query, A–Z toggle) → `LibraryViewModel` (likes, playlists, saved collections, hidden items).

- **Shortcuts:** Liked Songs, Recently played, Downloads.
- **Saved:** bookmarked provider albums/playlists (`SavedCollection`: kind, id, title, subtitle, artwork). No date and no track snapshot.
- **"Curated collections":** local playlists, then albums, artists and provider playlists derived from *evidence* (recent, played, liked, seed, playlist and downloaded songs). Order is evidence order, or A–Z.
- **Local playlists** are keyed by **name**: `playlists` (names), `playlistTracks` (name → song ids), `playlistIds` (name → stable id). Rename moves the keys. Tracks can be added (picker lists every `knownTracks` song, up to ~600, with no search) or removed. They cannot be reordered, and there is no description, cover or date added.
- **Collection page** (`CollectionPage`, same file): provider albums/playlists/artists with continuations, Save, download all, rename/delete for local playlists.
- Filter, query and sort reset every time the tab is rebuilt from scratch, because `LibraryBrowseViewModel` lives in the page state.

## 3. Problems that matter for daily use

### Search
1. **No "top result".** "All" is nine stacked category lists, so searching "travis scott" shows songs first and the artist card several screens down. YouTube Music, Spotify and Apple Music all lead with one best match plus its quick actions.
2. **"All" is expensive and slow.** Nine provider requests per submit, nine continuations per page, and the response waits for the slowest. One unfiltered `searchPage(query)` call returns YouTube Music's own mixed page (top result card + shelves) in one request.
3. **Too many categories.** Podcasts, Episodes, Profiles and Videos are rarely used in a music app and crowd the chip row. Podcast and episode playback isn't a supported flow.
4. **Search ignores your library and taste.** Your liked songs, playlists and downloads don't appear in results. Hidden songs and artists still show. Results aren't re-ranked by what you listen to.
5. **Recent searches are text only.** Tapping a result you opened before re-runs the whole query. Spotify and YouTube Music keep *recently opened items* (artist, album, song) as one-tap rows.
6. **Generic empty state.** The explore chips are hard-coded names unrelated to the listener, and "Recently played" duplicates Home.
7. **Offline search is shallow.** It only checks `repository.tracks` title/artist, not downloads, albums, playlists or lyrics.
8. **Small gaps:** suggestions don't show matching recent searches first; no "search for X" row when suggestions are empty; the query field isn't focused automatically when the tab is opened from the nav bar.

### Library
1. **No sorting beyond A–Z.** There's no *recently added*, *recently played* or *most played* sort, which are the defaults in every major player.
2. **Local playlists are fragile and minimal.** Name-keyed storage makes renames risky. There's no reorder, description, custom cover or "date added", and the add-tracks picker can't be searched.
3. **Saved provider collections are bookmarks only.** They need the network to open, can't be edited, and don't record when they were saved. There's no "follow artist".
4. **Liked Songs can't be searched, sorted or filtered**, and it can't be shuffled from inside the list or filtered by artist.
5. **No smart collections.** The listening data already exists (decayed taste, play counts, completion log), but Library doesn't offer *Most played*, *Forgotten favorites*, *On repeat* or *Recently added*.
6. **Downloads have no management:** no storage size, no "remove all", no sort, no grouping.
7. **No bulk actions:** no multi-select to add many songs to a playlist, download, or remove.
8. **No backup:** the whole library lives in one SharedPreferences blob. Uninstalling loses playlists and likes. There's no export/import.

## 4. What the provider offers (pinned InnerTubeX `1956379e…`)

Checked in the `innertubex-android` API jar:

| Call | Use here |
| --- | --- |
| `searchPage(query, filter = default)` | One unfiltered request returning YouTube Music's own *All* page, including the top-result card. **Verify on device** what the default filter is and how the top result is parsed into `sections`. |
| `searchPage(query, SearchFilter.X)` + `moreSearchResults` | Already used for category tabs. |
| `getSearchSuggestions` | Already used. |
| `moodsAndGenres()` | A browse page of genre and mood tiles. Fills the Search empty state with real categories instead of hard-coded names. Each tile opens with `browsePage(browseId, params)`, already used by chips. |
| `charts()` | Already used on Home; can be a "Top charts" tile on the Search empty state. |
| `lyrics` / `syncedLyrics` | Already used by the player. Not needed for search. |
| Account calls (`likeVideo`, `createPlaylist`, `addToPlaylist`, …) | Need a signed-in account. Out of scope: Stillwave is account-less. |

## 5. Plan

> **Status: all phases implemented** on `feat/search-library`. Deviations from the plan are listed in section 8.

Each phase is shippable on its own. Phases S1 and L1 are Dart only and work in demo mode; they're the best value for the effort.

### Phase S1: Search that knows you (Dart only)
1. **Library matches first.** When a query is submitted (and as you type), show a small "In your library" block above provider results: liked songs, local playlist names, downloaded songs, and known albums/artists that match, at most 3 rows with "See all". This also becomes the full offline search.
2. **Respect hidden items.** Drop hidden songs and artists from provider results (the same `LibraryState.hiddenTracks/hiddenArtists` filter Home uses).
3. **Taste-aware tie-break.** Within the Songs section, keep the provider order for the first few results (relevance comes first) but lift songs by artists you play when the provider order is otherwise close. Never reorder the top result.
4. **Recently opened items.** Record the last 12 opened results (song, artist, album, playlist) with title, subtitle, artwork and id. Show them as one-tap rows above recent search text. Persist as `recentItems` next to the existing `recent`, which stays backward compatible.
5. **Better suggestions.** Show matching recent searches first, then provider completions. Add a "Search for "X"" row so submitting is always one tap.
6. **Personal empty state.** Replace the hard-coded chips with "Your artists" (top `ListeningProfile` artists as circular cards) and remove the "Recently played" duplicate, or reduce it to 4 rows.
7. **Fewer chips.** Show All, Songs, Albums, Artists, Playlists. Put Videos, Community playlists, Profiles and Podcasts behind a "More" chip.

### Phase S2: Provider "All" page and browse (Android)
1. **Top result.** Replace the nine-way fan-out for "All" with one unfiltered `searchPage(query)`. Map its first card to a new `SearchHit.topResult` flag and render a large *Top result* card (artist: portrait + Play radio / Open; song: Play / Add to queue; album: Play / Open). Keep the fan-out only as a fallback when the unfiltered page has no sections. This cuts "All" from 9 requests to 1.
2. **Browse categories.** Add a bridge method `moods` → `moodsAndGenres()` returning tiles (title, browseId, params, colour if present). Show them as a grid on the empty Search page under "Browse all", cached for a day. A tile opens a page of shelves, reusing `DiscoverySection` and the chip page renderer. Apply the same taste filter as Home chips when the listener has history.
3. **Charts tile** at the top of Browse, reusing `charts()`.

### Phase L1: Library you can organise (Dart only)
1. **Sort options:** Recently added, Recently played, Most played, A–Z, Artist. To make *recently added* work, store `addedAt` for likes (`likedAt` map), saved collections (`savedAt` on `SavedCollection`) and playlist entries. Old snapshots get no dates and sort last, in their existing order.
2. **Persist browse state.** Move `LibraryBrowseViewModel` into `MusicSession` (or persist filter and sort as `libraryView`) so the tab reopens the way you left it.
3. **Grid/list toggle** for collections, list view showing kind, count and a play button (reuse `PlaylistRow`).
4. **Liked Songs page upgrades:** search within, sort (date liked, title, artist), and Play/Shuffle buttons in the header.
5. **Smart collections** (read-only, computed from existing data, shown as extra shortcuts): *On repeat* (most played in the last 30 days, from the event log), *Most played* (all time), *Forgotten favorites* (reuse the Home shelf), *Recently added*.
6. **Downloads management:** total size (native reports file sizes), sort by date/size/title, remove one or all with confirm.

### Phase L2: Better playlists (Dart, migration needed)
1. **Id-keyed playlists.** Introduce `LocalPlaylist { id, name, description, songIds, createdAt, updatedAt, coverSongId? }` and migrate from the name-keyed maps on restore. Keep writing the old keys for one release so a downgrade still works.
2. **Reorder** with drag handles (`ReorderableListView`) and **swipe to remove** with Undo.
3. **Searchable add-tracks sheet:** search within known tracks *and* provider search results, multi-add without closing, and a "Suggested" section from related tracks of the playlist's songs (`_relatedTracksBySeed`).
4. **Description and cover:** pick any track's artwork as the cover, otherwise use the current 2×2 grid.
5. **Copy a provider playlist into a local one** ("Save a copy") so it can be edited and works offline after downloading.
6. **Multi-select** in collection pages: add to playlist, add to queue, download, remove.

### Phase L3: Ownership and safety
1. **Export/import** the library (likes, playlists, saved collections, hidden items) as JSON through the system share sheet / file picker. Version the format. Import merges rather than replacing.
2. **Follow artists:** save an artist as a `SavedCollection(kind: 'Artist')`. Followed artists get a Library filter and feed Home's taste as a strong explicit signal.

## 6. Suggested order and size

| Phase | Area | Size | Notes |
| --- | --- | --- | --- |
| S1 | Search, Dart | Medium | Biggest daily win; works offline and in demo mode |
| L1 | Library, Dart | Medium | Needs date fields; backward compatible |
| S2 | Search, Kotlin + Dart | Medium | Verify the unfiltered search page shape on device first |
| L2 | Playlists, Dart | Large | Needs a storage migration with tests |
| L3 | Export, follow | Small–medium | Needs a file picker/share plugin for export |

Recommended start: **S1 + L1**, then **S2** (after checking the unfiltered search response on the connected device), then **L2**.

## 7. Guardrails

- Keep search requests generation-guarded and time-bounded, and keep loaded results when a later page fails.
- Never write search activity into taste signals. Opening a result is not a play.
- Treat provider data as incomplete: missing artwork, ids or subtitles must not crash or invent data.
- All new persistence fields are optional, and older snapshots must restore unchanged.
- No work on playback progress ticks; smart collections are memoised like `homeFeed`.
- Update `docs/ARCHITECTURE.md` (ViewModel ownership, persistence) and `docs/STREAMING.md` (new bridge methods) with each phase.

## 8. As built (deviations and decisions)

- **Search "All" page.** The provider's unfiltered `searchPage(query)` is *not* used. On device (InnerTubeX `1956379e…`) it returned mostly artists, playlists and a profile, no songs or albums, and blank section titles. "All" keeps the per-category fan-out. The **Top result** is chosen client-side by `bestSearchMatch` (exact title beats prefix beats contains; artists edge out same-named songs; videos, podcasts, episodes and profiles are never chosen), and a provider `topResult` flag wins if one ever appears.
- **"All" layout** (`_allResults` in `search_view.dart`): Top result, then **Songs (5)**, **Artists** (avatar strip, 8), **Albums (4)**, **Playlists (4)**, **Videos (3)**, each with a *See all* that switches to that category chip. "In your library" is shown **last** and only holds items the provider results did not already show (`withoutProviderHits`). It is the main answer only when the provider returns nothing (offline, error). Non-"All" categories show just their own results. There is no paging in "All"; use a category for more.
- **Playlist metadata** is stored as a `playlistMeta` map (description, cover song, created/updated) keyed by the existing stable playlist id, not an id-keyed `LocalPlaylist` model. That avoids a risky storage migration; old snapshots restore unchanged.
- **Backup** is clipboard text (Settings → Back up your library). There is no share or file-picker plugin in the project. Import merges and never removes.
- **Browse all** uses bridge methods `moods` and `moodPage`. Mood pages lead with searches over the listener's own artists and filter provider shelves to music that fits their taste.
- **Persistence added** (all optional): `recentItems`, `libraryAddedAt`, `playlistMeta`, `libraryView`.
