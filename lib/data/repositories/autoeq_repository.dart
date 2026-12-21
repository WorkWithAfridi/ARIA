part of '../../app/app.dart';

/// One headphone in the AutoEQ index.
@immutable
class AutoEqEntry {
  const AutoEqEntry({required this.name, required this.path, required this.source});
  final String name;

  /// Path under `results/`, URL-encoded as in the index.
  final String path;

  /// Who measured it ("oratory1990", "crinacle on GRAS 43AG-7").
  final String source;
}

/// Headphone correction curves from AutoEQ (github.com/jaakkopasanen/AutoEq,
/// MIT-licensed measurements). Nothing is bundled: the index is fetched only
/// when the user opens the search, and only public files are requested, so
/// nothing about the user leaves the device. Profiles are cached once
/// downloaded.
class AutoEqRepository {
  AutoEqRepository({http.Client? client}) : _client = client;
  final http.Client? _client;

  static const _base =
      'https://raw.githubusercontent.com/jaakkopasanen/AutoEq/master/results';
  static const _timeout = Duration(seconds: 20);

  Future<List<AutoEqEntry>>? _index;

  /// Every entry, in index order. Retried on the next call after a failure.
  Future<List<AutoEqEntry>> index() =>
      _index ??= _loadIndex().catchError((Object error) {
        _index = null;
        throw error;
      });

  Future<List<AutoEqEntry>> _loadIndex() async {
    final body = await _get('$_base/INDEX.md');
    return parseIndex(body);
  }

  /// Entries whose name contains every word of [query], best first.
  Future<List<AutoEqEntry>> search(String query, {int limit = 40}) async {
    final words = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return const [];
    final all = await index();
    final hits = [
      for (final e in all)
        if (words.every(e.name.toLowerCase().contains)) e
    ];
    // Names that start with the query first, then shorter names.
    hits.sort((a, b) {
      final q = words.first;
      final sa = a.name.toLowerCase().startsWith(q) ? 0 : 1;
      final sb = b.name.toLowerCase().startsWith(q) ? 0 : 1;
      if (sa != sb) return sa - sb;
      return a.name.length - b.name.length;
    });
    return hits.take(limit).toList();
  }

  /// The parametric profile for [entry].
  Future<HeadphoneProfile> profile(AutoEqEntry entry) async {
    final key = 'autoeq-v1:${entry.path}';
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(key);
      if (cached != null) {
        final parsed = ParametricEqText.parse(cached);
        if (parsed != null) {
          return HeadphoneProfile(name: entry.name, filters: parsed.filters);
        }
      }
    } catch (_) {}
    final file = Uri.decodeComponent(entry.path.split('/').last);
    final text = await _get(
        '$_base/${entry.path}/${Uri.encodeComponent('$file ParametricEQ.txt')}');
    final parsed = ParametricEqText.parse(text);
    if (parsed == null) throw const FormatException('No filters in profile');
    try {
      await prefs?.setString(key, text);
    } catch (_) {}
    return HeadphoneProfile(name: entry.name, filters: parsed.filters);
  }

  /// Lines like `- [Sennheiser HD 600](./oratory1990/over-ear/Sennheiser%20HD%20600) by oratory1990`.
  static List<AutoEqEntry> parseIndex(String markdown) {
    final line = RegExp(r'^- \[(.+)\]\(\./(.+)\) by (.+)$');
    return [
      for (final raw in const LineSplitter().convert(markdown))
        if (line.firstMatch(raw.trim()) case final RegExpMatch m)
          AutoEqEntry(name: m.group(1)!, path: m.group(2)!, source: m.group(3)!)
    ];
  }

  Future<String> _get(String url) async {
    final client = _client ?? http.Client();
    try {
      final response = await client.get(Uri.parse(url)).timeout(_timeout);
      if (response.statusCode != 200) {
        throw http.ClientException('AutoEQ returned ${response.statusCode}');
      }
      return utf8.decode(response.bodyBytes);
    } finally {
      if (_client == null) client.close();
    }
  }
}
