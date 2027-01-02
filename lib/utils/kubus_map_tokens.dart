import 'package:flutter/widgets.dart';

import 'app_animations.dart';
import 'design_tokens.dart';

/// Semantic map layout metrics.
///
/// This inventory intentionally covers values that recur across the mobile and
/// desktop map compositions: touch controls, header surfaces, desktop chrome
/// insets and marker overlay cards.
/// General-purpose spacing and navigation dimensions continue to come from [KubusSpacing],
/// [KubusHeaderMetrics], and [KubusLayout].
abstract final class KubusMapMetrics {
  /// Minimum interactive dimension for every map control.
  static const double minimumTouchTarget = KubusHeaderMetrics.actionHitArea;

  /// Corner radius shared by the stacked mobile map header surfaces (search
  /// field and discovery path bar).
  ///
  /// These two sit directly on top of each other, so they must resolve to the
  /// same token or the header reads as two unrelated shapes. [KubusRadius.sm]
  /// is the documented "Buttons, Inputs" radius: it keeps the header
  /// rectangular instead of the pill/capsule silhouette produced by the larger
  /// container tokens.
  static const double headerSurfaceRadius = KubusRadius.sm;

  /// Visible mobile primary control size, including its tap target.
  static const double mobileControlSize = 48.0;

  /// Map chrome control target on every platform (desktop toolbar, filter and
  /// discovery toggles, credit row). The app header keeps its own 44px metric.
  static const double chromeControlSize = 48.0;

  /// Marker overlay cards share this readable width range.
  static const double markerOverlayCardMinWidth = 272.0;

  /// Desktop chrome stays aligned with contextual panel geometry.
  static const double desktopChromeInset = KubusSpacing.lg;
  static const double desktopContextPanelTopInset = 80.0;
}

/// A semantic motion role resolved to app-wide duration and curve tokens.
@immutable
class KubusMapMotionSpec {
  const KubusMapMotionSpec({
    required this.duration,
    required this.curve,
    required this.allowsSpatialTransform,
  });

  final Duration duration;
  final Curve curve;

  /// Whether translation, scale, or camera interpolation is appropriate.
  ///
  /// Opacity and selected-state feedback can remain when this is false.
  final bool allowsSpatialTransform;
}

/// Resolved semantic motion tokens for map interactions.
///
/// Normal motion is derived exclusively from [AppAnimationTheme]. Reduced
/// motion removes regrouping, camera, spiderfy, repositioning, and panel travel
/// while retaining short non-spatial feedback for entrances and selection.
@immutable
class KubusMapMotion {
  const KubusMapMotion._({
    required this.markerEnter,
    required this.markerSelect,
    required this.clusterRegroup,
    required this.clusterExpand,
    required this.spiderfy,
    required this.overlayEnter,
    required this.overlayReposition,
    required this.panelEnter,
    required this.reduced,
  });

  final KubusMapMotionSpec markerEnter;
  final KubusMapMotionSpec markerSelect;
  final KubusMapMotionSpec clusterRegroup;
  final KubusMapMotionSpec clusterExpand;
  final KubusMapMotionSpec spiderfy;
  final KubusMapMotionSpec overlayEnter;
  final KubusMapMotionSpec overlayReposition;
  final KubusMapMotionSpec panelEnter;
  final bool reduced;

  factory KubusMapMotion.resolve({
    required AppAnimationTheme animationTheme,
    required bool reduceMotion,
  }) {
    KubusMapMotionSpec role(
      Duration duration,
      Curve curve, {
      required bool spatial,
      required bool essentialFeedback,
    }) {
      if (!reduceMotion) {
        return KubusMapMotionSpec(
          duration: duration,
          curve: curve,
          allowsSpatialTransform: spatial,
        );
      }
      return KubusMapMotionSpec(
        duration: essentialFeedback ? animationTheme.short : Duration.zero,
        curve: animationTheme.fadeCurve,
        allowsSpatialTransform: false,
      );
    }

    return KubusMapMotion._(
      markerEnter: role(
        animationTheme.short,
        animationTheme.defaultCurve,
        spatial: true,
        essentialFeedback: true,
      ),
      markerSelect: role(
        animationTheme.short,
        animationTheme.emphasisCurve,
        spatial: true,
        essentialFeedback: true,
      ),
      clusterRegroup: role(
        animationTheme.medium,
        animationTheme.defaultCurve,
        spatial: true,
        essentialFeedback: false,
      ),
      clusterExpand: role(
        animationTheme.long,
        animationTheme.emphasisCurve,
        spatial: true,
        essentialFeedback: false,
      ),
      spiderfy: role(
        animationTheme.medium,
        animationTheme.emphasisCurve,
        spatial: true,
        essentialFeedback: false,
      ),
      overlayEnter: role(
        animationTheme.short,
        animationTheme.defaultCurve,
        spatial: true,
        essentialFeedback: true,
      ),
      overlayReposition: role(
        animationTheme.medium,
        animationTheme.defaultCurve,
        spatial: true,
        essentialFeedback: false,
      ),
      panelEnter: role(
        animationTheme.medium,
        animationTheme.emphasisCurve,
        spatial: true,
        essentialFeedback: false,
      ),
      reduced: reduceMotion,
    );
  }

  factory KubusMapMotion.fromMediaQuery({
    required AppAnimationTheme animationTheme,
    required MediaQueryData mediaQuery,
  }) {
    return KubusMapMotion.resolve(
      animationTheme: animationTheme,
      reduceMotion:
          mediaQuery.disableAnimations || mediaQuery.accessibleNavigation,
    );
  }
}
