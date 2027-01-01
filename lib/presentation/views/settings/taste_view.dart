part of '../../../app/app.dart';

/// Familiar, Balanced or Discover: how much of autoplay is music the
/// listener already knows.
class QueueMixPicker extends StatelessWidget {
  const QueueMixPicker({super.key, required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<AutoplayViewModel, AutoplayState>(
          bloc: s.autoplay,
          buildWhen: (a, b) => a.mix != b.mix,
          builder: (context, state) => Semantics(
              container: true,
              label: 'Autoplay mix',
              child: Wrap(spacing: Space.s8, runSpacing: Space.s8, children: [
                for (final mix in QueueMix.values)
                  ChoiceChip(
                      key: ValueKey('queue-mix-${mix.name}'),
                      label: Text(mix.label),
                      tooltip: queueMixHint(mix),
                      selected: state.mix == mix,
                      onSelected: (_) => s.autoplay.setMix(mix)),
              ])));
}

String queueMixHint(QueueMix mix) => switch (mix) {
      QueueMix.familiar => 'Mostly songs and artists you know',
      QueueMix.balanced => 'Music you know with new finds',
      QueueMix.discover => 'Mostly music that is new to you',
    };

/// Says why autoplay chose [song] and offers the two ways to steer it.
Future<void> showWhyThisSong(BuildContext context, MusicSession s, Song song) =>
    showAppDialog<void>(
        context: context,
        builder: (dialog) => AppDialog(
            title: 'Why this song',
            icon: 'info',
            message:
                '${song.title}: ${s.autoplay.reasonFor(song.id) ?? 'Picked for you'}.',
            secondary: DialogAction('Not now', onPressed: () {
              Navigator.pop(dialog);
              s.notNow(song);
            }),
            primary: DialogAction('More like this', onPressed: () {
              Navigator.pop(dialog);
              unawaited(s.autoplay.moreLike(song));
            })));

/// Settings → Your taste: the tastes ARIA found, how well its picks land,
/// and a way to start over. Everything shown stays on this device.
class TastePage extends StatelessWidget {
  const TastePage({super.key, required this.s});
  final MusicSession s;

  Future<void> _rename(BuildContext context, Taste taste) async {
    final controller = TextEditingController(text: taste.name);
    final name = await showAppDialog<String>(
        context: context,
        builder: (dialog) => AppDialog(
            title: 'Rename taste',
            width: 480,
            content: TextField(
                key: const ValueKey('taste-name'),
                autofocus: true,
                controller: controller,
                maxLength: 60,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(labelText: 'Name'),
                onSubmitted: (value) => Navigator.pop(dialog, value)),
            secondary: DialogAction.close(dialog),
            primary: DialogAction('Save',
                onPressed: () => Navigator.pop(dialog, controller.text))));
    // After the closing transition has released the text field.
    Future<void>.delayed(const Duration(milliseconds: 300), controller.dispose);
    if (name != null) s.renameTaste(taste.id, name);
  }

  Future<void> _reset(BuildContext context) async {
    final ok = await showConfirmDialog(context,
        title: 'Reset what ARIA learned?',
        message: 'Recommendations start again from your likes and listening '
            'history, which stay. Taste names and choices are removed.',
        icon: 'arrow-counter-clockwise',
        destructive: true,
        confirmLabel: 'Reset');
    if (!ok) return;
    s.resetTaste();
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('Recommendations will learn from scratch')));
    }
  }

  static String _percent(double value) => '${(value * 100).round()}%';

  Widget _figure(
          BuildContext context, String title, String detail, String value) =>
      ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(title),
          subtitle: Text(detail),
          trailing:
              Text(value, style: Theme.of(context).textTheme.titleMedium));

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.catalog,
        SessionAspect.listening,
        SessionAspect.library
      ],
      builder: (context) {
        final tastes = s.tastes;
        final report = s.recommendationReport;
        final muted = Theme.of(context)
            .textTheme
            .bodyMedium
            ?.copyWith(color: context.studio.foregroundSecondary);
        return DetailFrame(
            s: s,
            title: 'Your taste',
            transport: false,
            narrow: true,
            railMark: 'settings',
            child: ListView(padding: pagePadding, children: [
              Text(
                  'ARIA learns from what you play, skip and like. What it '
                  'learns stays on this device.',
                  style: muted),
              const SizedBox(height: Space.s24),
              const SectionTitle('Autoplay mix'),
              const SizedBox(height: Space.s8),
              QueueMixPicker(s: s),
              const SizedBox(height: Space.s24),
              const SectionTitle('Tastes'),
              if (tastes.isEmpty)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.s8),
                    child: Text(
                        'Play or like a few more songs and your tastes will '
                        'show up here.',
                        style: muted))
              else
                for (final taste in tastes)
                  ListTile(
                      key: ValueKey('taste-${taste.id}'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(taste.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                          '${taste.songs.length} ${taste.songs.length == 1 ? 'song' : 'songs'}'
                          '${taste.muted ? ' · Not used for picks' : ''}'),
                      onTap: () => _rename(context, taste),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        TextButton(
                            onPressed: () => _rename(context, taste),
                            child: Text('Rename',
                                semanticsLabel: 'Rename ${taste.name}')),
                        Semantics(
                            label: 'Recommend from ${taste.name}',
                            child: Switch(
                                value: !taste.muted,
                                onChanged: (on) => s.muteTaste(taste.id, !on))),
                      ])),
              const SizedBox(height: Space.s24),
              const SectionTitle('How picks are landing'),
              if (report.played == 0)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.s8),
                    child: Text('Nothing to show until autoplay has played.',
                        style: muted))
              else ...[
                _figure(
                    context,
                    'Skipped',
                    'Of the last ${report.played} autoplay songs',
                    _percent(report.skipRate)),
                _figure(context, 'Skipped within 10 seconds',
                    'The clearest misses', _percent(report.earlySkipRate)),
                _figure(
                    context,
                    'New songs you liked',
                    'First heard through autoplay',
                    '${report.newLiked} of ${report.newSongs}'),
              ],
              if (s.canMeasureSound) ...[
                const SizedBox(height: Space.s24),
                const SectionTitle('Experiment'),
                ValueListenableBuilder<bool>(
                    valueListenable: s.soundOrder,
                    builder: (context, on, _) => _SettingSwitch(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Smoother order by sound'),
                        subtitle: const Text(
                            'Measures loudness and brightness of songs you '
                            'play, and avoids sudden jumps in autoplay'),
                        value: on,
                        onChanged: s.setSoundOrder)),
              ],
              const SizedBox(height: Space.s24),
              Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonalIcon(
                      key: const ValueKey('taste-reset'),
                      onPressed: () => _reset(context),
                      icon: const PhosphorAssetIcon(
                          name: 'arrow-counter-clockwise', size: 20),
                      label: const Text('Reset recommendations'))),
              const SizedBox(height: Space.s24),
            ]));
      });
}
