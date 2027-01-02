import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';

import '../../features/map/shared/gang_presence.dart';
import '../../features/map/shared/gang_tip_dismissal_store.dart';
import '../../utils/kubus_family_tokens.dart';
import '../map_overlay_blocker.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';

@immutable
class GangTipOverlayCardLayout {
  const GangTipOverlayCardLayout({
    required this.selectionToken,
    required this.rect,
    this.blockedRects = const <Rect>[],
  });

  final int selectionToken;
  final Rect rect;
  final List<Rect> blockedRects;
}

/// What a two-line tip and its gap to the roof take above a building.
const double gangTipRoomPx = 12 + 78;

/// A selected-venue fact, positioned above its map marker when the card and
/// map chrome leave a clear place for it.
class GangTipOverlay extends StatefulWidget {
  const GangTipOverlay({
    super.key,
    required this.venueId,
    required this.selectionToken,
    required this.text,
    required this.localDay,
    required this.buildingHeightPx,
    required this.anchor,
    required this.cardLayout,
    required this.showGang,
    this.liveBuildingHeight,
    this.dismissalStore,
    this.blockedRects = const <Rect>[],
    this.topClearance = 112,
    this.bottomClearance = 104,
    this.leftClearance = 16,
    this.rightClearance = 16,
  });

  final String venueId;
  final int selectionToken;
  final String text;
  final DateTime localDay;
  final double buildingHeightPx;

  /// Read at each camera move when given, so the tip stays above a building
  /// that grows with the zoom.
  final double Function()? liveBuildingHeight;

  final ValueListenable<Offset?> anchor;
  final ValueListenable<GangTipOverlayCardLayout?> cardLayout;
  final ValueListenable<bool> showGang;
  final GangTipDismissalStore? dismissalStore;
  final List<Rect> blockedRects;
  final double topClearance;
  final double bottomClearance;
  final double leftClearance;
  final double rightClearance;

  @override
  State<GangTipOverlay> createState() => _GangTipOverlayState();
}

class _GangTipOverlayState extends State<GangTipOverlay> {
  late final GangTipDismissalStore _store =
      widget.dismissalStore ?? GangTipDismissalStore();
  String? _loadedKey;
  String? _loadingKey;
  bool _dismissed = false;

  String get _currentKey => '${widget.venueId}|${_dayKey(widget.localDay)}';

  @override
  void initState() {
    super.initState();
    unawaited(_loadDismissal());
  }

  @override
  void didUpdateWidget(covariant GangTipOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.venueId != widget.venueId ||
        _dayKey(oldWidget.localDay) != _dayKey(widget.localDay)) {
      _loadedKey = null;
      _loadingKey = null;
      _dismissed = false;
      unawaited(_loadDismissal());
    }
  }

  Future<void> _loadDismissal() async {
    final key = _currentKey;
    if (_loadedKey == key || _loadingKey == key) return;
    _loadingKey = key;
    var dismissed = false;
    try {
      dismissed = await _store.isDismissed(widget.venueId, widget.localDay);
    } catch (_) {
      dismissed = false;
    }
    if (!mounted || _loadingKey != key) return;
    setState(() {
      _loadingKey = null;
      _loadedKey = key;
      _dismissed = dismissed;
    });
  }

  void _close() {
    setState(() => _dismissed = true);
    unawaited(_store.dismiss(widget.venueId, widget.localDay));
  }

  String _dayKey(DateTime day) => '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: widget.showGang,
      builder: (context, showGang, _) {
        if (!showGang ||
            widget.text.trim().isEmpty ||
            _loadedKey != _currentKey ||
            _dismissed) {
          return const SizedBox.shrink();
        }
        return ValueListenableBuilder<Offset?>(
          valueListenable: widget.anchor,
          builder: (context, anchor, _) {
            if (anchor == null || !anchor.isFinite) {
              return const SizedBox.shrink();
            }
            return ValueListenableBuilder<GangTipOverlayCardLayout?>(
              valueListenable: widget.cardLayout,
              builder: (context, cardLayout, _) {
                if (cardLayout == null ||
                    cardLayout.selectionToken != widget.selectionToken) {
                  return const SizedBox.shrink();
                }
                return _positionedTip(context, anchor, cardLayout);
              },
            );
          },
        );
      },
    );
  }

  Widget _positionedTip(
    BuildContext context,
    Offset anchor,
    GangTipOverlayCardLayout cardLayout,
  ) {
    final media = MediaQuery.of(context);
    final viewport = media.size;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final textStyle = theme.textTheme.bodyMedium;
    if (viewport.isEmpty || textStyle == null) return const SizedBox.shrink();

    final left = math.max(widget.leftClearance, media.padding.left).toDouble();
    final right =
        math.max(widget.rightClearance, media.padding.right).toDouble();
    final availableWidth = viewport.width - left - right;
    if (!availableWidth.isFinite || availableWidth < 180) {
      return const SizedBox.shrink();
    }
    final blockDepth = KubusOffsetBlock.depthOf(context);
    final width = math.min(280.0, availableWidth).toDouble();
    final plateWidth = width - blockDepth;
    const inset = KubusSpace.s13;
    const closeExtent = 44.0;
    final textWidth = plateWidth - inset * 2 - closeExtent;
    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: textStyle),
      textDirection: Directionality.of(context),
      textScaler: media.textScaler,
    )..layout(maxWidth: textWidth);
    final plateHeight =
        math.max(closeExtent, painter.height).toDouble() + inset * 2;
    final height = plateHeight + blockDepth;
    painter.dispose();

    final maxLeft = viewport.width - right - width;
    final buildingHeight =
        widget.liveBuildingHeight?.call() ?? widget.buildingHeightPx;
    if (buildingHeight <= gangFadeStartWidthPx * gangBuildingDrawnHeight) {
      return const SizedBox.shrink();
    }
    var tipLeft = (anchor.dx - width / 2).clamp(left, maxLeft).toDouble();
    final tipTop = anchor.dy - buildingHeight - height - 12;
    // A card standing to one side only pushes the tip the other way.
    final card = cardLayout.rect;
    if (Rect.fromLTWH(tipLeft, tipTop, width, height).overlaps(card)) {
      final beside =
          card.center.dx > anchor.dx ? card.left - width - 8 : card.right + 8;
      if (beside >= left && beside <= maxLeft) tipLeft = beside;
    }
    final tipRect = Rect.fromLTWH(tipLeft, tipTop, width, height);
    final safeTop = math.max(widget.topClearance, media.padding.top).toDouble();
    final safeBottom = viewport.height -
        math
            .max(
              widget.bottomClearance,
              media.padding.bottom,
            )
            .toDouble();
    if (!tipTop.isFinite ||
        tipRect.top < safeTop ||
        tipRect.bottom > safeBottom ||
        tipRect.overlaps(cardLayout.rect) ||
        cardLayout.blockedRects.any(tipRect.overlaps) ||
        widget.blockedRects.any(tipRect.overlaps)) {
      return const SizedBox.shrink();
    }

    return Positioned.fill(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: tipRect.left,
            top: tipRect.top,
            width: tipRect.width,
            height: tipRect.height,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: plateWidth,
                height: plateHeight,
                child: MapOverlayBlocker(
                  child: Semantics(
                    container: true,
                    child: KubusOffsetBlock(
                      depth: blockDepth,
                      child: ColoredBox(
                        color: KubusFamilyColors.of(context).ground,
                        child: Padding(
                          padding: const EdgeInsets.all(inset),
                          child: Row(
                            children: [
                              Expanded(
                                  child: Text(widget.text, style: textStyle)),
                              KubusPressable(
                                label: l10n.commonClose,
                                tooltip: l10n.commonClose,
                                onPressed: _close,
                                child: const SizedBox.square(
                                  dimension: closeExtent,
                                  child: Center(
                                    child:
                                        KubusIcon(KubusGlyph.close, size: 20),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
