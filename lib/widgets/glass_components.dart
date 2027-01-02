import 'dart:async';

import 'package:flutter/material.dart';
import '../utils/design_tokens.dart';
import 'common/kubus_scroll_edges.dart';
import 'common/kubus_account_watch.dart';
import 'common/kubus_offset_block.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/kubus_color_roles.dart';
import 'common/keyboard_inset_padding.dart';
import 'glass/glass_surface.dart';
import 'common/kubus_whole_words.dart';

export 'general_background.dart';
export 'glass/glass_surface.dart';

enum KubusGlassSurfaceType {
  panelBackground,
  card,
  button,
}

@immutable
class KubusGlassStyle {
  final Color tintColor;

  const KubusGlassStyle({required this.tintColor});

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
      KubusGlassSurfaceType.panelBackground => KubusGlassSurfaceTokens.panel,
      KubusGlassSurfaceType.card => KubusGlassSurfaceTokens.card,
      KubusGlassSurfaceType.button => KubusGlassSurfaceTokens.button,
    };

    return KubusGlassStyle(
      tintColor: base.withValues(
        alpha: isDark ? profile.tintAlphaDark : profile.tintAlphaLight,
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

/// A glassmorphism panel widget with blur backdrop and semi-transparent surface.
/// Perfect for cards, sidebars, and content containers that need depth.
class LiquidGlassPanel extends StatelessWidget {
  final Widget child;

  /// Padding inside the glass panel
  final EdgeInsetsGeometry? padding;

  /// Border radius of the panel
  final BorderRadius? borderRadius;

  /// Whether to show the border
  final bool showBorder;

  /// Custom background color (overrides theme-based)
  final Color? backgroundColor;

  /// Callback when tapped
  final VoidCallback? onTap;

  /// Force the panel onto the opaque fallback path while preserving canonical
  /// kubus glass tint, border, and shadow handling.
  final bool enableBlur;

  const LiquidGlassPanel({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius,
    this.showBorder = true,
    this.backgroundColor,
    this.onTap,
    this.enableBlur = true,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveRadius =
        borderRadius ?? BorderRadius.circular(KubusRadius.lg);

    final panel = GlassSurface(
      borderRadius: effectiveRadius,
      showBorder: showBorder,
      tintColor: backgroundColor,
      enableBlur: enableBlur,
      child: Padding(
        padding: padding ?? const EdgeInsets.all(KubusSpacing.md),
        child: child,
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

/// A card-flavored alias of [LiquidGlassPanel], so a surface can be told from
/// a panel.
class LiquidGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const LiquidGlassCard({super.key, required this.child, this.padding});

  @override
  Widget build(BuildContext context) =>
      LiquidGlassPanel(padding: padding, child: child);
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
/// [borderRadius], [showBorder], [fallbackMinOpacity], [enableBlur] and
/// [backgroundColor] belonged to the glass panel. They are
/// accepted and no longer change anything.
class BackdropGlassSheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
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
  standard(532);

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
/// [backgroundColor], [shape] and [opaque] belonged to the glass panel. They are accepted and no longer change anything.
class KubusAlertDialog extends StatelessWidget {
  final Widget? icon;
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final Color? backgroundColor;
  final ShapeBorder? shape;
  final EdgeInsets? insetPadding;
  final EdgeInsetsGeometry? titlePadding;
  final bool scrollable;
  final String? semanticLabel;
  final bool opaque;

  /// False only for a dialog that belongs to sign-in or sign-out itself.
  final bool closesWithAccount;

  /// Maximum width class. On narrow viewports the dialog still uses the
  /// available width minus [insetPadding].
  final KubusDialogSize size;

  const KubusAlertDialog({
    super.key,
    this.icon,
    this.title,
    this.content,
    this.actions,
    this.backgroundColor,
    this.shape,
    this.insetPadding,
    this.titlePadding,
    this.scrollable = false,
    this.semanticLabel,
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
                  IconTheme(
                    data: IconThemeData(color: colors.ink, size: 24),
                    child: icon!,
                  ),
                  if (title != null) const SizedBox(width: KubusSpace.s13),
                ],
                if (title != null)
                  Expanded(
                    child: DefaultTextStyle.merge(
                      style: type.body.copyWith(fontWeight: FontWeight.w800),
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
                padding: EdgeInsets.fromLTRB(pad, titleWidget == null ? pad : 0,
                    pad, hasActions ? 0 : pad),
                child: DefaultTextStyle.merge(
                  style: type.body,
                  child: content!,
                ),
              ),
            ),
          );

    final actionsWidget = !hasActions
        ? null
        : Padding(
            padding: EdgeInsets.fromLTRB(pad,
                content == null ? KubusSpace.s21 : KubusSpace.s34, pad, pad),
            child: Theme(
              data: actionTheme(context),
              // OverflowBar keeps actions on one row while they fit and stacks
              // them when they do not, so a long localized label on a phone is
              // never clipped by the dialog edge.
              child: OverflowBar(
                alignment: MainAxisAlignment.end,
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
              clipBehavior: Clip.hardEdge,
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
