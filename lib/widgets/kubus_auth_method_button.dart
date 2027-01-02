import 'package:flutter/material.dart';

import '../utils/app_color_utils.dart';
import '../utils/design_tokens.dart';
import '../utils/kubus_family_tokens.dart';
import 'inline_loading.dart';
import 'common/kubus_focus_ring.dart';
import 'kubus_button.dart';
import '../utils/kubus_color_roles.dart';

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
    this.leading,
    this.isLoading = false,
    this.isFullWidth = true,
    this.foregroundColor,
    this.variant = KubusButtonVariant.secondary,
    this.height = KubusAuthMethodMetrics.height,
  });

  final VoidCallback? onPressed;
  final String label;
  final String? loadingLabel;
  final Widget? leading;
  final bool isLoading;
  final bool isFullWidth;
  final Color? foregroundColor;
  final KubusButtonVariant variant;
  final double height;

  @override
  Widget build(BuildContext context) {
    final style = KubusAuthMethodButtonStyle.resolve(
      context,
      variant: variant,
      foregroundColor: foregroundColor,
      enabled: isLoading || onPressed != null,
    );
    final labelText = isLoading ? (loadingLabel ?? label) : label;

    final labelStyle = KubusTypography.textTheme.labelLarge?.copyWith(
      fontSize: 17,
      color: style.foregroundColor,
      fontWeight: FontWeight.w800,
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
            : null;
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
        shape: const RoundedRectangleBorder(),
        elevation: 0,
      ),
      child: content,
    );

    final button = KubusFocusRing(
      borderRadius: BorderRadius.zero,
      enabled: !isLoading && onPressed != null,
      child: KubusAuthMethodButtonShell(
        variant: variant,
        foregroundColor: foregroundColor,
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
    this.variant = KubusButtonVariant.secondary,
    this.foregroundColor,
    this.enabled = true,
    this.height = KubusAuthMethodMetrics.height,
  });

  final Widget child;
  final KubusButtonVariant variant;
  final Color? foregroundColor;
  final bool enabled;
  final double height;

  @override
  Widget build(BuildContext context) {
    final style = KubusAuthMethodButtonStyle.resolve(
      context,
      variant: variant,
      foregroundColor: foregroundColor,
      enabled: enabled,
    );
    final surface = DecoratedBox(
      decoration: BoxDecoration(color: style.fallbackColor),
      child: ClipRRect(child: child),
    );

    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: double.infinity, minHeight: height),
      child: DecoratedBox(
        // Over the fill, which would otherwise cover the outline.
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(color: style.borderColor, width: 2),
        ),
        child: surface,
      ),
    );
  }
}

@immutable
class KubusAuthMethodButtonStyle {
  const KubusAuthMethodButtonStyle({
    required this.foregroundColor,
    required this.fallbackColor,
    required this.borderColor,
    required this.isDark,
  });

  final Color foregroundColor;
  final Color fallbackColor;
  final Color borderColor;
  final bool isDark;

  static KubusAuthMethodButtonStyle resolve(
    BuildContext context, {
    required KubusButtonVariant variant,
    Color? foregroundColor,
    required bool enabled,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    // Auth methods only present the monochrome hero and quiet variants, but
    // the shared enum now also carries accent/destructive; fills follow the
    // same rules as KubusButton with contrast-computed foregrounds.
    final effectiveBackground = switch (variant) {
      KubusButtonVariant.primary =>
        isDark ? Colors.white : KubusColors.surfaceDark,
      KubusButtonVariant.secondary =>
        scheme.surface.withValues(alpha: isDark ? 0.9 : 0.96),
      KubusButtonVariant.quiet => Colors.transparent,
      KubusButtonVariant.contextual => scheme.primary,
      KubusButtonVariant.accent => scheme.primary,
      KubusButtonVariant.destructive => KubusColorRoles.of(context).destructive,
    };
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
        fallbackColor: fill,
        borderColor: isFilled ? family.offset : family.secondary,
        isDark: isDark,
      );
    }

    return KubusAuthMethodButtonStyle(
      foregroundColor: effectiveForeground,
      fallbackColor: isFilled
          ? effectiveBackground.withValues(alpha: 1)
          : effectiveBackground.withValues(alpha: isDark ? 0.92 : 0.98),
      borderColor: isFilled ? effectiveBackground : scheme.onSurface,
      isDark: isDark,
    );
  }
}
