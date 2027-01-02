import 'dart:async';

import 'package:flutter/material.dart';

import '../../utils/app_animations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_map_tokens.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_stock_icon.dart';

/// Geometry shared by the compact map control rail and its Nearby sheet.
/// [viewportHeight] is the actual Stack extent; [reservedBottom] is shared by
/// both the sheet and rail.
@immutable
class KubusMapMobileRailGeometry {
  const KubusMapMobileRailGeometry({
    required this.viewportHeight,
    required this.reservedBottom,
    required this.sheetExtent,
    required this.topChromeBottom,
    required this.railHeight,
    this.clearance = KubusMapMetrics.mobileControlSheetGap,
  });

  final double viewportHeight;
  final double reservedBottom;
  final double sheetExtent;
  final double topChromeBottom;
  final double railHeight;
  final double clearance;

  double get sheetTop {
    final safeViewportHeight = viewportHeight.clamp(0.0, double.infinity);
    final bottomReservation =
        reservedBottom.clamp(0.0, safeViewportHeight).toDouble();
    final usableHeight = safeViewportHeight - bottomReservation;
    return safeViewportHeight -
        bottomReservation -
        usableHeight * sheetExtent.clamp(0.0, 1.0).toDouble();
  }

  double get railBottomOffset => viewportHeight - sheetTop + clearance;

  double get availableBandHeight => sheetTop - clearance - topChromeBottom;

  bool get fits => availableBandHeight >= railHeight;

  /// A zero extent means the first layout has not measured the real control
  /// stack yet. Keep that rail hidden until its actual height is known.
  bool get canShowRail => railHeight > 0 && fits;
}

/// Credit line for the basemap, shown visibly on the map.
///
/// Mirrors the `attribution` string of the vendored Kubus styles
/// (`assets/map_styles/kubus_*.json`). The native MapLibre attribution control
/// is hidden on web (see `web/index.html`), so this line is the visible credit.
const String kubusMapAttributionCredit =
    'OpenFreeMap © OpenMapTiles Data from OpenStreetMap';

/// Flat map chrome: ONE surface level per cluster.
///
/// Every map chrome cluster (search, filter, control rail, attribution,
/// discovery card, prompt and chips) is a near-opaque theme-token surface with a
/// single hairline rule. There is no backdrop blur, no shadow and no sheen, so
/// nothing stacks blur-over-blur or outline-over-outline. Accent colour is
/// reserved for the selected/active state of a control.
///
/// Surfaces and rules come from [KubusColorRoles], so light and dark follow the
/// theme. Map markers are data and are never drawn through this surface.
Widget buildKubusMapChromeSurface({
  required BuildContext context,
  required Widget child,
  BorderRadius? borderRadius,
  EdgeInsetsGeometry padding = EdgeInsets.zero,
  EdgeInsetsGeometry margin = EdgeInsets.zero,
  Color? fill,
  bool showRule = true,
}) {
  final roles = KubusColorRoles.of(context);
  return Container(
    margin: margin,
    decoration: BoxDecoration(
      color: fill ?? roles.surfaceOverlay,
      borderRadius: borderRadius ?? BorderRadius.circular(KubusRadius.surface),
      border: showRule
          ? Border.all(color: roles.rule, width: KubusSizes.hairline)
          : null,
    ),
    child: Padding(padding: padding, child: child),
  );
}

/// Hairline that separates groups inside one chrome cluster.
class KubusMapChromeRule extends StatelessWidget {
  const KubusMapChromeRule({
    super.key,
    this.axis = Axis.vertical,
    required this.length,
  });

  /// [Axis.vertical] draws a divider between buttons in a row; [Axis.horizontal]
  /// draws one between buttons in a column.
  final Axis axis;

  /// Extent of the rule along the cluster direction. Explicit so the rule keeps
  /// its size inside an unbounded column.
  final double length;

  @override
  Widget build(BuildContext context) {
    final rule = KubusColorRoles.of(context).rule;
    final isVertical = axis == Axis.vertical;
    return SizedBox(
      width: isVertical ? KubusSizes.hairline : length,
      height: isVertical ? length : KubusSizes.hairline,
      child: ColoredBox(color: rule),
    );
  }
}

/// Square icon control used inside map chrome clusters.
///
/// Flat: no border, shadow or glass of its own. Hover is a neutral fill, focus
/// is a focus-role ring (2px, about 5:1 on the chrome surface in both themes),
/// and [active] (selected state) is the only place the accent appears. The hit
/// area is at least [size], which defaults to the 48px chrome target.
class KubusMapChromeIconButton extends StatefulWidget {
  const KubusMapChromeIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.active = false,
    this.size = KubusMapMetrics.chromeControlSize,
    this.accentColor,
    this.iconColor,
    this.activeIconColor,
    this.badgeCount,
    this.semanticsLabel,
    this.borderRadius = KubusRadius.surface,
    this.tooltipPreferBelow,
    this.tooltipVerticalOffset,
    this.tooltipMargin,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final bool active;
  final double size;

  /// Selected-state colour. Falls back to the family active role.
  final Color? accentColor;
  final Color? iconColor;
  final Color? activeIconColor;

  /// Optional count drawn in the top-right corner (values above 99 read `99+`).
  final int? badgeCount;

  /// Full accessible label; defaults to [tooltip].
  final String? semanticsLabel;
  final double borderRadius;
  final bool? tooltipPreferBelow;
  final double? tooltipVerticalOffset;
  final EdgeInsetsGeometry? tooltipMargin;

  @override
  State<KubusMapChromeIconButton> createState() =>
      _KubusMapChromeIconButtonState();
}

class _KubusMapChromeIconButtonState extends State<KubusMapChromeIconButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final roles = KubusColorRoles.of(context);
    final animation = context.animationTheme;
    final enabled = widget.onPressed != null;
    final active = widget.active;
    final accent = widget.accentColor ?? roles.active;
    final radius = BorderRadius.circular(widget.borderRadius);

    final Color fill;
    if (active) {
      fill = accent.withValues(alpha: 0.14);
    } else if (enabled && _hovered) {
      fill = scheme.onSurface.withValues(alpha: 0.06);
    } else {
      fill = Colors.transparent;
    }

    final baseIcon = widget.iconColor ?? scheme.onSurface;
    final iconColor = !enabled
        ? baseIcon.withValues(alpha: 0.38)
        : active
            ? (widget.activeIconColor ?? accent)
            : baseIcon;

    final showRing = _focused && enabled;
    final badgeCount = widget.badgeCount;
    final showBadge = badgeCount != null && badgeCount > 0;

    final hit = SizedBox.square(
      dimension: widget.size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              mouseCursor:
                  enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
              borderRadius: radius,
              // Focus, hover and press are drawn by this control alone: the
              // focus ring below and the neutral hover fill. Material's own
              // focus highlight is a low-contrast teal wash, so it is off.
              focusColor: Colors.transparent,
              hoverColor: Colors.transparent,
              highlightColor: Colors.transparent,
              onTap: widget.onPressed,
              onHover: (value) {
                if (_hovered != value) setState(() => _hovered = value);
              },
              onFocusChange: (value) {
                if (_focused != value) setState(() => _focused = value);
              },
              child: AnimatedContainer(
                duration: animation.short,
                curve: animation.defaultCurve,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: radius,
                  border: Border.all(
                    color: showRing ? roles.focus : Colors.transparent,
                    width: showRing ? 2 : 0,
                  ),
                ),
                child: Center(
                  child: KubusStockIcon(
                    widget.icon,
                    size: KubusHeaderMetrics.actionIcon,
                    color: iconColor,
                  ),
                ),
              ),
            ),
          ),
          if (showBadge)
            Positioned(
              top: KubusSpacing.xxs,
              right: KubusSpacing.xxs,
              child: ExcludeSemantics(
                child: IgnorePointer(
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 16,
                      minHeight: 16,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: roles.focus,
                      borderRadius: BorderRadius.circular(KubusRadius.pill),
                    ),
                    child: Text(
                      badgeCount > 99 ? '99+' : '$badgeCount',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: roles.onActive,
                        fontSize: 10,
                        height: 1.0,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    Widget control = Semantics(
      button: true,
      enabled: enabled,
      selected: active,
      label: widget.semanticsLabel ??
          (widget.tooltip.isEmpty ? null : widget.tooltip),
      child: hit,
    );
    if (widget.tooltip.isNotEmpty) {
      control = Tooltip(
        message: widget.tooltip,
        // The control's Semantics node already carries this name (or its
        // explicit semanticsLabel). Keep the visual hover copy only.
        excludeFromSemantics: true,
        preferBelow: widget.tooltipPreferBelow,
        verticalOffset: widget.tooltipVerticalOffset,
        margin: widget.tooltipMargin,
        child: control,
      );
    }
    return control;
  }
}

/// Visible basemap credit with the full attribution dialog behind it.
///
/// The credit is drawn as text on the same near-opaque chrome surface as the
/// other clusters, so its contrast comes from theme tokens rather than from
/// whatever map pixels are underneath. The whole row is the tap target (at
/// least [minHeight] high, 48px on desktop and mobile) and opens the attribution
/// sheet.
class KubusMapAttributionControl extends StatelessWidget {
  const KubusMapAttributionControl({
    super.key,
    required this.onPressed,
    required this.semanticsLabel,
    this.credit = kubusMapAttributionCredit,
    this.minHeight = KubusMapMetrics.chromeControlSize,
    this.compact = false,
  });

  final VoidCallback onPressed;
  final String semanticsLabel;
  final String credit;

  /// Shows only the info button (a square at [minHeight]); the credit text is
  /// then reachable through the same tap, the tooltip and the semantics label.
  final bool compact;

  /// Minimum tap height. The mobile map passes its 48px touch target.
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    if (compact) return _square(context);
    final theme = Theme.of(context);
    final roles = KubusColorRoles.of(context);
    final radius = BorderRadius.circular(KubusRadius.surface);
    final creditStyle = KubusTypography.textTheme.labelSmall?.copyWith(
      color: roles.foreground,
      fontSize: 12,
      height: 1.2,
      fontWeight: FontWeight.w500,
    );

    return Tooltip(
      message: semanticsLabel,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: semanticsLabel,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: buildKubusMapChromeSurface(
            context: context,
            borderRadius: radius,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: radius,
                onTap: onPressed,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: minHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: KubusSpacing.sm + KubusSpacing.xs,
                      vertical: KubusSpacing.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          // Two lines at most, so a narrow map keeps the whole
                          // credit visible instead of truncating it.
                          child: Text(
                            credit,
                            maxLines: 2,
                            style: creditStyle ??
                                theme.textTheme.labelSmall?.copyWith(
                                  color: roles.foreground,
                                ),
                          ),
                        ),
                        const SizedBox(
                            width: KubusSpacing.xs + KubusSpacing.xxs),
                        KubusStockIcon(
                          Icons.info_outline,
                          size: 18,
                          color: roles.foreground,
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
    );
  }

  /// The small square on a map picture: flat paper with the family's drawing.
  Widget _square(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final label = '$semanticsLabel: $credit';
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: KubusPressable(
        label: label,
        onPressed: onPressed,
        child: ColoredBox(
          color: colors.ground,
          child: SizedBox.square(
            dimension: minHeight,
            child: Center(
              child: KubusIcon(KubusGlyph.info, color: colors.ink),
            ),
          ),
        ),
      ),
    );
  }
}

/// The basemap credit as the map shows it: spelled out on arrival, then
/// collapsed to the compact info button beside the map controls once the
/// visitor has had a moment with it (or starts using the map).
///
/// The full credit stays one tap away (the same attribution dialog), in the
/// tooltip and in the semantics label, so nothing the licences require is
/// hidden; it is simply no longer a wide pill competing with the controls.
class KubusMapCollapsingAttribution extends StatefulWidget {
  const KubusMapCollapsingAttribution({
    super.key,
    required this.onPressed,
    required this.semanticsLabel,
    this.minHeight = KubusMapMetrics.chromeControlSize,
    this.credit = kubusMapAttributionCredit,
    this.expandedFor = const Duration(seconds: 6),
  });

  final VoidCallback onPressed;
  final String semanticsLabel;
  final double minHeight;
  final String credit;

  /// How long the spelled-out credit stays before collapsing.
  final Duration expandedFor;

  @override
  State<KubusMapCollapsingAttribution> createState() =>
      _KubusMapCollapsingAttributionState();
}

class _KubusMapCollapsingAttributionState
    extends State<KubusMapCollapsingAttribution> {
  Timer? _timer;
  bool _expanded = true;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.expandedFor, () {
      if (mounted) setState(() => _expanded = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KubusMapAttributionControl(
      onPressed: widget.onPressed,
      semanticsLabel: widget.semanticsLabel,
      credit: widget.credit,
      minHeight: widget.minHeight,
      compact: !_expanded,
    );
  }
}

/// Foreground/background contrast ratio (WCAG 2.x) for two opaque colours.
double kubusMapChromeContrastRatio(Color foreground, Color background) {
  final a = foreground.computeLuminance();
  final b = background.computeLuminance();
  final hi = a > b ? a : b;
  final lo = a > b ? b : a;
  return (hi + 0.05) / (lo + 0.05);
}
