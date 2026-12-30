import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../models/artwork.dart';
import '../utils/design_tokens.dart';
import '../utils/kubus_family_tokens.dart';
import 'artwork_private_preview_image.dart';
import 'common/kubus_icon.dart';
import 'detail/artwork_provenance_section.dart';
import 'disk_cached_artwork_image.dart';

class ArtworkGalleryView extends StatefulWidget {
  final List<String> imageUrls;
  final Artwork? creditArtwork;
  final double height;
  final String? semanticLabel;
  final Artwork? privateArtwork;
  final List<String>? privateSlots;

  const ArtworkGalleryView({
    super.key,
    required this.imageUrls,
    this.creditArtwork,
    this.height = 260,
    this.semanticLabel,
    this.privateArtwork,
    this.privateSlots,
  });

  @override
  State<ArtworkGalleryView> createState() => _ArtworkGalleryViewState();

  static void openLightbox(
    BuildContext context, {
    required List<String> urls,
    required String semanticLabel,
    int initialIndex = 0,
    Artwork? creditArtwork,
    bool includesCover = false,
    List<int?>? galleryMetaIndices,
    Artwork? privateArtwork,
    List<String>? privateSlots,
    void Function(Route<dynamic>? route)? onRouteOpened,
  }) {
    if (urls.isEmpty) return;
    showDialog<void>(
      context: context,
      barrierColor: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.92),
      builder: (context) {
        onRouteOpened?.call(ModalRoute.of(context));
        return _ArtworkLightboxDialog(
          urls: urls,
          creditArtwork: creditArtwork,
          includesCover: includesCover,
          galleryMetaIndices: galleryMetaIndices,
          initialIndex: initialIndex,
          semanticLabel: semanticLabel,
          privateArtwork: privateArtwork,
          privateSlots: privateSlots,
        );
      },
    );
  }
}

class _ArtworkGalleryViewState extends State<ArtworkGalleryView>
    with AutomaticKeepAliveClientMixin {
  late final PageController _pageController;
  int _index = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _prefetchAround(_index);
    });
  }

  @override
  void didUpdateWidget(ArtworkGalleryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Clamp the selected index when the image list changes (e.g. async load).
    final urls = widget.imageUrls
        .where((u) => u.trim().isNotEmpty)
        .toList(growable: false);
    if (urls.isNotEmpty && _index >= urls.length) {
      _index = urls.length - 1;
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _prefetchAround(int index) {
    if (widget.privateArtwork != null) return;
    final urls = widget.imageUrls
        .map((u) => u.trim())
        .where((u) => u.isNotEmpty)
        .toList(growable: false);
    if (urls.isEmpty) return;

    final candidates = <int>{
      index.clamp(0, urls.length - 1),
      (index - 1).clamp(0, urls.length - 1),
      (index + 1).clamp(0, urls.length - 1),
    };
    for (final i in candidates) {
      unawaited(prefetchDiskCachedArtworkImage(urls[i]).catchError((_) {}));
    }
  }

  void _selectImage(int index) {
    setState(() => _index = index);
    _prefetchAround(index);
  }

  String get _semanticSubject {
    final label = widget.semanticLabel?.trim();
    if (label == null || label.isEmpty) return 'Artwork image';
    return label;
  }

  String _imageSemanticLabel(int index, int total) {
    final clampedTotal = total < 1 ? 1 : total;
    final ordinal = (index + 1).clamp(1, clampedTotal);
    if (clampedTotal == 1) return _semanticSubject;
    return '$_semanticSubject $ordinal of $clampedTotal';
  }

  String _thumbnailSemanticLabel(int index, int total, bool selected) {
    final label = '${_imageSemanticLabel(index, total)} thumbnail';
    return selected ? '$label, selected' : label;
  }

  void _openLightbox(int initialIndex) {
    ArtworkGalleryView.openLightbox(
      context,
      urls: widget.imageUrls,
      creditArtwork: widget.creditArtwork,
      initialIndex: initialIndex,
      semanticLabel: _semanticSubject,
      privateArtwork: widget.privateArtwork,
      privateSlots: widget.privateSlots,
    );
  }

  Widget _imageFrame({
    required String url,
    required double height,
    required int index,
    required int total,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final label = _imageSemanticLabel(index, total);
    return Semantics(
      button: true,
      image: true,
      label: 'Open $label',
      onTap: onTap,
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(KubusRadius.lg),
          child: Material(
            color: scheme.surfaceContainerHighest,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: height,
                width: double.infinity,
                child: _imageAt(
                  url: url,
                  index: index,
                  fit: BoxFit.cover,
                  showProgress: true,
                  errorIconColor: scheme.outline.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _imageAt({
    required String url,
    required int index,
    required BoxFit fit,
    required bool showProgress,
    required Color errorIconColor,
  }) {
    final artwork = widget.privateArtwork;
    final slots = widget.privateSlots;
    final slot = slots != null && index < slots.length ? slots[index] : null;
    if (artwork != null) {
      return ArtworkPrivatePreviewImage(
        artworkId: artwork.id,
        isPublic: false,
        slot: slot ?? 'unavailable',
        descriptor: artwork.mediaPreview,
        descriptorProvided: artwork.mediaPreviewProvided,
        fit: fit,
        publicFallback: const SizedBox.expand(),
      );
    }
    return _DiskCachedArtworkImage(
      url: url,
      fit: fit,
      showProgress: showProgress,
      errorIconColor: errorIconColor,
      excludeFromSemantics: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required by AutomaticKeepAliveClientMixin
    final urls = widget.imageUrls
        .where((u) => u.trim().isNotEmpty)
        .toList(growable: false);
    if (urls.isEmpty) return const SizedBox.shrink();

    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 900;
    final height = widget.height;
    final credit = widget.creditArtwork;
    final mainUrl = urls[_index.clamp(0, urls.length - 1)];
    final attribution = credit == null
        ? null
        : ArtworkProvenanceSection(
            key: ValueKey(mainUrl),
            artwork: credit,
            galleryUrl: mainUrl,
          );

    if (!isWide && urls.length > 1) {
      return Column(
        children: [
          SizedBox(
            height: height,
            child: PageView.builder(
              controller: _pageController,
              itemCount: urls.length,
              onPageChanged: (idx) {
                _selectImage(idx);
              },
              itemBuilder: (context, idx) => _imageFrame(
                url: urls[idx],
                height: height,
                index: idx,
                total: urls.length,
                onTap: () => _openLightbox(idx),
              ),
            ),
          ),
          const SizedBox(height: KubusSpacing.sm),
          Semantics(
            label: '${_imageSemanticLabel(_index, urls.length)}, selected',
            liveRegion: true,
            child: ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  urls.length,
                  (idx) => Container(
                    width: KubusSpacing.sm,
                    height: KubusSpacing.sm,
                    margin: const EdgeInsets.symmetric(
                      horizontal: KubusSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: idx == _index
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(
                              context,
                            ).colorScheme.outline.withValues(alpha: 0.35),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (attribution != null) attribution,
        ],
      );
    }

    // Desktop / wide layout: main image + thumbnail strip.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _imageFrame(
          url: mainUrl,
          height: height,
          index: _index,
          total: urls.length,
          onTap: () => _openLightbox(_index),
        ),
        if (urls.length > 1) ...[
          const SizedBox(height: KubusSpacing.sm),
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: urls.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: KubusSpacing.sm),
              itemBuilder: (context, idx) {
                final url = urls[idx];
                final selected = idx == _index;
                void select() => _selectImage(idx);
                return Semantics(
                  button: true,
                  image: true,
                  selected: selected,
                  label: _thumbnailSemanticLabel(idx, urls.length, selected),
                  onTap: select,
                  child: ExcludeSemantics(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(KubusRadius.md),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: select,
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: selected
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context)
                                        .colorScheme
                                        .outline
                                        .withValues(alpha: 0.18),
                                width: selected ? 2 : 1,
                              ),
                            ),
                            child: _imageAt(
                              index: idx,
                              url: url,
                              fit: BoxFit.cover,
                              showProgress: false,
                              errorIconColor: Theme.of(
                                context,
                              ).colorScheme.outline.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        if (attribution != null) attribution,
      ],
    );
  }
}

class _ArtworkLightboxDialog extends StatefulWidget {
  final List<String> urls;
  final int initialIndex;
  final String semanticLabel;
  final Artwork? privateArtwork;
  final List<String>? privateSlots;

  final Artwork? creditArtwork;
  final bool includesCover;
  final List<int?>? galleryMetaIndices;
  const _ArtworkLightboxDialog({
    this.creditArtwork,
    this.includesCover = false,
    this.galleryMetaIndices,
    required this.urls,
    required this.initialIndex,
    required this.semanticLabel,
    this.privateArtwork,
    this.privateSlots,
  });

  @override
  State<_ArtworkLightboxDialog> createState() => _ArtworkLightboxDialogState();
}

class _ArtworkLightboxDialogState extends State<_ArtworkLightboxDialog> {
  final _transforms = <int, TransformationController>{};
  late final PageController _controller;
  late int _index;
  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.urls.length - 1);
    _controller = PageController(initialPage: _index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _prefetchAround(_index);
    });
  }

  @override
  void dispose() {
    for (final c in _transforms.values) {
      c.dispose();
    }
    _controller.dispose();
    super.dispose();
  }

  void _prefetchAround(int index) {
    if (widget.privateArtwork != null) return;
    final urls =
        widget.urls.map((u) => u.trim()).where((u) => u.isNotEmpty).toList();
    if (urls.isEmpty) return;
    final candidates = <int>{
      index.clamp(0, urls.length - 1),
      (index - 1).clamp(0, urls.length - 1),
      (index + 1).clamp(0, urls.length - 1),
    };
    for (final i in candidates) {
      unawaited(prefetchDiskCachedArtworkImage(urls[i]).catchError((_) {}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final urls = widget.urls;
    final grid = KubusGrid.of(context);
    final compact = MediaQuery.sizeOf(context).height < 600;
    final edge = compact ? KubusSpace.s8 : grid.gutter;
    final outside = grid.isDesktop
        ? KubusGrid.outside(MediaQuery.sizeOf(context).width)
        : 0.0;
    final head = compact ? 56.0 : KubusSpace.s89;
    final creditHeight = compact ? 76.0 : (grid.isDesktop ? 112.0 : 131.0);
    final credit = widget.creditArtwork;
    final scheme = Theme.of(context).colorScheme;
    void move(int delta) {
      final page = _index + delta;
      if (page >= 0 && page < urls.length) _controller.jumpToPage(page);
    }

    void zoom(double by) {
      final t = _transforms[_index];
      if (t == null) return;
      final scale =
          by == 1 ? 1.0 : (t.value.getMaxScaleOnAxis() * by).clamp(.8, 4.0);
      t.value = Matrix4.diagonal3Values(scale, scale, scale);
    }

    Widget button(String label, KubusGlyph glyph, VoidCallback? tap,
            {int turns = 0}) =>
        IconButton(
            constraints: const BoxConstraints.tightFor(width: 48, height: 48),
            tooltip: label,
            onPressed: tap,
            icon: KubusIcon(glyph, quarterTurns: turns));
    String subject(int i) => urls.length == 1
        ? widget.semanticLabel
        : l.workPhotoPosition(widget.semanticLabel, i + 1, urls.length);
    return Semantics(
        container: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: l.workPhotoViewing(subject(_index)),
        child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                  move(-1),
              const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                  move(1),
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  Navigator.pop(context)
            },
            child: Focus(
                autofocus: true,
                child: Dialog.fullscreen(
                    backgroundColor: KubusFamilyColors.of(context).ground,
                    child: SafeArea(
                        minimum: EdgeInsets.only(
                            left: edge, right: edge, bottom: edge),
                        child: Column(children: [
                          SizedBox(
                              height: head,
                              child: Padding(
                                  padding: EdgeInsets.only(
                                      top: edge, right: outside),
                                  child: Align(
                                      alignment: Alignment.topRight,
                                      child: button(
                                          l.commonClose,
                                          KubusGlyph.close,
                                          () => Navigator.pop(context))))),
                          Expanded(
                              child: PageView.builder(
                                  controller: _controller,
                                  itemCount: urls.length,
                                  onPageChanged: (index) {
                                    setState(() => _index = index);
                                    _prefetchAround(index);
                                  },
                                  itemBuilder: (context, index) => Semantics(
                                      image: true,
                                      label: subject(index),
                                      child: InteractiveViewer(
                                          alignment: Alignment.center,
                                          transformationController:
                                              _transforms.putIfAbsent(index,
                                                  TransformationController.new),
                                          minScale: .8,
                                          maxScale: 4,
                                          child: Center(
                                              child: _imageAt(
                                                  url: urls[index],
                                                  index: index,
                                                  scheme: scheme)))))),
                          if (credit != null)
                            SizedBox(
                                width: double.infinity,
                                height: creditHeight,
                                child: SingleChildScrollView(
                                    padding: EdgeInsets.only(
                                        top: 5,
                                        left: grid.isDesktop
                                            ? outside + grid.readingX - edge
                                            : 0,
                                        right: outside),
                                    child: ArtworkProvenanceSection(
                                        artwork: credit,
                                        galleryIndex:
                                            widget.galleryMetaIndices?[_index],
                                        galleryUrl:
                                            widget.galleryMetaIndices == null
                                                ? widget.includesCover &&
                                                        _index == 0
                                                    ? null
                                                    : urls[_index]
                                                : null,
                                        compact: true))),
                          Wrap(spacing: 8, children: [
                            if (urls.length > 1)
                              button(l.workPhotoPrevious, KubusGlyph.back,
                                  _index == 0 ? null : () => move(-1)),
                            button(l.workPhotoZoomOut, KubusGlyph.minus,
                                () => zoom(.8)),
                            button(l.workPhotoFit, KubusGlyph.fullscreen,
                                () => zoom(1)),
                            button(l.workPhotoZoomIn, KubusGlyph.add,
                                () => zoom(1.25)),
                            if (urls.length > 1)
                              button(
                                  l.workPhotoNext,
                                  KubusGlyph.back,
                                  _index == urls.length - 1
                                      ? null
                                      : () => move(1),
                                  turns: 2)
                          ])
                        ]))))));
  }

  Widget _imageAt({
    required String url,
    required int index,
    required ColorScheme scheme,
  }) {
    final artwork = widget.privateArtwork;
    final slots = widget.privateSlots;
    final slot = slots != null && index < slots.length ? slots[index] : null;
    if (artwork != null) {
      return ArtworkPrivatePreviewImage(
        artworkId: artwork.id,
        isPublic: false,
        slot: slot ?? 'unavailable',
        descriptor: artwork.mediaPreview,
        descriptorProvided: artwork.mediaPreviewProvided,
        fit: BoxFit.contain,
        publicFallback: const SizedBox.expand(),
      );
    }
    return _DiskCachedArtworkImage(
      url: url,
      fit: BoxFit.contain,
      showProgress: true,
      errorIconColor: scheme.outline.withValues(alpha: 0.8),
      excludeFromSemantics: true,
    );
  }
}

class _DiskCachedArtworkImage extends StatelessWidget {
  const _DiskCachedArtworkImage({
    required this.url,
    required this.fit,
    required this.showProgress,
    required this.errorIconColor,
    this.excludeFromSemantics = false,
  });

  final String url;
  final BoxFit fit;
  final bool showProgress;
  final Color errorIconColor;
  final bool excludeFromSemantics;

  @override
  Widget build(BuildContext context) {
    return DiskCachedArtworkImage(
      url: url,
      fit: fit,
      showProgress: showProgress,
      errorIconColor: errorIconColor,
      excludeFromSemantics: excludeFromSemantics,
    );
  }
}
