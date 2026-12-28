import 'package:flutter/material.dart';

import '../utils/app_color_utils.dart';
import '../utils/design_tokens.dart';
import '../utils/kubus_family_tokens.dart';
import 'inline_loading.dart';
import 'common/kubus_focus_ring.dart';
import 'kubus_button.dart';
import '../utils/kubus_color_roles.dart';
import 'common/kubus_stock_icon.dart';

class KubusAuthMethodMetrics {
  const KubusAuthMethodMetrics._();

  static const double height = 55;
  static const double iconSlot = 24;
  static const double iconSize = 20;
}

class KubusAuthMethodButton extends StatelessWidget {
  const KubusAuthMethodButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.loadingLabel,
    this.icon,
    this.leading,
    this.isLoading = false,
    this.isFullWidth = true,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
    this.variant = KubusButtonVariant.secondary,
    this.height = KubusAuthMethodMetrics.height,
  }) : assert(icon == null || leading == null);

  final VoidCallback? onPressed;
  final String label;
  final String? loadingLabel;
  final IconData? icon;
  final Widget? leading;
  final bool isLoading;
  final bool isFullWidth;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;
  final KubusButtonVariant variant;
  final double height;

  @override
  Widget build(BuildContext context) {
    final style = KubusAuthMethodButtonStyle.resolve(
      context,
      variant: variant,
      backgroundColor: backgroundColor,
      foregroundColor: foregroundColor,
      borderColor: borderColor,
      enabled: isLoading || onPressed != null,
    );
    final labelText = isLoading ? (loadingLabel ?? label) : label;

    final labelStyle = KubusTypography.textTheme.labelLarge?.copyWith(
      fontSize: 17,
      color: style.foregroundColor,
      fontWeight: FontWeight.bold,
    );
    final Widget? mark = isLoading
        ? InlineLoading(tileSize: 4, color: style.foregroundColor)
        : leading != null
            ? IconTheme(
                data: IconThemeData(
                  color: style.foregroundColor,
                  size: KubusAuthMethodMetrics.iconSize,
                ),
                child: leading!,
              )
            : (icon == null
                ? null
                : KubusStockIcon(icon, size: KubusAuthMethodMetrics.iconSize));
    final hasLabel = !isLoading || loadingLabel != null;

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (mark != null) ...[
          Semantics(
            // Alone, the loading tiles would leave the button unnamed.
            label: hasLabel ? null : label,
            child: SizedBox.square(
              dimension: KubusAuthMethodMetrics.iconSlot,
              child: Center(
                child: isLoading
                    ? SizedBox.square(
                        dimension: KubusAuthMethodMetrics.iconSize,
                        child: mark,
                      )
                    : mark,
              ),
            ),
          ),
          if (hasLabel) const SizedBox(width: KubusSpacing.sm),
        ],
        if (hasLabel) Flexible(child: Text(labelText, style: labelStyle)),
      ],
    );

    final buttonChild = ElevatedButton(
      onPressed: isLoading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.transparent,
        foregroundColor: style.foregroundColor,
        overlayColor: style.foregroundColor.withValues(
          alpha: style.isDark ? 0.10 : 0.08,
        ),
        shadowColor: Colors.transparent,
        side: BorderSide.none,
        disabledBackgroundColor: Colors.transparent,
        disabledForegroundColor: style.foregroundColor,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        minimumSize: Size(64, height),
        alignment: AlignmentDirectional.centerStart,
        shape: RoundedRectangleBorder(borderRadius: style.radius),
        elevation: 0,
      ),
      child: content,
    );

    final button = KubusFocusRing(
      borderRadius: style.radius,
      enabled: !isLoading && onPressed != null,
      child: KubusAuthMethodButtonShell(
        isLoading: false,
        variant: variant,
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        borderColor: borderColor,
        enabled: isLoading || onPressed != null,
        height: height,
        child: buttonChild,
      ),
    );

    if (isFullWidth) {
      return SizedBox(width: double.infinity, child: button);
    }
    return button;
  }
}

class KubusAuthMethodButtonShell extends StatelessWidget {
  const KubusAuthMethodButtonShell({
    super.key,
    required this.child,
    this.isLoading = false,
    this.loadingLabel,
    this.variant = KubusButtonVariant.secondary,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
    this.enabled = true,
    this.height = KubusAuthMethodMetrics.height,
  });

  final Widget child;
  final bool isLoading;
  final String? loadingLabel;
  final KubusButtonVariant variant;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;
  final bool enabled;
  final double height;

  @override
  Widget build(BuildContext context) {
    final style = KubusAuthMethodButtonStyle.resolve(
      context,
      variant: variant,
      backgroundColor: backgroundColor,
      foregroundColor: foregroundColor,
      borderColor: borderColor,
      enabled: enabled,
    );
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: style.fallbackColor,
        borderRadius: style.radius,
      ),
      child: ClipRRect(
        borderRadius: style.radius,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            child,
            if (isLoading)
              Positioned.fill(
                child:
                    _KubusAuthLoadingOverlay(style: style, label: loadingLabel),
              ),
          ],
        ),
      ),
    );

    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: double.infinity, minHeight: height),
      child: DecoratedBox(
        // Over the fill, which would otherwise cover the outline.
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: style.radius,
          border: Border.all(color: style.borderColor, width: 2),
        ),
        child: surface,
      ),
    );
  }
}

class KubusAuthMethodButtonSkeleton extends StatelessWidget {
  const KubusAuthMethodButtonSkeleton({
    super.key,
    this.label,
    this.variant = KubusButtonVariant.secondary,
    this.height = KubusAuthMethodMetrics.height,
  });

  final String? label;
  final KubusButtonVariant variant;
  final double height;

  @override
  Widget build(BuildContext context) {
    return KubusAuthMethodButtonShell(
      variant: variant,
      enabled: false,
      height: height,
      child: Center(
        heightFactor: 1,
        child: label == null
            ? SizedBox(
                width: KubusAuthMethodMetrics.iconSlot,
                height: KubusAuthMethodMetrics.iconSlot,
                child: Center(
                  child: SizedBox.square(
                    dimension: KubusAuthMethodMetrics.iconSize,
                    child: InlineLoading(
                      tileSize: 4,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              )
            : Text(
                label!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KubusTypography.textTheme.labelLarge?.copyWith(
                  fontSize: 17,
                  color: KubusButton.disabledLabel(context),
                  fontWeight: FontWeight.bold,
                ),
              ),
      ),
    );
  }
}

@immutable
class KubusAuthMethodButtonStyle {
  const KubusAuthMethodButtonStyle({
    required this.foregroundColor,
    required this.glassTint,
    required this.fallbackColor,
    required this.borderColor,
    required this.radius,
    required this.isDark,
  });

  final Color foregroundColor;
  final Color glassTint;
  final Color fallbackColor;
  final Color borderColor;
  final BorderRadius radius;
  final bool isDark;

  static KubusAuthMethodButtonStyle resolve(
    BuildContext context, {
    required KubusButtonVariant variant,
    Color? backgroundColor,
    Color? foregroundColor,
    Color? borderColor,
    required bool enabled,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    // Auth methods only present the monochrome hero and quiet variants, but
    // the shared enum now also carries accent/destructive; fills follow the
    // same rules as KubusButton with contrast-computed foregrounds.
    final defaultBackground = switch (variant) {
      KubusButtonVariant.primary =>
        isDark ? Colors.white : KubusColors.surfaceDark,
      KubusButtonVariant.secondary =>
        scheme.surface.withValues(alpha: isDark ? 0.9 : 0.96),
      KubusButtonVariant.quiet => Colors.transparent,
      KubusButtonVariant.contextual => backgroundColor ?? scheme.primary,
      KubusButtonVariant.accent => scheme.primary,
      KubusButtonVariant.destructive => KubusColorRoles.of(context).destructive,
    };
    final effectiveBackground = backgroundColor ?? defaultBackground;
    final defaultForeground = switch (variant) {
      KubusButtonVariant.primary =>
        isDark ? KubusColors.surfaceDark : Colors.white,
      KubusButtonVariant.secondary ||
      KubusButtonVariant.quiet =>
        scheme.onSurface,
      KubusButtonVariant.contextual =>
        AppColorUtils.onColor(effectiveBackground),
      KubusButtonVariant.accent ||
      KubusButtonVariant.destructive =>
        AppColorUtils.onColor(effectiveBackground),
    };
    final effectiveForeground = foregroundColor ?? defaultForeground;
    final isFilled = variant != KubusButtonVariant.secondary &&
        variant != KubusButtonVariant.quiet;
    // The one disabled look of the family (R63.1), as KubusButton draws it.
    if (!enabled) {
      final family = KubusFamilyColors.of(context);
      final ground = isFilled ? family.offset : effectiveBackground;
      final fill = ground.a == 0 ? ground : ground.withValues(alpha: 1);
      return KubusAuthMethodButtonStyle(
        foregroundColor: KubusButton.disabledLabel(context, filled: isFilled),
        glassTint: fill,
        fallbackColor: fill,
        borderColor: isFilled ? family.offset : family.secondary,
        radius: BorderRadius.zero,
        isDark: isDark,
      );
    }
    final glassTint = effectiveBackground.withValues(
      alpha: isFilled ? (isDark ? 0.96 : 0.92) : (isDark ? 0.92 : 0.98),
    );
    final resolvedBorderColor =
        borderColor ?? (isFilled ? effectiveBackground : scheme.onSurface);

    return KubusAuthMethodButtonStyle(
      foregroundColor: effectiveForeground,
      glassTint: glassTint,
      fallbackColor:
          isFilled ? effectiveBackground.withValues(alpha: 1) : glassTint,
      borderColor: resolvedBorderColor,
      radius: BorderRadius.zero,
      isDark: isDark,
    );
  }
}

class _KubusAuthLoadingOverlay extends StatelessWidget {
  const _KubusAuthLoadingOverlay({
    required this.style,
    this.label,
  });

  final KubusAuthMethodButtonStyle style;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: style.glassTint.withValues(alpha: style.isDark ? 0.82 : 0.88),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: KubusAuthMethodMetrics.iconSlot,
              child: Center(
                child: SizedBox.square(
                  dimension: KubusAuthMethodMetrics.iconSize,
                  child: InlineLoading(
                    tileSize: 4,
                    color: style.foregroundColor,
                  ),
                ),
              ),
            ),
            if (label != null) ...[
              const SizedBox(width: KubusSpacing.sm),
              Flexible(
                child: Text(
                  label!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KubusTypography.textTheme.labelLarge?.copyWith(
                    fontSize: 17,
                    color: style.foregroundColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
