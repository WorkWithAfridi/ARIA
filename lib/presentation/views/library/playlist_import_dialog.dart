part of '../../../app/app.dart';

/// Asks for a playlist link and imports it into a new local playlist
/// (docs/TASTE_ENGINE.md, section 5). Returns the new playlist's name, or
/// null when the dialog was closed without a finished import.
Future<String?> playlistImportDialog(
    BuildContext context, MusicSession s) async {
  final import = s.playlistImport..reset();
  final controller = TextEditingController();
  final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (c) => BlocConsumer<PlaylistImportViewModel,
              PlaylistImportState>(
          bloc: import,
          listenWhen: (before, after) =>
              after.status == PlaylistImportStatus.done &&
              before.status != PlaylistImportStatus.done,
          listener: (c, state) => Navigator.pop(c, state.playlist),
          builder: (c, state) {
            final text = Theme.of(c).textTheme;
            final muted = Theme.of(c).colorScheme.onSurfaceVariant;
            void submit() {
              if (!state.loading) import.start(controller.text);
            }

            return AppDialog(
                title: const Text('Import playlist'),
                content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          'Paste a link to a YouTube or YouTube Music playlist '
                          'or album. It becomes a playlist in your library.',
                          style: text.bodyMedium?.copyWith(color: muted)),
                      const SizedBox(height: Space.s16),
                      ValueListenableBuilder<TextEditingValue>(
                          valueListenable: controller,
                          builder: (c, value, _) {
                            final link = PlaylistImportLink.parse(value.text);
                            final failed =
                                state.status == PlaylistImportStatus.failed;
                            return TextField(
                                autofocus: true,
                                controller: controller,
                                enabled: !state.loading,
                                keyboardType: TextInputType.url,
                                textInputAction: TextInputAction.go,
                                onSubmitted: (_) => submit(),
                                onChanged: (_) {
                                  if (failed) import.reset();
                                },
                                decoration: InputDecoration(
                                    labelText: 'Playlist link',
                                    hintText:
                                        'music.youtube.com/playlist?list=…',
                                    prefixIcon: const PhosphorAssetIcon(
                                        name: 'list-plus', size: 20),
                                    helperText: failed || value.text.isEmpty
                                        ? null
                                        : link?.kind.label ??
                                            'Not a playlist link yet',
                                    errorText: failed ? state.error : null,
                                    errorMaxLines: 4));
                          }),
                      if (state.loading) ...[
                        const SizedBox(height: Space.s16),
                        const LinearProgressIndicator(),
                        const SizedBox(height: Space.s8),
                        Semantics(
                            liveRegion: true,
                            child: Text(
                                state.found == 0
                                    ? 'Loading ${state.link?.kind.label.toLowerCase() ?? 'playlist'}…'
                                    : '${state.found} ${state.found == 1 ? 'song' : 'songs'} found'
                                        '${state.title.isEmpty ? '' : ' in ${state.title}'}',
                                style: text.bodySmall?.copyWith(color: muted))),
                      ],
                    ]),
                actions: [
                  TextButton(
                      onPressed: () {
                        if (state.loading) import.cancel();
                        Navigator.pop(c);
                      },
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: state.loading ? null : submit,
                      child: const Text('Import')),
                ]);
          }));
  // Dispose after the dialog's closing transition has released its field.
  Future<void>.delayed(const Duration(milliseconds: 300), controller.dispose);
  return result;
}

/// Runs the import dialog, then shows the result and opens the playlist.
Future<void> importPlaylist(BuildContext context, MusicSession s) async {
  final name = await playlistImportDialog(context, s);
  if (name == null || !context.mounted) return;
  final state = s.playlistImport.state;
  final songs = state.found;
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
        content:
            Text('Imported $songs ${songs == 1 ? 'song' : 'songs'} into $name'
                '${state.partial ? '. Some songs could not be loaded.' : ''}'),
        action: SnackBarAction(
            label: 'Open',
            onPressed: () => openScreen(
                context,
                CollectionPage(
                    s: s,
                    title: name,
                    items: s.tracksForPlaylist(name),
                    kind: 'Playlist')))));
}
