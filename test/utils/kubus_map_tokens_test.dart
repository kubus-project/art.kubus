import 'package:art_kubus/features/map/shared/map_overlay_sizing.dart';
import 'package:art_kubus/features/map/shared/marker_overlay_card_metrics.dart';
import 'package:art_kubus/utils/app_animations.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_map_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('KubusMapMetrics', () {
    test('keeps map controls at or above the useful touch target', () {
      expect(KubusHeaderMetrics.actionHitArea, greaterThanOrEqualTo(44));
      expect(
        KubusMapMetrics.mobileControlSize,
        greaterThanOrEqualTo(KubusHeaderMetrics.actionHitArea),
      );
      expect(KubusMapMetrics.markerOverlayCardMinWidth, greaterThan(0));
      expect(
        MapOverlaySizing.resolveCardWidth(const BoxConstraints(maxWidth: 1440)),
        MarkerOverlayCardMetrics.boardWidth,
      );
      expect(
        MapOverlaySizing.resolveCardWidth(
          const BoxConstraints(maxWidth: 320),
          horizontalPadding: 21,
        ),
        278,
      );
    });
  });

  group('KubusMapMotion', () {
    test('normal roles map to the app animation theme', () {
      const theme = AppAnimationTheme(
        short: Duration(milliseconds: 101),
        medium: Duration(milliseconds: 202),
        long: Duration(milliseconds: 303),
        defaultCurve: Curves.linear,
        emphasisCurve: Curves.easeIn,
        fadeCurve: Curves.easeOut,
      );
      final motion = KubusMapMotion.resolve(
        animationTheme: theme,
        reduceMotion: false,
      );

      expect(motion.markerEnter.duration, theme.short);
      expect(motion.markerSelect.duration, theme.short);
      expect(motion.clusterRegroup.duration, theme.medium);
      expect(motion.clusterExpand.duration, theme.long);
      expect(motion.spiderfy.duration, theme.medium);
      expect(motion.overlayEnter.duration, theme.short);
      expect(motion.overlayReposition.duration, theme.medium);
      expect(motion.panelEnter.duration, theme.medium);
      expect(motion.clusterExpand.curve, same(theme.emphasisCurve));
      expect(motion.overlayReposition.curve, same(theme.defaultCurve));
      expect(motion.reduced, isFalse);
      expect(motion.clusterRegroup.allowsSpatialTransform, isTrue);
    });

    test('reduced motion removes spatial travel but keeps short feedback', () {
      final motion = KubusMapMotion.resolve(
        animationTheme: AppAnimationTheme.defaults,
        reduceMotion: true,
      );

      expect(motion.reduced, isTrue);
      expect(motion.markerEnter.duration, AppAnimationTheme.defaults.short);
      expect(motion.markerSelect.duration, AppAnimationTheme.defaults.short);
      expect(motion.overlayEnter.duration, AppAnimationTheme.defaults.short);
      expect(motion.clusterRegroup.duration, Duration.zero);
      expect(motion.clusterExpand.duration, Duration.zero);
      expect(motion.spiderfy.duration, Duration.zero);
      expect(motion.overlayReposition.duration, Duration.zero);
      expect(motion.panelEnter.duration, Duration.zero);

      final roles = <KubusMapMotionSpec>[
        motion.markerEnter,
        motion.markerSelect,
        motion.clusterRegroup,
        motion.clusterExpand,
        motion.spiderfy,
        motion.overlayEnter,
        motion.overlayReposition,
        motion.panelEnter,
      ];
      expect(roles.every((role) => !role.allowsSpatialTransform), isTrue);
    });

    test('media accessibility settings resolve reduced motion', () {
      final disabled = KubusMapMotion.fromMediaQuery(
        animationTheme: AppAnimationTheme.defaults,
        mediaQuery: const MediaQueryData(disableAnimations: true),
      );
      final accessible = KubusMapMotion.fromMediaQuery(
        animationTheme: AppAnimationTheme.defaults,
        mediaQuery: const MediaQueryData(accessibleNavigation: true),
      );
      final normal = KubusMapMotion.fromMediaQuery(
        animationTheme: AppAnimationTheme.defaults,
        mediaQuery: const MediaQueryData(),
      );

      expect(disabled.reduced, isTrue);
      expect(accessible.reduced, isTrue);
      expect(normal.reduced, isFalse);
    });

    test('default resolution is deterministic', () {
      final first = KubusMapMotion.resolve(
        animationTheme: AppAnimationTheme.defaults,
        reduceMotion: false,
      );
      final second = KubusMapMotion.resolve(
        animationTheme: AppAnimationTheme.defaults,
        reduceMotion: false,
      );

      expect(first.markerEnter.duration, second.markerEnter.duration);
      expect(first.clusterExpand.duration, second.clusterExpand.duration);
      expect(
        first.overlayReposition.allowsSpatialTransform,
        second.overlayReposition.allowsSpatialTransform,
      );
    });
  });
}
