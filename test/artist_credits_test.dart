import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

List<String> names(List<ArtistCredit> credits) =>
    [for (final c in credits) c.name];

List<String> guests(List<ArtistCredit> credits) => [
      for (final c in credits)
        if (c.role == ArtistRole.featured) c.name
    ];

List<ArtistCredit> parse(String artist, [String title = '']) =>
    ArtistCredits.parse(artist: artist, title: title);

void main() {
  group('artist field', () {
    for (final (field, expected) in [
      ('Drake', ['Drake']),
      ('Calvin Harris, Dua Lipa', ['Calvin Harris', 'Dua Lipa']),
      ('Ed Sheeran & Justin Bieber', ['Ed Sheeran', 'Justin Bieber']),
      (
        'Rihanna, Kanye West & Paul McCartney',
        ['Rihanna', 'Kanye West', 'Paul McCartney']
      ),
      ('Marshmello x Bastille', ['Marshmello', 'Bastille']),
      ('DJ Snake X Lil Jon', ['DJ Snake', 'Lil Jon']),
      ('Lil Nas X & Billy Ray Cyrus', ['Lil Nas X', 'Billy Ray Cyrus']),
      ('Lil Nas X x Jack Harlow', ['Lil Nas X', 'Jack Harlow']),
      ('Lil Nas X', ['Lil Nas X']),
      ('Malcolm X', ['Malcolm X']),
      ('YOASOBI × Ado', ['YOASOBI', 'Ado']),
      ('Daft Punk vs. Justice', ['Daft Punk', 'Justice']),
      ('Artist One / Artist Two', ['Artist One', 'Artist Two']),
      ('Artist One; Artist Two', ['Artist One', 'Artist Two']),
      ('AC/DC', ['AC/DC']),
      ('Simon & Garfunkel', ['Simon & Garfunkel']),
      ('Earth, Wind & Fire', ['Earth, Wind & Fire']),
      ('Tyler, The Creator & Kali Uchis', ['Tyler, The Creator', 'Kali Uchis']),
      ('Mumford & Sons, Baaba Maal', ['Mumford & Sons', 'Baaba Maal']),
      ('Of Monsters and Men', ['Of Monsters and Men']),
      ('Coldplay - Topic', ['Coldplay']),
      ('  Calvin  Harris ,, Dua Lipa ', ['Calvin Harris', 'Dua Lipa']),
    ]) {
      test(field, () => expect(names(parse(field)), expected));
    }

    test('names after feat. are guests', () {
      final credits = parse('Post Malone feat. 21 Savage');
      expect(names(credits), ['Post Malone', '21 Savage']);
      expect(guests(credits), ['21 Savage']);
      expect(guests(parse('A ft. B & C')), ['B', 'C']);
      expect(guests(parse('A featuring B and C')), ['B', 'C']);
      expect(guests(parse('A (feat. B)')), ['B']);
    });

    test('placeholders credit nobody', () {
      expect(parse('Unknown artist'), isEmpty);
      expect(parse('<unknown>'), isEmpty);
      expect(parse(''), isEmpty);
    });
  });

  group('title', () {
    for (final (title, expected) in [
      ('Señorita (feat. Camila Cabello)', ['Camila Cabello']),
      ('Stay (with Justin Bieber)', ['Justin Bieber']),
      ('Song [ft. A & B]', ['A', 'B']),
      ('Song (Feat. Drake and Future)', ['Drake', 'Future']),
      ('Song feat. A, B - Remix', ['A', 'B']),
      ('Song ft. A (Live)', ['A']),
      (
        'Dog Days (feat. Florence and the Machine)',
        ['Florence and the Machine']
      ),
      ('Song (Prod. by Metro Boomin)', <String>[]),
      ('Song (Live with the Orchestra)', <String>[]),
      ('Featuring Nobody', <String>[]),
    ]) {
      test(title,
          () => expect(names(ArtistCredits.titleFeatures(title)), expected));
    }

    test('adds guests after the leads', () {
      final credits = parse('Shawn Mendes', 'Señorita (feat. Camila Cabello)');
      expect(names(credits), ['Shawn Mendes', 'Camila Cabello']);
      expect(guests(credits), ['Camila Cabello']);
    });

    test('marks a co-artist named as a guest as featured', () {
      final credits =
          parse('Calvin Harris, Rihanna', 'This Is (feat. Rihanna)');
      expect(names(credits), ['Calvin Harris', 'Rihanna']);
      expect(guests(credits), ['Rihanna']);
    });

    test('does not repeat a guest also in the artist field', () {
      final credits = parse('A feat. B', 'Song (feat. b)');
      expect(names(credits), ['A', 'B']);
    });
  });

  group('provider credits', () {
    test('keep ids and are never split', () {
      final credits = ArtistCredits.parse(
          artist: 'Simon & Garfunkel, Someone',
          provided: const [
            ArtistCredit('Simon & Garfunkel', id: 'UC1'),
            ArtistCredit('Someone', id: 'UC2'),
          ]);
      expect(names(credits), ['Simon & Garfunkel', 'Someone']);
      expect([for (final c in credits) c.id], ['UC1', 'UC2']);
    });

    test('the title still marks guests', () {
      final credits = ArtistCredits.parse(
          artist: 'A, B',
          title: 'Song (feat. B)',
          provided: const [
            ArtistCredit('A', id: '1'),
            ArtistCredit('B', id: '2')
          ]);
      expect(guests(credits), ['B']);
      expect(credits.last.id, '2');
    });

    test('without a list, the first parsed name gets the provider id', () {
      final credits = ArtistCredits.parse(artist: 'A & B', primaryId: 'UC-A');
      expect([for (final c in credits) c.id], ['UC-A', null]);
    });
  });

  group('song', () {
    test('round-trips provider credits through JSON', () {
      final song = Song.fromRow({
        'videoId': 'v1',
        'title': 'Track',
        'artist': 'A, B & C',
        'artistId': 'id-a',
        'artists': [
          {'name': 'A', 'id': 'id-a'},
          {'name': 'B', 'id': 'id-b'},
          {'name': 'C'},
        ],
      })!;
      final copy = Song.fromJson(song.toJson());
      expect(copy.providerArtists, song.providerArtists);
      expect(names(copy.artistCredits), ['A', 'B', 'C']);
      expect(
          [for (final c in copy.artistCredits) c.id], ['id-a', 'id-b', null]);
    });

    test('older saved songs without a list still split', () {
      final song = Song.fromJson({
        'id': 'yt:v2',
        'videoId': 'v2',
        'title': 'Track (feat. D)',
        'artist': 'A & B',
        'providerArtistId': 'id-a',
      });
      expect(names(song.artistCredits), ['A', 'B', 'D']);
      expect(song.artistCredits.first.id, 'id-a');
    });
  });
}
