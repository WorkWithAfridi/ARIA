# Artist credits

How ARIA works out every artist on a song, and how a listener picks which
one to visit. Code: `lib/domain/entities/artist_credits.dart`
(`ArtistCredits`, `ArtistCredit`), `Song.artistCredits`,
`lib/presentation/widgets/artist_picker.dart` (`openArtist`,
`ArtistPickerDialog`), and the `artists` list in `AriaCore.kt`'s song rows.
Tests: `test/artist_credits_test.dart`, `test/artist_picker_test.dart`.

## 1. How catalogs write several artists

| Source | Shape | Example |
| --- | --- | --- |
| YouTube Music (InnerTube) | One text run per artist, each with its own browse id; separator runs (`, ` and ` & `) between them. The title often carries guests. | runs `Calvin Harris` · `, ` · `Dua Lipa`; title `One Kiss` |
| YouTube video/UGC rows | Channel name only; guests only in the title. Auto channels end in ` - Topic`. | `Coldplay - Topic`, `Song (Official Video) ft. X` |
| Spotify-style titles (imports, YouTube uploads) | Guests in the title: `(feat. X)`, `(with X)`, `[ft. X & Y]`, `feat. X and Y` | `Señorita (feat. Camila Cabello)` |
| Billboard / label credits | `A Featuring B`, `A & B`, `A x B` | `Post Malone Featuring 21 Savage` |
| EDM / K-pop / J-pop collabs | ` x `, ` X `, `×`, ` vs. ` | `Marshmello x Bastille`, `YOASOBI × Ado` |
| ID3 / Vorbis tags (local files) | Multi-value fields joined with `;`, ` / ` or the null separator; MediaStore gives one string | `Artist One; Artist Two` |
| CJK catalogs | Full-width separators `、` `，` | `米津玄師、菅田将暉` |

Names that contain the same characters are the hard part: `Simon &
Garfunkel`, `Earth, Wind & Fire`, `Tyler, The Creator`, `AC/DC`, `Of
Monsters and Men`, `Florence + The Machine`, `Lil Nas X`, `Malcolm X`.
`Bob Marley & The Wailers` (one act) and `Calvin Harris & The Weeknd` (two)
have the same shape, so no string rule can be right for both.

## 2. Strategy: trust ids, parse strings, check the whole name

1. **Provider credits first.** The core now sends every credited artist as
   `artists: [{name, id}]` next to the joined `artist` string (the old
   `artistId` stays the first one). A credit with an id is one act whatever
   its name contains, so YouTube Music streams never need string rules.
   `Song.providerArtists` keeps the list, persisted as `artists` in the song
   JSON; older saved songs without it fall back to parsing, with
   `providerArtistId` on the first name.
2. **Parse the artist string** (`ArtistCredits.splitArtistField`):
   - Guests: anything after ` feat. ` / ` ft. ` / ` featuring `, and
     bracketed `(feat. …)` inside the field.
   - Co-artists: `;`, ` / ` (spaced, so `AC/DC` stays), `、` `，`, `×`,
     ` x ` (lower case; upper-case ` X ` only when no lower-case one is used
     and a name follows, so `Lil Nas X & B` and `Malcolm X` keep their X),
     ` vs. `, then `, ` and ` & `.
   - ` and ` splits only inside guest lists (`feat. Drake and Future`); in
     an artist field it is part of names.
   - ` + ` never splits (`Dan + Shay`, `Florence + The Machine`).
   - A short built-in list of well-known acts with separators is shielded
     before splitting.
   - ` - Topic` is dropped; `Unknown artist` credits nobody.
3. **Parse the title** (`ArtistCredits.titleFeatures`): `(feat. …)`,
   `[ft. …]`, `(featuring …)`, `(with …)`, and an unbracketed `feat. …` up to
   the next ` - ` or bracket. `(Prod. by …)` and `(Live with …)` are not
   credits. A title guest already credited is marked featured (unless it is
   the first, lead credit); a new one is added.
4. **Merge**: one credit per name (case- and space-insensitive), ids kept,
   leads before guests.
5. **Check the whole name online.** When the leads came from splitting on
   `,` or `&` and none has an id, the picker searches the whole lead string
   first. An artist with exactly that name means it is one act, and the
   dialog shows that single artist. This covers acts the built-in list does
   not know without shipping a large list.

## 3. The picker

`openArtist(context, s, song)` is the single entry point (player artist
link, track menu "Go to artist", search rows, Explore, the desktop now
playing panel, library artist cards).

- One credit: opens the artist page as before.
- Several: an `AppDialog` "Choose an artist" lists each artist with a 48 dp
  circular photo, the name and "Artist" or "Featured artist", leads first.
  Photos and missing ids load in the background from an artist search by
  name (cached per name for the session, failures retried); rows show the
  person placeholder until then, and offline.
- Picking opens `openArtistCredit`: the provider page when the credit (or
  the lookup) has an id, otherwise a lookup by name for streams, with the
  known songs that credit that artist.

## 4. Limits and next steps

- Songs from other providers (Audius, Internet Archive, Piped/Invidious) and
  local files rely on string parsing; their ids are not mapped.
- Local tags: MediaStore joins multi-value artist tags. Reading the raw
  tag list (or `ARTISTS`/`TPE1` multi-values) would make local files exact.
- Library groups artists by the joined string; grouping by credit would
  list each artist once.
- Taste and Explore still key on the first artist id.
