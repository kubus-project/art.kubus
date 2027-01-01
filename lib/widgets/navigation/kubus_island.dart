import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';
import '../map_overlay_blocker.dart';
import 'kubus_place.dart';
import 'kubus_rail_ground.dart';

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

  /// From the screen's bottom edge to the island's upper edge.
  static double top(BuildContext context) => bottomGap(context) + thickness;

  /// From the screen's bottom edge to 13 above the island: the room a sheet or
  /// a floating control leaves free.
  static double slot(BuildContext context) => top(context) + KubusSpace.s13;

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

  /// The same, 0 where the window is too narrow for the upright island.
  static double uprightInsetOrZero(double width) =>
      width >= uprightFrom ? uprightInset(width) : 0;

  /// How far the page's columns stand from the left edge of a slot [room] wide
  /// inside [window]. A slot beside the island ends at the window's edge; any
  /// other slot no wider than the page is that centred page, less what it lost
  /// on its left.
  static double pageShift({
    required double window,
    required double room,
    bool inShell = false,
  }) {
    final page = math.min(window, KubusGrid.widest);
    final lost = window - room;
    final besideIsland = (lost - uprightInsetOrZero(window)).abs() < 1;
    if (inShell && besideIsland) return KubusGrid.outside(window) - lost;
    // The centred page itself, also where the two sides together are as wide
    // as the island's room.
    if ((room - page).abs() < 1) return 0;
    return room < page && !besideIsland
        ? room - page
        : KubusGrid.outside(window) - lost;
  }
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
    this.railHasBack = false,
    this.setRailStep,
    this.railGround,
    required super.child,
  });

  /// Room the upright island takes on the left; 0 where the phone island is.
  final double uprightInset;

  /// Opens the island.
  final VoidCallback openPlaces;

  /// The rail carries the one Back of the page inside, so the page, its strip,
  /// its cover and its states draw none (R65).
  final bool railHasBack;

  /// For the page of a main place, which has no rail Back of its own: while it
  /// shows a step (a pane), the rail's Back takes that step back. A null step
  /// takes it away again; [owner] keeps one page from clearing another's.
  final void Function(Object owner, VoidCallback? step)? setRailStep;

  /// What a page tells the menu about the picture under its top square.
  final KubusRailGround? railGround;

  static bool railHasBackOf(BuildContext context) =>
      maybeOf(context)?.railHasBack ?? false;

  static KubusIslandScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KubusIslandScope>();

  @override
  bool updateShouldNotify(KubusIslandScope old) =>
      old.uprightInset != uprightInset ||
      old.railHasBack != railHasBack ||
      old.railGround != railGround;
}

/// The upright island highlights the current icon. Only the phone pairs it
/// with a written name. Every cell has a tooltip and one spoken label.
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
    this.uprightPitch = KubusIslandMetrics.cell,
  });

  final List<KubusIslandEntry> entries;
  final ValueChanged<KubusPlace> onPressed;
  final VoidCallback onOpen;

  /// Name of the whole island for a screen reader.
  final String semanticLabel;
  final Axis axis;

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

  Widget _label(BuildContext context, KubusIslandEntry entry) => Text(
        entry.label,
        maxLines: 1,
        softWrap: false,
        textScaler: _scaler(context),
        style: _nameStyle(context).copyWith(
          decoration: TextDecoration.none,
        ),
      );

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
            offsetColor: KubusColorRoles.of(context).chosenAccentSurface,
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
          sideTooltip: axis == Axis.vertical,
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
