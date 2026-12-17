part of '../../app/app.dart';

class CollectionPreviewGrid extends StatelessWidget {
  const CollectionPreviewGrid(
      {super.key, required this.s, required this.items});
  final MusicSession s;
  final List<CollectionPreview> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final columns = box.maxWidth >= 900
            ? 4
            : box.maxWidth >= 600
                ? 3
                : 2;
        const gap = 12.0;
        final width = (box.maxWidth - (columns - 1) * gap) / columns;
        final artSize = min(160.0, max(48.0, width - 12));
        final scale = MediaQuery.textScalerOf(context);
        return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: gap,
                mainAxisSpacing: gap,
                mainAxisExtent: artSize +
                    scale.scale(14) * 2.8 +
                    scale.scale(12) * 2.8 +
                    36),
            itemCount: items.length,
            itemBuilder: (context, index) => _CollectionPreviewTile(
                s: s, item: items[index], artSize: artSize));
      });
}

class _CollectionPreviewTile extends StatelessWidget {
  const _CollectionPreviewTile(
      {required this.s, required this.item, required this.artSize});
  final MusicSession s;
  final CollectionPreview item;
  final double artSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final artist = item.kind == 'Artist';
    final pixels = (artSize * MediaQuery.devicePixelRatioOf(context)).round();
    final placeholder = ColoredBox(
        color: theme.colorScheme.surfaceContainerHighest,
        child: Center(
            child: Icon(
                switch (item.kind) {
                  'Artist' => Icons.person_outline,
                  'Album' => Icons.album_outlined,
                  'Favorites' => Icons.favorite_border,
                  'Recently played' => Icons.history,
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
            ? Art(song: item.tracks.first, size: artSize)
            : placeholder;
    return Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: () => openScreen(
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
                    providerId: item.providerId)),
            child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                    crossAxisAlignment: artist
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: [
                      Align(
                          alignment:
                              artist ? Alignment.center : Alignment.centerLeft,
                          child: ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(artist ? artSize : 12),
                              child: SizedBox.square(
                                  dimension: artSize, child: image))),
                      const SizedBox(height: 10),
                      Text(item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign:
                              artist ? TextAlign.center : TextAlign.start,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(artist ? item.hint : '${item.kind} · ${item.hint}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign:
                              artist ? TextAlign.center : TextAlign.start,
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant)),
                    ]))));
  }
}
