import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import '../providers/glass_capabilities_provider.dart';
import '../utils/design_tokens.dart';
import 'common/kubus_scroll_edges.dart';
import 'common/kubus_account_watch.dart';
import 'common/kubus_offset_block.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/kubus_color_roles.dart';
import 'common/keyboard_inset_padding.dart';
import 'general_background.dart';
import 'glass/glass_surface.dart';
import 'common/kubus_whole_words.dart';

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

/// The one shade behind a dialog, a sheet and a window drawn by a page itself.
Color kubusBarrierColor(BuildContext context) {
  final ink = KubusFamilyColors.light.ink;
  return Theme.of(context).brightness == Brightness.dark
      ? Color.lerp(Colors.black, ink, .5)!.withValues(alpha: .72)
      : ink.withValues(alpha: .45);
}

Future<T?> showKubusDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Duration transitionDuration = const Duration(milliseconds: 180),
  bool useSafeArea = true,
  Offset? anchorPoint,
  // The family dialog has no backdrop blur; kept so callers still compile.
  bool useBackdropFilterOverride = true,
  // For content that is not a [KubusAlertDialog] (which does this itself) and
  // shows private things or acts for an account.
  bool closesWithAccount = false,
  // For a window where nothing typed can be lost. Its own panel keeps the taps
  // on it ([KubusAlertDialog] and the sheet panel do).
  bool tapBesideCloses = false,
}) {
  final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel ??
        MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: barrierColor ?? kubusBarrierColor(context),
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    transitionDuration: still ? Duration.zero : transitionDuration,
    anchorPoint: anchorPoint,
    pageBuilder: (dialogContext, __, ___) {
      final inner = Builder(builder: (ctx) => builder(ctx));
      // Swallows a tap beside the panel: it must not reach the barrier and
      // throw away what was typed. Back and Escape still close.
      final centred = Center(
        child: closesWithAccount
            ? KubusAccountBound(enabled: true, child: inner)
            : inner,
      );
      final content = tapBesideCloses
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: () => unawaited(Navigator.of(dialogContext).maybePop()),
              child: centred,
            )
          : ColoredBox(color: Colors.transparent, child: centred);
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
        child: AnimatedBuilder(
          animation: curved,
          builder: (_, child) => Transform.translate(
              offset: Offset(0, 8 * (1 - curved.value)), child: child),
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

/// The content of a sheet on a window wider than a phone: the family panel, as
/// [KubusAlertDialog] draws it, around content that brings its own words.
class KubusSheetPanel extends StatelessWidget {
  const KubusSheetPanel({super.key, required this.child});

  final Widget child;

  /// Whether [context] stands in such a panel: no grip, nothing to pull.
  static bool holds(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_InSheetPanel>() != null;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final depth = KubusOffsetBlock.depthOf(context);
    final width = KubusDialogSize.standard.maxWidth;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(KubusSpace.s21),
      clipBehavior: Clip.none,
      shape: const RoundedRectangleBorder(),
      constraints: BoxConstraints(minWidth: 0, maxWidth: width),
      child: SizedBox(
        width: width,
        child: DecoratedBox(
          key: const ValueKey('kubus_dialog_panel'),
          decoration: BoxDecoration(boxShadow: [
            BoxShadow(offset: Offset(depth, depth), color: colors.offset),
          ]),
          child: GestureDetector(
            // A tap on the panel's own ground is not a tap beside it.
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () {},
            child: Material(
              color: colors.ground,
              clipBehavior: Clip.hardEdge,
              child: _InSheetPanel(child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _InSheetPanel extends InheritedWidget {
  const _InSheetPanel({required super.child});

  @override
  bool updateShouldNotify(_InSheetPanel oldWidget) => false;
}

/// A glass wrapper suitable for bottom sheets and floating "sheet" surfaces.
///
/// Use inside `showModalBottomSheet` builders so the sheet inherits the app's
/// glass rules (blur, border, opacity) without re-implementing them.
/// The family bottom sheet: flat ground, square top, a 42 x 5 handle and a
/// 21 px gutter, above the keyboard. Use inside `showModalBottomSheet` with a
/// transparent background, or through `showKubusSheet`.
///
/// [borderRadius], [blurSigma], [showBorder], [fallbackMinOpacity],
/// [enableBlur] and [backgroundColor] belonged to the glass panel. They are
/// accepted and no longer change anything.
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

  /// False only for a sheet that belongs to sign-in or sign-out itself.
  final bool closesWithAccount;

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
    this.closesWithAccount = true,
  });

  @override
  Widget build(BuildContext context) => KubusAccountBound(
        enabled: closesWithAccount,
        child: _sheet(context),
      );

  Widget _sheet(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final panel = KubusSheetPanel.holds(context);
    return KeyboardInsetPadding(
      child: Material(
        key: const ValueKey('kubus_sheet'),
        color: colors.ground,
        child: SafeArea(
          top: false,
          child: Container(
            width: double.infinity,
            padding: panel
                ? const EdgeInsets.all(KubusSpace.s34)
                : padding ??
                    const EdgeInsets.fromLTRB(KubusSpace.s21, KubusSpace.s13,
                        KubusSpace.s21, KubusSpace.s21),
            child: ListTileTheme.merge(
              minTileHeight: 56,
              iconColor: colors.ink,
              textColor: colors.ink,
              shape: const RoundedRectangleBorder(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showHandle && !panel) ...[
                    SizedBox(
                      key: const ValueKey('kubus_sheet_handle'),
                      width: 42,
                      height: 5,
                      child: ColoredBox(color: colors.ink),
                    ),
                    const SizedBox(height: KubusSpace.s13),
                  ],
                  child,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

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

/// Width class for [KubusAlertDialog], so no dialog stretches with the
/// viewport. A phone always uses the width between the 21 px gutters.
enum KubusDialogSize {
  /// Short confirmations and single-question prompts.
  compact(KubusSizes.dialogWidthMd),

  /// Typical forms, settings and report dialogs.
  standard(532),

  /// Two-column or tabular content that genuinely needs room.
  wide(KubusSizes.dialogWidthXl);

  const KubusDialogSize(this.maxWidth);

  final double maxWidth;
}

/// The family dialog (the look of `SettingsConfirmation`, ruling R55): flat
/// ground, square corners and an offset block; at the foot of a phone, centred
/// on a wider window. One ink action, "Cancel" as plain text.
///
/// It closes, with no result, when the account it was opened for leaves
/// (ruling R55.4). One opened by a guest stays through signing in.
///
/// [backgroundColor], [shape], [blurSigma], [showBorder] and [opaque] belonged
/// to the glass panel. They are accepted and no longer change anything.
class KubusAlertDialog extends StatelessWidget {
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
  final bool opaque;

  /// False only for a dialog that belongs to sign-in or sign-out itself.
  final bool closesWithAccount;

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
    this.closesWithAccount = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final media = MediaQuery.of(context);
    final phone = media.size.width < KubusGrid.tabletFrom;
    final pad = phone ? KubusSpace.s21 : KubusSpace.s34;
    final hasActions = actions != null && actions!.isNotEmpty;
    // With large text, or in a very low window, the title and the actions can
    // be taller than the screen on their own, so everything scrolls together.
    // Otherwise both stay in view and only the content between them scrolls.
    // The keyboard must not decide it: a field would lose its focus.
    final scrollAll = media.textScaler.scale(10) > 13 ||
        scrollable && media.size.height < 560;

    // The title names the dialog's route, so a screen reader says it when the
    // dialog opens, as Material's AlertDialog does. On iOS the focus lands on
    // the title anyway.
    final named = semanticLabel == null || semanticLabel!.trim().isEmpty;
    final titleWidget = title == null && icon == null
        ? null
        : Padding(
            padding: titlePadding ??
                EdgeInsets.fromLTRB(pad, pad, pad, KubusSpace.s13),
            child: Row(
              children: [
                if (icon != null) ...[
                  Padding(
                    padding: iconPadding ?? EdgeInsets.zero,
                    child: IconTheme(
                      data: IconThemeData(color: colors.ink, size: 24),
                      child: icon!,
                    ),
                  ),
                  if (title != null) const SizedBox(width: KubusSpace.s13),
                ],
                if (title != null)
                  Expanded(
                    child: DefaultTextStyle.merge(
                      style: titleTextStyle ??
                          type.body.copyWith(fontWeight: FontWeight.w800),
                      child: Semantics(
                        namesRoute:
                            named && theme.platform != TargetPlatform.iOS,
                        container: true,
                        child: KubusWholeWords(child: title!),
                      ),
                    ),
                  ),
              ],
            ),
          );

    final contentWidget = content == null
        ? null
        : Flexible(
            fit: FlexFit.loose,
            child: KubusScrollEdges(
              child: SingleChildScrollView(
                padding: contentPadding ??
                    EdgeInsets.fromLTRB(pad, titleWidget == null ? pad : 0, pad,
                        hasActions ? 0 : pad),
                child: DefaultTextStyle.merge(
                  style: contentTextStyle ?? type.body,
                  child: content!,
                ),
              ),
            ),
          );

    final actionsWidget = !hasActions
        ? null
        : Padding(
            padding: actionsPadding ??
                EdgeInsets.fromLTRB(
                    pad,
                    content == null ? KubusSpace.s21 : KubusSpace.s34,
                    pad,
                    pad),
            child: Theme(
              data: actionTheme(context),
              // OverflowBar keeps actions on one row while they fit and stacks
              // them when they do not, so a long localized label on a phone is
              // never clipped by the dialog edge.
              child: OverflowBar(
                alignment: actionsAlignment,
                overflowAlignment: OverflowBarAlignment.end,
                spacing: KubusSpace.s13,
                overflowSpacing: KubusSpace.s8,
                children: actions!,
              ),
            ),
          );

    Widget body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (titleWidget != null) titleWidget,
        if (contentWidget != null) contentWidget,
        if (actionsWidget != null) actionsWidget,
      ],
    );

    if (scrollAll) {
      body = SingleChildScrollView(child: body);
    }

    // Links and controls inside the dialog keep the family link colour; a
    // button drawn in the content is the same ink button as in the actions.
    final buttons = actionTheme(context);
    body = Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme
            .copyWith(primary: colors.active, onPrimary: colors.ground),
        elevatedButtonTheme: buttons.elevatedButtonTheme,
        filledButtonTheme: buttons.filledButtonTheme,
        outlinedButtonTheme: buttons.outlinedButtonTheme,
      ),
      child: body,
    );

    final keyboard = media.viewInsets.bottom > 0;
    final depth = KubusOffsetBlock.depthOf(context);
    Widget dialog = Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: insetPadding ??
          EdgeInsets.fromLTRB(KubusSpace.s21, KubusSpace.s21, KubusSpace.s21,
              phone && !keyboard ? KubusSpace.s55 : KubusSpace.s21),
      alignment: phone ? Alignment.bottomCenter : Alignment.center,
      clipBehavior: Clip.none,
      shape: const RoundedRectangleBorder(),
      constraints: BoxConstraints(minWidth: 0, maxWidth: size.maxWidth),
      child: SizedBox(
        width: size.maxWidth,
        child: DecoratedBox(
          key: const ValueKey('kubus_dialog_panel'),
          decoration: BoxDecoration(boxShadow: [
            BoxShadow(offset: Offset(depth, depth), color: colors.offset),
          ]),
          // A tap on the window's own words is not a tap beside it.
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () {},
            child: Material(
              color: colors.ground,
              clipBehavior: clipBehavior,
              child: body,
            ),
          ),
        ),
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

    return KubusAccountBound(enabled: closesWithAccount, child: dialog);
  }

  /// One ink action, plain text for the rest. A caller's own destructive
  /// colour stays, because a button style wins over the theme. Also for the
  /// action row a sheet draws itself.
  static ThemeData actionTheme(BuildContext context) {
    final theme = Theme.of(context);
    final colors = KubusFamilyColors.of(context);
    final roles = KubusColorRoles.of(context);
    final label = KubusTypography.content(
        fontSize: 17, height: 21 / 17, fontWeight: FontWeight.w800);
    WidgetStateProperty<BorderSide?> ring(Color color, [BorderSide? rest]) =>
        WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.focused)
                ? BorderSide(color: color, width: 2)
                : rest);
    // A disabled button (R63.1): filled on the offset block, outlined with a
    // secondary side and label.
    final offLabel = kubusDisabledOnFill(context);
    ButtonStyle style(Color foreground, Color? fill, BorderSide focused,
            {BorderSide? rest, bool link = false}) =>
        ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.disabled)
                  ? (fill == null ? colors.secondary : offLabel)
                  : foreground),
          backgroundColor:
              WidgetStateProperty.resolveWith((states) => fill == null
                  ? Colors.transparent
                  : states.contains(WidgetState.disabled)
                      ? colors.offset
                      : fill),
          // A text action is underlined while it can be used (R64).
          textStyle: WidgetStateProperty.resolveWith((states) => !link
              ? label
              : label.copyWith(
                  decoration: states.contains(WidgetState.disabled)
                      ? TextDecoration.none
                      : TextDecoration.underline)),
          minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
          // A label that wraps keeps off the edges.
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(
              horizontal: KubusSpace.s21, vertical: KubusSpace.s8)),
          shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
          elevation: const WidgetStatePropertyAll(0),
          side: WidgetStateProperty.resolveWith((states) =>
              rest != null && states.contains(WidgetState.disabled)
                  ? rest.copyWith(color: colors.secondary)
                  : ring(focused.color, rest).resolve(states)),
        );
    final ink =
        style(colors.ground, colors.ink, BorderSide(color: roles.focus));
    final ownAccent = roles.userAccent != roles.active;
    return theme.copyWith(
      colorScheme: theme.colorScheme
          .copyWith(primary: colors.ink, onPrimary: colors.ground),
      extensions: {
        ...theme.extensions,
        KubusColorRoles:
            // Without an accent of one's own the accent stays the action's
            // colour, or a form button would take the ink for a choice.
            roles.copyWith(
          active: colors.ink,
          onActive: colors.ground,
          userAccent: ownAccent ? null : colors.ink,
          onUserAccent: ownAccent ? null : colors.ground,
        ),
      }.values,
      textButtonTheme: TextButtonThemeData(
          style: style(colors.ink, null, BorderSide(color: roles.focus),
              link: true)),
      elevatedButtonTheme: ElevatedButtonThemeData(style: ink),
      filledButtonTheme: FilledButtonThemeData(style: ink),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: style(colors.ink, null, BorderSide(color: roles.focus),
            rest: BorderSide(color: colors.ink, width: 2)),
      ),
    );
  }
}

/// The label of a disabled filled button, on the offset block (R63.1). Ink in
/// the dark theme, where secondary on offset reads below 4.5:1.
Color kubusDisabledOnFill(BuildContext context) {
  final colors = KubusFamilyColors.of(context);
  return Theme.of(context).brightness == Brightness.dark
      ? colors.ink
      : colors.secondary;
}

/// The look of the button that deletes, removes or revokes (R55.4): filled for
/// an action drawn as a button, coloured text for a plain one.
ButtonStyle kubusDestructiveStyle(BuildContext context, {bool filled = true}) {
  final roles = KubusColorRoles.of(context);
  return filled
      ? FilledButton.styleFrom(
          backgroundColor: roles.destructive,
          foregroundColor: roles.onDestructive)
      : TextButton.styleFrom(foregroundColor: roles.destructive);
}

/// A progress dialog its caller closes. The returned function removes that
/// dialog only, and only while it is still there, so it never takes the page
/// with it after the dialog has left by itself (its account went).
VoidCallback showKubusProgressDialog(
    {required BuildContext context, required WidgetBuilder builder}) {
  Route<dynamic>? route;
  var closed = false;
  void remove() {
    final open = route;
    if (open != null && open.isActive) open.navigator?.removeRoute(open);
  }

  showKubusDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      route = ModalRoute.of(dialogContext);
      // Closed before it was ever built.
      if (closed) WidgetsBinding.instance.addPostFrameCallback((_) => remove());
      // Back does not close it while the work goes on.
      return PopScope(canPop: false, child: builder(dialogContext));
    },
  );
  return () {
    closed = true;
    remove();
  };
}
