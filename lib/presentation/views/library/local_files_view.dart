part of '../../../app/app.dart';

/// Library ▸ On this device: the music files on the phone, lossless
/// included (docs/AUDIO_HIFI.md H4a). Access is asked for only from here.
class LocalFilesPage extends StatefulWidget {
  const LocalFilesPage({super.key, required this.s});
  final MusicSession s;
  @override
  State<LocalFilesPage> createState() => _LocalFilesPageState();
}

class _LocalFilesPageState extends State<LocalFilesPage> {
  MusicSession get s => widget.s;

  @override
  void initState() {
    super.initState();
    unawaited(s.localLibrary.refresh());
  }

  static const _source = QueueSource('On this device', '');

  @override
  Widget build(BuildContext context) => BlocBuilder<LocalLibraryViewModel,
          LocalLibraryState>(
      bloc: s.localLibrary,
      builder: (context, state) => SessionView(
          session: s,
          aspects: const [SessionAspect.track, SessionAspect.preferences],
          builder: (context) => DetailFrame(
              s: s,
              title: 'On this device',
              section: true,
              actions: [
                if (state.access == LocalLibraryAccess.granted)
                  IconButton(
                      tooltip: 'Scan again',
                      onPressed: state.scanning
                          ? null
                          : () => unawaited(s.localLibrary.refresh()),
                      icon: PhosphorAssetIcon.fromMaterialIcon(Icons.refresh)),
              ],
              child: ListView(
                  padding: pagePadding, children: _children(context, state)))));

  List<Widget> _children(BuildContext context, LocalLibraryState state) {
    final theme = Theme.of(context);
    if (state.access == LocalLibraryAccess.unknown ||
        state.scanning && state.tracks.isEmpty) {
      return const [
        Padding(
            padding: EdgeInsets.all(Space.s32),
            child: Center(child: CircularProgressIndicator())),
      ];
    }
    if (state.access == LocalLibraryAccess.denied) {
      return [
        EmptyView(
            title: 'Play the music on your phone',
            message: 'Allow ARIA to read your audio files to play FLAC, '
                'ALAC, WAV and other files here. Nothing leaves your device.',
            icon: Icons.phone_android,
            action: FilledButton(
                onPressed: () => unawaited(s.localLibrary.requestAccess()),
                child: const Text('Allow access'))),
      ];
    }
    if (state.error.isNotEmpty && state.tracks.isEmpty) {
      return [
        EmptyView(
            title: 'Something went wrong',
            message: state.error,
            icon: Icons.phone_android,
            action: TextButton(
                onPressed: () => unawaited(s.localLibrary.refresh()),
                child: const Text('Try again'))),
      ];
    }
    if (state.tracks.isEmpty) {
      return const [
        EmptyView(
            title: 'No music files found',
            message: 'Copy music to your phone, for example into the Music '
                'folder, and it will show up here.',
            icon: Icons.phone_android),
      ];
    }
    final tracks = state.tracks;
    final lossless = state.losslessCount;
    return [
      Text(
          [
            '${tracks.length} song${tracks.length == 1 ? '' : 's'}',
            if (lossless > 0) '$lossless lossless',
          ].join(' · '),
          style: theme.textTheme.bodySmall),
      const SizedBox(height: Space.s8),
      for (final song in tracks)
        TrackRow(
            song: song,
            s: s,
            onPlay: () => s.playFromCollection(song, tracks, source: _source)),
    ];
  }
}
