# Recommendation test data

`test/recommend/playlist_quality_test.dart` scores the real engine on public
community playlists stored in `test/recommend/corpus.json.gz` (107 playlists,
24,461 songs, collected 2027-01-01). Tests never use the network.

For each playlist five random songs are the "session". Their radios are what
the app would have fetched, and the other songs are the right answers. The
file holds public song ids, titles, artists and durations. It holds no
listener data.

Collect again when YouTube changes its radios, or to add genres:

```sh
./android/gradlew -p native/web installWebCore     # builds web/core/aria-core.js
python tool/rec_eval/collect.py a.json             # about 2.5 minutes
python tool/rec_eval/pack.py test/recommend/corpus.json.gz a.json
flutter test test/recommend/playlist_quality_test.dart
```

The genres are the list `Q` in `collect.html`. One run covers about 30.
For more, change `Q`, collect to another file and pass all of them to
`pack.py`.

Compare strategies with each other, not with 100%: a good song that the
playlist happens to lack counts as a miss.
