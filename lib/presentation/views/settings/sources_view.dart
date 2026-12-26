part of '../../../app/app.dart';

/// Settings ▸ Music sources: where songs play from, in the order they are
/// tried, with each source's state and settings (docs/PROVIDERS.md §4.6).
class SourcesPage extends StatelessWidget {
  const SourcesPage({super.key, required this.s});
  final MusicSession s;

  static String kindLabel(ProviderKind kind) => switch (kind) {
        ProviderKind.owned => 'Your server',
        ProviderKind.youtube => 'Same song from YouTube Music',
        ProviderKind.catalog => 'May play a different recording',
      };

  static String statusLabel(ProviderEntry entry, DateTime now) =>
      switch (entry.status) {
        ProviderStatus.working => entry.successRate == null
            ? 'Ready'
            : 'Working · ${(entry.successRate! * 100).round()}% played',
        ProviderStatus.cooling =>
          'Paused after errors · back in ${max(1, entry.coolingUntil!.difference(now).inMinutes)} min',
        ProviderStatus.needsSetup => 'Needs setup',
        ProviderStatus.off => 'Off',
        ProviderStatus.remoteOff => 'Turned off by ARIA for now',
      };

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ProvidersViewModel, ProvidersState>(
          bloc: s.providers,
          builder: (context, state) {
            final vm = s.providers;
            final entries = vm.entries;
            final theme = Theme.of(context);
            final muted = theme.colorScheme.onSurfaceVariant;
            return DetailFrame(
                s: s,
                title: 'Music sources',
                transport: false,
                narrow: true,
                railMark: 'settings',
                child: ReorderableListView.builder(
                    padding: pagePadding,
                    buildDefaultDragHandles: false,
                    header: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              'ARIA tries these in order. When one fails, the '
                              'next one plays the song.',
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(color: muted)),
                          const SizedBox(height: Space.s16),
                          SettingsRow(
                              title: 'Choose automatically',
                              subtitle:
                                  'Sources that keep failing wait their turn',
                              control: CompactSwitch(
                                  label: 'Choose automatically',
                                  value: state.automatic,
                                  onChanged: vm.setAutomatic)),
                          const SizedBox(height: Space.s8),
                          const SectionTitle('Order'),
                        ]),
                    footer: Padding(
                        padding: const EdgeInsets.only(top: Space.s16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  'Catalog sources find the song by its title, '
                                  'artist and length. Only close matches play '
                                  'by themselves, and the player says where '
                                  'the song comes from.',
                                  style: theme.textTheme.bodySmall
                                      ?.copyWith(color: muted)),
                              const SizedBox(height: Space.s8),
                              TextButton(
                                  onPressed: vm.resetOrder,
                                  child: const Text('Reset order')),
                            ])),
                    itemCount: entries.length,
                    onReorder: (from, to) =>
                        vm.move(entries[from].id, to > from ? to - 1 : to),
                    itemBuilder: (context, index) => _SourceRow(
                        key: ValueKey(entries[index].id),
                        s: s,
                        entry: entries[index],
                        index: index,
                        count: entries.length)));
          });
}

class _SourceRow extends StatelessWidget {
  const _SourceRow(
      {super.key,
      required this.s,
      required this.entry,
      required this.index,
      required this.count});
  final MusicSession s;
  final ProviderEntry entry;
  final int index, count;

  @override
  Widget build(BuildContext context) {
    final vm = s.providers;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final status = SourcesPage.statusLabel(entry, DateTime.now());
    final configurable = entry.fields.isNotEmpty;
    return Semantics(
        customSemanticsActions: {
          if (index > 0)
            const CustomSemanticsAction(label: 'Move up'): () =>
                vm.move(entry.id, index - 1),
          if (index < count - 1)
            const CustomSemanticsAction(label: 'Move down'): () =>
                vm.move(entry.id, index + 1),
        },
        child: Row(children: [
          ReorderableDragStartListener(
              index: index,
              child: Tooltip(
                  message: 'Drag to reorder',
                  child: Padding(
                      padding: const EdgeInsets.all(Space.s8),
                      child: PhosphorAssetIcon(
                          name: 'dots-six-vertical', size: 20, color: muted)))),
          Expanded(
              child: SettingsRow(
                  title: entry.label,
                  subtitle: '${SourcesPage.kindLabel(entry.kind)} · $status',
                  onTap: configurable
                      ? () => showSourceSettings(context, s, entry)
                      : null,
                  control: entry.status == ProviderStatus.needsSetup
                      ? TextButton(
                          onPressed: () =>
                              showSourceSettings(context, s, entry),
                          child: const Text('Set up'))
                      : CompactSwitch(
                          label: entry.label,
                          value: entry.enabled,
                          onChanged: entry.status == ProviderStatus.remoteOff
                              ? null
                              : (value) => vm.setEnabled(entry.id, value)))),
        ]));
  }
}

/// A source's settings: its fields, a Test button and Save.
Future<void> showSourceSettings(
        BuildContext context, MusicSession s, ProviderEntry entry) =>
    showAppDialog<void>(
        context: context,
        builder: (_) => _SourceSettingsDialog(s: s, entry: entry));

class _SourceSettingsDialog extends StatefulWidget {
  const _SourceSettingsDialog({required this.s, required this.entry});
  final MusicSession s;
  final ProviderEntry entry;
  @override
  State<_SourceSettingsDialog> createState() => _SourceSettingsDialogState();
}

class _SourceSettingsDialogState extends State<_SourceSettingsDialog> {
  ProvidersViewModel get vm => widget.s.providers;
  ProviderEntry get entry => widget.entry;
  late final Map<String, TextEditingController> controllers = {
    for (final field in entry.fields)
      field.key: TextEditingController(text: vm.valueOf(entry.id, field)),
  };
  String? result;
  var checking = false;

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Map<String, String> get values => {
        for (final entry in controllers.entries) entry.key: entry.value.text,
      };

  Future<void> _test() async {
    setState(() {
      checking = true;
      result = null;
    });
    await vm.configure(entry.id, values);
    final error = await vm.check(entry.id);
    if (!mounted) return;
    setState(() {
      checking = false;
      result = error ?? 'Connected.';
    });
  }

  Future<void> _save() async {
    await vm.configure(entry.id, values);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
      title: entry.label,
      message: 'Test checks these settings before you save them.',
      width: 480,
      content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                for (final field in entry.fields) ...[
                  TextField(
                      controller: controllers[field.key],
                      obscureText: field.secret,
                      autocorrect: false,
                      enableSuggestions: !field.secret,
                      keyboardType: field.key == 'url'
                          ? TextInputType.url
                          : TextInputType.text,
                      decoration: InputDecoration(
                          labelText: field.optional
                              ? '${field.label} (optional)'
                              : field.label,
                          hintText: field.hint.isEmpty ? null : field.hint)),
                  const SizedBox(height: Space.s12),
                ],
                if (entry.fields.any((field) => field.secret))
                  Text(
                      'Passwords stay on this device and are left out of '
                      'library backups.',
                      style: Theme.of(context).textTheme.bodySmall),
                if (checking || result != null) ...[
                  const SizedBox(height: Space.s12),
                  Semantics(
                      liveRegion: true,
                      child: Text(checking ? 'Checking…' : result!,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: context.studio.foreground))),
                ],
              ]),
      secondary: DialogAction(checking ? 'Testing…' : 'Test',
          onPressed: checking ? null : () => unawaited(_test())),
      primary: DialogAction('Save', onPressed: () => unawaited(_save())));
}

/// "Try another source": the other sources that might play [song], with
/// how sure each catalog match is.
Future<void> showSourcePicker(BuildContext context, MusicSession s, Song song) {
  final alternatives = s.sourceAlternatives(song);
  return showAdaptiveSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) {
        var always = false;
        return StatefulBuilder(
            builder: (sheet, setState) => SafeArea(
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                        Space.s24, 0, Space.s24, Space.s24),
                    child: FutureBuilder(
                        future: alternatives,
                        builder: (sheet, snapshot) {
                          final rows = snapshot.data;
                          final theme = Theme.of(sheet);
                          return Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Try another source',
                                    style: theme.textTheme.titleLarge),
                                const SizedBox(height: Space.s8),
                                if (rows == null)
                                  const Padding(
                                      padding: EdgeInsets.symmetric(
                                          vertical: Space.s24),
                                      child: Center(
                                          child: CircularProgressIndicator(
                                              semanticsLabel:
                                                  'Looking for sources')))
                                else if (rows.isEmpty)
                                  Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: Space.s16),
                                      child: Text(
                                          'No other source has this song. '
                                          'Turn more on in Settings ▸ Music '
                                          'sources.',
                                          style: theme.textTheme.bodyMedium))
                                else ...[
                                  for (final row in rows)
                                    ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        title: Text(row.provider.label),
                                        subtitle: Text(_matchLabel(row.match)),
                                        onTap: () {
                                          Navigator.pop(sheet);
                                          s.playFromSource(
                                              song, row.provider.id,
                                              always: always);
                                        }),
                                  CheckboxListTile(
                                      contentPadding: EdgeInsets.zero,
                                      controlAffinity:
                                          ListTileControlAffinity.leading,
                                      value: always,
                                      onChanged: (value) =>
                                          setState(() => always = value!),
                                      title: const Text(
                                          'Always use it for this song')),
                                ],
                              ]);
                        }))));
      });
}

String _matchLabel(ProviderMatch? match) {
  if (match == null) return 'The same song';
  final found =
      [match.title, match.artist].where((part) => part.isNotEmpty).join(' · ');
  return switch (match.confidence) {
    MatchConfidence.sure => 'Close match: $found',
    _ => 'Might be a different recording: $found',
  };
}
