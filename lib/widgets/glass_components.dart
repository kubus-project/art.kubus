import 'package:flutter/material.dart';
import 'dart:ui';
import '../providers/glass_capabilities_provider.dart';
import '../utils/design_tokens.dart';
import 'common/keyboard_inset_padding.dart';
import 'general_background.dart';
import 'glass/glass_surface.dart';

export 'general_background.dart';
export 'glass/glass_surface.dart';

enum KubusGlassSurfaceType {
  header,
  sidebarBackground,
  panelBackground,
  card,
  button,
}

@immutable
class KubusGlassStyle {
  final Color tintColor;
  final double blurSigma;
  final double fallbackMinOpacity;

  const KubusGlassStyle({
    required this.tintColor,
    required this.blurSigma,
    required this.fallbackMinOpacity,
  });

  static KubusGlassStyle resolve(
    BuildContext context, {
    required KubusGlassSurfaceType surfaceType,
    Color? tintBase,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final base = tintBase ?? scheme.surface;

    final profile = switch (surfaceType) {
      KubusGlassSurfaceType.header => KubusGlassSurfaceTokens.header,
      KubusGlassSurfaceType.sidebarBackground =>
        KubusGlassSurfaceTokens.sidebar,
      KubusGlassSurfaceType.panelBackground => KubusGlassSurfaceTokens.panel,
      KubusGlassSurfaceType.card => KubusGlassSurfaceTokens.card,
      KubusGlassSurfaceType.button => KubusGlassSurfaceTokens.button,
    };

    return KubusGlassStyle(
      tintColor: base.withValues(
        alpha: isDark ? profile.tintAlphaDark : profile.tintAlphaLight,
      ),
      blurSigma: profile.blurSigma,
      fallbackMinOpacity: KubusGlassEffects.fallbackOpaqueOpacity,
    );
  }
}

class KubusGlassAppBarBackdrop extends StatelessWidget {
  final Color? tintBase;
  final bool showBottomDivider;

  const KubusGlassAppBarBackdrop({
    super.key,
    this.tintBase,
    this.showBottomDivider = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = KubusGlassStyle.resolve(
      context,
      surfaceType: KubusGlassSurfaceType.header,
      tintBase: tintBase,
    );
    final scheme = Theme.of(context).colorScheme;
    final divider = showBottomDivider
        ? Border(
            bottom: BorderSide(
              color: scheme.outline.withValues(alpha: 0.06),
              width: KubusSizes.hairline,
            ),
          )
        : null;
    return IgnorePointer(
      child: GlassSurface(
        borderRadius: BorderRadius.zero,
        blurSigma: style.blurSigma,
        tintColor: style.tintColor,
        fallbackMinOpacity: style.fallbackMinOpacity,
        showBorder: false,
        border: divider,
        child: const SizedBox.expand(),
      ),
    );
  }
}

Future<T?> showKubusDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Duration transitionDuration = const Duration(milliseconds: 220),
  bool useSafeArea = true,
  Offset? anchorPoint,
  bool useBackdropFilterOverride = true,
}) {
  final scheme = Theme.of(context).colorScheme;
  final resolvedBarrierColor = barrierColor ??
      scheme.scrim.withValues(alpha: KubusGlassEffects.backdropDimming);
  final resolvedBarrierLabel = barrierLabel ??
      MaterialLocalizations.of(context).modalBarrierDismissLabel;

  // Determine blur state from the canonical policy (falls back to true if unavailable).
  final useBackdropFilter = useBackdropFilterOverride &&
      GlassCapabilitiesProvider.allowBlurEnabled(context);

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: resolvedBarrierLabel,
    barrierColor: resolvedBarrierColor,
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    transitionDuration: transitionDuration,
    anchorPoint: anchorPoint,
    pageBuilder: (dialogContext, __, ___) {
      Widget content;
      if (useBackdropFilter) {
        content = BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: KubusGlassEffects.blurSigmaLight,
            sigmaY: KubusGlassEffects.blurSigmaLight,
          ),
          child: ColoredBox(
            color: Colors.transparent,
            child: Center(
              child: Builder(builder: (ctx) => builder(ctx)),
            ),
          ),
        );
      } else {
        content = ColoredBox(
          color: Colors.transparent,
          child: Center(
            child: Builder(builder: (ctx) => builder(ctx)),
          ),
        );
      }

      if (!useSafeArea) return content;
      return SafeArea(child: content);
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.98, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Legacy animated full-screen gradient background.
///
/// Prefer [KubusProductBackground] for ordinary PRODUCT pages. Retain this
/// only for explicit media, spatial, or transitional contexts during migration.
@Deprecated(
  'Use KubusProductBackground for ordinary PRODUCT pages; reserve gradients '
  'for deliberate media or spatial contexts.',
)
class AnimatedGradientBackground extends StatelessWidget {
  final Widget child;

  /// Duration of one full animation cycle
  final Duration duration;

  /// Whether to animate the gradient (set to false for static)
  final bool animate;

  /// Optional custom colors (defaults to theme-appropriate colors)
  final List<Color>? colors;

  /// Duration for smooth transitions when [colors] (or theme brightness)
  /// changes.
  final Duration paletteTransitionDuration;

  /// Optional hue shift in degrees applied subtly over time.
  ///
  /// This helps gradients feel more "alive" without requiring hardcoded
  /// multi-palette animations.
  final double hueShiftDegrees;

  /// Intensity of the animation (0.0 - 1.0)
  final double intensity;

  const AnimatedGradientBackground({
    super.key,
    required this.child,
    this.duration = const Duration(seconds: 8),
    this.animate = true,
    this.colors,
    this.intensity = 0.3,
    this.paletteTransitionDuration = const Duration(milliseconds: 900),
    this.hueShiftDegrees = 10.0,
  });

  @override
  Widget build(BuildContext context) {
    return GeneralBackground(
      duration: duration,
      animate: animate,
      colors: colors,
      intensity: intensity,
      paletteTransitionDuration: paletteTransitionDuration,
      hueShiftDegrees: hueShiftDegrees,
      child: child,
    );
  }
}

/// A glassmorphism panel widget with blur backdrop and semi-transparent surface.
/// Perfect for cards, sidebars, and content containers that need depth.
class LiquidGlassPanel extends StatelessWidget {
  final Widget child;

  /// Padding inside the glass panel
  final EdgeInsetsGeometry? padding;

  /// Margin around the glass panel
  final EdgeInsetsGeometry? margin;

  /// Border radius of the panel
  final BorderRadius? borderRadius;

  /// Blur intensity (defaults to standard)
  final double blurSigma;

  /// Whether to show the border
  final bool showBorder;

  /// Custom background color (overrides theme-based)
  final Color? backgroundColor;

  /// Callback when tapped
  final VoidCallback? onTap;

  /// Minimum tint opacity to keep in low-power fallback mode.
  final double fallbackMinOpacity;

  /// Force the panel onto the opaque fallback path while preserving canonical
  /// kubus glass tint, border, and shadow handling.
  final bool enableBlur;

  /// Lower bound for both gradient stops; forwarded to [GlassSurface].
  final double? minimumStopOpacity;

  const LiquidGlassPanel({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius,
    this.blurSigma = KubusGlassEffects.blurSigma,
    this.showBorder = true,
    this.backgroundColor,
    this.onTap,
    this.fallbackMinOpacity = KubusGlassEffects.fallbackOpaqueOpacity,
    this.enableBlur = true,
    this.minimumStopOpacity,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveRadius =
        borderRadius ?? BorderRadius.circular(KubusRadius.lg);

    Widget panel = Container(
      margin: margin,
      child: GlassSurface(
        borderRadius: effectiveRadius,
        blurSigma: blurSigma,
        showBorder: showBorder,
        tintColor: backgroundColor,
        fallbackMinOpacity: fallbackMinOpacity,
        enableBlur: enableBlur,
        minimumStopOpacity: minimumStopOpacity,
        child: Padding(
          padding: padding ?? const EdgeInsets.all(KubusSpacing.md),
          child: child,
        ),
      ),
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: effectiveRadius,
          child: panel,
        ),
      );
    }

    return panel;
  }
}

/// A card-flavored alias of [LiquidGlassPanel] that uses the app's card radius
/// and a slightly calmer blur by default.
///
/// This is intentionally a thin wrapper so the glass logic stays in one place.
class LiquidGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;
  final double blurSigma;
  final bool showBorder;
  final Color? backgroundColor;
  final VoidCallback? onTap;
  final double fallbackMinOpacity;
  final bool enableBlur;

  const LiquidGlassCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius,
    this.blurSigma = KubusGlassEffects.blurSigmaLight,
    this.showBorder = true,
    this.backgroundColor,
    this.onTap,
    this.fallbackMinOpacity = KubusGlassEffects.fallbackOpaqueOpacity,
    this.enableBlur = true,
  });

  @override
  Widget build(BuildContext context) {
    return LiquidGlassPanel(
      padding: padding,
      margin: margin,
      borderRadius: borderRadius ?? BorderRadius.circular(KubusRadius.md),
      blurSigma: blurSigma,
      showBorder: showBorder,
      backgroundColor: backgroundColor,
      onTap: onTap,
      fallbackMinOpacity: fallbackMinOpacity,
      enableBlur: enableBlur,
      child: child,
    );
  }
}

/// A lightweight frosted container used for small floating UI (badges, chips,
/// info panels). Defaults are tuned for compact content.
class FrostedContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;
  final double blurSigma;
  final bool showBorder;
  final Color? backgroundColor;
  final VoidCallback? onTap;
  final double fallbackMinOpacity;
  final bool enableBlur;

  const FrostedContainer({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius,
    this.blurSigma = KubusGlassEffects.blurSigmaLight,
    this.showBorder = true,
    this.backgroundColor,
    this.onTap,
    this.fallbackMinOpacity = KubusGlassEffects.fallbackOpaqueOpacity,
    this.enableBlur = true,
  });

  @override
  Widget build(BuildContext context) {
    return LiquidGlassPanel(
      padding: padding ?? const EdgeInsets.all(KubusSpacing.sm),
      margin: margin,
      borderRadius: borderRadius ?? BorderRadius.circular(KubusRadius.sm),
      blurSigma: blurSigma,
      showBorder: showBorder,
      backgroundColor: backgroundColor,
      onTap: onTap,
      fallbackMinOpacity: fallbackMinOpacity,
      enableBlur: enableBlur,
      child: child,
    );
  }
}

/// A glass wrapper suitable for bottom sheets and floating "sheet" surfaces.
///
/// Use inside `showModalBottomSheet` builders so the sheet inherits the app's
/// glass rules (blur, border, opacity) without re-implementing them.
class BackdropGlassSheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final double blurSigma;
  final Color? backgroundColor;
  final bool showBorder;
  final bool showHandle;
  final double fallbackMinOpacity;
  final bool enableBlur;

  const BackdropGlassSheet({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius,
    this.blurSigma = KubusGlassEffects.blurSigmaHeavy,
    this.backgroundColor,
    this.showBorder = true,
    this.showHandle = true,
    this.fallbackMinOpacity = KubusGlassEffects.fallbackOpaqueOpacity,
    this.enableBlur = true,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = borderRadius ??
        const BorderRadius.vertical(
          top: Radius.circular(KubusRadius.xl),
        );

    return SafeArea(
      top: false,
      child: KeyboardInsetPadding(
        child: LiquidGlassPanel(
          padding: padding ?? const EdgeInsets.all(KubusSpacing.lg),
          margin: EdgeInsets.zero,
          borderRadius: effectiveRadius,
          blurSigma: blurSigma,
          showBorder: showBorder,
          backgroundColor: backgroundColor,
          fallbackMinOpacity: fallbackMinOpacity,
          enableBlur: enableBlur,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showHandle) ...[
                Container(
                  height: KubusSpacing.xs,
                  width: KubusSpacing.xl,
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(KubusRadius.xl),
                  ),
                ),
                const SizedBox(height: KubusSpacing.md),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// A frosted glass modal wrapper for dialogs and overlays
class FrostedModal extends StatelessWidget {
  final Widget child;

  /// Maximum width of the modal content
  final double? maxWidth;

  /// Padding inside the modal
  final EdgeInsetsGeometry? padding;

  /// Whether to close on tap outside
  final bool barrierDismissible;

  /// Callback when barrier is tapped
  final VoidCallback? onBarrierTap;

  const FrostedModal({
    super.key,
    required this.child,
    this.maxWidth = 500,
    this.padding,
    this.barrierDismissible = true,
    this.onBarrierTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final useBackdropFilter =
        GlassCapabilitiesProvider.allowBlurEnabled(context);

    Widget content = Center(
      child: GestureDetector(
        onTap: () {}, // Absorb taps on content
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: maxWidth ?? double.infinity,
          ),
          child: LiquidGlassPanel(
            padding: padding ?? const EdgeInsets.all(KubusSpacing.lg),
            blurSigma: KubusGlassEffects.blurSigmaHeavy,
            child: child,
          ),
        ),
      ),
    );

    if (useBackdropFilter) {
      content = BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: KubusGlassEffects.blurSigmaLight,
          sigmaY: KubusGlassEffects.blurSigmaLight,
        ),
        child: content,
      );
    }

    return GestureDetector(
      onTap: barrierDismissible
          ? (onBarrierTap ?? () => Navigator.of(context).pop())
          : null,
      child: Container(
        color:
            scheme.scrim.withValues(alpha: KubusGlassEffects.backdropDimming),
        child: content,
      ),
    );
  }
}

/// A subtle glass shimmer effect widget for premium look
class GlassShimmer extends StatefulWidget {
  final Widget child;
  final Duration duration;
  final bool enabled;

  const GlassShimmer({
    super.key,
    required this.child,
    this.duration = const Duration(seconds: 3),
    this.enabled = true,
  });

  @override
  State<GlassShimmer> createState() => _GlassShimmerState();
}

class _GlassShimmerState extends State<GlassShimmer>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: widget.duration,
      vsync: this,
    );

    if (widget.enabled) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(GlassShimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled != oldWidget.enabled) {
      if (widget.enabled) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return ShaderMask(
          shaderCallback: (bounds) {
            final base = KubusGradients.glassShimmer;
            return LinearGradient(
              colors: base.colors,
              stops: base.stops,
              begin: Alignment(-2.0 + (_controller.value * 4), -1.0),
              end: Alignment(-1.0 + (_controller.value * 4), 1.0),
            ).createShader(bounds);
          },
          blendMode: BlendMode.srcATop,
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// Width class for [KubusAlertDialog]. Resolves to the shared
/// `KubusSizes.dialogWidth*` tokens so no dialog stretches with the viewport.
enum KubusDialogSize {
  /// Short confirmations and single-question prompts.
  compact(KubusSizes.dialogWidthMd),

  /// Typical forms, settings and report dialogs.
  standard(KubusSizes.dialogWidthLg),

  /// Two-column or tabular content that genuinely needs room.
  wide(KubusSizes.dialogWidthXl);

  const KubusDialogSize(this.maxWidth);

  final double maxWidth;
}

/// A glass-first dialog surface matching kubus liquid glass rules.
///
/// Prefer using this with [showKubusDialog] so dialogs also blur the background.
class KubusAlertDialog extends StatelessWidget {
  /// Lowest stop opacity for light-mode dialog panels.
  ///
  /// The panel tint is 0.98 alpha, but the gradient's second stop is dimmed to
  /// 85% (blur) or 94% (fallback). Over a black backdrop that drops the stop
  /// to about 0.83, where the deepened action primary (0,94,85) measures about
  /// 4.4:1 against the composite. A 0.92 floor keeps both stops at or above
  /// about 5.4:1 over black and well above 4.5:1 over white.
  static const double lightStopOpacityFloor = 0.92;

  final Widget? icon;
  final EdgeInsetsGeometry? iconPadding;
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final Color? backgroundColor;
  final ShapeBorder? shape;
  final EdgeInsets? insetPadding;
  final EdgeInsetsGeometry? titlePadding;
  final EdgeInsetsGeometry? contentPadding;
  final EdgeInsetsGeometry? actionsPadding;
  final MainAxisAlignment actionsAlignment;
  final bool scrollable;
  final double blurSigma;
  final bool showBorder;
  final Clip clipBehavior;
  final String? semanticLabel;
  final double? elevation;
  final TextStyle? titleTextStyle;
  final TextStyle? contentTextStyle;

  /// Renders a solid panel: the theme surface at full alpha, no backdrop blur
  /// and no translucent gradient stop, so page content never shows through.
  ///
  /// Use it for dialogs that hold dense, interactive content (a curation
  /// editor with reorder rows and action buttons) where text from the page
  /// behind the panel would collide with the controls. The default stays the
  /// frosted glass panel.
  final bool opaque;

  /// Maximum width class. On narrow viewports the dialog still uses the
  /// available width minus [insetPadding].
  final KubusDialogSize size;

  const KubusAlertDialog({
    super.key,
    this.icon,
    this.iconPadding,
    this.title,
    this.content,
    this.actions,
    this.backgroundColor,
    this.shape,
    this.insetPadding,
    this.titlePadding,
    this.contentPadding,
    this.actionsPadding,
    this.actionsAlignment = MainAxisAlignment.end,
    this.scrollable = false,
    this.blurSigma = KubusGlassEffects.blurSigmaHeavy,
    this.showBorder = true,
    this.clipBehavior = Clip.hardEdge,
    this.semanticLabel,
    this.elevation,
    this.titleTextStyle,
    this.contentTextStyle,
    this.size = KubusDialogSize.standard,
    this.opaque = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final surface = backgroundColor ?? scheme.surface;
    final tint =
        (Color.lerp(surface, scheme.primary, 0.06) ?? surface).withValues(
            alpha: opaque
                ? 1.0
                : isDark
                    ? 0.22
                    : KubusGlassEffects.dialogTintAlphaLight);

    final resolvedShape = shape ??
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KubusRadius.xl),
        );

    BorderRadius resolvedRadius = BorderRadius.circular(KubusRadius.xl);
    if (resolvedShape is RoundedRectangleBorder) {
      final borderRadius = resolvedShape.borderRadius;
      if (borderRadius is BorderRadius) {
        resolvedRadius = borderRadius;
      } else {
        resolvedRadius = BorderRadius.circular(KubusRadius.xl);
      }
    }

    final effectiveTitlePadding = titlePadding ??
        const EdgeInsets.fromLTRB(
          KubusSpacing.lg,
          KubusSpacing.lg,
          KubusSpacing.lg,
          KubusSpacing.sm,
        );

    final effectiveContentPadding = contentPadding ??
        const EdgeInsets.fromLTRB(
          KubusSpacing.lg,
          KubusSpacing.none,
          KubusSpacing.lg,
          KubusSpacing.lg,
        );

    final effectiveActionsPadding = actionsPadding ??
        const EdgeInsets.fromLTRB(
          KubusSpacing.lg,
          KubusSpacing.none,
          KubusSpacing.lg,
          KubusSpacing.lg,
        );

    final iconWidget = icon == null
        ? null
        : Padding(
            padding: iconPadding ??
                const EdgeInsets.fromLTRB(
                  KubusSpacing.lg,
                  KubusSpacing.lg,
                  KubusSpacing.lg,
                  KubusSpacing.none,
                ),
            child: IconTheme(
              data: IconThemeData(color: scheme.onSurface),
              child: icon!,
            ),
          );

    final titleWidget = title == null
        ? null
        : Padding(
            padding: effectiveTitlePadding,
            child: DefaultTextStyle.merge(
              style: (titleTextStyle ?? KubusTextStyles.screenTitle).copyWith(
                color: scheme.onSurface,
              ),
              child: title!,
            ),
          );

    final contentWidget = content == null
        ? null
        : Flexible(
            fit: FlexFit.loose,
            child: SingleChildScrollView(
              padding: effectiveContentPadding,
              child: DefaultTextStyle.merge(
                style: (contentTextStyle ??
                        (KubusTypography.textTheme.bodyMedium ??
                            const TextStyle()))
                    .copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.9),
                ),
                child: content!,
              ),
            ),
          );

    final actionsWidget = (actions == null || actions!.isEmpty)
        ? null
        : Padding(
            padding: effectiveActionsPadding,
            // OverflowBar keeps actions on one row while they fit and stacks
            // them (full width) when they do not, so a long localized label
            // on a phone is never clipped by the dialog edge.
            child: OverflowBar(
              alignment: actionsAlignment,
              overflowAlignment: OverflowBarAlignment.end,
              overflowSpacing: KubusSpacing.sm,
              children: actions!,
            ),
          );

    Widget body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (iconWidget != null) iconWidget,
        if (titleWidget != null) titleWidget,
        if (contentWidget != null) contentWidget,
        if (actionsWidget != null) actionsWidget,
      ],
    );

    if (scrollable) {
      body = SingleChildScrollView(child: body);
    }

    if (!isDark) {
      // Light dialogs deepen primary so action labels meet WCAG AA on the
      // frosted panel; see KubusGlassEffects.dialogActionDarkenLight.
      final actionPrimary = Color.lerp(
            scheme.primary,
            Colors.black,
            KubusGlassEffects.dialogActionDarkenLight,
          ) ??
          scheme.primary;
      body = Theme(
        data: theme.copyWith(
          colorScheme: scheme.copyWith(primary: actionPrimary),
        ),
        child: body,
      );
    }

    Widget dialog = Dialog(
      backgroundColor: Colors.transparent,
      elevation: elevation ?? 0,
      insetPadding: insetPadding ?? const EdgeInsets.all(KubusSpacing.lg),
      clipBehavior: clipBehavior,
      shape: resolvedShape,
      constraints: BoxConstraints(minWidth: 280, maxWidth: size.maxWidth),
      child: LiquidGlassPanel(
        padding: EdgeInsets.zero,
        margin: EdgeInsets.zero,
        borderRadius: resolvedRadius,
        blurSigma: blurSigma,
        showBorder: showBorder,
        backgroundColor: tint,
        // A solid panel skips the backdrop blur (nothing shows through to
        // blur) and holds both gradient stops at full alpha.
        enableBlur: !opaque,
        fallbackMinOpacity:
            opaque ? 1.0 : KubusGlassEffects.fallbackOpaqueOpacity,
        minimumStopOpacity:
            opaque ? 1.0 : (isDark ? null : lightStopOpacityFloor),
        child: body,
      ),
    );

    if (semanticLabel != null && semanticLabel!.trim().isNotEmpty) {
      dialog = Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: semanticLabel,
        child: dialog,
      );
    }

    return dialog;
  }
}
