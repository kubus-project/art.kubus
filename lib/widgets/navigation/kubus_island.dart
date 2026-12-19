import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';
import '../map_overlay_blocker.dart';
import 'kubus_place.dart';

/// Where the island stands and how much room it needs.
abstract final class KubusIslandMetrics {
  static const double cell = 48;
  static const double compactCell = 44;
  static const double edge = 4;

  /// Thickness of the island: one cell and its edge on both sides.
  static const double thickness = cell + 2 * edge;

  /// The current place on a phone, icon and name together.
  static const double currentWidth = 128;

  /// Keeps a narrow secondary label clear of the panel's text edge.
  static const double detailTrailingInset = 1;

  /// Air between content and the island.
  static const double air = KubusSpace.s34;

  /// From the screen's bottom edge to the island: 21, or 8 over the phone's
  /// own gesture bar.
  static double bottomGap(BuildContext context) => math.max(
        KubusSpace.s21,
        MediaQuery.viewPaddingOf(context).bottom + KubusSpace.s8,
      );

  /// From the screen's bottom edge to 13 above the island: the room a sheet or
  /// a floating control leaves free.
  static double slot(BuildContext context) =>
      bottomGap(context) + thickness + KubusSpace.s13;

  /// From the screen's bottom edge to where a page's last item may end.
  ///
  /// Inside the shell the scaffold has already turned the gesture bar and the
  /// island into bottom padding, so the larger of the two counts.
  static double contentClearance(BuildContext context) => math.max(
        bottomGap(context) + thickness + air,
        MediaQuery.paddingOf(context).bottom - KubusSpace.s13 + air,
      );

  /// Window width from which the island stands upright.
  static const double uprightFrom = 900;

  /// Clear space between the painted plate edges.
  static const double uprightGap = KubusSpace.s13;

  /// Layout spacing that leaves [uprightGap] clear after the offset block.
  static double uprightPlateSpacing({required double offsetDepth}) =>
      uprightGap + offsetDepth;

  static double uprightIcons(int count, {double pitch = cell}) =>
      2 * edge + count * pitch;

  /// Window-space left edge shared by the rail and its open panel.
  static double uprightRailLeft(double windowWidth) =>
      windowWidth >= KubusGrid.desktopFrom ? 40 : KubusSpace.s21;

  /// What a page that does not know the upright island keeps free on its left.
  static double uprightInset(double width) => width >= KubusGrid.desktopFrom
      ? uprightRailLeft(width) +
          thickness +
          KubusOffsetBlock.desktopDepth +
          KubusSpace.s21
      : KubusSpace.s21 +
          thickness +
          KubusOffsetBlock.phoneDepth +
          KubusSpace.s13;
}

/// A screen that composes itself around the upright island and reaches the left
/// edge of the window: the map, and every screen built on `KubusPage`. Any other
/// screen is moved clear of the island.
abstract interface class KubusIslandAware {}

/// Tells the pages inside a shell that the upright island floats over them.
class KubusIslandScope extends InheritedWidget {
  const KubusIslandScope({
    super.key,
    required this.uprightInset,
    required this.openPlaces,
    required super.child,
  });

  /// Room the upright island takes on the left; 0 where the phone island is.
  final double uprightInset;

  /// Opens the island.
  final VoidCallback openPlaces;

  static KubusIslandScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KubusIslandScope>();

  @override
  bool updateShouldNotify(KubusIslandScope old) =>
      old.uprightInset != uprightInset;
}

/// The island at rest: a solid ink plate on the offset block. The current place
/// shows its icon and name, the others their icon, with the name as tooltip and
/// spoken name.
///
/// Holding any place, or a right click, opens everything ([onOpen]). The shell
/// also opens it when the current place is pressed, so holding is never the
/// only way.
class KubusIsland extends StatelessWidget {
  const KubusIsland({
    super.key,
    required this.entries,
    required this.onPressed,
    required this.onOpen,
    required this.semanticLabel,
    this.axis = Axis.horizontal,
    this.uprightNameHeight = 0,
    this.uprightPitch = KubusIslandMetrics.cell,
  });

  final List<KubusIslandEntry> entries;
  final ValueChanged<KubusPlace> onPressed;
  final VoidCallback onOpen;

  /// Name of the whole island for a screen reader.
  final String semanticLabel;
  final Axis axis;

  /// A single caption shared by the five places. Zero on the second plate
  /// and when the window only has room for icons.
  final double uprightNameHeight;
  final double uprightPitch;

  static const double _icon = 24;

  /// The name on the island does not grow past this; the open island and the
  /// spoken name carry it at any text size.
  static const double _largestScale = 1.3;

  static TextStyle _nameStyle(BuildContext context) =>
      KubusFamilyType.of(context).smallStrong;

  static TextScaler _scaler(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: _largestScale);

  static double _nameWidth(BuildContext context, String name) {
    final painter = TextPainter(
      text: TextSpan(text: name, style: _nameStyle(context)),
      textDirection: TextDirection.ltr,
      textScaler: _scaler(context),
      maxLines: 1,
    )..layout();
    final width = painter.width.ceilToDouble();
    painter.dispose();
    return width;
  }

  /// Measure once for both placement and painting, irrespective of selection.
  static double measureUprightName(
    BuildContext context,
    List<KubusIslandEntry> entries,
  ) =>
      entries
          .map((entry) => _nameWidth(context, entry.label))
          .reduce(math.max) +
      2 * KubusSpace.s13;

  Widget _label(BuildContext context, KubusIslandEntry entry, {Color? color}) =>
      Text(
        entry.label,
        maxLines: 1,
        softWrap: false,
        textScaler: _scaler(context),
        style: _nameStyle(context).copyWith(
          color: color,
          decoration: TextDecoration.none,
        ),
      );

  Widget _uprightName(BuildContext context, Color color) {
    final selected = entries.where((entry) => entry.selected).firstOrNull;
    // The name remains tappable without a second spoken name or Tab stop.
    return SizedBox(
      width: KubusIslandMetrics.cell,
      height: uprightNameHeight,
      child: selected == null
          ? null
          : ExcludeSemantics(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onPressed(selected.place),
                  child: Center(
                    child: RotatedBox(
                      quarterTurns: 3,
                      child: _label(context, selected, color: color),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final upright = axis == Axis.vertical;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: semanticLabel,
      child: MapOverlayBlocker(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onLongPress: onOpen,
          onSecondaryTap: onOpen,
          child: KubusOffsetBlock(
            color: colors.ink,
            child: Padding(
              padding: const EdgeInsets.all(KubusIslandMetrics.edge),
              child: LayoutBuilder(
                builder: (context, constraints) => Flex(
                  direction: axis,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final entry in entries)
                      upright
                          ? _cell(context, entry, height: uprightPitch)
                          : _phoneCell(context, entry, constraints.maxWidth),
                    if (upright && uprightNameHeight > 0)
                      _uprightName(context, colors.ground),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _phoneCell(BuildContext context, KubusIslandEntry entry, double room) {
    final compact = MediaQuery.sizeOf(context).width < 360;
    final cell =
        compact ? KubusIslandMetrics.compactCell : KubusIslandMetrics.cell;
    if (!entry.selected) return _cell(context, entry, width: cell);
    final name = _nameWidth(context, entry.label);
    final free = math.max(
      KubusIslandMetrics.cell,
      room - (entries.length - 1) * cell,
    );
    final whole = _icon + KubusSpace.s8 + name;
    final width = compact
        ? free
        : math.min(
            free,
            math.max(
                KubusIslandMetrics.currentWidth, whole + 2 * KubusSpace.s13),
          );
    return _cell(
      context,
      entry,
      width: width,
      showGlyph: whole + 12 <= width,
      // Center the row on whole pixels at 1x. A fractional origin blurs
      // vertical strokes even with Sofia Sans at its true 800 weight.
      labelWidth: (name / 2).ceilToDouble() * 2,
      name: true,
    );
  }

  Widget _cell(
    BuildContext context,
    KubusIslandEntry entry, {
    double width = KubusIslandMetrics.cell,
    double height = KubusIslandMetrics.cell,
    bool name = false,
    bool showGlyph = true,
    double? labelWidth,
  }) {
    final colors = KubusFamilyColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final glyph = KubusIcon(
      entry.place.glyph,
      color: entry.selected ? colors.ink : colors.islandRest,
    );
    return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.contextMenu): onOpen,
          const SingleActivator(LogicalKeyboardKey.f10, shift: true): onOpen,
        },
        child: KubusPressable(
          key: entry.key,
          label: entry.semanticLabel,
          tooltip: entry.label,
          selected: entry.selected,
          onPressed: () => onPressed(entry.place),
          onHold: onOpen,
          holdHint: l10n.islandEverything,
          hint: '${l10n.islandEverything} (Shift+F10)',
          focusGap: -4,
          focusColor: entry.selected ? null : colors.ground,
          child: ColoredBox(
            color: entry.selected ? colors.ground : colors.ink,
            child: SizedBox(
              width: width,
              height: height,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (!name)
                    glyph
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: KubusIslandMetrics.edge,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (showGlyph) ...[
                              glyph,
                              const SizedBox(width: KubusSpace.s8),
                            ],
                            SizedBox(
                                width: labelWidth,
                                child: _label(context, entry)),
                          ],
                        ),
                      ),
                    ),
                  if (entry.unread > 0 && !entry.selected)
                    Positioned(
                      top: KubusSpace.s8 - 2,
                      right: 10 - 2,
                      child: KubusUnreadSquare(ring: colors.ink),
                    ),
                ],
              ),
            ),
          ),
        ));
  }
}

/// The 8 px square that says something is unread, with the 2 px ring that
/// parts it from the icon under it.
class KubusUnreadSquare extends StatelessWidget {
  const KubusUnreadSquare({super.key, required this.ring});

  final Color ring;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: KubusFamilyColors.light.active,
          border: Border.all(
            color: ring,
            width: 2,
            strokeAlign: BorderSide.strokeAlignInside,
          ),
        ),
        child: const SizedBox.square(dimension: 12),
      );
}
