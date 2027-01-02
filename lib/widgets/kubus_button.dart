import 'package:flutter/material.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/app_color_utils.dart';
import '../utils/design_tokens.dart';
import '../utils/kubus_color_roles.dart';
import 'common/kubus_family_brand.dart';
import 'common/kubus_icon.dart';
import 'common/kubus_focus_ring.dart';
import 'inline_loading.dart';
import 'common/kubus_stock_icon.dart';

enum KubusButtonVariant {
  /// One strong family-active action.
  primary,

  /// Surface-raised action with a structural rule.
  secondary,

  /// Low-chrome supporting action.
  quiet,

  /// Explicit semantic/data colour supplied by the caller.
  contextual,

  /// Compatibility variant for user-selected accents. Prefer `contextual`
  /// with a real semantic color when the action communicates context.
  @Deprecated('Use quiet or contextual for new PRODUCT buttons.')
  accent,

  /// Destructive action filled with the theme error color.
  destructive,
}

/// Shared hover/press micro-interaction shell for kubus buttons.
///
/// Hover and focus use Material's restrained state overlay; press scales down.
/// All motion collapses to zero duration when the platform requests reduced
/// motion (`MediaQuery.disableAnimations`).
class _KubusButtonInteraction extends StatefulWidget {
  const _KubusButtonInteraction({
    required this.enabled,
    required this.child,
  });

  final bool enabled;
  final Widget child;

  @override
  State<_KubusButtonInteraction> createState() =>
      _KubusButtonInteractionState();
}

class _KubusButtonInteractionState extends State<_KubusButtonInteraction> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 130);
    final active = widget.enabled;
    final pressed = active && _pressed;

    return MouseRegion(
      cursor: active ? SystemMouseCursors.click : MouseCursor.defer,
      child: Listener(
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: pressed ? 0.985 : 1.0,
          duration: duration,
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

class KubusButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String label;

  /// A drawing of the family set beside the label.
  final KubusGlyph? glyph;
  final bool isLoading;

  /// When true (and not loading), the button shows a restrained success
  /// check next to the label instead of [glyph].
  final bool isSuccess;
  final bool isFullWidth;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final KubusButtonVariant variant;

  /// The family's flat form control: square, 55 high, 17 px label, and a
  /// 2 px ink outline when it is not the filled action.
  final bool form;

  /// Room beside the label; less than the usual where two buttons share a row.
  final double? horizontalPadding;

  const KubusButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.glyph,
    this.isLoading = false,
    this.isSuccess = false,
    this.isFullWidth = false,
    this.backgroundColor,
    this.foregroundColor,
    this.variant = KubusButtonVariant.primary,
    this.form = false,
    this.horizontalPadding,
  });

  /// The label of a button that cannot be pressed (R63.1): secondary, and on
  /// a filled button's offset block in the dark theme ink, where secondary
  /// reads only 4.45:1.
  static Color disabledLabel(BuildContext context, {bool filled = false}) {
    final family = KubusFamilyColors.of(context);
    return filled && Theme.of(context).brightness == Brightness.dark
        ? family.ink
        : family.secondary;
  }

  @override
  Widget build(BuildContext context) {
    final isEnabled = !isLoading && onPressed != null;
    // A running button keeps its full strength; only this one looks off.
    final unavailable = !isLoading && onPressed == null;
    final roles = KubusColorRoles.of(context);

    // A form's main action is ink, as the family draws it; a person who chose
    // an accent gets that one.
    final family = KubusFamilyColors.of(context);
    final chosen = roles.userAccent != roles.active;
    final defaultBackground = switch (variant) {
      KubusButtonVariant.primary =>
        form ? (chosen ? roles.userAccent : family.ink) : roles.active,
      // A form's second action stands on the page ground.
      KubusButtonVariant.secondary =>
        form ? Colors.transparent : roles.surfaceRaised,
      KubusButtonVariant.quiet => Colors.transparent,
      KubusButtonVariant.contextual => roles.surfaceRaised,
      KubusButtonVariant.accent => roles.userAccent,
      KubusButtonVariant.destructive => roles.destructive,
    };
    // Not possible yet: a filled button becomes the offset block, an outlined
    // or quiet one keeps its ground. No alpha, no paled colour.
    final outlined = variant == KubusButtonVariant.secondary;
    final quiet = variant == KubusButtonVariant.quiet;
    final effectiveBackground = unavailable && !outlined && !quiet
        ? family.offset
        : backgroundColor ?? defaultBackground;
    final defaultForeground = switch (variant) {
      KubusButtonVariant.primary =>
        form ? (chosen ? roles.onUserAccent : family.ground) : roles.onActive,
      KubusButtonVariant.secondary ||
      KubusButtonVariant.quiet =>
        roles.foreground,
      // Contrast is computed from the resolved fill (which may be a caller
      // override), never assumed from the theme.
      KubusButtonVariant.contextual => backgroundColor == null
          ? roles.foreground
          : AppColorUtils.onColor(effectiveBackground),
      KubusButtonVariant.accent => backgroundColor == null
          ? roles.onUserAccent
          : AppColorUtils.onColor(effectiveBackground),
      KubusButtonVariant.destructive => roles.onDestructive,
    };
    final effectiveForeground = unavailable
        ? disabledLabel(context, filled: !outlined && !quiet)
        : foregroundColor ?? defaultForeground;
    final hasFill = !quiet && effectiveBackground != Colors.transparent;
    final radius =
        form ? BorderRadius.zero : BorderRadius.circular(KubusRadius.control);
    final borderColor = switch (variant) {
      KubusButtonVariant.secondary =>
        unavailable ? family.secondary : (form ? roles.foreground : roles.rule),
      KubusButtonVariant.quiet => Colors.transparent,
      KubusButtonVariant.primary ||
      KubusButtonVariant.contextual ||
      KubusButtonVariant.accent ||
      KubusButtonVariant.destructive =>
        // The border takes 2 px of the box; in the fill's own colour the
        // filled button is as wide as the outlined ones and the fields.
        form ? effectiveBackground : Colors.transparent,
    };

    final text = KubusFamilyBrandText(
      label,
      textAlign: TextAlign.center,
      style: KubusTypography.textTheme.labelLarge?.copyWith(
        fontSize: form ? 17 : null,
        color: effectiveForeground,
        fontWeight: FontWeight.w800,
      ),
    );

    Widget content = isLoading
        // The tiles are only a drawing; the button keeps its name.
        ? Semantics(
            label: label,
            child: SizedBox(
              height: 20,
              width: 20,
              child: InlineLoading(tileSize: 4, color: effectiveForeground),
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (glyph != null && !isSuccess) ...[
                KubusIcon(glyph!, size: 24, color: effectiveForeground),
                const SizedBox(width: KubusSpacing.sm),
              ] else if (isSuccess) ...[
                const KubusStockIcon(Icons.check_rounded, size: 20),
                const SizedBox(width: KubusSpacing.sm),
              ],
              // A form's button grows to a second line; the others shrink
              // their label to keep their height.
              if (form) Flexible(child: text) else text,
            ],
          );
    if (!form && !isLoading) {
      content = FittedBox(fit: BoxFit.scaleDown, child: content);
    }

    final buttonChild = ElevatedButton(
      onPressed: isLoading ? null : onPressed,
      style: ButtonStyle(
        backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
        foregroundColor: WidgetStatePropertyAll(effectiveForeground),
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return roles.focus.withValues(alpha: 0.22);
          }
          if (states.contains(WidgetState.pressed)) {
            return effectiveForeground.withValues(alpha: 0.14);
          }
          if (states.contains(WidgetState.hovered)) {
            return effectiveForeground.withValues(alpha: 0.07);
          }
          return Colors.transparent;
        }),
        shadowColor: const WidgetStatePropertyAll(Colors.transparent),
        // The shared KubusFocusRing draws the keyboard indicator.
        side: const WidgetStatePropertyAll(BorderSide.none),
        // Core actions keep a 44 px minimum target on every platform.
        minimumSize: WidgetStatePropertyAll(Size(44, form ? 55 : 44)),
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(
          horizontal: horizontalPadding ?? KubusSpacing.lg,
          vertical: KubusSpacing.md,
        )),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(
          borderRadius: radius,
        )),
        elevation: const WidgetStatePropertyAll(0),
      ),
      child: content,
    );

    final buttonSurface = DecoratedBox(
      decoration: BoxDecoration(
        // A caller's pale surface must not show what is behind.
        color: hasFill
            ? effectiveBackground.withValues(alpha: 1)
            : Colors.transparent,
        borderRadius: radius,
      ),
      child: buttonChild,
    );

    final button = KubusFocusRing(
      borderRadius: radius,
      enabled: isEnabled,
      child: _KubusButtonInteraction(
        enabled: isEnabled,
        child: Container(
          decoration: BoxDecoration(
            // Fill and edge of one colour are one surface: at a fractional
            // width the ground would show between them (N216).
            color: hasFill && borderColor == effectiveBackground
                ? borderColor.withValues(alpha: 1)
                : null,
            borderRadius: radius,
            border: Border.all(
              color: borderColor,
              width: form ? 2 : KubusSizes.hairline,
            ),
          ),
          child: buttonSurface,
        ),
      ),
    );

    if (isFullWidth) {
      return SizedBox(width: double.infinity, child: button);
    }
    return button;
  }
}
