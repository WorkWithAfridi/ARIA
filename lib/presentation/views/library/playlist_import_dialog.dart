part of '../../../app/app.dart';

/// Asks for a playlist link or a pasted song list and imports it into a new
/// local playlist (docs/TASTE_ENGINE.md, section 5). Returns the new
/// playlist's name, or null when the dialog was closed without a finished
/// import.
Future<String?> playlistImportDialog(BuildContext context, MusicSession s) {
  s.playlistImport.reset();
  return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (c) => _PlaylistImportDialog(s: s));
}

class _PlaylistImportDialog extends StatefulWidget {
  const _PlaylistImportDialog({required this.s});
  final MusicSession s;
  @override
  State<_PlaylistImportDialog> createState() => _PlaylistImportDialogState();
}

class _PlaylistImportDialogState extends State<_PlaylistImportDialog> {
  final _link = TextEditingController();
  final _list = TextEditingController();

  /// Paste a song list instead of a link.
  bool _pasting = false;

  /// Uncertain matches the listener left out, by index into `matches`.
  final _rejected = <int>{};
  PlaylistImportViewModel get _import => widget.s.playlistImport;

  @override
  void dispose() {
    _link.dispose();
    _list.dispose();
    super.dispose();
  }

  void _submit(PlaylistImportState state) {
    if (state.loading) return;
    if (state.status == PlaylistImportStatus.review) {
      _import.confirm(rejected: _rejected);
    } else if (_pasting) {
      _import.startPasted(_list.text);
    } else {
      _import.start(_link.text);
    }
  }

  void _switchMode() {
    _import.reset();
    setState(() => _pasting = !_pasting);
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<PlaylistImportViewModel, PlaylistImportState>(
          bloc: _import,
          listenWhen: (before, after) =>
              after.status == PlaylistImportStatus.done &&
              before.status != PlaylistImportStatus.done,
          listener: (c, state) => Navigator.pop(c, state.playlist),
          builder: (c, state) {
            final review = state.status == PlaylistImportStatus.review;
            final kept =
                state.sureCount + state.unsure.length - _rejected.length;
            return AppDialog(
                title: Text(review ? 'Check the matches' : 'Import playlist'),
                width: 480,
                // A fixed width: the review list has no intrinsic width, and
                // AlertDialog asks its content for one.
                content: SizedBox(
                    width: double.maxFinite,
                    child: review ? _review(c, state) : _form(c, state)),
                actions: [
                  TextButton(
                      onPressed: () {
                        if (state.loading || review) _import.cancel();
                        Navigator.pop(c);
                      },
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: state.loading || review && kept <= 0
                          ? null
                          : () => _submit(state),
                      child:
                          Text(review ? 'Create playlist ($kept)' : 'Import')),
                ]);
          });

  Widget _form(BuildContext c, PlaylistImportState state) {
    final text = Theme.of(c).textTheme;
    final muted = Theme.of(c).colorScheme.onSurfaceVariant;
    final failed = state.status == PlaylistImportStatus.failed;
    void clearError(String _) {
      if (failed) _import.reset();
    }

    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              _pasting
                  ? 'Paste one song per line, like "Artist – Title", or a CSV '
                      'export (for example from Exportify). Songs are found '
                      'on YouTube Music.'
                  : 'Paste a link to a Spotify, YouTube or YouTube Music '
                      'playlist or album. It becomes a playlist in your '
                      'library.',
              style: text.bodyMedium?.copyWith(color: muted)),
          const SizedBox(height: Space.s16),
          if (_pasting)
            TextField(
                autofocus: true,
                controller: _list,
                enabled: !state.loading,
                minLines: 5,
                maxLines: 8,
                keyboardType: TextInputType.multiline,
                onChanged: clearError,
                decoration: InputDecoration(
                    labelText: 'Songs',
                    hintText: 'Daft Punk – Digital Love\nRadiohead – Reckoner',
                    alignLabelWithHint: true,
                    errorText: failed ? state.error : null,
                    errorMaxLines: 4))
          else
            ValueListenableBuilder<TextEditingValue>(
                valueListenable: _link,
                builder: (c, value, _) {
                  final link = PlaylistImportLink.parse(value.text);
                  return TextField(
                      autofocus: true,
                      controller: _link,
                      enabled: !state.loading,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.go,
                      onSubmitted: (_) => _submit(state),
                      onChanged: clearError,
                      decoration: InputDecoration(
                          labelText: 'Playlist link',
                          hintText: 'open.spotify.com/playlist/…',
                          prefixIcon: const PhosphorAssetIcon(
                              name: 'list-plus', size: 20),
                          helperText: failed || value.text.isEmpty
                              ? null
                              : link?.kind.label ?? 'Not a playlist link yet',
                          errorText: failed ? state.error : null,
                          errorMaxLines: 4));
                }),
          if (!state.loading)
            Padding(
                padding: const EdgeInsets.only(top: Space.s8),
                child: TextButton(
                    onPressed: _switchMode,
                    child: Text(_pasting
                        ? 'Paste a link instead'
                        : 'Paste a list of songs instead'))),
          if (state.loading) ...[
            const SizedBox(height: Space.s16),
            LinearProgressIndicator(
                value: state.status == PlaylistImportStatus.matching &&
                        state.total > 0
                    ? state.found / state.total
                    : null),
            const SizedBox(height: Space.s8),
            Semantics(
                liveRegion: true,
                child: Text(_progress(state),
                    style: text.bodySmall?.copyWith(color: muted))),
          ],
        ]);
  }

  static String _progress(PlaylistImportState state) {
    String songs(int count) => '$count ${count == 1 ? 'song' : 'songs'}';
    if (state.status == PlaylistImportStatus.matching) {
      return 'Finding songs on YouTube Music… ${state.found} of ${state.total}';
    }
    if (state.found == 0) {
      return 'Loading ${state.link?.kind.label.toLowerCase() ?? 'playlist'}…';
    }
    return '${songs(state.found)} found'
        '${state.title.isEmpty ? '' : ' in ${state.title}'}';
  }

  Widget _review(BuildContext c, PlaylistImportState state) {
    final text = Theme.of(c).textTheme;
    final muted = Theme.of(c).colorScheme.onSurfaceVariant;
    final unsure = state.unsure, missing = state.missing;
    final indexes = {
      for (var i = 0; i < state.matches.length; i++) state.matches[i]: i
    };
    final height = min(360.0, MediaQuery.sizeOf(c).height * .45);
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              '${state.sureCount} of ${state.total} songs matched. '
              '${unsure.isEmpty ? '' : 'Untick any of the ${unsure.length} '
                  'uncertain matches that are wrong. '}'
              '${missing.isEmpty ? '' : '${missing.length} could not be found.'}'
              '${state.capped ? ' Spotify only shares the first 100 songs; '
                  'paste the rest as a list to add them.' : ''}',
              style: text.bodyMedium?.copyWith(color: muted)),
          const SizedBox(height: Space.s12),
          SizedBox(
              height: height,
              child: ListView(children: [
                for (final match in unsure)
                  CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: !_rejected.contains(indexes[match]),
                      onChanged: (keep) => setState(() => keep == true
                          ? _rejected.remove(indexes[match])
                          : _rejected.add(indexes[match]!)),
                      title: Text(
                          '${match.song!.title} · ${match.song!.artist}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                      subtitle: Text('For ${match.source.label}',
                          maxLines: 2, overflow: TextOverflow.ellipsis)),
                if (missing.isNotEmpty) ...[
                  Padding(
                      padding: const EdgeInsets.only(
                          top: Space.s12, bottom: Space.s4),
                      child: Text('Not found', style: text.titleSmall)),
                  for (final match in missing)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: Space.s4),
                        child: Text(match.source.label,
                            style: text.bodyMedium?.copyWith(color: muted))),
                ],
              ])),
        ]);
  }
}

/// Runs the import dialog, then shows the result and opens the playlist.
Future<void> importPlaylist(BuildContext context, MusicSession s) async {
  final name = await playlistImportDialog(context, s);
  if (name == null || !context.mounted) return;
  final state = s.playlistImport.state;
  final songs = state.found;
  final missing = state.total > songs ? state.total - songs : 0;
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
        content:
            Text('Imported $songs ${songs == 1 ? 'song' : 'songs'} into $name'
                '${state.partial ? '. Some songs could not be loaded.' : ''}'
                '${missing > 0 ? '. $missing not found.' : ''}'),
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
