part of '../../app/app.dart';

/// A collection page on TV (docs/TV.md §5.6): album, playlist, artist, mix,
/// favorites. The header (artwork, title and the Play / Shuffle / Radio /
/// More buttons as one region) sits at the left and the songs scroll at the
/// right. It is the same `CollectionPage` state, so loading, paging and
/// saving behave as on the phone.
extension _TvCollectionPage on _CollectionPageState {
  Widget tvBody(BuildContext context) => SessionView(
      session: s,
      builder: (context) {
        if (kind == 'Albums' || kind == 'Artists') return _tvGroups(context);
        final list = tracks;
        final studio = context.studio;
        final cover = list.firstOrNull;
        final artworkUrl = _providerArtwork ?? widget.initialArtworkUrl;
        final artistId = widget.providerId ?? _resolvedArtistId;
        final saveable = (kind == 'Album' || kind == 'Playlist') &&
                widget.providerId != null ||
            kind == 'Artist' && artistId != null;
        final saveId = kind == 'Artist' ? artistId : widget.providerId;
        final saved =
            saveId != null && s.library.hasSavedCollection(kind, saveId);
        final hasMore = _generated?.state.hasMore ?? (_nextPageToken != null);
        final count = list.isEmpty
            ? ''
            : '${list.length}${hasMore ? '+' : ''} song${list.length == 1 ? '' : 's'}';
        const art = 200.0;
        final sections = _artistSections;
        return Scaffold(
            backgroundColor: studio.canvas,
            body: Padding(
                padding: TvTokens.safe,
                child: TvInitialFocus(
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      SizedBox(
                          width: 300,
                          child: SingleChildScrollView(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                        kind == 'Artist'
                                            ? art / 2
                                            : artworkRadius(art)),
                                    child: artworkUrl != null
                                        ? Art(
                                            song: Song('art:$artworkUrl', title,
                                                '', '', 0,
                                                artworkUrl: artworkUrl),
                                            size: art)
                                        : cover != null
                                            ? Art(song: cover, size: art)
                                            : ArtworkPlaceholder(size: art)),
                                const SizedBox(height: Space.s16),
                                Text(kind.toUpperCase(),
                                    style: TvType.meta(context)
                                        .copyWith(letterSpacing: 1.2)),
                                const SizedBox(height: Space.s4),
                                Text(title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TvType.title(context)),
                                if (_providerSubtitle.isNotEmpty ||
                                    count.isNotEmpty)
                                  Padding(
                                      padding:
                                          const EdgeInsets.only(top: Space.s4),
                                      child: Text(
                                          [
                                            if (_providerSubtitle.isNotEmpty)
                                              _providerSubtitle,
                                            if (count.isNotEmpty) count,
                                          ].join(' · '),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TvType.meta(context))),
                                const SizedBox(height: Space.s20),
                                TvRegion(
                                    debugLabel: 'collection-actions',
                                    child: Wrap(
                                        spacing: Space.s12,
                                        runSpacing: Space.s12,
                                        children: [
                                          TvButton(
                                              key: const ValueKey(
                                                  'tv-collection-play'),
                                              label: 'Play',
                                              icon: 'play-fill',
                                              onSelect: list.isEmpty
                                                  ? null
                                                  : () => s.playFromCollection(
                                                      list.first, list,
                                                      source: _queueSource)),
                                          TvButton(
                                              label: 'Shuffle',
                                              icon: 'shuffle',
                                              iconOnly: true,
                                              onSelect: list.isEmpty
                                                  ? null
                                                  : () => s.playCollection(list,
                                                      shuffled: true,
                                                      source: _queueSource)),
                                          if (cover != null &&
                                              (cover.isStream ||
                                                  !s.repository.isOnline))
                                            TvButton(
                                                label: 'Radio',
                                                icon: 'radio',
                                                iconOnly: true,
                                                onSelect: () =>
                                                    s.startRadio(cover)),
                                          if (saveable)
                                            TvButton(
                                                label: saved
                                                    ? 'Remove from library'
                                                    : 'Save to library',
                                                icon: saved
                                                    ? 'bookmark-simple-fill'
                                                    : 'bookmark-simple',
                                                iconOnly: true,
                                                selected: saved,
                                                onSelect: () => saved
                                                    ? s.library
                                                        .removeSavedCollection(
                                                            kind, saveId)
                                                    : s.library.saveCollection(
                                                        SavedCollection(
                                                            kind: kind,
                                                            providerId: saveId!,
                                                            title: title,
                                                            subtitle:
                                                                _providerSubtitle,
                                                            artworkUrl:
                                                                _providerArtwork))),
                                          if (sections.isNotEmpty)
                                            TvButton(
                                                label: 'Releases',
                                                icon: 'vinyl-record',
                                                iconOnly: true,
                                                onSelect: () =>
                                                    _tvReleases(context)),
                                        ])),
                              ]))),
                      const SizedBox(width: Space.s40),
                      Expanded(child: _tvSongs(context, list, hasMore)),
                    ]))));
      });

  Widget _tvSongs(BuildContext context, List<Song> list, bool hasMore) {
    if (list.isEmpty) {
      return Align(
          alignment: Alignment.topLeft,
          child: _providerLoading || (_generated?.state.loading ?? false)
              ? const Padding(
                  padding: EdgeInsets.all(Space.s24),
                  child: CircularProgressIndicator())
              : _providerError.isNotEmpty
                  ? TvRegion(
                      child: TvButton(
                          label: 'Retry',
                          icon: 'arrow-clockwise',
                          onSelect: () => unawaited(_loadProviderPage())))
                  : Text('Nothing here yet', style: TvType.meta(context)));
    }
    return TvGrid(
        debugLabel: 'collection-songs',
        itemCount: list.length,
        mainExtent: TvTokens.row,
        spacing: Space.s4,
        padding: const EdgeInsets.only(right: Space.s8),
        onNearEnd: hasMore ? _tvLoadMore : null,
        itemBuilder: (context, index, node) {
          final song = list[index];
          return TvRow(
              focusNode: node,
              song: song,
              number: index + 1,
              playing: s.current.id == song.id,
              liked: s.likes.contains(song.id),
              onSelect: () =>
                  s.playFromCollection(song, list, source: _queueSource),
              onMenu: () => showTvTrackActions(context, s, song));
        });
  }

  void _tvLoadMore() {
    final generated = _generated;
    if (generated != null) {
      if (generated.state.error.isEmpty) unawaited(generated.loadMore());
      return;
    }
    if (_providerLoading || _nextPageToken == null) return;
    unawaited(_loadProviderPage(pageToken: _nextPageToken));
  }

  /// An artist's albums, singles and related artists, in a panel.
  void _tvReleases(BuildContext context) => unawaited(showTvPanel<void>(context,
      title: 'Releases',
      builder: (_) => TvActionList(actions: [
            for (final section in _artistSections)
              for (final hit in section.items)
                (
                  label: [
                    hit.title,
                    if (section.title.isNotEmpty) section.title,
                  ].join(' · '),
                  run: () => _openSearchHit(context, s, hit),
                ),
          ])));

  /// Library ▸ Albums and Artists on TV: a grid of cards.
  Widget _tvGroups(BuildContext context) {
    final artists = kind == 'Artists';
    final groups = artists
        ? s.artistGroups.map((a) => a.tracks).toList()
        : s.albumGroups.map((a) => a.tracks).toList();
    return Scaffold(
        backgroundColor: context.studio.canvas,
        body: Padding(
            padding: TvTokens.safe,
            child: TvInitialFocus(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title, style: TvType.title(context)),
                  const SizedBox(height: Space.s16),
                  Expanded(
                      child: LayoutBuilder(
                          builder: (context, box) => TvGrid(
                              debugLabel: kind,
                              columns: tvGridColumns(box.maxWidth - Space.s24,
                                  spacing: Space.s24),
                              itemCount: groups.length,
                              mainExtent: TvTokens.card + 64,
                              spacing: Space.s24,
                              padding: const EdgeInsets.all(Space.s12),
                              itemBuilder: (context, index, node) {
                                final first = groups[index].first;
                                return Align(
                                    alignment: Alignment.topLeft,
                                    child: TvCard(
                                        focusNode: node,
                                        song: first,
                                        circle: artists,
                                        title: artists
                                            ? first.artist
                                            : first.album,
                                        subtitle: artists
                                            ? '${groups[index].length} songs'
                                            : first.artist,
                                        onSelect: () => artists
                                            ? openArtist(context, s, first)
                                            : openAlbum(context, s, first),
                                        onMenu: () => showTvPanel<void>(context,
                                            title: artists
                                                ? first.artist
                                                : first.album,
                                            builder: (_) =>
                                                TvActionList(actions: [
                                                  (
                                                    label: 'Play',
                                                    run: () => s.playCollection(
                                                        groups[index])
                                                  ),
                                                  (
                                                    label: 'Shuffle',
                                                    run: () => s.playCollection(
                                                        groups[index],
                                                        shuffled: true)
                                                  ),
                                                ]))));
                              }))),
                ]))));
  }
}
