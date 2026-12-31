import 'dart:math' as math;

import 'package:art_kubus/features/map/shared/map_marker_overlay_viewport_planner.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('approved marker card placement', () {
    MapMarkerOverlayAnchorLayout resolve({
      required MapMarkerOverlayAnchorPreference preference,
      required Size viewport,
      required Offset anchor,
      double cardHeight = 288,
    }) =>
        resolveMapMarkerOverlayAnchorLayout(
          preference: preference,
          viewportSize: viewport,
          cardSize: Size(348, cardHeight),
          markerAnchor: anchor,
          safeInsets: EdgeInsets.zero,
          horizontalPadding:
              preference == MapMarkerOverlayAnchorPreference.phone ? 21 : 16,
          topPadding: 12,
          bottomPadding: 12,
          markerOffset: 24,
          coverLift: 34,
        );

    test('phone card follows the marker below the approved anchor', () {
      final result = resolve(
        preference: MapMarkerOverlayAnchorPreference.phone,
        viewport: const Size(390, 844),
        anchor: const Offset(239, 320),
      );
      expect(result.side, MapMarkerOverlayAnchorSide.below);
      expect(result.card, const Rect.fromLTWH(21, 445, 348, 288));
      // R59/4: with the card below, the line starts at the marker's foot.
      expect(result.connectorStart, const Offset(239, 320));
      expect(result.connectorEnd, const Offset(239, 445));
    });

    test('a tall phone card shortens the line instead of hiding its marker',
        () {
      final result = resolve(
        preference: MapMarkerOverlayAnchorPreference.phone,
        viewport: const Size(390, 844),
        anchor: const Offset(195, 392),
        cardHeight: 340,
      );
      expect(result.side, MapMarkerOverlayAnchorSide.below);
      expect(result.card.bottom, 832);
      expect(result.connectorStart, const Offset(195, 392));
      expect(result.connectorEnd, const Offset(195, 492));
    });

    test('desktop card follows the marker beside the approved anchor', () {
      final result = resolve(
        preference: MapMarkerOverlayAnchorPreference.desktop,
        viewport: const Size(1440, 900),
        anchor: const Offset(820, 389),
      );
      expect(result.side, MapMarkerOverlayAnchorSide.right);
      expect(result.card, const Rect.fromLTWH(930, 311, 348, 288));
      // The line starts at the badge's edge (44 wide), never across its face
      // (coordinator item 7, 22 December).
      expect(result.connectorStart, const Offset(842, 367));
      // R59/4: it ends at the card, not short of it.
      expect(result.connectorEnd, const Offset(930, 367));
    });

    test('viewport edges keep the card visible and separate from the marker',
        () {
      final phone = resolve(
        preference: MapMarkerOverlayAnchorPreference.phone,
        viewport: const Size(390, 844),
        anchor: const Offset(35, 760),
      );
      expect(phone.side, MapMarkerOverlayAnchorSide.above);
      expect(phone.card.bottom, lessThan(760));
      // Rule 6: the selected marker joins its card with the thin ink line,
      // above it too, from the top of the badge.
      expect(phone.card.bottom, 695);
      expect(phone.connectorStart, const Offset(35, 716));
      expect(phone.connectorEnd, const Offset(35, 695));

      final desktop = resolve(
        preference: MapMarkerOverlayAnchorPreference.desktop,
        viewport: const Size(1440, 900),
        anchor: const Offset(1290, 590),
      );
      expect(desktop.side, MapMarkerOverlayAnchorSide.left);
      expect(desktop.card.right, lessThan(1290));
      expect(desktop.connectorEnd!.dx, desktop.card.right);
    });

    test('a card with no room above its marker draws no line through it', () {
      final layout = resolve(
        preference: MapMarkerOverlayAnchorPreference.above,
        viewport: const Size(390, 844),
        anchor: const Offset(195, 320),
        cardHeight: 600,
      );
      expect(layout.side, MapMarkerOverlayAnchorSide.above);
      expect(layout.connectorEnd, isNull);
    });

    test('mobile correction aims above the card while the layout fits', () {
      final plan = planSelectedMarkerOverlayViewport(
        viewportSize: const Size(390, 844),
        markerAnchor: const Offset(239, 565),
        cardSize: const Size(348, 288),
        safeInsets: EdgeInsets.zero,
        markerOffset: 24,
        anchorPreference: MapMarkerOverlayAnchorPreference.phone,
        verticalComposition: MapMarkerOverlayVerticalComposition.lowerThird,
        maxNudgePx: 650,
      );
      expect(plan.targetAnchorY, closeTo(320, 0.1));
      expect(plan.compositionYOffsetPx, closeTo(-245, 0.1));
      expect(plan.canApplyCorrection, isTrue);
    });

    test('a building stands lower, with room for its tip, where it fits', () {
      double target(double height, double? room) =>
          planSelectedMarkerOverlayViewport(
            viewportSize: Size(390, height),
            markerAnchor: Offset(195, height / 2),
            cardSize: const Size(348, 319),
            safeInsets: const EdgeInsets.only(top: 13),
            topChromePx: 12,
            bottomChromePx: 111,
            markerRoomPx: room,
            markerOffset: 24,
            anchorPreference: MapMarkerOverlayAnchorPreference.phone,
            verticalComposition: MapMarkerOverlayVerticalComposition.lowerThird,
            maxNudgePx: 650,
          ).targetAnchorY;

      expect(target(844, 290), closeTo(303, 0.1));
      expect(target(844, 290), greaterThan(target(844, null)));
      // A cube never asks for less than it had.
      expect(target(844, 20), target(844, null));
      // On a short phone the card keeps its place: the tip gives way.
      expect(target(640, 290), target(640, null));
    });

    // On a 640 px phone the card jumped over the search field and its marker.
    for (final size in const [Size(360, 640), Size(412, 641), Size(375, 667)]) {
      test('a short phone keeps the card under its marker, $size', () {
        // As measured on the phone: the status bar, the map's own padding and the
        // island.
        const safeTop = 13.0, top = 12.0, bottom = 111.0;
        final card = Size(math.min(348, size.width - 32), 319);
        final plan = planSelectedMarkerOverlayViewport(
          viewportSize: size,
          markerAnchor: Offset(size.width / 2, size.height / 2),
          cardSize: card,
          safeInsets: const EdgeInsets.fromLTRB(0, safeTop, 0, 90),
          topChromePx: top,
          bottomChromePx: bottom,
          markerOffset: 24,
          anchorPreference: MapMarkerOverlayAnchorPreference.phone,
          verticalComposition: MapMarkerOverlayVerticalComposition.lowerThird,
          maxNudgePx: 650,
        );
        // The cube reaches the search field at most, never the status bar.
        expect(plan.targetAnchorY - 65, greaterThanOrEqualTo(safeTop + 65));
        final layout = resolveMapMarkerOverlayAnchorLayout(
          preference: MapMarkerOverlayAnchorPreference.phone,
          viewportSize: size,
          cardSize: card,
          // The camera may rest a hair lower than asked.
          markerAnchor: Offset(size.width / 2, plan.targetAnchorY + 3),
          safeInsets: const EdgeInsets.fromLTRB(0, safeTop, 0, 90),
          horizontalPadding: 16,
          topPadding: top,
          bottomPadding: bottom,
          markerOffset: 24,
          coverLift: 34,
        );
        expect(layout.side, MapMarkerOverlayAnchorSide.below);
        expect(layout.connectorEnd, isNotNull);
        expect(layout.card.bottom, lessThanOrEqualTo(size.height - bottom));
      });
    }
  });

  group('the line never crosses the selected marker', () {
    // The pennants stand above the badge: foot of the drawing to flag top.
    for (final scale in [0.72, 1.0, 2.0]) {
      test('flags at scale $scale: the line stops above them', () {
        final extent = MapMarkerExtent.forMarker(scale: scale, flagged: true);
        expect(extent.top, greaterThanOrEqualTo(64 * scale));
        final result = resolveMapMarkerOverlayAnchorLayout(
          preference: MapMarkerOverlayAnchorPreference.above,
          viewportSize: const Size(390, 844),
          cardSize: const Size(348, 288),
          markerAnchor: const Offset(195, 700),
          safeInsets: EdgeInsets.zero,
          horizontalPadding: 21,
          topPadding: 12,
          bottomPadding: 12,
          markerOffset: 24,
          markerExtent: extent,
        );
        expect(result.connectorStart, Offset(195, 700 - extent.top));
        expect(result.card.bottom, lessThanOrEqualTo(700 - extent.top - 8));
      });

      test('at scale $scale a side line starts at the badge edge', () {
        final extent = MapMarkerExtent.forMarker(scale: scale, flagged: true);
        final result = resolveMapMarkerOverlayAnchorLayout(
          preference: MapMarkerOverlayAnchorPreference.desktop,
          viewportSize: const Size(1440, 900),
          cardSize: const Size(348, 288),
          markerAnchor: const Offset(500, 450),
          safeInsets: EdgeInsets.zero,
          horizontalPadding: 16,
          topPadding: 12,
          bottomPadding: 12,
          markerOffset: 32,
          markerExtent: extent,
        );
        expect(result.side, MapMarkerOverlayAnchorSide.right);
        expect(
            result.connectorStart, Offset(500 + 22 * scale, 450 - 22 * scale));
      });
    }

    test('an unflagged marker is as tall as its badge', () {
      expect(MapMarkerExtent.forMarker(scale: 1, flagged: false).top, 44);
    });
  });

  group('no room: the camera makes it', () {
    test('a card over its marker asks for the marker to move below it', () {
      MapMarkerOverlayAnchorLayout at(Offset anchor) =>
          resolveMapMarkerOverlayAnchorLayout(
            preference: MapMarkerOverlayAnchorPreference.above,
            viewportSize: const Size(900, 700),
            cardSize: const Size(348, 420),
            markerAnchor: anchor,
            safeInsets: EdgeInsets.zero,
            horizontalPadding: 16,
            topPadding: 12,
            bottomPadding: 12,
            markerOffset: 32,
          );
      const anchor = Offset(450, 300);
      final covered = at(anchor);
      expect(covered.card.contains(anchor.translate(0, -22)), isTrue);

      final nudge = mapMarkerCardClearanceNudge(
        layout: covered,
        markerAnchor: anchor,
        bottomLimit: 688,
      );
      final moved = at(anchor.translate(0, nudge));
      expect(moved.card.bottom, lessThanOrEqualTo(anchor.dy + nudge - 44 - 8));
      expect(moved.connectorStart, isNotNull);
    });

    test('a card that stands clear asks for nothing', () {
      final layout = resolveMapMarkerOverlayAnchorLayout(
        preference: MapMarkerOverlayAnchorPreference.above,
        viewportSize: const Size(900, 700),
        cardSize: const Size(348, 200),
        markerAnchor: const Offset(450, 500),
        safeInsets: EdgeInsets.zero,
        horizontalPadding: 16,
        topPadding: 12,
        bottomPadding: 12,
        markerOffset: 32,
      );
      expect(
          mapMarkerCardClearanceNudge(
              layout: layout,
              markerAnchor: const Offset(450, 500),
              bottomLimit: 688),
          0);
    });

    test('the phone plan clears a covered marker', () {
      const viewport = Size(390, 844);
      const card = Size(348, 420);
      const anchor = Offset(195, 300);
      final plan = planSelectedMarkerOverlayViewport(
        viewportSize: viewport,
        markerAnchor: anchor,
        cardSize: card,
        safeInsets: EdgeInsets.zero,
        markerOffset: 24,
        maxNudgePx: viewport.height * 0.75,
        anchorPreference: MapMarkerOverlayAnchorPreference.above,
        verticalComposition: MapMarkerOverlayVerticalComposition.lowerThird,
      );
      expect(plan.canApplyCorrection, isTrue);
      final moved = resolveMapMarkerOverlayAnchorLayout(
        preference: MapMarkerOverlayAnchorPreference.above,
        viewportSize: viewport,
        cardSize: card,
        markerAnchor: anchor.translate(0, plan.compositionYOffsetPx),
        safeInsets: EdgeInsets.zero,
        horizontalPadding: 21,
        topPadding: 12,
        bottomPadding: 12,
        markerOffset: 24,
      );
      expect(moved.card.bottom,
          lessThanOrEqualTo(anchor.dy + plan.compositionYOffsetPx - 44 - 8));
    });
  });

  group('planSelectedMarkerOverlayViewport', () {
    MapMarkerOverlayViewportPlan planLowerThird({
      required Size viewportSize,
      required Offset markerAnchor,
      required Size cardSize,
      required EdgeInsets safeInsets,
      required double markerOffset,
      double topChromePx = 0,
      double bottomChromePx = 0,
      double maxNudgePx = 120,
      double maxOverlayShiftPx = 160,
      double epsilonPx = 8,
      double markerTailPx = 18,
      int layoutRevision = 0,
      int? expectedLayoutRevision,
      int? lastCorrectedLayoutRevision,
    }) {
      return planSelectedMarkerOverlayViewport(
        viewportSize: viewportSize,
        markerAnchor: markerAnchor,
        cardSize: cardSize,
        safeInsets: safeInsets,
        markerOffset: markerOffset,
        topChromePx: topChromePx,
        bottomChromePx: bottomChromePx,
        maxNudgePx: maxNudgePx,
        maxOverlayShiftPx: maxOverlayShiftPx,
        epsilonPx: epsilonPx,
        markerTailPx: markerTailPx,
        verticalComposition: MapMarkerOverlayVerticalComposition.lowerThird,
        layoutRevision: layoutRevision,
        expectedLayoutRevision: expectedLayoutRevision,
        lastCorrectedLayoutRevision: lastCorrectedLayoutRevision,
      );
    }

    test('default strategy preserves existing ensure-visible composition', () {
      final plan = planSelectedMarkerOverlayViewport(
        viewportSize: const Size(1200, 800),
        markerAnchor: const Offset(600, 400),
        cardSize: const Size(320, 260),
        safeInsets: const EdgeInsets.all(24),
        markerOffset: 24,
      );

      expect(plan.targetAnchorY, 400);
      expect(plan.needsNudge, isFalse);
    });

    test('does not correct a marker already on the usable lower-third guide',
        () {
      final plan = planLowerThird(
        viewportSize: const Size(400, 700),
        markerAnchor: const Offset(200, 420),
        cardSize: const Size(320, 260),
        safeInsets: const EdgeInsets.only(top: 20, bottom: 80),
        markerOffset: 24,
      );

      expect(plan.targetAnchorY, 420);
      expect(plan.needsNudge, isFalse);
      expect(plan.compositionYOffsetPx, 0);
      expect(plan.needsOverlayShift, isFalse);
    });

    test('moves a marker above the guide down', () {
      final plan = planLowerThird(
        viewportSize: const Size(400, 700),
        markerAnchor: const Offset(200, 350),
        cardSize: const Size(320, 260),
        safeInsets: const EdgeInsets.only(top: 20, bottom: 80),
        markerOffset: 24,
      );

      expect(plan.rawNudgePx, 70);
      expect(plan.compositionYOffsetPx, 70);
      expect(plan.needsNudge, isTrue);
    });

    test('moves a marker below the guide up', () {
      final plan = planLowerThird(
        viewportSize: const Size(400, 700),
        markerAnchor: const Offset(200, 500),
        cardSize: const Size(320, 260),
        safeInsets: const EdgeInsets.only(top: 20, bottom: 80),
        markerOffset: 24,
      );

      expect(plan.rawNudgePx, -80);
      expect(plan.compositionYOffsetPx, -80);
    });

    test('uses safe insets and persistent top and bottom reservations', () {
      final plan = planLowerThird(
        viewportSize: const Size(400, 800),
        markerAnchor: const Offset(200, 450),
        cardSize: const Size(300, 220),
        safeInsets: const EdgeInsets.only(top: 24, bottom: 34),
        markerOffset: 20,
        topChromePx: 80,
        bottomChromePx: 120,
      );

      expect(plan.safeTop, 104);
      expect(plan.safeBottom, 680);
      expect(plan.targetAnchorY, 488);
      expect(plan.compositionYOffsetPx, 38);
    });

    test('bottom navigation reservation raises the lower-third guide', () {
      final withoutNavigation = planLowerThird(
        viewportSize: const Size(390, 844),
        markerAnchor: const Offset(195, 550),
        cardSize: const Size(320, 260),
        safeInsets: const EdgeInsets.only(top: 44, bottom: 34),
        markerOffset: 24,
      );
      final withNavigation = planLowerThird(
        viewportSize: const Size(390, 844),
        markerAnchor: const Offset(195, 550),
        cardSize: const Size(320, 260),
        safeInsets: const EdgeInsets.only(top: 44, bottom: 34),
        markerOffset: 24,
        bottomChromePx: 100,
      );

      expect(
        withNavigation.targetAnchorY,
        lessThan(withoutNavigation.targetAnchorY),
      );
      expect(withNavigation.safeBottom, 744);
    });

    test('short viewport reports oversized fallback and stays bounded', () {
      final plan = planLowerThird(
        viewportSize: const Size(360, 320),
        markerAnchor: const Offset(180, 80),
        cardSize: const Size(320, 280),
        safeInsets: const EdgeInsets.only(top: 24, bottom: 32),
        markerOffset: 24,
        markerTailPx: 18,
        maxNudgePx: 72,
      );

      expect(plan.oversizedCard, isTrue);
      expect(plan.targetAnchorY, closeTo(200, 0.001));
      expect(plan.compositionYOffsetPx, 72);
      expect(plan.compositionYOffsetPx.abs(), lessThanOrEqualTo(72));
    });

    test('tall viewport constrains guide enough to keep card above marker', () {
      final plan = planLowerThird(
        viewportSize: const Size(412, 1000),
        markerAnchor: const Offset(206, 600),
        cardSize: const Size(336, 500),
        safeInsets: const EdgeInsets.only(top: 40, bottom: 40),
        markerOffset: 24,
      );

      expect(plan.oversizedCard, isFalse);
      expect(plan.targetAnchorY, closeTo(653.333, 0.001));
      expect(
        plan.targetAnchorY - 500 - 24,
        greaterThanOrEqualTo(plan.safeTop),
      );
    });

    test('landscape viewport uses its usable geometry', () {
      final plan = planLowerThird(
        viewportSize: const Size(844, 390),
        markerAnchor: const Offset(422, 250),
        cardSize: const Size(336, 260),
        safeInsets: const EdgeInsets.only(
          left: 44,
          right: 44,
          top: 16,
          bottom: 24,
        ),
        markerOffset: 20,
      );

      expect(plan.oversizedCard, isFalse);
      expect(plan.targetAnchorY, 296);
      expect(plan.compositionYOffsetPx, 46);
    });

    test('centers an oversized card in the usable horizontal region', () {
      final plan = planLowerThird(
        viewportSize: const Size(260, 500),
        markerAnchor: const Offset(210, 350),
        cardSize: const Size(320, 220),
        safeInsets: const EdgeInsets.symmetric(horizontal: 12),
        markerOffset: 20,
      );

      expect(plan.rawOverlayShiftXPx, -80);
      expect(plan.overlayShiftXPx, -80);
      expect(plan.needsOverlayShift, isTrue);
    });

    test('shifts left and right edge cards toward the safe region', () {
      final left = planLowerThird(
        viewportSize: const Size(400, 700),
        markerAnchor: const Offset(42, 460),
        cardSize: const Size(320, 260),
        safeInsets: const EdgeInsets.symmetric(horizontal: 16),
        markerOffset: 24,
      );
      final right = planLowerThird(
        viewportSize: const Size(400, 700),
        markerAnchor: const Offset(370, 460),
        cardSize: const Size(320, 260),
        safeInsets: const EdgeInsets.symmetric(horizontal: 16),
        markerOffset: 24,
      );

      expect(left.overlayShiftXPx, 134);
      expect(right.overlayShiftXPx, -146);
    });

    test('bounds extreme vertical and horizontal corrections', () {
      final plan = planLowerThird(
        viewportSize: const Size(400, 700),
        markerAnchor: const Offset(390, 40),
        cardSize: const Size(340, 260),
        safeInsets: const EdgeInsets.symmetric(horizontal: 16),
        markerOffset: 24,
        maxNudgePx: 64,
        maxOverlayShiftPx: 96,
      );

      expect(plan.rawNudgePx, greaterThan(64));
      expect(plan.compositionYOffsetPx, 64);
      expect(plan.overlayShiftXPx, -96);
    });

    test('ignores a correction below the geometry epsilon', () {
      final plan = planLowerThird(
        viewportSize: const Size(400, 700),
        markerAnchor: const Offset(200, 414),
        cardSize: const Size(320, 260),
        safeInsets: const EdgeInsets.only(top: 20, bottom: 80),
        markerOffset: 24,
        epsilonPx: 8,
      );

      expect(plan.rawNudgePx, 6);
      expect(plan.isMaterialCorrection, isFalse);
      expect(plan.needsNudge, isFalse);
    });

    test('rejects a stale layout revision', () {
      final plan = planLowerThird(
        viewportSize: const Size(400, 700),
        markerAnchor: const Offset(200, 300),
        cardSize: const Size(320, 260),
        safeInsets: const EdgeInsets.only(top: 20, bottom: 80),
        markerOffset: 24,
        layoutRevision: 4,
        expectedLayoutRevision: 5,
      );

      expect(plan.isStale, isTrue);
      expect(plan.isMaterialCorrection, isTrue);
      expect(plan.needsNudge, isFalse);
      expect(plan.canApplyCorrection, isFalse);
    });

    test('does not repeat correction for an already applied layout revision',
        () {
      final first = planLowerThird(
        viewportSize: const Size(400, 700),
        markerAnchor: const Offset(200, 300),
        cardSize: const Size(320, 260),
        safeInsets: const EdgeInsets.only(top: 20, bottom: 80),
        markerOffset: 24,
        layoutRevision: 9,
      );
      final repeated = planLowerThird(
        viewportSize: const Size(400, 700),
        markerAnchor: const Offset(200, 300),
        cardSize: const Size(320, 260),
        safeInsets: const EdgeInsets.only(top: 20, bottom: 80),
        markerOffset: 24,
        layoutRevision: 9,
        lastCorrectedLayoutRevision: 9,
      );

      expect(first.canApplyCorrection, isTrue);
      expect(repeated.correctionAlreadyApplied, isTrue);
      expect(repeated.needsNudge, isFalse);
    });

    test('new orientation or card-height revision may compose again', () {
      final orientationChanged = planLowerThird(
        viewportSize: const Size(700, 400),
        markerAnchor: const Offset(350, 180),
        cardSize: const Size(320, 220),
        safeInsets: const EdgeInsets.only(top: 20, bottom: 40),
        markerOffset: 20,
        layoutRevision: 11,
        expectedLayoutRevision: 11,
        lastCorrectedLayoutRevision: 10,
      );
      final cardHeightChanged = planLowerThird(
        viewportSize: const Size(700, 400),
        markerAnchor: const Offset(350, 180),
        cardSize: const Size(320, 260),
        safeInsets: const EdgeInsets.only(top: 20, bottom: 40),
        markerOffset: 20,
        layoutRevision: 12,
        expectedLayoutRevision: 12,
        lastCorrectedLayoutRevision: 11,
      );

      expect(orientationChanged.canApplyCorrection, isTrue);
      expect(cardHeightChanged.canApplyCorrection, isTrue);
      expect(cardHeightChanged.layoutRevision, 12);
    });
  });
}
