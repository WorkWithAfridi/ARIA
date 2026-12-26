part of '../../app/app.dart';

/// How an artist is credited on a song.
enum ArtistRole {
  /// A lead or co-lead artist ("A, B & C", "A x B").
  main,

  /// A guest: "feat.", "ft.", "featuring" or "(with …)".
  featured,
}

/// One artist credited on a song. [id] is the provider's artist id when the
/// provider sent one; parsed names have none and are looked up by name.
@immutable
class ArtistCredit {
  const ArtistCredit(this.name, {this.id, this.role = ArtistRole.main});

  final String name;
  final String? id;
  final ArtistRole role;

  /// Case- and space-insensitive identity of the name.
  String get key => artistNameKey(name);

  bool get hasId => id != null && id!.trim().isNotEmpty;

  ArtistCredit copyWith({String? id, ArtistRole? role}) =>
      ArtistCredit(name, id: id ?? this.id, role: role ?? this.role);

  Map<String, Object?> toJson() => {
        'name': name,
        if (hasId) 'id': id,
        if (role != ArtistRole.main) 'role': role.name
      };

  static ArtistCredit? fromJson(Object? value) {
    if (value is! Map) return null;
    final name = value['name'];
    if (name is! String || name.trim().isEmpty) return null;
    final id = value['id'];
    return ArtistCredit(name.trim(),
        id: id is String && id.trim().isNotEmpty ? id.trim() : null,
        role: value['role'] == ArtistRole.featured.name
            ? ArtistRole.featured
            : ArtistRole.main);
  }

  /// A provider's list of credits (`[{name, id}]`), or empty.
  static List<ArtistCredit> listFromJson(Object? value) => value is List
      ? List.unmodifiable(value.map(fromJson).whereType<ArtistCredit>())
      : const [];

  @override
  bool operator ==(Object other) =>
      other is ArtistCredit &&
      other.key == key &&
      other.id == id &&
      other.role == role;

  @override
  int get hashCode => Object.hash(key, id, role);

  @override
  String toString() => 'ArtistCredit($name, $id, ${role.name})';
}

/// The comparison key for artist names: lower case, single spaces.
String artistNameKey(String name) =>
    name.toLowerCase().replaceAll(_spaces, ' ').trim();

final _spaces = RegExp(r'\s+');

/// Works out every artist on a song from what the provider sent and what the
/// artist and title strings say. See docs/ARTIST_CREDITS.md.
///
/// Provider credits (YouTube Music sends one run per artist, with its id)
/// are trusted as they are. Strings are split on the separators catalogs
/// use: "feat." / "ft." / "featuring" for guests, then ";", " / ", "、",
/// "×", " x ", " vs. " and finally ", " and " & " for co-artists. Acts
/// whose names contain a separator ("Simon & Garfunkel", "Tyler, The
/// Creator", "AC/DC") are kept whole. Guests named in the title ("(feat.
/// B)", "[ft. B & C]", "(with B)") are added or marked as featured.
abstract final class ArtistCredits {
  /// Every credited artist, main artists first, without duplicates.
  static List<ArtistCredit> parse({
    required String artist,
    String title = '',
    List<ArtistCredit> provided = const [],
    String? primaryId,
  }) {
    final credits = <ArtistCredit>[];
    void add(ArtistCredit credit) {
      final name = _cleanName(credit.name);
      if (name.isEmpty || _placeholders.contains(artistNameKey(name))) return;
      final next = ArtistCredit(name, id: credit.id, role: credit.role);
      final i = credits.indexWhere((c) => c.key == next.key);
      if (i < 0) {
        credits.add(next);
      } else if (!credits[i].hasId && next.hasId) {
        credits[i] = credits[i].copyWith(id: next.id);
      }
    }

    if (provided.isNotEmpty) {
      for (final credit in provided) {
        if (credit.hasId) {
          // A provider artist with its own page is one act, whatever its
          // name contains.
          add(credit);
        } else {
          for (final part in splitArtistField(credit.name)) {
            add(part.copyWith(
                role: credit.role == ArtistRole.featured
                    ? ArtistRole.featured
                    : part.role));
          }
        }
      }
      // A provider string can name guests its runs leave out.
      for (final part in splitArtistField(artist)) {
        if (part.role == ArtistRole.featured) add(part);
      }
    } else {
      final parts = splitArtistField(artist);
      for (var i = 0; i < parts.length; i++) {
        final id = i == 0 && primaryId?.trim().isNotEmpty == true
            ? primaryId!.trim()
            : null;
        add(parts[i].copyWith(id: id));
      }
    }

    for (final guest in titleFeatures(title)) {
      final i = credits.indexWhere((c) => c.key == guest.key);
      if (i < 0) {
        add(guest);
      } else if (i > 0) {
        // Named as a guest in the title: featured, not a co-lead. The first
        // credit stays the lead even when a title repeats it.
        credits[i] = credits[i].copyWith(role: ArtistRole.featured);
      }
    }

    // Leads before guests, each group in credit order.
    return List.unmodifiable([
      ...credits.where((c) => c.role == ArtistRole.main),
      ...credits.where((c) => c.role == ArtistRole.featured),
    ]);
  }

  /// Splits an artist string into credits. Names after "feat." are
  /// featured; everything else is a main artist.
  static List<ArtistCredit> splitArtistField(String field) {
    var text = field.replaceAll(_spaces, ' ').trim();
    if (text.isEmpty) return const [];
    final guests = <String>[];
    // "A (feat. B)" inside the artist field itself.
    text = text.replaceAllMapped(_bracketFeature, (m) {
      guests.add(m.group(2)!);
      return ' ';
    }).trim();
    final marker = _featureMarker.firstMatch(text);
    if (marker != null) {
      guests.insert(0, text.substring(marker.end));
      text = text.substring(0, marker.start);
    }
    return [
      for (final name in splitNames(text)) ArtistCredit(name),
      for (final group in guests)
        for (final name in splitNames(group, list: true))
          ArtistCredit(name, role: ArtistRole.featured),
    ];
  }

  /// Guests named in a song title: "(feat. B)", "[ft. B & C]", "(with B)",
  /// "Song feat. B - Remix".
  static List<ArtistCredit> titleFeatures(String title) {
    final groups = <String>[];
    var rest = title.replaceAllMapped(_bracketFeature, (m) {
      groups.add(m.group(2)!);
      return ' ';
    });
    final marker = _featureMarker.firstMatch(rest);
    if (marker != null) {
      rest = rest.substring(marker.end);
      // "Song feat. B - Remix" / "Song ft. B (Live)": the guest list ends
      // at the next dash or bracket.
      final end = RegExp(r'\s+[-–—]\s+|[(\[]').firstMatch(rest);
      groups.add(end == null ? rest : rest.substring(0, end.start));
    }
    return [
      for (final group in groups)
        for (final name in splitNames(group, list: true))
          ArtistCredit(name, role: ArtistRole.featured),
    ];
  }

  /// Splits co-artists. [list] also splits on " and ", which guest lists
  /// use ("feat. Drake and Future") but artist fields do not (it is part of
  /// names like "Of Monsters and Men").
  static List<String> splitNames(String text, {bool list = false}) {
    var source = text.replaceAll(_spaces, ' ').trim();
    if (source.isEmpty) return const [];
    // Shield whole acts whose names contain a separator.
    final shielded = <String>[];
    for (final act in _knownActs) {
      source = source.replaceAllMapped(act, (m) {
        shielded.add(m.group(0)!);
        return '\u0000${shielded.length - 1}\u0000';
      });
    }
    // " x " is the usual collab joiner; an upper-case " X " counts only when
    // no lower-case one is used and a name follows, so "Lil Nas X & B"
    // keeps its X.
    final cross = RegExp(r'\s+x\s+').hasMatch(source)
        ? r'\s+x\s+'
        : r'\s+X\s+(?=[^\s&,;/])';
    final separators = RegExp(
        [
          r'\s*;\s*',
          r'\s+/\s+',
          r'\s*[、，]\s*',
          r'\s*×\s*',
          r'\s+(?:vs\.?|versus)\s+',
          r'\s*,\s*',
          r'\s+&\s+',
          if (list) r'\s+and\s+',
        ].join('|'),
        caseSensitive: false);
    // The cross keeps its case: "X" and "x" mean different things above.
    final parts =
        source.split(separators).expand((part) => part.split(RegExp(cross)));
    return [
      for (final part in parts)
        if (_cleanName(_unshield(part, shielded)) case final name
            when name.isNotEmpty)
          name,
    ];
  }

  /// The main-artist part of an artist string, before any "feat.".
  static String mainSegment(String field) {
    final text =
        field.replaceAll(_bracketFeature, ' ').replaceAll(_spaces, ' ');
    final marker = _featureMarker.firstMatch(text);
    return (marker == null ? text : text.substring(0, marker.start)).trim();
  }

  static String _unshield(String text, List<String> shielded) =>
      text.replaceAllMapped(RegExp('\u0000(\\d+)\u0000'),
          (m) => shielded[int.parse(m.group(1)!)]);

  /// Trims stray punctuation and YouTube's " - Topic" channel suffix.
  static String _cleanName(String name) => name
      .replaceAll(_spaces, ' ')
      .replaceFirst(RegExp(r'\s+-\s+Topic$', caseSensitive: false), '')
      .replaceAll(RegExp(r'^[\s,&;/·•\-–—]+|[\s,&;/·•\-–—]+$'), '')
      .trim();

  static final _featureMarker =
      RegExp(r'\s(?:feat\.?|ft\.?|featuring)\s+', caseSensitive: false);

  static final _bracketFeature = RegExp(
      r'[(\[]\s*(feat\.?|ft\.?|featuring|with)\s+([^)\]]+)[)\]]',
      caseSensitive: false);

  static const _placeholders = {'unknown artist', '<unknown>', 'unknown'};

  /// Well-known acts whose names contain a separator. The list is short on
  /// purpose: provider ids cover most streams, and the artist picker checks
  /// the whole string online before splitting it (docs/ARTIST_CREDITS.md).
  static final _knownActs = [
    for (final name in const [
      'Crosby, Stills, Nash & Young',
      'Crosby, Stills & Nash',
      'Earth, Wind & Fire',
      'Emerson, Lake & Palmer',
      'Blood, Sweat & Tears',
      'Peter, Paul and Mary',
      'Tyler, The Creator',
      'Simon & Garfunkel',
      'Daryl Hall & John Oates',
      'Hall & Oates',
      'Mumford & Sons',
      'Florence + The Machine',
      'Florence and the Machine',
      'Marina and the Diamonds',
      'Bob Marley & The Wailers',
      'Tom Petty and the Heartbreakers',
      'Hootie & the Blowfish',
      'Kool & the Gang',
      'Sly & the Family Stone',
      'Echo & the Bunnymen',
      'Katrina and the Waves',
      'Huey Lewis and the News',
      'Bruce Springsteen & The E Street Band',
      'Martha and the Vandellas',
      'Smokey Robinson & The Miracles',
      'Iron & Wine',
      'Years & Years',
      'Chase & Status',
      'Above & Beyond',
      'Brooks & Dunn',
      'Sam & Dave',
      'Ashford & Simpson',
      'Dan + Shay',
      'Mike + The Mechanics',
      'AC/DC',
      'Me First and the Gimme Gimmes',
      'Belle and Sebastian',
      'Of Monsters and Men',
      'Angus & Julia Stone',
      'Nick Cave & The Bad Seeds',
      'Joan Jett & the Blackhearts',
      'Derek & the Dominos',
      'Prince & The Revolution',
      'Gerry & the Pacemakers',
    ])
      RegExp('(?<![\\p{L}\\p{N}])${RegExp.escape(name)}(?![\\p{L}\\p{N}])',
          caseSensitive: false, unicode: true),
  ];
}
