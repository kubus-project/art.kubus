import 'package:flutter/material.dart';

import '../../providers/glass_capabilities_provider.dart';
import '../../utils/app_animations.dart';
import '../../utils/design_tokens.dart';
import '../glass_components.dart';
import '../../utils/kubus_color_roles.dart';
import '../map/kubus_map_chrome.dart';
import '../map/kubus_map_glass_surface.dart';
import 'kubus_stock_icon.dart';

/// Reusable glass chip used for filter/sort selections.
class KubusGlassChip extends StatelessWidget {
  const KubusGlassChip({
    super.key,
    required this.label,
    required this.icon,
    required this.active,
    required this.onPressed,
    this.accentColor,
    this.borderRadius = 20,
    this.enableBlur = true,
    this.fullWidth = false,
    this.minWidth,
    this.minHeight,
    this.useMapAwareGlass = false,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback? onPressed;
  final Color? accentColor;
  final double borderRadius;
  final bool enableBlur;

  /// When `true`, the chip stretches to fill its parent's width and centres its
  /// content so the border wraps the whole button/cell (grid-style) instead of
  /// shrink-wrapping the icon + label. The parent must provide bounded width
  /// (e.g. a grid cell or stretched column).
  final bool fullWidth;

  /// Minimum cell width; ignored when [fullWidth] is set.
  final double? minWidth;

  /// Consistent cell height so a row/grid of chips reads with equal weight.
  final double? minHeight;

  /// Routes map-overlay filter chips through the centralized map-aware glass
  /// policy so their tint, fallback sheen, and border read as one surface over
  /// MapLibre rather than a generic chip inside a separate outline.
  final bool useMapAwareGlass;

  @override
  Widget build(BuildContext context) {
    final animationTheme = context.animationTheme;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = accentColor ?? scheme.primary;
    final idleStyle = KubusGlassStyle.resolve(
      context,
      surfaceType: KubusGlassSurfaceType.button,
      tintBase: scheme.surface,
    );
    final activeStyle = KubusGlassStyle.resolve(
      context,
      surfaceType: KubusGlassSurfaceType.button,
      tintBase: accent,
    );
    final allowBlur = GlassCapabilitiesProvider.watchAllowBlurEnabled(context);

    final resolvedRadius = borderRadius.clamp(0.0, 999.0).toDouble();
    final radius = BorderRadius.circular(resolvedRadius);
    final constraints = BoxConstraints(
      minWidth: fullWidth ? double.infinity : (minWidth ?? 0.0),
      minHeight: minHeight ?? 0.0,
    );
    final idleTint = idleStyle.tintColor;
    final selectedTint = activeStyle.tintColor.withValues(
      alpha: allowBlur
          ? activeStyle.tintColor.a
          : KubusGlassEffects.fallbackOpaqueOpacity,
    );

    // Map chips are one flat surface (see useMapAwareGlass below): no fallback
    // sheen is painted inside them, in either blur mode. Other chips keep the
    // glass fallback when real blur is unavailable.
    final child = wrapWithKubusMapGlassSheen(
      show: !useMapAwareGlass && !(enableBlur && allowBlur),
      borderRadius: radius,
      isDark: isDark,
      child: Row(
        mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment:
            fullWidth ? MainAxisAlignment.center : MainAxisAlignment.start,
        children: [
          KubusStockIcon(
            icon,
            size: KubusHeaderMetrics.actionIcon - KubusSpacing.xxs,
            color: active ? accent : scheme.onSurface.withValues(alpha: 0.65),
          ),
          const SizedBox(width: KubusSpacing.sm),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: fullWidth ? TextAlign.center : TextAlign.start,
              style: (active
                      ? theme.textTheme.labelLarge
                      : theme.textTheme.labelMedium)
                  ?.copyWith(color: active ? accent : scheme.onSurface),
            ),
          ),
        ],
      ),
    );

    final surface = useMapAwareGlass
        // Map chrome: one flat surface per chip. The selected state is a light
        // accent wash over the same surface, never a glass tint.
        ? buildKubusMapChromeSurface(
            context: context,
            borderRadius: radius,
            fill: active
                ? Color.alphaBlend(
                    accent.withValues(alpha: 0.14),
                    KubusColorRoles.of(context).surfaceOverlay,
                  )
                : null,
            padding: const EdgeInsets.symmetric(
              horizontal: KubusSpacing.sm + KubusSpacing.xs,
              vertical: KubusSpacing.sm + KubusSpacing.xxs,
            ),
            child: child,
          )
        : LiquidGlassPanel(
            padding: const EdgeInsets.symmetric(
              horizontal: KubusSpacing.sm + KubusSpacing.xs,
              vertical: KubusSpacing.sm + KubusSpacing.xxs,
            ),
            margin: EdgeInsets.zero,
            borderRadius: radius,
            blurSigma: KubusGlassEffects.blurSigmaLight,
            showBorder: false,
            backgroundColor: active ? selectedTint : idleTint,
            enableBlur: enableBlur,
            child: child,
          );

    return Semantics(
      // Filter/layer chips are toggleable; expose the on/off state so screen
      // readers announce selection instead of a plain button. The inner Text
      // still provides the accessible label.
      button: true,
      toggled: active,
      enabled: onPressed != null,
      child: MouseRegion(
        cursor: onPressed == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: animationTheme.short,
          curve: animationTheme.defaultCurve,
          constraints: constraints,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: useMapAwareGlass
                ? null
                : Border.all(
                    color: active
                        ? accent.withValues(alpha: 0.85)
                        : scheme.outline.withValues(
                            alpha: KubusGlassEffects.glassBorderOpacitySubtle,
                          ),
                    width: active ? 1.25 : 1,
                  ),
            boxShadow: !useMapAwareGlass && active
                ? [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.12),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: radius,
              onTap: onPressed,
              child: surface,
            ),
          ),
        ),
      ),
    );
  }
}
