part of 'artwork_detail_page.dart';

class _PhotoRef {
  const _PhotoRef(this.url, {this.galleryIndex});

  final String url;
  final int? galleryIndex;
}

/// Public keys and authorized slots are disjoint, including in the viewer.
class _Photos {
  _Photos(this.artwork, {required this.onRouteOpened});
  final Artwork artwork;
  final void Function(Route<dynamic>? route) onRouteOpened;
  late final private =
      !artwork.canUsePublicMedia || artwork.mediaPreview != null;
  late final List<_PhotoRef> sources = _makeSources();
  late final List<String> items =
      sources.map((source) => source.url).toList(growable: false);

  List<_PhotoRef> _makeSources() {
    if (private) {
      return <_PhotoRef>[
        if (artwork.mediaPreview?.cover != null || artwork.mediaPreview == null)
          const _PhotoRef('cover'),
        for (int i = 0; i < (artwork.mediaPreview?.gallery.length ?? 0); i++)
          _PhotoRef('gallery-$i'),
      ];
    }

    final result = <_PhotoRef>[];
    final cover = ArtworkMediaResolver.detailCover(artwork);
    if (cover != null) {
      final explicitCover = ArtworkMediaResolver.resolveCover(artwork: artwork);
      final promotedIndex = explicitCover == null
          ? _firstGalleryIndex(cover, const <int>{})
          : null;
      result.add(_PhotoRef(cover, galleryIndex: promotedIndex));
    }

    final promoted = result.isNotEmpty ? result.first.galleryIndex : null;
    final usedGalleryIndices = <int>{if (promoted != null) promoted};
    for (final url in ArtworkMediaResolver.detailGallery(artwork)) {
      final index = _firstGalleryIndex(url, usedGalleryIndices);
      if (index == null) continue;
      usedGalleryIndices.add(index);
      result.add(_PhotoRef(url, galleryIndex: index));
    }
    return result;
  }

  int? _firstGalleryIndex(String url, Set<int> excluded) {
    final key = ArtworkMediaResolver.photoKey(url);
    if (key == null) return null;
    for (var index = 0; index < artwork.galleryUrls.length; index++) {
      if (!excluded.contains(index) &&
          ArtworkMediaResolver.photoKey(artwork.galleryUrls[index]) == key) {
        return index;
      }
    }
    return null;
  }

  int get count => items.length;
  Widget _photo(
    BuildContext context,
    int index, {
    ValueChanged<Size>? onImageSize,
  }) {
    final l = AppLocalizations.of(context)!;
    final label = artwork.title.trim().isEmpty
        ? l.workPhoto
        : l.workPhotoOf(artwork.title);
    void open() => ArtworkGalleryView.openLightbox(context,
        urls: items,
        semanticLabel: label,
        initialIndex: index,
        privateArtwork: private ? artwork : null,
        privateSlots: private ? items : null,
        creditArtwork: private ? null : artwork,
        includesCover: true,
        onRouteOpened: onRouteOpened,
        galleryMetaIndices: private
            ? null
            : sources.map((source) => source.galleryIndex).toList());
    final name =
        count == 1 ? l.workPhotoOpen : l.workPhotoOpenAt(index + 1, count);
    if (private) {
      return ArtworkPrivatePreviewImage(
          authorizedBuilder: (image) =>
              KubusPressable(label: name, onPressed: open, child: image),
          onImageDimensions: onImageSize,
          artworkId: artwork.id,
          isPublic: false,
          slot: items[index],
          descriptor: artwork.mediaPreview,
          descriptorProvided: artwork.mediaPreviewProvided,
          publicFallback: const SizedBox.expand(),
          fit: BoxFit.contain);
    }
    return _PublicPhoto(
        key: ValueKey(items[index]),
        url: items[index],
        name: name,
        open: open,
        fit: index == 0 ? BoxFit.contain : BoxFit.cover,
        onImageSize: onImageSize);
  }

  Map<String, dynamic>? _galleryMetaAt(int index) {
    if (index < 0 || index >= artwork.galleryUrls.length) return null;
    final key = ArtworkMediaResolver.photoKey(artwork.galleryUrls[index]);
    if (index < artwork.galleryMeta.length) {
      final candidate = artwork.galleryMeta[index];
      final candidateKey =
          ArtworkMediaResolver.photoKey(candidate['url']?.toString());
      if (candidateKey == null || candidateKey == key) return candidate;
    }
    if (key == null) return null;
    final occurrence = artwork.galleryUrls
        .take(index)
        .where((url) => ArtworkMediaResolver.photoKey(url) == key)
        .length;
    final matches = artwork.galleryMeta
        .where((entry) =>
            ArtworkMediaResolver.photoKey(entry['url']?.toString()) == key)
        .toList(growable: false);
    return occurrence < matches.length ? matches[occurrence] : null;
  }

  Widget _credit(int index) => ArtworkProvenanceSection(
      artwork: artwork,
      galleryIndex: sources[index].galleryIndex,
      compact: true);
  Widget cover(BuildContext context, KubusGrid grid) {
    final empty = count == 0;
    final variant = familyPictureVariant(artwork.id);
    final theme = Theme.of(context).brightness.name;
    final drawing = empty
        ? KeyedSubtree(
            key: const Key('work-picture'),
            child: SvgPicture.asset(
              'assets/programme_covers/artwork-$variant-gallery-$theme.svg',
              excludeFromSemantics: true,
            ),
          )
        : const SizedBox.expand();
    return ProgrammeCoverOpening(
      grid: grid,
      // The picture can give way to a walk around the work's 3D scan.
      pictureFrame: (picture,
              {required words, required rail, required beside}) =>
          WalkAroundHost(
              artwork: artwork,
              words: words,
              rail: rail,
              beside: beside,
              child: ArrivalTarget(child: picture)),
      // Only the artist sees this, and only while their answer is wanted.
      note: PreparedScanLine(
          artworkId: artwork.id,
          ownerWallet: artwork.walletAddress,
          viewerIsOwner: artwork.viewerIsOwner),
      photographBuilder: empty
          ? null
          : (onImageSize) => KeyedSubtree(
                key: const Key('work-picture'),
                child: _photo(context, 0, onImageSize: onImageSize),
              ),
      photoIdentity: empty ? null : items.first,
      drawing: drawing,
      drawingAspectRatio: 4 / 5,
      drawingCaption: empty
          ? Text(
              AppLocalizations.of(context)!.workNoPhoto,
              key: const Key('work-missing'),
              style: KubusFamilyType.of(context).small,
            )
          : null,
      credit: !private && !empty
          ? KeyedSubtree(key: const Key('work-credit'), child: _credit(0))
          : null,
      availableHeight: MediaQuery.sizeOf(context).height * .9,
    );
  }

  Widget gallery(BuildContext context, bool desktop) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    // A series may supply a single shared credit and separate captions.
    // Group only complete, identical, plain-text credits. All other fields
    // (especially licences and external destinations) stay on their own item.
    final captions = <String>[];
    String? shared;
    if (!private) {
      for (final photoSource in sources.skip(1)) {
        final galleryIndex = photoSource.galleryIndex;
        final entry =
            galleryIndex == null ? null : _galleryMetaAt(galleryIndex);
        if (entry == null ||
            entry.keys.any((key) =>
                !{'url', 'caption', 'author', 'sourceUrl'}.contains(key))) {
          break;
        }
        final author = entry['author'],
            sourceLink = entry['sourceUrl'],
            caption = entry['caption'];
        if (author is! String ||
            sourceLink is! String ||
            caption is! String ||
            [author, sourceLink, caption].any((s) =>
                s.trim().isEmpty || Uri.tryParse(s)?.hasScheme == true)) {
          break;
        }
        final line = l.workPhotoVia(author, sourceLink);
        if (shared != null && shared != line) break;
        shared = line;
        captions.add(caption);
      }
    }
    final group = shared != null && captions.length == count - 1;
    // R48: a credit already under the cover is not written again.
    bool repeats(int i) =>
        !private &&
        ArtworkProvenanceSection(artwork: artwork).repeatsCoverCredit(
            sources[i].galleryIndex,
            coverIndex: sources.first.galleryIndex);
    final sharedRepeats =
        group && [for (var i = 1; i < count; i++) i].every(repeats);
    String? captionAt(int i) {
      final index = sources[i].galleryIndex;
      final caption = index == null ? null : _galleryMetaAt(index)?['caption'];
      return caption is String && caption.trim().isNotEmpty
          ? caption.trim()
          : null;
    }

    final gap = desktop ? 21.0 : 13.0;
    return _stack([
      Row(
          key: const Key('work-gallery'),
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
                child: Semantics(
                    headingLevel: 2,
                    child: Text(l.galleryTitle,
                        key: const Key('work-gallery-title'),
                        style: type.subheading))),
            const SizedBox(width: 8),
            Flexible(
                child: Text(l.workPhotoCount(count - 1),
                    key: const Key('work-gallery-total'), style: type.small))
          ]),
      const SizedBox(height: 13),
      LayoutBuilder(builder: (context, box) {
        final columns = MediaQuery.textScalerOf(context).scale(17) > 22 ? 2 : 3;
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(spacing: gap, runSpacing: 34, children: [
          for (int i = 1; i < count; i++)
            SizedBox(
                width: width,
                child: Padding(
                    padding: EdgeInsets.only(top: 21.0 * ((i - 1) % columns)),
                    child: _stack([
                      AspectRatio(
                          key: ValueKey('work-gallery-$i'),
                          aspectRatio: desktop ? 5 / 4 : 4 / 5,
                          child: _photo(context, i)),
                      if (group)
                        Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(captions[i - 1],
                                key: ValueKey('work-caption-$i'),
                                style: type.small))
                      else if (repeats(i))
                        if (captionAt(i) case final caption?)
                          Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(caption, style: type.small))
                        else
                          const SizedBox.shrink()
                      else if (!private)
                        _credit(i)
                    ])))
        ]);
      }),
      if (group && !sharedRepeats) ...[
        const SizedBox(height: 8),
        Text(shared, key: const Key('work-source'), style: type.small),
        const SizedBox(height: 8),
        Text(l.workPhotoScope, key: const Key('work-scope'), style: type.small)
      ]
    ]);
  }
}

class _PublicPhoto extends StatefulWidget {
  const _PublicPhoto(
      {super.key,
      required this.url,
      required this.open,
      required this.name,
      required this.fit,
      this.onImageSize});
  final String url, name;
  final VoidCallback open;
  final BoxFit fit;
  final ValueChanged<Size>? onImageSize;
  @override
  State<_PublicPhoto> createState() => _PublicPhotoState();
}

class _PublicPhotoState extends State<_PublicPhoto> {
  int _attempt = 0;
  bool _failed = false;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    if (_failed) {
      return ColoredBox(
          color: KubusFamilyColors.of(context).photo,
          child: Center(
              child: SingleChildScrollView(
                  child: _stack([
            Text(l.workPhotoFailed, style: KubusFamilyType.of(context).small),
            _action(
                context,
                'retry-photo',
                KubusGlyph.refresh,
                l.commonRetry,
                () => setState(() {
                      _attempt++;
                      _failed = false;
                    }),
                text: l.commonRetry)
          ]))));
    }
    return KubusPressable(
        label: widget.name,
        onPressed: widget.open,
        child: KubusCachedImage(
            key: ValueKey(_attempt),
            imageUrl: widget.url,
            fit: widget.fit,
            onImageDimensions: widget.onImageSize,
            errorBuilder: (_, __, ___) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && !_failed) setState(() => _failed = true);
              });
              return const SizedBox.expand();
            }));
  }
}
