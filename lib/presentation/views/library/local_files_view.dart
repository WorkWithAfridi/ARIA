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
                if (s.localLibrary.usesFolders &&
                    state.access == LocalLibraryAccess.granted)
                  IconButton(
                      tooltip: 'Add a music folder',
                      onPressed: state.scanning
                          ? null
                          : () => unawaited(s.localLibrary.addFolder()),
                      icon: PhosphorAssetIcon.fromMaterialIcon(
                          Icons.folder_outlined)),
                if (state.access == LocalLibraryAccess.granted)
                  IconButton(
                      tooltip: 'Scan again',
                      onPressed: state.scanning
                          ? null
                          : () => unawaited(s.localLibrary.refresh()),
                      icon: PhosphorAssetIcon.fromMaterialIcon(Icons.refresh)),
              ],
              // Built under the frame so it sees the mini player's clearance.
              child: Builder(
                  builder: (context) => ListView(
                      padding: pageInsets(context),
                      children: _children(context, state))))));

  /// The chosen folders, each with a remove button (desktop).
  List<Widget> _folders(BuildContext context, LocalLibraryState state) {
    if (state.folders.isEmpty) return const [];
    final theme = Theme.of(context);
    return [
      for (final folder in state.folders)
        Row(children: [
          PhosphorAssetIcon.fromMaterialIcon(Icons.folder_outlined, size: 16),
          const SizedBox(width: Space.s8),
          Expanded(
              child: Text(folder,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall)),
          IconButton(
              tooltip: 'Remove $folder',
              onPressed: state.scanning
                  ? null
                  : () => unawaited(s.localLibrary.removeFolder(folder)),
              icon: PhosphorAssetIcon.fromMaterialIcon(Icons.close, size: 16)),
        ]),
      const SizedBox(height: Space.s8),
    ];
  }

  List<Widget> _children(BuildContext context, LocalLibraryState state) {
    final theme = Theme.of(context);
    final folders = s.localLibrary.usesFolders;
    if (state.access == LocalLibraryAccess.unknown ||
        state.scanning && state.tracks.isEmpty) {
      return const [
        Padding(
            padding: EdgeInsets.all(Space.s32),
            child: Center(child: CircularProgressIndicator())),
      ];
    }
    if (state.access == LocalLibraryAccess.denied && folders) {
      return [
        EmptyView(
            title: 'Add your music folders',
            message: 'Choose a folder with FLAC, ALAC, WAV or other music '
                'files. ARIA reads it on this computer only.',
            icon: Icons.folder_outlined,
            action: FilledButton(
                onPressed: () => unawaited(s.localLibrary.addFolder()),
                child: const Text('Choose a folder'))),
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
      return [
        ..._folders(context, state),
        EmptyView(
            title: 'No music files found',
            message: folders
                ? 'These folders have no FLAC, ALAC, WAV, MP3, AAC or Opus '
                    'files. Add another folder.'
                : Features.current.has(Feature.filesAppLibrary)
                    ? 'Copy FLAC, ALAC, WAV, MP3 or AAC files to '
                        '${FilesAppLocalLibrary.filesAppLocation}, '
                        'then scan again.'
                    : 'Copy music to your phone, for example into the Music '
                        'folder, and it will show up here.',
            icon: folders ? Icons.folder_outlined : Icons.phone_android),
      ];
    }
    final tracks = state.tracks;
    final lossless = state.losslessCount;
    return [
      ..._folders(context, state),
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
