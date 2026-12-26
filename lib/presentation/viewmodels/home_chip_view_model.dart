import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

import '../../domain/domain.dart';

@immutable
class HomeChipState {
  HomeChipState({
    Iterable<HomeChip> chips = const [],
    this.selected,
    Iterable<DiscoverySection> sections = const [],
    this.loading = false,
    this.error = '',
  })  : chips = List.unmodifiable(chips),
        sections = List.unmodifiable(sections);

  /// Provider mood and activity filters from the last Home load.
  final List<HomeChip> chips;

  /// The active chip, or null for the personal feed.
  final HomeChip? selected;

  /// The active chip's shelves, in provider order.
  final List<DiscoverySection> sections;
  final bool loading;
  final String error;
}

/// Owns the Home chip row. A chip swaps the Home body for that chip's shelves;
/// it never writes taste, plays or the personal feed.
class HomeChipViewModel extends Cubit<HomeChipState> {
  HomeChipViewModel(this.repository,
      {DateTime Function()? clock, this.tasteSections})
      : _clock = clock ?? DateTime.now,
        super(HomeChipState());

  final MusicRepository repository;

  /// Extra shelves built from the listener's own taste for a chip. They load
  /// beside the provider's page and lead it; their failure is never an error.
  final Future<List<DiscoverySection>> Function(HomeChip chip)? tasteSections;
  final DateTime Function() _clock;
  int _generation = 0;
  final _cache = <String, (DateTime, List<DiscoverySection>)>{};
  static const cacheAge = Duration(minutes: 10);
  static const loadTimeout = Duration(seconds: 30);

  HomeChipsRepository? get _chips => repository is HomeChipsRepository
      ? repository as HomeChipsRepository
      : null;
  bool get supported => _chips != null;

  /// Replaces the chip list after a Home load. The selection survives only
  /// while its chip is still offered.
  void setChips(Iterable<HomeChip> chips) {
    if (isClosed) return;
    final list = chips.take(16).toList();
    if (list.isEmpty) return;
    final selected = state.selected;
    final keep = selected != null && list.contains(selected);
    if (!keep) _generation++;
    emit(HomeChipState(
        chips: list,
        selected: keep ? selected : null,
        sections: keep ? state.sections : const [],
        loading: keep && state.loading,
        error: keep ? state.error : ''));
  }

  /// Selects [chip]; selecting the active chip, or null, returns to the
  /// personal feed.
  Future<void> select(HomeChip? chip) async {
    if (isClosed) return;
    final repo = _chips;
    if (chip == null || chip == state.selected || repo == null) {
      _generation++;
      emit(HomeChipState(chips: state.chips));
      return;
    }
    final generation = ++_generation;
    final cached = _cache[chip.params];
    if (cached != null && _clock().difference(cached.$1) < cacheAge) {
      emit(HomeChipState(
          chips: state.chips, selected: chip, sections: cached.$2));
      return;
    }
    emit(HomeChipState(chips: state.chips, selected: chip, loading: true));
    await _load(repo, chip, generation);
  }

  /// Reloads the active chip, bypassing the cache (pull to refresh, Retry).
  Future<void> reload() async {
    final chip = state.selected;
    final repo = _chips;
    if (isClosed || chip == null || repo == null) return;
    final generation = ++_generation;
    _cache.remove(chip.params);
    emit(HomeChipState(
        chips: state.chips,
        selected: chip,
        sections: state.sections,
        loading: true));
    await _load(repo, chip, generation);
  }

  Future<void> _load(
      HomeChipsRepository repo, HomeChip chip, int generation) async {
    var providerFailed = false;
    final provider =
        repo.homeChipSections(chip).timeout(loadTimeout).catchError((Object _) {
      providerFailed = true;
      return <DiscoverySection>[];
    });
    final own =
        (tasteSections?.call(chip) ?? Future.value(const <DiscoverySection>[]))
            .timeout(const Duration(seconds: 20))
            .catchError((Object _) => <DiscoverySection>[]);
    final results = await Future.wait([own, provider]);
    if (isClosed || generation != _generation) return;
    final sections = [...results[0], ...results[1]];
    if (sections.isEmpty) {
      emit(HomeChipState(
          chips: state.chips,
          selected: chip,
          sections: state.sections,
          error: providerFailed
              ? 'Could not load ${chip.title}. Check your connection and retry.'
              : 'Nothing to show for ${chip.title} right now.'));
      return;
    }
    _cache[chip.params] = (_clock(), sections);
    emit(HomeChipState(chips: state.chips, selected: chip, sections: sections));
  }

  void restore(Map<String, dynamic> data) {
    final rows = data['homeChips'];
    if (rows is! List) return;
    final chips = rows
        .whereType<Map>()
        .map((row) => HomeChip((row['title'] as String? ?? '').trim(),
            (row['params'] as String? ?? '').trim()))
        .where((chip) => chip.title.isNotEmpty && chip.params.isNotEmpty);
    setChips(chips);
  }

  List<Map<String, String>> toJson() => [
        for (final chip in state.chips)
          {'title': chip.title, 'params': chip.params}
      ];
}
