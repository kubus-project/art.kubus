import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../community/community_post_media.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/media_url_resolver.dart';
import '../common/kubus_focus_ring.dart';
import '../common/kubus_icon.dart';
import '../inline_loading.dart';
import '../navigation/kubus_rail_ground.dart';
import 'community_post_video_slide.dart';
import '../common/kubus_stock_icon.dart';
import '../common/kubus_tap_area.dart';

/// Default stage proportion. Feed cards may choose another stage; within one
/// carousel every page keeps the same proportion so swiping never moves feed.
const double kCommunityMediaStageAspect = 4 / 3;

/// Initial stage shape for a clip whose geometry is not known yet. It is only
/// a starting point: the poster's shape and then the player's real shape each
/// replace it at most once (see `_VideoAspectSource`), so a portrait clip is
/// never left in a landscape stage.
const double kCommunityVideoStageFallbackAspect = 16 / 9;

/// A newly learned shape must differ from the shown one by more than this
/// share before the stage is resized, so sub-pixel metadata noise never moves
/// the feed.
const double kCommunityVideoStageAspectTolerance = 0.03;

/// The stage never gets shallower than this, so the player controls always
/// have room, however wide the clip is.
const double kCommunityVideoStageMinHeight = 112;

/// Keep a single-video stage below most of the visible viewport so portrait
/// media and an unavailable-preview still cannot dominate a desktop feed.
const double kCommunityVideoStageViewportFraction = 0.72;

/// Captures the bounded content viewport before a scroll view makes its child
/// height unbounded. Scaffold/navigation and SafeArea have already reserved
/// their space here; video stages must not use the entire device height.
class CommunityMediaViewport extends StatelessWidget {
  const CommunityMediaViewport({
    super.key,
    required this.child,
    this.reservedHeight = 0,
  });

  final Widget child;
  final double reservedHeight;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final media = MediaQuery.of(context);
          final height = constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : media.size.height;
          return _CommunityMediaViewportScope(
            usableHeight: math.max(
              0,
              height - reservedHeight - media.padding.vertical,
            ),
            child: child,
          );
        },
      );
}

class _CommunityMediaViewportScope extends InheritedWidget {
  const _CommunityMediaViewportScope({
    required this.usableHeight,
    required super.child,
  });

  final double usableHeight;

  @override
  bool updateShouldNotify(_CommunityMediaViewportScope oldWidget) =>
      usableHeight != oldWidget.usableHeight;
}

/// Quoted posts show one compact preview at this proportion.
const double kCommunityMediaCompactAspect = 16 / 9;

@immutable
class CommunityPostMediaSelection {
  const CommunityPostMediaSelection({required this.index, required this.url});

  final int index;
  final String url;
}

/// An image whose shape is within this factor of the stage fills it (cover).
/// Anything further from the stage shape is fitted whole (contain), so tall
/// portraits and wide panoramas are not cropped away.
const double _coverTolerance = 1.25;

/// Where a video's stage shape came from. Sources only move upward: each
/// later, more trustworthy source may replace an earlier one once, and nothing
/// replaces the player's real dimensions.
enum _VideoAspectSource {
  /// The stable 16:9 start for a clip nothing is known about.
  fallback,

  /// The post's recorded `kubus-aspect` hint or a shape learned earlier this
  /// session, or the poster's own proportions.
  hinted,

  /// The real dimensions reported by the player once it has loaded.
  player,
}

/// The ordered media of one Community post, shown as a swipeable carousel.
///
/// One item renders as a plain stage with no page indicators. Several items
/// add swipe, a `1 / N` counter, dots, hover arrows on pointer devices and
/// left/right keys when focused. Compact mode shows the first item with a
/// `+N` badge, for quoted posts.
class CommunityPostMediaCarousel extends StatefulWidget {
  const CommunityPostMediaCarousel({
    super.key,
    required this.mediaUrls,
    this.onOpenMedia,
    this.initialIndex = 0,
    this.compact = false,
    this.stageAspectRatio = kCommunityMediaStageAspect,
    this.compactAspectRatio = kCommunityMediaCompactAspect,
    this.squareCorners = false,
    this.adaptVideoShape = true,
    this.indicatorsOverStage = false,
    this.failedPictureFallback,
    this.pictureAlignment = AlignmentDirectional.centerStart,
  });

  final List<String> mediaUrls;

  /// Called when an image is tapped with the selected item and its identity.
  /// Video taps continue to control playback.
  final ValueChanged<CommunityPostMediaSelection>? onOpenMedia;

  /// The media to show when this carousel is first built.
  final int initialIndex;

  final bool compact;
  final double stageAspectRatio;
  final double compactAspectRatio;

  /// The flat phone Feed's look (contract 4.2 and 12): the stage, the position
  /// tag, the position marks, the arrows and the loading tiles have no radius,
  /// and the tag reads at 15 px.
  final bool squareCorners;
  final bool adaptVideoShape;
  final bool indicatorsOverStage;
  final Widget? failedPictureFallback;

  /// Where a picture or a film stands that is shown whole and leaves part of
  /// its stage empty: on the edge of the words it belongs to.
  final AlignmentGeometry pictureAlignment;

  /// Poster probes started since the last reset. Tests read it to prove that a
  /// layout which cannot show a poster never downloads one.
  @visibleForTesting
  static int posterProbesStarted = 0;

  @override
  State<CommunityPostMediaCarousel> createState() =>
      _CommunityPostMediaCarouselState();
}

class _CommunityPostMediaCarouselState
    extends State<CommunityPostMediaCarousel> {
  late final PageController _pages;
  final FocusNode _focusNode = FocusNode(debugLabel: 'community-media');
  final Map<int, _NaturalSizeProbe> _probes = <int, _NaturalSizeProbe>{};
  final Map<int, double> _naturalAspects = <int, double>{};
  final Map<String, _NaturalSizeProbe> _posterProbes =
      <String, _NaturalSizeProbe>{};
  final Map<String, _VideoAspectSource> _videoAspectSources =
      <String, _VideoAspectSource>{};
  int _index = 0;
  bool _hovering = false;
  late Map<String, double> _videoAspects;

  /// Only a single video in a non-compact card adapts its stage to a learned
  /// shape. Compact previews and multi-item carousels use fixed layouts, so
  /// they never probe posters.
  bool get _adaptsToVideoShape =>
      widget.adaptVideoShape &&
      !widget.compact &&
      widget.mediaUrls.length == 1 &&
      communityMediaUrlIsVideo(widget.mediaUrls.first);

  @override
  void initState() {
    super.initState();
    _index = _clampedIndex(widget.initialIndex, widget.mediaUrls.length);
    _pages = PageController(initialPage: _index);
    _captureVideoAspect();
    _probeImages();
    _probePosters();
  }

  @override
  void didUpdateWidget(covariant CommunityPostMediaCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameMedia(oldWidget.mediaUrls, widget.mediaUrls)) {
      _disposeProbes();
      _naturalAspects.clear();
      _captureVideoAspect();
      _probePosters();
      _index = _clampedIndex(widget.initialIndex, widget.mediaUrls.length);
      _probeImages();
      if (_pages.hasClients) _pages.jumpToPage(_index);
    } else if (oldWidget.initialIndex != widget.initialIndex) {
      _index = _clampedIndex(widget.initialIndex, widget.mediaUrls.length);
      if (_pages.hasClients) _pages.jumpToPage(_index);
    } else if (oldWidget.compact != widget.compact) {
      // Switching layout changes whether a poster can be shown at all.
      _disposePosterProbes();
      _probePosters();
    }
  }

  int _clampedIndex(int index, int length) =>
      length <= 0 ? 0 : index.clamp(0, length - 1).toInt();

  void _openMediaAt(int index) {
    if (widget.onOpenMedia == null ||
        index < 0 ||
        index >= widget.mediaUrls.length ||
        communityMediaUrlIsVideo(widget.mediaUrls[index])) {
      return;
    }
    widget.onOpenMedia!(
      CommunityPostMediaSelection(index: index, url: widget.mediaUrls[index]),
    );
  }

  void _captureVideoAspect() {
    _videoAspects = <String, double>{};
    _videoAspectSources.clear();
    for (final url in widget.mediaUrls.where(communityMediaUrlIsVideo)) {
      final sourceUrl = communityMediaVideoSourceUrl(url);
      final knownAspect = communityMediaVideoAspect(url) ??
          CommunityPostVideoSlide.knownAspects[sourceUrl];
      final known =
          knownAspect != null && knownAspect.isFinite && knownAspect > 0;
      _videoAspects[url] =
          known ? knownAspect : kCommunityVideoStageFallbackAspect;
      _videoAspectSources[url] =
          known ? _VideoAspectSource.hinted : _VideoAspectSource.fallback;
    }
  }

  /// Learns a clip's real shape. A source only replaces a less trustworthy one,
  /// and only when the shape really differs, so each clip's stage changes at
  /// most twice (poster, then player) and normally once. The stage eases to the
  /// new height; the page and its anchor do not move.
  void _learnVideoAspect(
    String url,
    double aspect,
    _VideoAspectSource source,
  ) {
    if (!mounted || !aspect.isFinite || aspect <= 0) return;
    final current = _videoAspectSources[url];
    final shown = _videoAspects[url];
    if (current == null || shown == null) return;
    if (source.index <= current.index) return;
    // A clip with a recorded or already-learned shape keeps it unless the
    // player contradicts it; the poster never overrides a known shape.
    if (source == _VideoAspectSource.hinted &&
        current != _VideoAspectSource.fallback) {
      return;
    }
    final ratio = aspect / shown;
    final differs = (ratio - 1).abs() > kCommunityVideoStageAspectTolerance;
    setState(() {
      _videoAspectSources[url] = source;
      if (differs) _videoAspects[url] = aspect;
    });
  }

  void _probePosters() {
    if (!_adaptsToVideoShape) return;
    for (final url in widget.mediaUrls.where(communityMediaUrlIsVideo)) {
      if (_videoAspectSources[url] != _VideoAspectSource.fallback) continue;
      final reference = communityMediaPosterReference(url);
      final resolved = reference == null
          ? null
          : MediaUrlResolver.resolveDisplayUrl(reference);
      if (resolved == null) continue;
      CommunityPostMediaCarousel.posterProbesStarted++;
      _posterProbes[url] = _NaturalSizeProbe(
        NetworkImage(resolved),
        onSize: (aspect) =>
            _learnVideoAspect(url, aspect, _VideoAspectSource.hinted),
      );
    }
  }

  @override
  void dispose() {
    _disposeProbes();
    _pages.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  bool _sameMedia(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _probeImages() {
    for (var i = 0; i < widget.mediaUrls.length; i++) {
      final index = i;
      final url = widget.mediaUrls[index];
      if (communityMediaUrlIsVideo(url)) continue;
      final resolved = MediaUrlResolver.resolveDisplayUrl(url);
      if (resolved == null) continue;
      _probes[index] = _NaturalSizeProbe(
        NetworkImage(resolved),
        onSize: (aspect) {
          if (!mounted) return;
          setState(() => _naturalAspects[index] = aspect);
        },
      );
    }
  }

  void _disposeProbes() {
    for (final probe in _probes.values) {
      probe.dispose();
    }
    _probes.clear();
    _disposePosterProbes();
  }

  void _disposePosterProbes() {
    for (final probe in _posterProbes.values) {
      probe.dispose();
    }
    _posterProbes.clear();
  }

  BoxFit _fitFor(int index) {
    final aspect = _naturalAspects[index];
    if (aspect == null) return BoxFit.contain;
    final ratio = aspect / widget.stageAspectRatio;
    final near = ratio <= _coverTolerance && ratio >= 1 / _coverTolerance;
    return near ? BoxFit.cover : BoxFit.contain;
  }

  void _goTo(int index) {
    if (index < 0 || index >= widget.mediaUrls.length) return;
    // Keep arrow-key navigation available after using an arrow control.
    _focusNode.requestFocus();
    // A page controller is not shortened by the framework under reduced
    // motion: the picture changes at once (contract 11).
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(index);
      return;
    }
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    // On the flat Feed the focused picture is a button (see [_flatPage]).
    if (widget.squareCorners &&
        widget.onOpenMedia != null &&
        node.hasPrimaryFocus &&
        !communityMediaUrlIsVideo(widget.mediaUrls[_index]) &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.space)) {
      _openMediaAt(_index);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _goTo(_index - 1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _goTo(_index + 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.mediaUrls.isEmpty) return const SizedBox.shrink();
    if (widget.compact) return _buildCompact(context);
    return _buildCarousel(context);
  }

  /// A page of the flat Feed's stage: the keyboard focus the arrow keys need is
  /// on the named picture ("Media 1 of 3"), not on an unnamed area around it,
  /// and a picture that opens its post says it is a button.
  Widget _flatPage(int index, String label, Widget slide) {
    final current = index == _index;
    return Semantics(
      container: true,
      label: label,
      button: widget.onOpenMedia != null &&
              !communityMediaUrlIsVideo(widget.mediaUrls[index])
          ? true
          : null,
      focusable: true,
      focused: current && _focusNode.hasPrimaryFocus,
      onFocus: current ? _focusNode.requestFocus : null,
      child: slide,
    );
  }

  Widget _buildCompact(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final extra = widget.mediaUrls.length - 1;
    final first = widget.mediaUrls.first;
    final preview = AspectRatio(
      aspectRatio: widget.compactAspectRatio,
      child: ClipRRect(
        borderRadius: widget.squareCorners
            ? BorderRadius.zero
            : BorderRadius.circular(KubusRadius.md),
        child: KubusTapArea(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onOpenMedia == null ? null : () => _openMediaAt(0),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // A thumbnail names the film; a quote that opens its media keeps
              // the film's own play control.
              if (widget.onOpenMedia == null &&
                  communityMediaUrlIsVideo(first) &&
                  communityMediaPosterReference(first) == null)
                ColoredBox(
                  key: const ValueKey<String>('community-media-video-preview'),
                  color: KubusFamilyColors.of(context).offset,
                  child: Center(
                    child: KubusIcon(
                      KubusGlyph.video,
                      color: KubusColorRoles.of(context).foregroundMuted,
                      size: 24,
                    ),
                  ),
                )
              else
                // A quoted preview shows a video's poster but never autoplays.
                _buildSlide(
                  0,
                  first,
                  fit: BoxFit.cover,
                  onTap:
                      widget.onOpenMedia == null ? null : () => _openMediaAt(0),
                  autoplay: false,
                ),
              if (extra > 0)
                Positioned(
                  right: KubusSpacing.sm,
                  bottom: KubusSpacing.sm,
                  child: Semantics(
                    label: widget.squareCorners
                        ? null
                        : l10n.communityMediaCarouselPosition(1, extra + 1),
                    child: ExcludeSemantics(
                      excluding: widget.squareCorners,
                      child: _CountTag(
                        text: '+$extra',
                        square: widget.squareCorners,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (!widget.squareCorners) return preview;
    // The flat quote's preview: one named node, a button when it is a picture
    // (a video keeps its own controls).
    final label = l10n.communityMediaCarouselPosition(1, extra + 1);
    if (communityMediaUrlIsVideo(first)) {
      return Semantics(container: true, label: label, child: preview);
    }
    return MergeSemantics(
      child: Semantics(
        button: widget.onOpenMedia != null && !communityMediaUrlIsVideo(first),
        label: label,
        child: preview,
      ),
    );
  }

  Widget _buildCarousel(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final count = widget.mediaUrls.length;
    final multiple = count > 1;

    // Only a post whose single item is a video adapts its stage to the clip.
    // Every carousel (images, videos or both) keeps one stage for all pages,
    // so swiping never moves the feed; clips that do not fit remain contained.
    final singleVideo = !multiple && _adaptsToVideoShape;
    final stageAspect = widget.stageAspectRatio;

    Widget sizedStage(Widget child) {
      if (!singleVideo) {
        return AspectRatio(aspectRatio: stageAspect, child: child);
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final stageWidth = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : MediaQuery.sizeOf(context).width;
          final media = MediaQuery.of(context);
          final viewport = context.dependOnInheritedWidgetOfExactType<
              _CommunityMediaViewportScope>();
          final usableHeight = viewport?.usableHeight ??
              math.max(
                0,
                media.size.height -
                    media.padding.vertical -
                    media.viewInsets.bottom,
              );
          // A shape known before the first frame gives portrait clips the full
          // usable viewport and keeps panoramas compact. A clip nothing is
          // known about starts at 16:9 and takes its real shape once, from the
          // poster or the player; the stage eases there and then stays put.
          final aspect = _videoAspects[widget.mediaUrls.first] ??
              kCommunityVideoStageFallbackAspect;
          final height = math.min(
            math.max(kCommunityVideoStageMinHeight, stageWidth / aspect),
            usableHeight *
                (media.size.shortestSide < 600
                    ? 1
                    : kCommunityVideoStageViewportFraction),
          );
          // Only this one deliberate correction (poster or player, once) moves
          // the stage, and it eases; reduced motion jumps. Carousels never get
          // here, so swiping between pages cannot resize the feed.
          return AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            height: height,
            child: child,
          );
        },
      );
    }

    Widget stage = sizedStage(
      ClipRRect(
        borderRadius: widget.squareCorners
            ? BorderRadius.zero
            : BorderRadius.circular(KubusRadius.md),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Focus(
              focusNode: _focusNode,
              onKeyEvent: _handleKey,
              includeSemantics: !widget.squareCorners,
              onFocusChange:
                  widget.squareCorners ? (_) => setState(() {}) : null,
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: const <PointerDeviceKind>{
                    PointerDeviceKind.touch,
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.stylus,
                    PointerDeviceKind.trackpad,
                  },
                ),
                child: PageView.builder(
                  controller: _pages,
                  itemCount: count,
                  onPageChanged: (index) => setState(() => _index = index),
                  itemBuilder: (context, index) {
                    final url = widget.mediaUrls[index];
                    final label = l10n.communityMediaCarouselPosition(
                      index + 1,
                      count,
                    );
                    final slide = _buildSlide(
                      index,
                      url,
                      fit: _fitFor(index),
                      onTap: widget.onOpenMedia == null
                          ? null
                          : () => _openMediaAt(index),
                      isActive: index == _index,
                    );
                    return widget.squareCorners
                        ? _flatPage(index, label, slide)
                        : Semantics(label: label, child: slide);
                  },
                ),
              ),
            ),
            if (multiple)
              Positioned(
                top: KubusSpacing.sm,
                right: KubusSpacing.sm,
                child: IgnorePointer(
                  // The page itself says "Media 1 of 3" on the flat Feed.
                  child: ExcludeSemantics(
                    excluding: widget.squareCorners,
                    child: _CountTag(
                      text: '${_index + 1} / $count',
                      square: widget.squareCorners,
                    ),
                  ),
                ),
              ),
            if (multiple)
              Positioned(
                left: KubusSpacing.xs,
                top: 0,
                bottom: 0,
                child: _ArrowButton(
                  visible: _hovering && _index > 0,
                  icon: Icons.chevron_left,
                  tooltip: l10n.communityMediaPrevious,
                  square: widget.squareCorners,
                  onPressed: () => _goTo(_index - 1),
                ),
              ),
            if (multiple)
              Positioned(
                right: KubusSpacing.xs,
                top: 0,
                bottom: 0,
                child: _ArrowButton(
                  visible: _hovering && _index < count - 1,
                  icon: Icons.chevron_right,
                  tooltip: l10n.communityMediaNext,
                  square: widget.squareCorners,
                  onPressed: () => _goTo(_index + 1),
                ),
              ),
          ],
        ),
      ),
    );

    if (widget.squareCorners) {
      stage = KubusFocusRing(borderRadius: BorderRadius.zero, child: stage);
    }
    final stageWithHover = MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: stage,
    );

    if (!multiple) return stageWithHover;

    final indicators = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(
              horizontal: KubusSpacing.xxs,
            ),
            width: i == _index ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == _index
                  ? scheme.onSurface
                  : scheme.onSurface.withValues(alpha: 0.25),
              borderRadius: widget.squareCorners
                  ? null
                  : BorderRadius.circular(KubusRadius.pill),
            ),
          ),
      ],
    );
    if (widget.indicatorsOverStage) {
      return Stack(
        fit: StackFit.expand,
        children: [
          stageWithHover,
          Positioned(
            left: 0,
            right: 0,
            bottom: KubusSpacing.sm,
            child: IgnorePointer(child: indicators),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        stageWithHover,
        const SizedBox(height: KubusSpacing.sm),
        indicators,
      ],
    );
  }

  Widget _buildSlide(
    int index,
    String url, {
    required BoxFit fit,
    VoidCallback? onTap,
    bool isActive = true,
    bool autoplay = true,
  }) {
    if (communityMediaUrlIsVideo(url)) {
      return CommunityPostVideoSlide(
        key: ValueKey<String>('video-$url'),
        url: url,
        isActive: isActive,
        autoplay: autoplay,
        videoAlignment: widget.pictureAlignment,
        aspect: _videoAspectSources[url] == _VideoAspectSource.fallback
            ? null
            : _videoAspects[url],
        onAspect: (aspect) =>
            _learnVideoAspect(url, aspect, _VideoAspectSource.player),
      );
    }
    return _CommunityMediaImageSlide(
      url: url,
      fit: fit,
      onTap: onTap,
      square: widget.squareCorners,
      fallback: widget.failedPictureFallback,
      alignment: widget.pictureAlignment,
    );
  }
}

class _CommunityMediaImageSlide extends StatelessWidget {
  const _CommunityMediaImageSlide({
    required this.url,
    required this.fit,
    this.onTap,
    this.square = false,
    this.fallback,
    this.alignment = AlignmentDirectional.centerStart,
  });

  final String url;
  final BoxFit fit;
  final VoidCallback? onTap;

  /// Square loading tiles in the active colour (the flat Feed).
  final bool square;
  final Widget? fallback;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final resolved = MediaUrlResolver.resolveDisplayUrl(url);
    final ground = KubusColorRoles.of(context).ground;
    final unavailable = Center(
      child: Tooltip(
        message: l10n.communityMediaImageUnavailable,
        child: KubusStockIcon(
          Icons.image_not_supported_outlined,
          size: 40,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );

    return KubusTapArea(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ColoredBox(
        color: ground,
        child: resolved == null
            ? fallback ?? unavailable
            : KubusRailPicture(
                child: Image.network(
                resolved,
                fit: fit,
                alignment: alignment,
                width: double.infinity,
                height: double.infinity,
                gaplessPlayback: true,
                frameBuilder: (context, child, frame, _) {
                  if (frame == 0) KubusRailPicture.arrived(context);
                  return child;
                },
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  final loaded = progress.expectedTotalBytes != null
                      ? progress.cumulativeBytesLoaded /
                          progress.expectedTotalBytes!
                      : null;
                  return Center(
                    child: square
                        ? InlineLoading.square(
                            size: 36,
                            tileSize: 4,
                            progress: loaded,
                            color: KubusColorRoles.of(context).active,
                          )
                        : SizedBox(
                            width: 36,
                            height: 36,
                            child: InlineLoading(
                              expand: true,
                              shape: BoxShape.circle,
                              tileSize: 4,
                              progress: loaded,
                            ),
                          ),
                  );
                },
                errorBuilder: (context, error, stackTrace) =>
                    fallback ?? unavailable,
              )),
      ),
    );
  }
}

/// "1 / 3" over the stage, "+2" over a quoted preview. On the flat Feed it is
/// a square tag with its text at 15 px.
class _CountTag extends StatelessWidget {
  const _CountTag({required this.text, required this.square});

  final String text;
  final bool square;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KubusSpacing.sm,
        vertical: KubusSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.9),
        borderRadius: square ? null : BorderRadius.circular(KubusRadius.pill),
      ),
      child: Text(
        text,
        style: square
            ? KubusTypography.content(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                height: 1.25,
                color: scheme.onSurface,
              )
            : KubusTypography.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    required this.visible,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.square = false,
  });

  final bool visible;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool square;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: visible ? 1 : 0,
        child: IgnorePointer(
          ignoring: !visible,
          // Not shown, it is no stop for Tab either: the picture itself turns
          // with the arrow keys.
          child: ExcludeFocus(
            excluding: !visible,
            child: Material(
              color: scheme.surface.withValues(alpha: 0.9),
              shape: square
                  ? const RoundedRectangleBorder()
                  : const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: IconButton(
                tooltip: tooltip,
                onPressed: onPressed,
                style: square
                    ? const ButtonStyle(
                        shape: WidgetStatePropertyAll(RoundedRectangleBorder()),
                      )
                    : null,
                icon: KubusStockIcon(icon, color: scheme.onSurface),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Resolves an image's natural size once, through the same provider the stage
/// uses, so the bitmap is not downloaded twice.
class _NaturalSizeProbe {
  _NaturalSizeProbe(ImageProvider provider, {required this.onSize}) {
    _stream = provider.resolve(ImageConfiguration.empty);
    _listener = ImageStreamListener((info, _) {
      final height = info.image.height;
      if (height > 0) {
        onSize(info.image.width / height);
      }
      _detach();
    }, onError: (_, __) => _detach());
    _stream.addListener(_listener);
  }

  final void Function(double aspect) onSize;
  late final ImageStream _stream;
  late final ImageStreamListener _listener;
  bool _attached = true;

  void _detach() {
    if (!_attached) return;
    _attached = false;
    _stream.removeListener(_listener);
  }

  void dispose() => _detach();
}
