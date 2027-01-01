part of '../../../app/app.dart';

/// "12.4 MB" for a download size; empty when unknown.
String formatUpdateSize(int bytes) {
  if (bytes <= 0) return '';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble(), unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(unit < 2 ? 0 : 1)} ${units[unit]}';
}

/// Release notes are Markdown from git-cliff. The sheet shows plain lines:
/// headings stay as headings, list markers become bullets, links lose their
/// markup.
List<({bool heading, String text})> parseReleaseNotes(String notes) {
  final lines = <({bool heading, String text})>[];
  final link = RegExp(r'\[([^\]]+)\]\([^)]*\)');
  for (var raw in const LineSplitter().convert(notes)) {
    raw = raw.trim();
    if (raw.isEmpty) continue;
    final heading = RegExp(r'^#{1,6}\s+').firstMatch(raw);
    final text = (heading == null
            ? raw.replaceFirst(RegExp(r'^[-*]\s+'), '')
            : raw.substring(heading.end))
        .replaceAllMapped(link, (m) => m[1]!)
        .replaceAll('**', '')
        .replaceAll('`', '')
        .trim();
    if (text.isNotEmpty) lines.add((heading: heading != null, text: text));
  }
  return lines;
}

String _checkedAgo(DateTime? at, DateTime now) {
  if (at == null) return 'Not checked yet';
  final age = now.difference(at);
  if (age.inMinutes < 1) return 'Checked just now';
  if (age.inHours < 1) return 'Checked ${age.inMinutes} min ago';
  if (age.inDays < 1) return 'Checked ${age.inHours} h ago';
  return 'Checked ${age.inDays} d ago';
}

/// The one button that moves an update forward in its current phase.
({String label, VoidCallback? onTap}) _updateAction(
    UpdateState state, UpdateViewModel updates) {
  final canSelf = state.unsupportedReason == null;
  switch (state.phase) {
    case UpdatePhase.available:
      return (
        label: canSelf ? 'Update' : 'Open release page',
        onTap: updates.startUpdate
      );
    case UpdatePhase.downloading:
      return (label: 'Cancel', onTap: updates.cancel);
    case UpdatePhase.ready:
      return state.needsPermission
          ? (label: 'Allow installs', onTap: updates.openInstallSettings)
          : (label: 'Install', onTap: updates.install);
    case UpdatePhase.installing:
      return (label: 'Installing…', onTap: null);
    case UpdatePhase.failed:
      return state.metered
          ? (
              label: 'Use mobile data',
              onTap: () => updates.retry(allowMetered: true)
            )
          : (label: 'Try again', onTap: updates.retry);
    case UpdatePhase.saved:
    case UpdatePhase.idle:
    case UpdatePhase.checking:
    case UpdatePhase.upToDate:
      return (label: '', onTap: null);
  }
}

/// What is happening, in one sentence.
String _updateHeadline(UpdateState state) {
  final version = state.release?.version;
  return switch (state.phase) {
    UpdatePhase.downloading => state.progress == null
        ? 'Downloading $version'
        : 'Downloading $version · ${(state.progress! * 100).round()}%',
    UpdatePhase.ready => state.needsPermission
        ? 'Allow ARIA to install updates'
        : 'ARIA $version is ready to install',
    UpdatePhase.installing => 'Installing ARIA $version',
    UpdatePhase.saved => 'Saved to Downloads. Extract it to finish updating.',
    UpdatePhase.failed => state.error ?? 'The update did not finish.',
    _ => 'ARIA $version is available',
  };
}

/// The Home notice: shown when a newer release exists.
class UpdateNotice extends StatelessWidget {
  const UpdateNotice({super.key, required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) {
    final updates = s.updates;
    if (updates == null) return const SizedBox.shrink();
    return BlocBuilder<UpdateViewModel, UpdateState>(
        bloc: updates,
        builder: (context, state) {
          if (!state.showNotice) return const SizedBox.shrink();
          final action = _updateAction(state, updates);
          final scheme = Theme.of(context).colorScheme;
          final busy = state.phase == UpdatePhase.downloading ||
              state.phase == UpdatePhase.installing;
          return Padding(
              key: const ValueKey('update-notice'),
              padding: const EdgeInsets.only(bottom: 16),
              child: Surface(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => showUpdateSheet(context, s),
                    child: Row(children: [
                      const SizedBox(width: 4),
                      PhosphorAssetIcon(
                          name: state.phase == UpdatePhase.failed
                              ? 'info'
                              : 'download-simple',
                          color: scheme.primary),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(_updateHeadline(state)))),
                      if (action.label.isNotEmpty)
                        TextButton(
                            key: const ValueKey('update-action'),
                            onPressed: action.onTap,
                            child: Text(action.label)),
                      if (!state.mandatory &&
                          (state.phase == UpdatePhase.available ||
                              state.phase == UpdatePhase.saved ||
                              state.phase == UpdatePhase.failed))
                        IconButton(
                            tooltip: 'Later',
                            onPressed: updates.later,
                            icon: const PhosphorAssetIcon(name: 'x', size: 20)),
                    ])),
                if (busy)
                  Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: LinearProgressIndicator(
                          value: state.phase == UpdatePhase.downloading
                              ? state.progress
                              : null)),
              ])));
        });
  }
}

/// Version, size and notes, with the same action as the notice.
Future<void> showUpdateSheet(BuildContext context, MusicSession s) =>
    showAdaptiveSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (c) => UpdateSheet(s: s));

class UpdateSheet extends StatelessWidget {
  const UpdateSheet({super.key, required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) {
    final updates = s.updates;
    if (updates == null) return const SizedBox.shrink();
    return BlocBuilder<UpdateViewModel, UpdateState>(
        bloc: updates,
        builder: (context, state) {
          final release = state.release;
          final theme = Theme.of(context);
          if (release == null) {
            return Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                child: Text('ARIA is up to date.',
                    style: theme.textTheme.titleMedium));
          }
          final action = _updateAction(state, updates);
          final notes = parseReleaseNotes(release.notes);
          final info = updates.sizeLabel(release);
          return SafeArea(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ARIA ${release.version}',
                            style: theme.textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text(
                            [
                              if (state.current != null)
                                'You have ${state.current}',
                              if (info.isNotEmpty) info,
                            ].join(' · '),
                            style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant)),
                        if (state.unsupportedReason != null) ...[
                          const SizedBox(height: 12),
                          Text('${state.unsupportedReason}',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant)),
                        ],
                        if (state.phase != UpdatePhase.available) ...[
                          const SizedBox(height: 16),
                          Text(_updateHeadline(state),
                              style: theme.textTheme.bodyLarge),
                          if (state.phase == UpdatePhase.downloading ||
                              state.phase == UpdatePhase.installing) ...[
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                                value: state.phase == UpdatePhase.downloading
                                    ? state.progress
                                    : null),
                          ],
                          if (state.phase == UpdatePhase.installing) ...[
                            const SizedBox(height: 8),
                            Text('Playback stops while ARIA updates.',
                                style: theme.textTheme.bodySmall),
                          ],
                        ],
                        if (notes.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Flexible(
                              child: SingleChildScrollView(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                for (final line in notes)
                                  Padding(
                                      padding: EdgeInsets.only(
                                          top: line.heading ? 12 : 4),
                                      child: Text(
                                          line.heading
                                              ? line.text
                                              : '•  ${line.text}',
                                          style: line.heading
                                              ? theme.textTheme.titleSmall
                                              : theme.textTheme.bodyMedium)),
                              ]))),
                        ],
                        const SizedBox(height: 16),
                        Row(children: [
                          TextButton(
                              onPressed: () => unawaited(updates.installer
                                  .openReleasePage(release.notesUrl)),
                              child: const Text('Full release notes')),
                          const Spacer(),
                          if (!state.mandatory &&
                              state.phase == UpdatePhase.available) ...[
                            TextButton(
                                onPressed: () {
                                  updates.skip();
                                  Navigator.of(context).pop();
                                },
                                child: const Text('Skip this version')),
                            const SizedBox(width: 8),
                          ],
                          if (action.label.isNotEmpty)
                            FilledButton(
                                key: const ValueKey('update-sheet-action'),
                                onPressed: action.onTap,
                                child: Text(action.label)),
                        ]),
                      ])));
        });
  }
}

/// Settings → About & updates.
class UpdatesPage extends StatelessWidget {
  const UpdatesPage({super.key, required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) {
    final updates = s.updates!;
    return BlocBuilder<UpdateViewModel, UpdateState>(
        bloc: updates,
        builder: (context, state) {
          final scheme = Theme.of(context).colorScheme;
          final checking = state.phase == UpdatePhase.checking;
          final status = switch (state.phase) {
            UpdatePhase.checking => 'Checking…',
            UpdatePhase.upToDate => 'ARIA is up to date',
            UpdatePhase.failed when state.release == null =>
              state.error ?? 'The update check failed',
            _ when state.hasUpdate =>
              'Version ${state.release!.version} is available',
            _ => _checkedAgo(state.lastCheckAt, DateTime.now()),
          };
          return DetailFrame(
              s: s,
              title: 'About & updates',
              transport: false,
              narrow: true,
              railMark: 'settings',
              child: ListView(padding: pagePadding, children: [
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const PhosphorAssetIcon(name: 'info'),
                    title: const Text('Installed version'),
                    subtitle: Text(state.current?.toString() ?? 'Unknown')),
                ListTile(
                    key: const ValueKey('check-for-updates'),
                    contentPadding: EdgeInsets.zero,
                    leading: checking
                        ? const SizedBox.square(
                            dimension: 24,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const PhosphorAssetIcon(name: 'download-simple'),
                    title: const Text('Check for updates'),
                    subtitle: Text(status),
                    onTap: checking ? null : () => updates.check(manual: true)),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const PhosphorAssetIcon(name: 'check-circle'),
                    title: const Text('Check automatically'),
                    subtitle: const Text('Look for a new release once a day'),
                    value: state.autoCheck,
                    onChanged: updates.setAutoCheck),
                if (state.unsupportedReason != null) ...[
                  const SizedBox(height: 8),
                  Text(state.unsupportedReason!,
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                ],
                if (state.hasUpdate) ...[
                  const SizedBox(height: 16),
                  FilledButton(
                      onPressed: () => showUpdateSheet(context, s),
                      child:
                          Text('See what is new in ${state.release!.version}')),
                ],
              ]));
        });
  }
}

/// Home's offer of the real app in a narrow browser window, until dismissed.
/// Wide windows have the button in the top bar (docs/WEB_EMBED.md).
class InstallHint extends StatelessWidget {
  const InstallHint({super.key, required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) {
    final install = s.install;
    if (install == null ||
        MediaQuery.sizeOf(context).width >= desktopRailWidth) {
      return const SizedBox.shrink();
    }
    return BlocBuilder<InstallViewModel, bool>(
        bloc: install,
        builder: (context, offered) => !offered
            ? const SizedBox.shrink()
            : Padding(
                key: const ValueKey('install-hint'),
                padding: const EdgeInsets.only(bottom: Space.s16),
                child: Surface(
                    child: Row(children: [
                  const SizedBox(width: Space.s4),
                  const PhosphorAssetIcon(name: 'download-simple'),
                  const SizedBox(width: Space.s12),
                  const Expanded(
                      child: Text('Install ARIA · Downloads and equalizer')),
                  TextButton(
                      onPressed: install.install, child: const Text('Install')),
                  IconButton(
                      tooltip: 'Dismiss',
                      onPressed: install.dismissHint,
                      icon: const PhosphorAssetIcon(name: 'x', size: 20)),
                ]))));
  }
}
