import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../widgets/art_marker_cube.dart';
import 'marker_overlay_card_metrics.dart';

enum MapMarkerOverlayVerticalComposition {
  /// Retains the current anchor unless the marker/card pair crosses a safe edge.
  ensureVisible,

  /// Places the marker on the usable viewport's lower-third guide.
  lowerThird,
}

enum MapMarkerOverlayAnchorPreference { above, phone, desktop }

enum MapMarkerOverlayAnchorSide { above, below, left, right }

@immutable
class MapMarkerOverlayAnchorLayout {
  const MapMarkerOverlayAnchorLayout({
    required this.card,
    required this.side,
    this.connectorStart,
    this.connectorEnd,
    this.separatedFromMarker = true,
  });

  final Rect card;
  final MapMarkerOverlayAnchorSide side;
  final Offset? connectorStart;
  final Offset? connectorEnd;
  final bool separatedFromMarker;
}

// Measured from the approved phone and desktop map boards. The artwork cover
// starts above the panel, so only the held-open card design needs that inset.
const _phoneCardGap = 125.0;
const _phoneAnchorFraction = 320 / 844;
// The shortest line under a marker: the cover's rise over the panel, the
// marker's foot and a visible piece of line.
const _phoneMinCardGap =
    MarkerOverlayCardMetrics.coverLift + _markerFaceInset + _minLine;
// A selected cube under the search field: the field's foot below the safe
// area, a gap and the cube.
const _phoneMarkerRoom = 72.0 + 8.0 + 65.0;
const _desktopCardGap = 110.0;
const _desktopAnchorInset = 78.0;
const _markerFaceInset = 12.0;
const _lineAbove = 21.0;
const _minLine = 8.0;
const _selectedFaceCenterOffset = ArtMarkerCubeIconRenderer.badgePngHeight -
    ArtMarkerCubeIconRenderer.badgeBodyCenterY;

/// The part of the selected marker that shows above its map point, in logical
/// pixels: the badge, or its programme flags where it carries them.
@immutable
class MapMarkerExtent {
  const MapMarkerExtent({
    this.top = 2 * _selectedFaceCenterOffset,
    this.faceCenter = _selectedFaceCenterOffset,
    this.halfWidth = _selectedFaceCenterOffset,
  });

  factory MapMarkerExtent.forMarker({
    required double scale,
    required bool flagged,
  }) =>
      MapMarkerExtent(
        top: (flagged
                ? ArtMarkerCubeIconRenderer.flagReachAboveBase
                : 2 * _selectedFaceCenterOffset) *
            scale,
        faceCenter: _selectedFaceCenterOffset * scale,
        halfWidth: _selectedFaceCenterOffset * scale,
      );

  final double top;
  final double faceCenter;
  final double halfWidth;
}

/// How far down the screen the marker must go so that a card which could not
/// stand clear of it does, with its line. Zero when the card is already clear.
double mapMarkerCardClearanceNudge({
  required MapMarkerOverlayAnchorLayout layout,
  required Offset markerAnchor,
  required double bottomLimit,
  MapMarkerExtent extent = const MapMarkerExtent(),
}) {
  if (layout.side != MapMarkerOverlayAnchorSide.above ||
      layout.connectorStart != null) {
    return 0;
  }
  final needed = layout.card.bottom + _minLine + extent.top - markerAnchor.dy;
  if (needed <= 0) return 0;
  return math.max(0, math.min(needed, bottomLimit - markerAnchor.dy));
}

/// Positions a measured card from the selected marker's actual map projection.
MapMarkerOverlayAnchorLayout resolveMapMarkerOverlayAnchorLayout({
  required MapMarkerOverlayAnchorPreference preference,
  required Size viewportSize,
  required Size cardSize,
  required Offset markerAnchor,
  required EdgeInsets safeInsets,
  required double horizontalPadding,
  required double topPadding,
  required double bottomPadding,
  required double markerOffset,
  double coverLift = 0,
  // Whether the card is drawn with its picture standing over its top edge.
  bool hasCover = true,
  MapMarkerExtent markerExtent = const MapMarkerExtent(),
}) {
  final family = preference != MapMarkerOverlayAnchorPreference.above;
  final left = math.max(horizontalPadding, safeInsets.left);
  final right =
      viewportSize.width - math.max(horizontalPadding, safeInsets.right);
  final top = safeInsets.top + topPadding + (family ? coverLift : 0);
  final bottom =
      viewportSize.height - math.max(bottomPadding, safeInsets.bottom);
  final lastLeft = math.max(left, right - cardSize.width);
  final lastTop = math.max(top, bottom - cardSize.height);
  final centeredLeft =
      (markerAnchor.dx - cardSize.width / 2).clamp(left, lastLeft).toDouble();

  final fitsWidth = cardSize.width <= right - left;
  if (preference == MapMarkerOverlayAnchorPreference.phone && fitsWidth) {
    // Keep the board's connector length where it fits. On a pitched map
    // the camera can settle a little lower than its requested projection.
    // Shorten the line before falling back to a card above the point.
    final belowTop = math.min(markerAnchor.dy + _phoneCardGap, lastTop);
    final minimumGap = coverLift + _markerFaceInset + 8;
    if (belowTop >= top &&
        belowTop - markerAnchor.dy >= minimumGap &&
        belowTop + cardSize.height <= bottom &&
        markerAnchor.dx >= centeredLeft &&
        markerAnchor.dx <= centeredLeft + cardSize.width) {
      return MapMarkerOverlayAnchorLayout(
        card: Rect.fromLTWH(
            centeredLeft, belowTop, cardSize.width, cardSize.height),
        side: MapMarkerOverlayAnchorSide.below,
        // From the marker's foot to the picture where the line meets it,
        // else to the card's own edge (R59/4).
        connectorStart: markerAnchor,
        connectorEnd: Offset(
            markerAnchor.dx,
            hasCover &&
                    markerAnchor.dx >=
                        centeredLeft + MarkerOverlayCardMetrics.boardInset &&
                    markerAnchor.dx <=
                        centeredLeft +
                            MarkerOverlayCardMetrics.boardInset +
                            MarkerOverlayCardMetrics.coverWidth
                ? belowTop - coverLift
                : belowTop),
      );
    }
  }
  if (preference == MapMarkerOverlayAnchorPreference.desktop &&
      fitsWidth &&
      cardSize.height <= bottom - top) {
    final faceCenter = markerAnchor.translate(0, -markerExtent.faceCenter);
    final cardTop =
        (faceCenter.dy - (_desktopAnchorInset - _selectedFaceCenterOffset))
            .clamp(top, lastTop)
            .toDouble();
    final rightLeft = markerAnchor.dx + _desktopCardGap;
    final leftLeft = markerAnchor.dx - _desktopCardGap - cardSize.width;
    if (faceCenter.dy >= cardTop &&
        faceCenter.dy <= cardTop + cardSize.height) {
      if (rightLeft >= left && rightLeft <= lastLeft) {
        return MapMarkerOverlayAnchorLayout(
          card: Rect.fromLTWH(
              rightLeft, cardTop, cardSize.width, cardSize.height),
          side: MapMarkerOverlayAnchorSide.right,
          connectorStart: faceCenter.translate(markerExtent.halfWidth, 0),
          connectorEnd: Offset(rightLeft, faceCenter.dy),
        );
      }
      if (leftLeft >= left && leftLeft <= lastLeft) {
        return MapMarkerOverlayAnchorLayout(
          card:
              Rect.fromLTWH(leftLeft, cardTop, cardSize.width, cardSize.height),
          side: MapMarkerOverlayAnchorSide.left,
          connectorStart: faceCenter.translate(-markerExtent.halfWidth, 0),
          connectorEnd: Offset(leftLeft + cardSize.width, faceCenter.dy),
        );
      }
    }
  }

  final aboveTop = markerAnchor.dy - cardSize.height - markerOffset;
  // The badge stands on its coordinate; the card stays clear of it far enough
  // for the line to show, where the viewport has the room.
  final markerTop = markerAnchor.dy - markerExtent.top;
  // A marker drawn smaller than its badge keeps the badge's room.
  final clearTop =
      math.min(markerTop, markerAnchor.dy - 2 * _selectedFaceCenterOffset);
  final joinedTop = math.min(aboveTop, clearTop - cardSize.height - _lineAbove);
  final cardTop = joinedTop.clamp(top, lastTop).toDouble();
  final cardBottom = cardTop + cardSize.height;
  final joined = markerTop - cardBottom >= _minLine &&
      markerAnchor.dx >= centeredLeft &&
      markerAnchor.dx <= centeredLeft + cardSize.width;
  return MapMarkerOverlayAnchorLayout(
    card: Rect.fromLTWH(centeredLeft, cardTop, cardSize.width, cardSize.height),
    side: MapMarkerOverlayAnchorSide.above,
    connectorStart: joined ? Offset(markerAnchor.dx, markerTop) : null,
    connectorEnd: joined ? Offset(markerAnchor.dx, cardBottom) : null,
    separatedFromMarker: cardTop <= aboveTop + 1,
  );
}

@immutable
class MapMarkerOverlayViewportPlan {
  const MapMarkerOverlayViewportPlan({
    required this.needsNudge,
    required this.isMaterialCorrection,
    required this.compositionYOffsetPx,
    required this.rawNudgePx,
    required this.targetAnchorY,
    required this.overlayShiftXPx,
    required this.rawOverlayShiftXPx,
    required this.needsOverlayShift,
    required this.oversizedCard,
    required this.layoutRevision,
    required this.isStale,
    required this.correctionAlreadyApplied,
    required this.pairLeft,
    required this.pairRight,
    required this.pairTop,
    required this.pairBottom,
    required this.safeLeft,
    required this.safeRight,
    required this.safeTop,
    required this.safeBottom,
    required this.diagnostics,
  });

  final bool needsNudge;
  final bool isMaterialCorrection;
  final double compositionYOffsetPx;
  final double rawNudgePx;
  final double targetAnchorY;
  final double overlayShiftXPx;
  final double rawOverlayShiftXPx;
  final bool needsOverlayShift;
  final bool oversizedCard;
  final int layoutRevision;
  final bool isStale;
  final bool correctionAlreadyApplied;
  final double pairLeft;
  final double pairRight;
  final double pairTop;
  final double pairBottom;
  final double safeLeft;
  final double safeRight;
  final double safeTop;
  final double safeBottom;
  final String diagnostics;

  /// Whether this plan may perform its one automatic camera correction.
  bool get canApplyCorrection =>
      needsNudge && !isStale && !correctionAlreadyApplied;
}

/// Plans selected-marker composition within the usable map viewport.
///
/// Positive [compositionYOffsetPx] moves the selected marker/card pair lower in
/// the viewport through the existing MapLibre camera composition path.
///
/// With [MapMarkerOverlayVerticalComposition.lowerThird], the marker target is
/// the lower-third guide of the usable viewport. When the anchored card fits,
/// the guide is constrained so the card and marker tail remain inside the safe
/// region. Oversized cards retain the lower-third marker guide and rely on the
/// overlay's bounded, internally scrollable layout.
MapMarkerOverlayViewportPlan planSelectedMarkerOverlayViewport({
  required Size viewportSize,
  required Offset markerAnchor,
  required Size cardSize,
  required EdgeInsets safeInsets,
  required double markerOffset,
  double topChromePx = 0,
  double bottomChromePx = 0,
  double? markerRoomPx,
  double maxNudgePx = 120,
  double maxOverlayShiftPx = 160,
  double epsilonPx = 8,
  double markerTailPx = 18,
  MapMarkerOverlayVerticalComposition verticalComposition =
      MapMarkerOverlayVerticalComposition.ensureVisible,
  MapMarkerOverlayAnchorPreference anchorPreference =
      MapMarkerOverlayAnchorPreference.above,
  int layoutRevision = 0,
  int? expectedLayoutRevision,
  int? lastCorrectedLayoutRevision,
}) {
  final viewportWidth =
      viewportSize.width.isFinite ? math.max(0.0, viewportSize.width) : 0.0;
  final viewportHeight =
      viewportSize.height.isFinite ? math.max(0.0, viewportSize.height) : 0.0;
  final effectiveEpsilon = epsilonPx.isFinite ? math.max(0.0, epsilonPx) : 0.0;
  final effectiveMarkerOffset =
      markerOffset.isFinite ? math.max(0.0, markerOffset) : 0.0;
  final effectiveMarkerTail =
      markerTailPx.isFinite ? math.max(0.0, markerTailPx) : 0.0;
  final effectiveCardWidth =
      cardSize.width.isFinite ? math.max(0.0, cardSize.width) : 0.0;
  final effectiveCardHeight =
      cardSize.height.isFinite ? math.max(0.0, cardSize.height) : 0.0;
  final safeLeft = safeInsets.left.clamp(0.0, viewportWidth).toDouble();
  final safeRight = (viewportWidth - safeInsets.right)
      .clamp(safeLeft, viewportWidth)
      .toDouble();
  // The overlay wrapper reserves both the device safe area and its own chrome
  // padding. Keep the camera planner on that exact same coordinate system.
  final safeTop =
      (safeInsets.top + topChromePx).clamp(0.0, viewportHeight).toDouble();
  final safeBottom =
      (viewportHeight - math.max(safeInsets.bottom, bottomChromePx))
          .clamp(safeTop, viewportHeight)
          .toDouble();
  final usableWidth = math.max(0.0, safeRight - safeLeft);
  final usableHeight = math.max(0.0, safeBottom - safeTop);
  final lowerThirdTarget = safeTop + (usableHeight * 2 / 3);
  final minimumFittingAnchor =
      safeTop + effectiveCardHeight + effectiveMarkerOffset;
  final maximumFittingAnchor = safeBottom - effectiveMarkerTail;
  final oversizedCard = minimumFittingAnchor > maximumFittingAnchor;
  final markerX = markerAnchor.dx.isFinite ? markerAnchor.dx : safeLeft;
  final markerY = markerAnchor.dy.isFinite ? markerAnchor.dy : safeTop;
  final pairLeft = markerX - (effectiveCardWidth / 2);
  final pairRight = markerX + (effectiveCardWidth / 2);
  // On a short phone the line gives way first, then the room over the marker:
  // the card keeps its place under it and off the search field. Four pixels
  // stay free, so a camera that rests a hair lower still leaves it room.
  final phoneLowest = safeBottom - effectiveCardHeight - _phoneMinCardGap - 4;
  final phoneRoom = math.max(_phoneMarkerRoom, markerRoomPx ?? 0);
  final phoneAnchorMin = math.max(safeTop + effectiveMarkerTail,
      math.min(safeInsets.top + phoneRoom, phoneLowest));
  final phoneGap = (safeBottom - effectiveCardHeight - phoneAnchorMin)
      .clamp(_phoneMinCardGap, _phoneCardGap)
      .toDouble();
  final phoneAnchorMax = safeBottom - effectiveCardHeight - phoneGap;
  final canFitPhoneCard =
      anchorPreference == MapMarkerOverlayAnchorPreference.phone &&
          phoneAnchorMax >= phoneAnchorMin;
  final pairTop = canFitPhoneCard
      ? markerY - effectiveMarkerTail
      : markerY - effectiveCardHeight - effectiveMarkerOffset;
  final pairBottom = canFitPhoneCard
      ? markerY + phoneGap + effectiveCardHeight
      : markerY + effectiveMarkerTail;
  final targetAnchorY = switch (verticalComposition) {
    MapMarkerOverlayVerticalComposition.lowerThird when canFitPhoneCard =>
      (safeTop + usableHeight * _phoneAnchorFraction)
          .clamp(phoneAnchorMin, phoneAnchorMax)
          .toDouble(),
    MapMarkerOverlayVerticalComposition.lowerThird => oversizedCard
        ? lowerThirdTarget.clamp(safeTop, safeBottom).toDouble()
        : lowerThirdTarget
            .clamp(minimumFittingAnchor, maximumFittingAnchor)
            .toDouble(),
    MapMarkerOverlayVerticalComposition.ensureVisible => pairTop < safeTop
        ? markerY + (safeTop - pairTop)
        : pairBottom > safeBottom
            ? markerY + (safeBottom - pairBottom)
            : markerY,
  };

  double rawOverlayShift = 0;
  if (effectiveCardWidth > usableWidth) {
    rawOverlayShift = ((safeLeft + safeRight) / 2) - markerX;
  } else if (pairLeft < safeLeft) {
    rawOverlayShift = safeLeft - pairLeft;
  } else if (pairRight > safeRight) {
    rawOverlayShift = safeRight - pairRight;
  }

  final effectiveMaxOverlayShift =
      maxOverlayShiftPx.isFinite ? math.max(0.0, maxOverlayShiftPx) : 0.0;
  final clampedOverlayShift = rawOverlayShift
      .clamp(-effectiveMaxOverlayShift, effectiveMaxOverlayShift)
      .toDouble();
  final needsOverlayShift = clampedOverlayShift.abs() >= effectiveEpsilon;
  final overlayShiftXPx = needsOverlayShift ? clampedOverlayShift : 0.0;

  final rawNudge = targetAnchorY - markerY;
  final effectiveMaxNudge =
      maxNudgePx.isFinite ? math.max(0.0, maxNudgePx) : 0.0;
  final clampedNudge =
      rawNudge.clamp(-effectiveMaxNudge, effectiveMaxNudge).toDouble();
  final isMaterialCorrection = clampedNudge.abs() >= effectiveEpsilon;
  final isStale = expectedLayoutRevision != null &&
      layoutRevision != expectedLayoutRevision;
  final correctionAlreadyApplied =
      lastCorrectedLayoutRevision == layoutRevision;
  final needsNudge =
      isMaterialCorrection && !isStale && !correctionAlreadyApplied;
  final compositionYOffsetPx = needsNudge ? clampedNudge : 0.0;

  return MapMarkerOverlayViewportPlan(
    needsNudge: needsNudge,
    isMaterialCorrection: isMaterialCorrection,
    compositionYOffsetPx: compositionYOffsetPx,
    rawNudgePx: rawNudge,
    targetAnchorY: targetAnchorY,
    overlayShiftXPx: overlayShiftXPx,
    rawOverlayShiftXPx: rawOverlayShift,
    needsOverlayShift: needsOverlayShift,
    oversizedCard: oversizedCard,
    layoutRevision: layoutRevision,
    isStale: isStale,
    correctionAlreadyApplied: correctionAlreadyApplied,
    pairLeft: pairLeft,
    pairRight: pairRight,
    pairTop: pairTop,
    pairBottom: pairBottom,
    safeLeft: safeLeft,
    safeRight: safeRight,
    safeTop: safeTop,
    safeBottom: safeBottom,
    diagnostics: 'pairLeft=${pairLeft.toStringAsFixed(1)}, '
        'pairRight=${pairRight.toStringAsFixed(1)}, '
        'pairTop=${pairTop.toStringAsFixed(1)}, '
        'pairBottom=${pairBottom.toStringAsFixed(1)}, '
        'safeLeft=${safeLeft.toStringAsFixed(1)}, '
        'safeRight=${safeRight.toStringAsFixed(1)}, '
        'safeTop=${safeTop.toStringAsFixed(1)}, '
        'safeBottom=${safeBottom.toStringAsFixed(1)}, '
        'targetY=${targetAnchorY.toStringAsFixed(1)}, '
        'composition=${verticalComposition.name}, '
        'oversized=$oversizedCard, '
        'revision=$layoutRevision, '
        'stale=$isStale, '
        'applied=$correctionAlreadyApplied, '
        'raw=${rawNudge.toStringAsFixed(1)}, '
        'rawX=${rawOverlayShift.toStringAsFixed(1)}, '
        'shiftX=${overlayShiftXPx.toStringAsFixed(1)}, '
        'clamped=${compositionYOffsetPx.toStringAsFixed(1)}',
  );
}
