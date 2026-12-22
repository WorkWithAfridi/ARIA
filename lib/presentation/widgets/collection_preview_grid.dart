part of '../../app/app.dart';

/// Opens a collection card's detail page.
void openCollectionPreview(
        BuildContext context, MusicSession s, CollectionPreview item,
        {Object? artworkTag, bool slide = false}) =>
    openScreen(
        context,
        CollectionPage(
            s: s,
            title: item.title,
            items: item.tracks,
            // Offline system collections use the filtered snapshot, not all library tracks.
            kind: s.offline &&
                    const ['Playlist', 'Favorites', 'Recently played']
                        .contains(item.kind)
                ? 'Mix'
                : item.kind,
            providerId: item.providerId,
            artworkTag: artworkTag,
            initialArtworkUrl: item.artworkUrl),
        slide: slide);

class CollectionPreviewGrid extends StatelessWidget {
  const CollectionPreviewGrid(
      {super.key,
      required this.s,
      required this.items,
      this.slideNavigation = true});
  final MusicSession s;
  final List<CollectionPreview> items;
  final bool slideNavigation;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final tokens = DesktopTokens.of(context);
        final columns = _compact
            ? tokens.gridColumns(box.maxWidth + 16)
            : box.maxWidth >= 900
                ? 4
                : box.maxWidth >= 600
                    ? 3
                    : 3;
        final gap = _compact ? tokens.gridGap - 8 : 12.0;
        final width = (box.maxWidth - (columns - 1) * gap) / columns;
        final inset = _compact ? 16.0 : 12.0;
        final artSize = _compact
            ? max(48.0, width - inset)
            : min(160.0, max(48.0, width - inset));
        final scale = MediaQuery.textScalerOf(context);
        return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: gap,
                mainAxisSpacing: gap,
                mainAxisExtent: _compact
                    ? artSize + scale.scale(13) * 1.4 + scale.scale(12) * 1.4 + 36
                    : artSize +
                        scale.scale(14) * 2.8 +
                        scale.scale(12) * 2.8 +
                        36),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return _CollectionPreviewTile(
                  key:
                      ValueKey((item.kind, item.providerId, item.title, index)),
                  s: s,
                  item: item,
                  artSize: artSize,
                  variant: index,
                  slideNavigation: slideNavigation);
            });
      });
}

class _CollectionPreviewTile extends StatefulWidget {
  const _CollectionPreviewTile(
      {super.key,
      required this.s,
      required this.item,
      required this.artSize,
      required this.variant,
      required this.slideNavigation});
  final MusicSession s;
  final CollectionPreview item;
  final double artSize;
  final int variant;
  final bool slideNavigation;

  @override
  State<_CollectionPreviewTile> createState() => _CollectionPreviewTileState();
}

class _CollectionPreviewTileState extends State<_CollectionPreviewTile> {
  final _artworkTag = Object();

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final s = widget.s;
    final artSize = widget.artSize;
    final artworkTag = const ['Artist', 'Album', 'Playlist'].contains(item.kind)
        ? _artworkTag
        : null;
    final theme = Theme.of(context);
    final artist = item.kind == 'Artist';
    final pixels = (artSize * MediaQuery.devicePixelRatioOf(context)).round();
    final placeholder = ColoredBox(
        color: theme.colorScheme.surfaceContainerHighest,
        child: Center(
            child: PhosphorAssetIcon.fromMaterialIcon(
                switch (item.kind) {
                  'Artist' => Icons.person_outline,
                  'Album' => Icons.album_outlined,
                  'Favorites' => Icons.favorite_border,
                  'Recently played' => Icons.history,
                  'Downloads' => Icons.folder_outlined,
                  _ => Icons.queue_music,
                },
                size: 40,
                color: theme.colorScheme.onSurfaceVariant)));
    final image = item.artworkUrl?.trim().isNotEmpty == true
        ? Image(
            image: ResizeImage(
                artworkImageProvider(sizedArtworkUrl(item.artworkUrl, pixels)!),
                width: pixels,
                height: pixels),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => placeholder)
        : !artist && item.tracks.isNotEmpty
            ? Art(song: item.coverTrack ?? item.tracks.first, size: artSize)
            : placeholder;
    final tile = Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(_compact ? 8 : artworkCornerRadius),
        clipBehavior: Clip.antiAlias,
        child: _PressMotion(
            onTap: () => openCollectionPreview(context, s, item,
                artworkTag: artworkTag, slide: widget.slideNavigation),
            child: Padding(
                padding: EdgeInsets.all(_compact ? 8 : 6),
                child: Column(
                    crossAxisAlignment: artist
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: [
                      Align(
                          alignment:
                              artist ? Alignment.center : Alignment.centerLeft,
                          child: _artworkHero(
                              context,
                              artworkTag,
                              _compact && artist
                                  ? ClipOval(
                                      child: SizedBox.square(
                                          dimension: artSize, child: image))
                                  : const ['Artist', 'Album', 'Playlist', 'Mix']
                                      .contains(item.kind)
                                  ? collectionArtworkFrame(
                                      kind: item.kind,
                                      variant: widget.variant,
                                      child: SizedBox.square(
                                          dimension: artSize, child: image))
                                  : ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                          _compact
                                              ? 6
                                              : min(artworkCornerRadius,
                                                  artSize * .2)),
                                      child: SizedBox.square(
                                          dimension: artSize, child: image)))),
                      SizedBox(height: _compact ? 8 : 10),
                      Text(item.title,
                          maxLines: _compact ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign:
                              artist ? TextAlign.center : TextAlign.start,
                          style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: _compact ? 13 : null,
                              fontWeight: FontWeight.w600)),
                      SizedBox(height: _compact ? 2 : 4),
                      Text(artist ? item.hint : '${item.kind} · ${item.hint}',
                          maxLines: _compact ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign:
                              artist ? TextAlign.center : TextAlign.start,
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant)),
                    ]))));
    if (!_compact || !contextMenusOn) return tile;
    void open() => openCollectionPreview(context, s, item,
        artworkTag: artworkTag, slide: widget.slideNavigation);
    return ActionMenuArea(
        actions: (_) => [
              (label: 'Open', run: open),
              (
                label: s.libraryBrowse.isPinned(item.id)
                    ? 'Unpin from sidebar'
                    : 'Pin to sidebar',
                run: () => s.libraryBrowse.togglePin(item.id)
              ),
            ],
        child: tile);
  }
}
