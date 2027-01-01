"""Packs collected reports into the corpus the playlist test reads.

    python tool/rec_eval/pack.py test/recommend/corpus.json.gz a.json b.json
"""
import gzip
import json
import sys


def main():
    target, sources = sys.argv[1], sys.argv[2:]
    songs, index, playlists, names = [], {}, [], set()

    def add(song):
        key = song['id']
        if key not in index:
            index[key] = len(songs)
            audio = 'ATV' in (song.get('mv') or '')
            songs.append([key, song.get('t') or '', song.get('a') or '',
                          1 if audio else 0, song.get('d') or 0])
        return index[key]

    for source in sources:
        with open(source, encoding='utf8') as file:
            report = json.load(file)
        for row in report['res']:
            radios = [got['p1'] for got in row['got']]
            if row['name'] in names or len(radios) < 5 or not all(radios):
                continue
            names.add(row['name'])
            playlists.append({
                'q': row['q'],
                'tracks': [add(s) for s in row['tracks']],
                'seeds': [add(got['seed']) for got in row['got']],
                'radios': [[add(s) for s in radio] for radio in radios],
            })
    data = json.dumps({'songs': songs, 'playlists': playlists},
                      ensure_ascii=False, separators=(',', ':'))
    with gzip.GzipFile(target, 'wb', mtime=0) as file:
        file.write(data.encode('utf8'))
    print(f'{len(playlists)} playlists, {len(songs)} songs')


if __name__ == '__main__':
    main()
