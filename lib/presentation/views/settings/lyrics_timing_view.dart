part of '../../../app/app.dart';

/// −0.5, −0.1, +0.1 and +0.5 s: the buttons that shift lyrics.
class LyricsNudgeRow extends StatelessWidget {
  const LyricsNudgeRow({super.key, required this.onNudge, this.keyPrefix = ''});
  final void Function(int milliseconds) onNudge;
  final String keyPrefix;

  static const steps = [-500, -100, 100, 500];

  @override
  Widget build(BuildContext context) => Row(children: [
        for (final (i, step) in steps.indexed) ...[
          if (i > 0) const SizedBox(width: Space.s8),
          Expanded(
              child: Semantics(
                  button: true,
                  label: describeLyricsOffset(step)
                      .replaceFirst(' s ', ' seconds '),
                  excludeSemantics: true,
                  child: FilledButton.tonal(
                      key: ValueKey('${keyPrefix}lyrics-nudge-$step'),
                      style: FilledButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 40)),
                      onPressed: () => onNudge(step),
                      child: Text(
                          '${step > 0 ? '+' : '−'}${(step.abs() / 1000).toStringAsFixed(1)} s',
                          maxLines: 1)))),
        ],
      ]);
}

/// Settings ▸ Lyrics timing: an offset for every song (headphones that
/// lag), the playing song's own, and a way to forget all song offsets
/// (docs/LYRICS.md).
class LyricsTimingPage extends StatelessWidget {
  const LyricsTimingPage({super.key, required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<LyricsTimingViewModel, LyricsTimingState>(
          bloc: s.lyricsTiming,
          builder: (context, timing) {
            final theme = Theme.of(context);
            final muted = theme.colorScheme.onSurfaceVariant;
            final vm = s.lyricsTiming;
            final count = timing.songs.length;
            return DetailFrame(
                s: s,
                title: 'Lyrics timing',
                transport: false,
                narrow: true,
                railMark: 'settings',
                child: ListView(padding: pagePadding, children: [
                  Text(
                      'Synced lyrics are timed to the studio release. A music '
                      'video or another version can start earlier or later. '
                      'Fix one song from its lyrics: tap Timing, then tap the '
                      'line you hear.',
                      style:
                          theme.textTheme.bodyMedium?.copyWith(color: muted)),
                  const SizedBox(height: Space.s16),
                  const SectionTitle('All songs'),
                  Row(children: [
                    Expanded(
                        child: Semantics(
                            liveRegion: true,
                            child: Text(describeLyricsOffset(timing.global),
                                key: const ValueKey('lyrics-global-value'),
                                style: theme.textTheme.titleSmall))),
                    if (timing.global != 0)
                      TextButton(
                          onPressed: () => vm.setGlobal(0),
                          child: const Text('Reset')),
                  ]),
                  const SizedBox(height: Space.s8),
                  LyricsNudgeRow(onNudge: vm.nudgeGlobal, keyPrefix: 'global-'),
                  const SizedBox(height: Space.s8),
                  Text(
                      'For headphones or speakers that play behind the '
                      'screen. Adds to each song’s own timing.',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted)),
                  if (s.hasCurrent) ...[
                    const SizedBox(height: Space.s24),
                    SectionTitle('Now playing: ${s.current.title}'),
                    LyricsTimingBar(
                        s: s,
                        timingKey: s.lyricsTimingKey(s.current),
                        tapHint: false),
                  ],
                  const SizedBox(height: Space.s24),
                  const SectionTitle('Songs'),
                  Row(children: [
                    Expanded(
                        child: Text(
                            count == 0
                                ? 'No song has its own timing'
                                : count == 1
                                    ? '1 song has its own timing'
                                    : '$count songs have their own timing',
                            style: theme.textTheme.bodyMedium)),
                    if (count > 0)
                      TextButton(
                          key: const ValueKey('lyrics-reset-songs'),
                          onPressed: vm.resetSongs,
                          child: const Text('Reset all')),
                  ]),
                ]));
          });
}
