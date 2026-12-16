part of '../../../app/app.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.s});
  final MusicSession s;
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final TextEditingController ctrl;
  @override
  void initState() {
    super.initState();
    ctrl = TextEditingController(text: widget.s.search.state.query);
  }

  String get category => widget.s.search.state.category;
  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  void search(String text) {
    ctrl.text = text;
    widget.s.search.query(text);
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: widget.s,
      aspects: const [
        SessionAspect.search,
        SessionAspect.catalog,
        SessionAspect.downloads,
        SessionAspect.preferences,
        SessionAspect.library
      ],
      builder: (context) {
        final s = widget.s, q = s.search.state.query.trim().toLowerCase();
        if (ctrl.text != s.search.state.query) {
          ctrl.value = TextEditingValue(
              text: s.search.state.query,
              selection:
                  TextSelection.collapsed(offset: s.search.state.query.length));
        }
        final found = (q.isEmpty ? s.availableTracks : s.search.state.results)
            .where((x) => !s.offline || s.downloaded.contains(x.id))
            .toList();
        final albumResults = s.albumGroups
            .where((a) =>
                '${a.title} ${a.artist}'.toLowerCase().contains(q) &&
                (!s.offline || a.trackIds.any(s.downloaded.contains)))
            .toList();
        final artistResults = s.artistGroups
            .where((a) =>
                a.name.toLowerCase().contains(q) &&
                (!s.offline ||
                    a.tracks.any((x) => s.downloaded.contains(x.id))))
            .toList();
        final playlistResults =
            s.playlists.where((p) => p.toLowerCase().contains(q)).toList();
        final empty = category == 'Songs'
            ? found.isEmpty
            : category == 'Albums'
                ? albumResults.isEmpty
                : category == 'Artists'
                    ? artistResults.isEmpty
                    : playlistResults.isEmpty;
        return Page(
            title: 'Search',
            child: ListView(padding: pagePadding, children: [
              TextField(
                  controller: ctrl,
                  onChanged: s.search.query,
                  onSubmitted: s.search.submit,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                      hintText: 'Songs, albums, artists',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: ctrl.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: () => search(''),
                              icon: const Icon(Icons.close)))),
              const SizedBox(height: 12),
              SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                      children: ['Songs', 'Albums', 'Artists', 'Playlists']
                          .map((c) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                  label: Text(c),
                                  selected: category == c,
                                  onSelected: (_) => s.search.category(c))))
                          .toList())),
              const SizedBox(height: 20),
              if (s.offline)
                Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(children: [
                      const Icon(Icons.offline_pin_outlined, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                          child: Text('Searching your offline library'))
                    ])),
              if (q.isEmpty) ...[
                Row(children: [
                  const Expanded(child: SectionTitle('Recent searches')),
                  if (s.recent.isNotEmpty)
                    TextButton(
                        onPressed: () {
                          s.clearHistory();
                        },
                        child: const Text('Clear history'))
                ]),
                if (s.recent.isEmpty)
                  const Padding(
                      padding: EdgeInsets.only(bottom: 24),
                      child: Text(
                          'Search for a song, album, or artist you love.')),
                ...s.recent.map((text) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.history),
                    title: Text(text),
                    onTap: () => search(text),
                    trailing: IconButton(
                        tooltip: 'Remove recent search',
                        onPressed: () {
                          s.removeRecent(text);
                        },
                        icon: const Icon(Icons.close, size: 18)))),
                const SizedBox(height: 12),
                const SectionTitle('Explore your sound'),
                Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (s.repository.isOnline) ...[
                        'Adele',
                        'Daft Punk',
                        'Ambient music',
                        'Jazz'
                      ] else ...[
                        'Nora Vale',
                        'Lunar Field',
                        'Soft Geometry',
                        'Blue Hours'
                      ]
                    ]
                        .map((t) => ActionChip(
                            label: Text(t), onPressed: () => search(t)))
                        .toList()),
                const SizedBox(height: 24)
              ],
              if (s.search.state.loading)
                const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator())),
              if (s.search.state.error.isNotEmpty)
                EmptyView(
                    title: 'Search unavailable',
                    message: s.search.state.error,
                    action: TextButton(
                        onPressed: s.search.retry, child: const Text('Retry'))),
              if (q.isNotEmpty &&
                  empty &&
                  !s.search.state.loading &&
                  s.search.state.error.isEmpty)
                EmptyView(
                    title: 'No results',
                    message:
                        'Try another song, album, or artist${s.offline ? ' or turn off offline mode' : ''}.',
                    icon: Icons.search_off),
              if (!empty && !s.search.state.loading) ...[
                SectionTitle(q.isEmpty ? 'Browse $category' : category),
                if (category == 'Songs')
                  ...found.map((x) => TrackRow(
                      song: x,
                      s: s,
                      onPlay: () {
                        s.rememberSearch(ctrl.text);
                        s.playFromCollection(x, found);
                      }))
                else if (category == 'Albums')
                  ...albumResults.map((a) => ListTile(
                      leading: Art(song: a.tracks.first, size: 48),
                      title: Text(a.title),
                      subtitle: Text(a.artist),
                      onTap: () {
                        s.rememberSearch(ctrl.text);
                        openAlbum(context, s, a.tracks.first);
                      }))
                else if (category == 'Artists')
                  ...artistResults.map((a) => ListTile(
                      leading: Art(song: a.tracks.first, size: 48),
                      title: Text(a.name),
                      subtitle: const Text('Artist'),
                      onTap: () {
                        s.rememberSearch(ctrl.text);
                        openArtist(context, s, a.tracks.first);
                      }))
                else
                  ...playlistResults.map((p) => ListTile(
                      leading: const Icon(Icons.queue_music),
                      title: Text(p),
                      subtitle:
                          Text('${s.playlistTracks[p]?.length ?? 0} tracks'),
                      onTap: () {
                        s.rememberSearch(ctrl.text);
                        openScreen(
                            context,
                            CollectionPage(
                                s: s,
                                title: p,
                                items: const [],
                                kind: 'Playlist'));
                      }))
              ]
            ]));
      });
}
