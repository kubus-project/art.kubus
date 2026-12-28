import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../features/map/shared/map_marker_overlay_viewport_planner.dart';
import '../../../features/map/shared/marker_overlay_card_metrics.dart';
import '../../../utils/app_animations.dart';
import '../../../utils/kubus_map_tokens.dart';
import '../../map_overlay_blocker.dart';
import '../glass/kubus_map_platform_backdrop_mount.dart';

enum KubusMarkerOverlayPlacementStrategy {
  anchored,
  centered,
  bottomDocked,
}

@immutable
class KubusMarkerOverlayAnimationConfig {
  const KubusMarkerOverlayAnimationConfig({
    this.duration = const Duration(milliseconds: 220),
    this.curve = Curves.easeOutCubic,
    this.allowsSpatialTransform = true,
  });

  /// Resolves the entrance motion from [AppAnimationTheme] so overlay cards
  /// share the app-wide motion tokens instead of ad-hoc durations.
  factory KubusMarkerOverlayAnimationConfig.of(BuildContext context) {
    final animationTheme = context.animationTheme;
    return KubusMarkerOverlayAnimationConfig(
      duration: animationTheme.medium,
      curve: animationTheme.defaultCurve,
      allowsSpatialTransform: true,
    );
  }

  factory KubusMarkerOverlayAnimationConfig.fromMotion(
    KubusMapMotionSpec motion,
  ) {
    return KubusMarkerOverlayAnimationConfig(
      duration: motion.duration,
      curve: motion.curve,
      allowsSpatialTransform: motion.allowsSpatialTransform,
    );
  }

  final Duration duration;
  final Curve curve;
  final bool allowsSpatialTransform;
}

@immutable
class KubusMarkerOverlayLayoutState {
  const KubusMarkerOverlayLayoutState({
    required this.cardWidth,
    required this.cardHeight,
    required this.maxCardHeight,
    this.anchor,
  });

  final double cardWidth;
  final double cardHeight;
  final double maxCardHeight;
  final Offset? anchor;
}

typedef KubusMarkerOverlayWidthResolver = double Function(
  BoxConstraints constraints,
  MediaQueryData mediaQuery,
);

typedef KubusMarkerOverlayMaxHeightResolver = double Function(
  BoxConstraints constraints,
  MediaQueryData mediaQuery,
);

typedef KubusMarkerOverlayHeightResolver = double Function(
  BoxConstraints constraints,
  MediaQueryData mediaQuery,
  double maxCardHeight,
);

typedef KubusMarkerOverlayFallbackAnchorResolver = Offset Function(
  BoxConstraints constraints,
);

typedef KubusMarkerOverlayCardBuilder = Widget Function(
  BuildContext context,
  KubusMarkerOverlayLayoutState layout,
);

@immutable
class KubusMarkerOverlayResolvedLayout {
  const KubusMarkerOverlayResolvedLayout({
    required this.layout,
    required this.viewportSize,
    required this.mediaQuery,
    required this.horizontalPadding,
    required this.topPadding,
    required this.bottomPadding,
    required this.markerOffset,
    required this.cardLeft,
    required this.cardTop,
    this.anchorLayout,
    this.anchorPreference = MapMarkerOverlayAnchorPreference.above,
  });

  final KubusMarkerOverlayLayoutState layout;
  final Size viewportSize;
  final MediaQueryData mediaQuery;
  final double horizontalPadding;
  final double topPadding;
  final double bottomPadding;
  final double markerOffset;
  final double cardLeft;
  final double cardTop;
  final MapMarkerOverlayAnchorLayout? anchorLayout;
  final MapMarkerOverlayAnchorPreference anchorPreference;
}

typedef KubusMarkerOverlayLayoutCallback = void Function(
  KubusMarkerOverlayResolvedLayout resolvedLayout,
);

/// Gives the panel and lifted cover separate pointer interception regions.
class KubusMarkerOverlayHitRegions extends InheritedWidget {
  const KubusMarkerOverlayHitRegions({
    super.key,
    required this.coverInset,
    required this.cursor,
    required this.interceptPlatformViews,
    required super.child,
  });

  final double coverInset;
  final MouseCursor cursor;
  final bool interceptPlatformViews;

  static KubusMarkerOverlayHitRegions? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<KubusMarkerOverlayHitRegions>();

  Widget protect(Widget child) => MapOverlayBlocker(
        cursor: cursor,
        interceptPlatformViews: interceptPlatformViews,
        child: child,
      );

  @override
  bool updateShouldNotify(KubusMarkerOverlayHitRegions oldWidget) =>
      oldWidget.coverInset != coverInset ||
      oldWidget.cursor != cursor ||
      oldWidget.interceptPlatformViews != interceptPlatformViews;
}

/// Shared anchored/centered marker overlay placement wrapper.
///
/// This centralizes width/height clamping, safe-area handling, pointer
/// interception, and desktop/mobile animation defaults.
class KubusMarkerOverlayCardWrapper extends StatelessWidget {
  const KubusMarkerOverlayCardWrapper({
    super.key,
    required this.anchorListenable,
    required this.cardBuilder,
    this.placementStrategy = KubusMarkerOverlayPlacementStrategy.anchored,
    this.anchorPreference = MapMarkerOverlayAnchorPreference.above,
    this.widthResolver = _defaultWidthResolver,
    this.maxHeightResolver = _defaultMaxHeightResolver,
    this.heightResolver = _defaultHeightResolver,
    this.fallbackAnchorResolver,
    this.markerExtent,
    this.horizontalPadding = 16,
    this.topPadding = 12,
    this.bottomPadding = 12,
    this.markerOffset = 32,
    this.animation,
    this.cursor = SystemMouseCursors.basic,
    this.interceptPlatformViews = true,
    this.includeLiftedCover = false,
    this.enabled = true,
    this.centerWhenAnchorMissing = true,
    this.onLayoutResolved,
  });

  final ValueListenable<Offset?> anchorListenable;
  final KubusMarkerOverlayCardBuilder cardBuilder;

  final KubusMarkerOverlayPlacementStrategy placementStrategy;
  final MapMarkerOverlayAnchorPreference anchorPreference;
  final KubusMarkerOverlayWidthResolver widthResolver;
  final KubusMarkerOverlayMaxHeightResolver maxHeightResolver;
  final KubusMarkerOverlayHeightResolver heightResolver;
  final KubusMarkerOverlayFallbackAnchorResolver? fallbackAnchorResolver;

  /// How much of the selected marker shows, read when the card is placed: its
  /// size follows the zoom and the pitch.
  final MapMarkerExtent Function()? markerExtent;

  final double horizontalPadding;
  final double topPadding;
  final double bottomPadding;
  final double markerOffset;

  /// Entrance motion override. When null, resolves from
  /// [KubusMarkerOverlayAnimationConfig.of] (app animation theme tokens).
  final KubusMarkerOverlayAnimationConfig? animation;
  final MouseCursor cursor;
  final bool interceptPlatformViews;

  /// Reserves the card's lifted cover above the panel measured by the planner.
  final bool includeLiftedCover;
  final bool enabled;
  final bool centerWhenAnchorMissing;
  final KubusMarkerOverlayLayoutCallback? onLayoutResolved;

  static double _defaultWidthResolver(
    BoxConstraints constraints,
    MediaQueryData mediaQuery,
  ) {
    return math.min(280.0, constraints.maxWidth - 32.0);
  }

  static double _defaultMaxHeightResolver(
    BoxConstraints constraints,
    MediaQueryData mediaQuery,
  ) {
    return math
        .max(240.0, constraints.maxHeight - mediaQuery.padding.vertical - 24)
        .toDouble();
  }

  static double _defaultHeightResolver(
    BoxConstraints constraints,
    MediaQueryData mediaQuery,
    double maxCardHeight,
  ) {
    return math.min(360.0, maxCardHeight);
  }

  @override
  Widget build(BuildContext context) {
    if (!enabled) {
      return const SizedBox.shrink();
    }

    final effectiveAnchorListenable =
        placementStrategy == KubusMarkerOverlayPlacementStrategy.bottomDocked
            ? const _NullAnchorListenable()
            : anchorListenable;
    return ValueListenableBuilder<Offset?>(
      valueListenable: effectiveAnchorListenable,
      builder: (context, liveAnchor, _) {
        final content = LayoutBuilder(
          builder: (context, constraints) {
            final media = MediaQuery.of(context);
            final rawWidth = widthResolver(constraints, media);
            final cardWidth = rawWidth.isFinite
                ? rawWidth.clamp(1.0, constraints.maxWidth).toDouble()
                : math.min(280.0, constraints.maxWidth);

            final rawMaxHeight = maxHeightResolver(constraints, media);
            final maxCardHeight = rawMaxHeight.isFinite
                ? rawMaxHeight.clamp(1.0, constraints.maxHeight).toDouble()
                : constraints.maxHeight;

            final rawCardHeight = heightResolver(
              constraints,
              media,
              maxCardHeight,
            );
            final cardHeight =
                rawCardHeight.clamp(1.0, maxCardHeight).toDouble();
            final fitsBoard = MarkerOverlayCardMetrics.fitsBoardGeometry(
              cardWidth: cardWidth,
              availableHeight: cardHeight,
              textScale: media.textScaler.scale(100) / 100,
            );
            final coverInset = includeLiftedCover && fitsBoard
                ? MarkerOverlayCardMetrics.coverLift
                : 0.0;
            // The camera and occlusion calculations still use the panel rect.
            // Only the rendered and hit-tested overlay extends above it.
            final overlayHeight = cardHeight + coverInset;

            final fallbackAnchor = fallbackAnchorResolver?.call(constraints);
            final anchor = _resolveAnchor(
              constraints: constraints,
              candidate: liveAnchor,
              fallback: fallbackAnchor,
            );

            final layout = KubusMarkerOverlayLayoutState(
              cardWidth: cardWidth,
              cardHeight: cardHeight,
              maxCardHeight: maxCardHeight,
              anchor: anchor,
            );
            final card = _buildWrappedCard(context, layout, coverInset);

            if (placementStrategy ==
                KubusMarkerOverlayPlacementStrategy.bottomDocked) {
              final maxLeft = math.max(
                horizontalPadding,
                constraints.maxWidth - cardWidth - horizontalPadding,
              );
              final left = ((constraints.maxWidth - cardWidth) / 2)
                  .clamp(horizontalPadding, maxLeft)
                  .toDouble();
              final bottom = bottomPadding
                  .clamp(
                    0.0,
                    math.max(0.0, constraints.maxHeight - cardHeight),
                  )
                  .toDouble();
              final top = constraints.maxHeight - cardHeight - bottom;

              _scheduleLayoutCallback(
                KubusMarkerOverlayResolvedLayout(
                  layout: layout,
                  viewportSize: constraints.biggest,
                  mediaQuery: media,
                  horizontalPadding: horizontalPadding,
                  topPadding: topPadding,
                  bottomPadding: bottomPadding,
                  markerOffset: markerOffset,
                  cardLeft: left,
                  cardTop: top,
                ),
              );
              return KeyedSubtree(
                key: const ValueKey<String>(
                  'kubus_marker_overlay_bottom_docked',
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: left,
                      bottom: bottom,
                      child: UnconstrainedBox(
                        alignment: Alignment.bottomLeft,
                        constrainedAxis: Axis.horizontal,
                        child: SizedBox(
                          width: cardWidth,
                          height: overlayHeight,
                          child: card,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            final shouldCenter = placementStrategy ==
                    KubusMarkerOverlayPlacementStrategy.centered ||
                (anchor == null && centerWhenAnchorMissing);

            if (shouldCenter) {
              _scheduleLayoutCallback(
                KubusMarkerOverlayResolvedLayout(
                  layout: layout,
                  viewportSize: constraints.biggest,
                  mediaQuery: media,
                  horizontalPadding: horizontalPadding,
                  topPadding: topPadding,
                  bottomPadding: bottomPadding,
                  markerOffset: markerOffset,
                  cardLeft: (constraints.maxWidth - cardWidth) / 2,
                  cardTop: (constraints.maxHeight - cardHeight) / 2,
                ),
              );
              return KeyedSubtree(
                key: const ValueKey<String>('kubus_marker_overlay_centered'),
                child: Center(
                  child: Transform.translate(
                    offset: Offset(0, -coverInset / 2),
                    child: UnconstrainedBox(
                      child: SizedBox(
                        width: cardWidth,
                        height: overlayHeight,
                        child: card,
                      ),
                    ),
                  ),
                ),
              );
            }

            final anchored = anchor ?? fallbackAnchor;
            if (anchored == null) {
              return const SizedBox.shrink();
            }

            final preference = fitsBoard
                ? anchorPreference
                : MapMarkerOverlayAnchorPreference.above;
            final anchoredLayout = resolveMapMarkerOverlayAnchorLayout(
              preference: preference,
              viewportSize: constraints.biggest,
              cardSize: Size(cardWidth, cardHeight),
              markerAnchor: anchored,
              safeInsets: EdgeInsets.fromLTRB(
                math.max(media.padding.left, media.viewPadding.left),
                math.max(media.padding.top, media.viewPadding.top),
                math.max(media.padding.right, media.viewPadding.right),
                math.max(media.padding.bottom, media.viewPadding.bottom) +
                    media.viewInsets.bottom,
              ),
              horizontalPadding: horizontalPadding,
              topPadding: topPadding,
              bottomPadding: bottomPadding,
              markerOffset: markerOffset,
              coverLift: MarkerOverlayCardMetrics.coverLift,
              hasCover: coverInset > 0,
              markerExtent: markerExtent?.call() ?? const MapMarkerExtent(),
            );
            final left = anchoredLayout.card.left;
            final top = anchoredLayout.card.top;
            final overlayTop = top - coverInset;
            final connectorStart = anchoredLayout.connectorStart;
            final connectorEnd = anchoredLayout.connectorEnd;

            final resolvedLayout = KubusMarkerOverlayResolvedLayout(
              layout: layout,
              viewportSize: constraints.biggest,
              mediaQuery: media,
              horizontalPadding: horizontalPadding,
              topPadding: topPadding,
              bottomPadding: bottomPadding,
              markerOffset: markerOffset,
              cardLeft: left,
              cardTop: top,
              anchorLayout: anchoredLayout,
              anchorPreference: preference,
            );

            final resolvedAnimation =
                animation ?? KubusMarkerOverlayAnimationConfig.of(context);
            final positionedCard = UnconstrainedBox(
              alignment: Alignment.topLeft,
              constrainedAxis: Axis.horizontal,
              child: SizedBox(
                width: cardWidth,
                height: overlayHeight,
                // Above its marker the card stands on the slot's foot, where
                // the line meets it, however tall its content is.
                child: Align(
                  alignment:
                      anchoredLayout.side == MapMarkerOverlayAnchorSide.above
                          ? Alignment.bottomLeft
                          : Alignment.topLeft,
                  child: card,
                ),
              ),
            );

            return KeyedSubtree(
              key: const ValueKey<String>('kubus_marker_overlay_anchored'),
              child: Stack(
                children: [
                  if (resolvedAnimation.allowsSpatialTransform &&
                      resolvedAnimation.duration > Duration.zero)
                    _KubusMarkerOverlayAnimatedPositioned(
                      left: left,
                      top: overlayTop,
                      duration: resolvedAnimation.duration,
                      curve: resolvedAnimation.curve,
                      geometryKey: Object.hashAll(<Object?>[
                        cardWidth,
                        cardHeight,
                        coverInset,
                        constraints.maxWidth,
                        constraints.maxHeight,
                        media.padding,
                        horizontalPadding,
                        topPadding,
                        bottomPadding,
                        markerOffset,
                      ]),
                      onLayoutSettled: () =>
                          _scheduleLayoutCallback(resolvedLayout),
                      child: positionedCard,
                    )
                  else
                    _buildStaticAnchoredCard(
                      left: left,
                      top: overlayTop,
                      child: positionedCard,
                      resolvedLayout: resolvedLayout,
                    ),
                  // Painted last: a line ends at the card's face, so it runs
                  // over the shadow the face throws (R59/4).
                  if (anchored == liveAnchor &&
                      connectorStart != null &&
                      connectorEnd != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          key: const ValueKey<String>(
                              'marker_overlay_connector'),
                          painter: _MarkerOverlayConnector(
                            connectorStart,
                            connectorEnd,
                            Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        );
        if (liveAnchor == null &&
            placementStrategy == KubusMarkerOverlayPlacementStrategy.anchored) {
          return _ProjectionFallback(child: content);
        }
        return content;
      },
    );
  }

  void _scheduleLayoutCallback(KubusMarkerOverlayResolvedLayout layout) {
    final callback = onLayoutResolved;
    if (callback == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      callback(layout);
    });
  }

  Widget _buildStaticAnchoredCard({
    required double left,
    required double top,
    required Widget child,
    required KubusMarkerOverlayResolvedLayout resolvedLayout,
  }) {
    _scheduleLayoutCallback(resolvedLayout);
    return Positioned(left: left, top: top, child: child);
  }

  Widget _buildWrappedCard(
    BuildContext context,
    KubusMarkerOverlayLayoutState layout,
    double coverInset,
  ) {
    final resolvedAnimation =
        animation ?? KubusMarkerOverlayAnimationConfig.of(context);
    final card = _OverlayEntranceFade(
      duration: resolvedAnimation.duration,
      curve: resolvedAnimation.curve,
      child: cardBuilder(context, layout),
    );
    if (coverInset > 0) {
      return KubusMarkerOverlayHitRegions(
        coverInset: coverInset,
        cursor: cursor,
        interceptPlatformViews: interceptPlatformViews,
        child: card,
      );
    }
    return MapOverlayBlocker(
      enabled: true,
      cursor: cursor,
      interceptPlatformViews: interceptPlatformViews,
      child: card,
    );
  }

  Offset? _resolveAnchor({
    required BoxConstraints constraints,
    required Offset? candidate,
    required Offset? fallback,
  }) {
    final anchor = candidate;
    if (anchor == null) return fallback;
    if (!anchor.dx.isFinite || !anchor.dy.isFinite) return fallback;

    final looksUsable = anchor.dx >= -constraints.maxWidth * 0.5 &&
        anchor.dx <= constraints.maxWidth * 1.5 &&
        anchor.dy >= -constraints.maxHeight * 0.5 &&
        anchor.dy <= constraints.maxHeight * 1.5;

    return looksUsable ? anchor : fallback;
  }
}

class _MarkerOverlayConnector extends CustomPainter {
  const _MarkerOverlayConnector(this.start, this.end, this.color);

  final Offset start;
  final Offset end;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    canvas.drawLine(start, end, paint);
  }

  @override
  bool shouldRepaint(_MarkerOverlayConnector oldDelegate) =>
      start != oldDelegate.start ||
      end != oldDelegate.end ||
      color != oldDelegate.color;
}

/// A selection clears the previous anchor before MapLibre projects the new
/// point. Mount the real card as soon as the point arrives. Reserve fallback
/// placement for a stalled map, including the phone's lower-third fallback.
class _ProjectionFallback extends StatefulWidget {
  const _ProjectionFallback({required this.child});
  final Widget child;

  @override
  State<_ProjectionFallback> createState() => _ProjectionFallbackState();
}

class _ProjectionFallbackState extends State<_ProjectionFallback> {
  late final Timer _timeout;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _timeout = Timer(const Duration(milliseconds: 320), () {
      setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _timeout.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _ready ? widget.child : const SizedBox.shrink();
}

class _KubusMarkerOverlayAnimatedPositioned extends StatefulWidget {
  const _KubusMarkerOverlayAnimatedPositioned({
    required this.left,
    required this.top,
    required this.duration,
    required this.curve,
    required this.geometryKey,
    required this.onLayoutSettled,
    required this.child,
  });

  final double left;
  final double top;
  final Duration duration;
  final Curve curve;
  final int geometryKey;
  final VoidCallback onLayoutSettled;
  final Widget child;

  @override
  State<_KubusMarkerOverlayAnimatedPositioned> createState() =>
      _KubusMarkerOverlayAnimatedPositionedState();
}

class _KubusMarkerOverlayAnimatedPositionedState
    extends State<_KubusMarkerOverlayAnimatedPositioned> {
  @override
  void initState() {
    super.initState();
    widget.onLayoutSettled();
  }

  @override
  void didUpdateWidget(
    covariant _KubusMarkerOverlayAnimatedPositioned oldWidget,
  ) {
    super.didUpdateWidget(oldWidget);
    final positionChanged =
        oldWidget.left != widget.left || oldWidget.top != widget.top;
    if (!positionChanged && oldWidget.geometryKey != widget.geometryKey) {
      widget.onLayoutSettled();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedPositioned(
      left: widget.left,
      top: widget.top,
      duration: widget.duration,
      curve: widget.curve,
      onEnd: widget.onLayoutSettled,
      child: widget.child,
    );
  }
}

class _NullAnchorListenable implements ValueListenable<Offset?> {
  const _NullAnchorListenable();

  @override
  Offset? get value => null;

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

/// One-shot entrance fade for the overlay card.
///
/// Opacity-only by design: it must not affect layout, anchoring, or hit
/// regions while the map keeps repositioning the card every frame.
///
/// The card's frosted glass can be a platform backdrop region (a DOM blur on
/// web) that Flutter's [Opacity] cannot fade, so on the first frames it showed
/// as an empty frosted rectangle at full strength with the content still
/// invisible. The region is therefore only published once the content is
/// [backdropRevealOpacity] visible. The widget tree keeps the same shape for
/// the whole fade: dropping the [Opacity] wrapper when it ends would remount
/// the card and restart its media.
class _OverlayEntranceFade extends StatelessWidget {
  const _OverlayEntranceFade({
    required this.duration,
    required this.curve,
    required this.child,
  });

  static const double backdropRevealOpacity = 0.5;

  final Duration duration;
  final Curve curve;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ancestorVisible = KubusMapBackdropRegionVisibility.isVisible(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: duration,
      curve: curve,
      child: child,
      builder: (context, opacity, child) {
        return Opacity(
          opacity: opacity,
          child: KubusMapBackdropRegionVisibility(
            visible: ancestorVisible && opacity >= backdropRevealOpacity,
            child: child!,
          ),
        );
      },
    );
  }
}
