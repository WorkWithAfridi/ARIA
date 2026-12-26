part of '../../app/app.dart';

/// Opens the artist of [song]. A song credited to several artists ("A, B &
/// C", "A feat. B", "Song (with B)") first asks which one, in
/// [ArtistPickerDialog]; a single artist opens straight away.
Future<void> openArtist(BuildContext context, MusicSession s, Song song) async {
  final credits = song.artistCredits;
  if (credits.length <= 1) return _openSongArtist(context, s, song);
  final picked = await showAppDialog<ArtistPick>(
      context: context,
      builder: (_) => ArtistPickerDialog(s: s, song: song, credits: credits));
  if (picked == null || !context.mounted) return;
  return openArtistCredit(context, s, picked.credit,
      stream: song.isStream, artworkUrl: picked.artworkUrl);
}

/// The single artist of [song], as before credits were split.
Future<void> _openSongArtist(BuildContext context, MusicSession s, Song song) =>
    openScreen(
        context,
        CollectionPage(
            s: s,
            title: song.artist,
            items: s.knownTracks
                .where((x) => x.artistId == song.artistId)
                .toList(),
            kind: 'Artist',
            providerId: song.providerArtistId?.trim().isNotEmpty == true
                ? song.providerArtistId
                : null,
            lookupArtist: song.isStream));

/// Opens one credited artist's page: the provider page when the credit has
/// an id, a lookup by name for streams, and the known songs crediting them.
Future<void> openArtistCredit(
    BuildContext context, MusicSession s, ArtistCredit credit,
    {bool stream = true, String? artworkUrl}) {
  final items = s.knownTracks
      .where((song) => song.artistCredits
          .any((c) => c.key == credit.key || credit.hasId && c.id == credit.id))
      .toList();
  return openScreen(
      context,
      CollectionPage(
          s: s,
          title: credit.name,
          items: items,
          kind: 'Artist',
          providerId: credit.hasId ? credit.id : null,
          initialArtworkUrl: artworkUrl,
          lookupArtist: stream && !credit.hasId));
}

/// The artist picked in [ArtistPickerDialog], with what the lookup found.
@immutable
class ArtistPick {
  const ArtistPick(this.credit, {this.artworkUrl});
  final ArtistCredit credit;
  final String? artworkUrl;
}

/// "Which artist?": every artist credited on a song, leads first, each with
/// a photo and an Artist / Featured label. Photos and missing ids are looked
/// up by name in the background; offline the rows show initials.
class ArtistPickerDialog extends StatefulWidget {
  const ArtistPickerDialog(
      {super.key, required this.s, required this.song, required this.credits});
  final MusicSession s;
  final Song song;
  final List<ArtistCredit> credits;

  @override
  State<ArtistPickerDialog> createState() => _ArtistPickerDialogState();
}

class _ArtistPickerDialogState extends State<ArtistPickerDialog> {
  late List<ArtistCredit> _credits = widget.credits;
  final Map<String, SearchHit> _found = {};

  /// Lookups by name, shared across dialogs so reopening is instant.
  static final Map<String, Future<List<SearchHit>>> _searches = {};

  TypedMusicSearchRepository? get _search {
    final repository = widget.s.repository;
    if (widget.s.offline || repository is! TypedMusicSearchRepository) {
      return null;
    }
    return repository as TypedMusicSearchRepository;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_resolve());
  }

  Future<List<SearchHit>> _artists(String name) {
    final key = artistNameKey(name);
    final search = _search;
    if (search == null) return Future.value(const []);
    if (_searches.length > 64) _searches.remove(_searches.keys.first);
    return _searches[key] ??= search
        .searchItems(name, 'Artists')
        .then((page) => [
              for (final hit in page.items)
                if (hit.kind == 'artist' && hit.id.trim().isNotEmpty) hit
            ])
        .catchError((Object _) {
      // A failed lookup is retried next time rather than cached.
      _searches.remove(key);
      return const <SearchHit>[];
    });
  }

  Future<void> _resolve() async {
    if (_search == null) return;
    await _collapseWholeAct();
    await Future.wait([
      for (final credit in _credits)
        _artists(credit.name).then((hits) {
          final hit = hits
                  .where((h) => credit.hasId && h.id == credit.id)
                  .firstOrNull ??
              hits
                  .where((h) => artistNameKey(h.title) == credit.key)
                  .firstOrNull;
          if (hit == null || !mounted) return;
          setState(() => _found[credit.key] = hit);
        }),
    ]);
  }

  /// A string split on "," or "&" without provider ids may be one act the
  /// built-in list does not know ("Chase & Status"-style names). When the
  /// catalog has an artist named exactly the whole string, it is one.
  Future<void> _collapseWholeAct() async {
    final leads = [
      for (final c in _credits)
        if (c.role == ArtistRole.main) c
    ];
    if (leads.length < 2 || leads.any((c) => c.hasId)) return;
    final whole = ArtistCredits.mainSegment(widget.song.artist);
    if (!whole.contains(',') && !whole.contains('&')) return;
    final hits = await _artists(whole);
    final act = hits
        .where((h) => artistNameKey(h.title) == artistNameKey(whole))
        .firstOrNull;
    if (act == null || !mounted) return;
    setState(() {
      _credits = [
        ArtistCredit(act.title, id: act.id),
        for (final c in _credits)
          if (c.role == ArtistRole.featured) c,
      ];
      _found[artistNameKey(act.title)] = act;
    });
  }

  void _pick(ArtistCredit credit) {
    final hit = _found[credit.key];
    Navigator.of(context).pop(ArtistPick(
        hit == null || credit.hasId ? credit : credit.copyWith(id: hit.id),
        artworkUrl: hit?.artworkUrl));
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
        title: 'Choose an artist',
        message: _credits.length > 1
            ? 'This song credits ${_credits.length} artists.'
            : null,
        width: 420,
        scrollable: false,
        bleed: true,
        content: ListView(shrinkWrap: true, children: [
          for (final credit in _credits)
            _ArtistPickerRow(
                key: ValueKey('artist-pick-${credit.key}'),
                credit: credit,
                artworkUrl: _found[credit.key]?.artworkUrl,
                onTap: () => _pick(credit)),
        ]),
        secondary: DialogAction.close(context));
  }
}

class _ArtistPickerRow extends StatelessWidget {
  const _ArtistPickerRow(
      {super.key, required this.credit, required this.onTap, this.artworkUrl});
  final ArtistCredit credit;
  final String? artworkUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final url = sizedArtworkUrl(artworkUrl, 144);
    final role =
        credit.role == ArtistRole.featured ? 'Featured artist' : 'Artist';
    return ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.s24),
        leading: SizedBox.square(
            dimension: 48,
            // Artists are circles (DESIGN_SYSTEM: one geometry).
            child: ClipOval(
                child: AnimatedSwitcher(
                    duration: motionDuration(context, StudioMotion.state),
                    child: url == null
                        ? const ArtworkPlaceholder(
                            key: ValueKey('placeholder'), person: true)
                        : Image(
                            key: ValueKey(url),
                            image: ResizeImage(artworkImageProvider(url),
                                width: 144, height: 144),
                            fit: BoxFit.cover,
                            width: 48,
                            height: 48,
                            errorBuilder: (_, __, ___) =>
                                const ArtworkPlaceholder(person: true))))),
        title: Text(credit.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall),
        subtitle: Text(role,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: context.studio.foregroundSecondary)),
        trailing: const PhosphorAssetIcon(name: 'caret-right', size: 20));
  }
}
