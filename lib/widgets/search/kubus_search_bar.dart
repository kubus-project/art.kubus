import 'dart:async';

import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../common/kubus_focus_ring.dart';
import '../forms/kubus_form.dart'
    show KubusFlatFieldNode, kubusFlatFieldEdgeWidth;
import '../glass_components.dart';
import '../map/kubus_map_glass_surface.dart';

@immutable
class KubusSearchBarStyle {
  const KubusSearchBarStyle({
    required this.borderRadius,
    required this.backgroundColor,
    required this.borderColor,
    required this.focusedBorderColor,
    required this.borderWidth,
    required this.focusedBorderWidth,
    required this.blurSigma,
    required this.contentPadding,
    required this.boxShadow,
    required this.focusedBoxShadow,
    required this.prefixIconConstraints,
    required this.suffixIconConstraints,
    this.textStyle,
    this.hintStyle,
    this.flat = false,
  });

  /// The family field of the draft boards: square, no fill but the ground,
  /// no blur, one 2 px ink edge that turns to the focus role while the field
  /// has focus ([kubusFlatFieldDecoration] draws the same field for a plain
  /// `TextField`).
  factory KubusSearchBarStyle.flat(KubusColorRoles roles) =>
      KubusSearchBarStyle(
        borderRadius: BorderRadius.zero,
        backgroundColor: roles.ground,
        borderColor: roles.foreground,
        focusedBorderColor: roles.focus,
        borderWidth: kubusFlatFieldEdgeWidth,
        focusedBorderWidth: kubusFlatFieldEdgeWidth,
        blurSigma: null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 13),
        boxShadow: null,
        focusedBoxShadow: null,
        prefixIconConstraints: const BoxConstraints(
          minWidth: KubusHeaderMetrics.actionHitArea,
          minHeight: KubusHeaderMetrics.actionHitArea,
        ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: KubusHeaderMetrics.actionHitArea,
          minHeight: KubusHeaderMetrics.actionHitArea,
        ),
        textStyle: KubusTypography.content(
          fontSize: 17,
          height: 1.35,
          color: roles.foreground,
        ),
        hintStyle: KubusTypography.content(
          fontSize: 17,
          height: 1.35,
          color: roles.foregroundMuted,
        ),
        flat: true,
      );

  /// Draws the field on the ground with no glass panel or blur under it.
  final bool flat;

  final BorderRadius borderRadius;
  final Color backgroundColor;
  final Color borderColor;
  final Color focusedBorderColor;
  final double borderWidth;
  final double focusedBorderWidth;

  /// If null, falls back to the default blur used by [LiquidGlassPanel].
  final double? blurSigma;
  final EdgeInsets contentPadding;
  final List<BoxShadow>? boxShadow;
  final List<BoxShadow>? focusedBoxShadow;
  final BoxConstraints? prefixIconConstraints;
  final BoxConstraints? suffixIconConstraints;
  final TextStyle? textStyle;
  final TextStyle? hintStyle;
}

class KubusSearchBar extends StatefulWidget {
  const KubusSearchBar({
    super.key,
    required this.hintText,
    this.controller,
    this.focusNode,
    this.readOnly = false,
    this.autofocus = false,
    this.enabled = true,
    this.semanticsLabel,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.debounceDuration,
    this.leading,
    this.trailing,
    this.trailingBuilder,
    this.showClearButton = true,
    this.onClear,
    this.style,
    this.mouseCursor,
    this.animationDuration = const Duration(milliseconds: 120),
    this.animationCurve = Curves.easeOut,
    this.enableBlur = true,
    this.useMapGlassSurface = false,
  });

  final String hintText;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool readOnly;
  final bool autofocus;
  final bool enabled;
  final String? semanticsLabel;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;

  /// If set, `onChanged` is invoked after the debounce delay.
  /// This is UI-only; screens/services still own fetching.
  final Duration? debounceDuration;

  /// Optional leading widget (defaults to search icon).
  final Widget? leading;

  /// Optional fixed trailing widget.
  final Widget? trailing;

  /// Optional trailing builder that receives `hasText`.
  /// If provided, it wins over [trailing] and the default clear button.
  final Widget Function(BuildContext context, bool hasText)? trailingBuilder;

  final bool showClearButton;
  final VoidCallback? onClear;

  final KubusSearchBarStyle? style;

  final MouseCursor? mouseCursor;

  final Duration animationDuration;
  final Curve animationCurve;
  final bool enableBlur;

  /// When `true`, the search bar applies the shared map glass material sheen on
  /// its tinted fallback (real blur off) so it reads as liquid glass over the
  /// MapLibre platform view, matching the filter panel, chips, controls, and
  /// discovery card. Leave `false` for normal screens where the standard
  /// [LiquidGlassPanel] frosted look is correct.
  final bool useMapGlassSurface;

  @override
  State<KubusSearchBar> createState() => _KubusSearchBarState();
}

class _KubusSearchBarState extends State<KubusSearchBar> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  late bool _ownsController;
  late bool _ownsFocusNode;

  Timer? _debounce;
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      _controller = TextEditingController();
      _ownsController = true;
    }

    if (widget.focusNode != null) {
      _focusNode = widget.focusNode!;
      _ownsFocusNode = false;
    } else {
      _focusNode = FocusNode();
      _ownsFocusNode = true;
    }

    _isFocused = _focusNode.hasFocus;
    _focusNode.addListener(_handleFocusChanged);
    _controller.addListener(_handleTextChanged);
  }

  @override
  void didUpdateWidget(covariant KubusSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.controller != widget.controller) {
      final previous = _controller;
      final previousText = previous.text;

      previous.removeListener(_handleTextChanged);

      if (_ownsController) {
        previous.dispose();
      }

      if (widget.controller != null) {
        _controller = widget.controller!;
        _ownsController = false;
      } else {
        _controller = TextEditingController(text: previousText);
        _ownsController = true;
      }

      _controller.addListener(_handleTextChanged);
    }

    if (oldWidget.focusNode != widget.focusNode) {
      final previous = _focusNode;

      previous.removeListener(_handleFocusChanged);

      if (_ownsFocusNode) {
        previous.dispose();
      }

      if (widget.focusNode != null) {
        _focusNode = widget.focusNode!;
        _ownsFocusNode = false;
      } else {
        _focusNode = FocusNode();
        _ownsFocusNode = true;
      }

      _isFocused = _focusNode.hasFocus;
      _focusNode.addListener(_handleFocusChanged);
    }
  }

  void _handleFocusChanged() {
    if (!mounted) return;
    setState(() => _isFocused = _focusNode.hasFocus);
  }

  void _handleTextChanged() {
    if (!mounted) return;
    // Rebuild to refresh trailing clear button visibility.
    setState(() {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.removeListener(_handleFocusChanged);
    _controller.removeListener(_handleTextChanged);

    if (_ownsController) {
      _controller.dispose();
    }
    if (_ownsFocusNode) {
      _focusNode.dispose();
    }
    super.dispose();
  }

  void _emitChanged(String value) {
    final handler = widget.onChanged;
    if (handler == null) return;

    final delay = widget.debounceDuration;
    if (delay == null) {
      handler(value);
      return;
    }

    _debounce?.cancel();
    _debounce = Timer(delay, () {
      if (!mounted) return;
      handler(value);
    });
  }

  void _handleClear() {
    widget.onClear?.call();
    _controller.clear();
    // Match the common pattern across the app: after clearing, notify listeners.
    _emitChanged('');
  }

  KubusSearchBarStyle _resolveStyle(ThemeData theme) {
    if (widget.style != null) return widget.style!;

    final scheme = theme.colorScheme;
    final surfaceStyle = KubusGlassStyle.resolve(
      context,
      surfaceType: KubusGlassSurfaceType.button,
      tintBase: scheme.surface,
    );
    final radius = BorderRadius.circular(KubusRadius.md);
    final roles = KubusColorRoles.of(context);
    final onMap = widget.useMapGlassSurface;

    return KubusSearchBarStyle(
      borderRadius: radius,
      backgroundColor: onMap ? roles.surfaceOverlay : surfaceStyle.tintColor,
      borderColor: onMap ? roles.rule : scheme.outline.withValues(alpha: 0.18),
      focusedBorderColor: onMap ? roles.focus : scheme.primary,
      borderWidth: 1,
      focusedBorderWidth: 2,
      blurSigma: onMap ? null : surfaceStyle.blurSigma,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: KubusSpacing.md,
        vertical: KubusSpacing.md - KubusSpacing.xxs,
      ),
      boxShadow: null,
      focusedBoxShadow: null,
      prefixIconConstraints: const BoxConstraints(
        minWidth: KubusHeaderMetrics.actionHitArea,
        minHeight: KubusHeaderMetrics.searchBarHeight,
      ),
      suffixIconConstraints: const BoxConstraints(
        minWidth: KubusHeaderMetrics.actionHitArea,
        minHeight: KubusHeaderMetrics.searchBarHeight,
      ),
      textStyle: theme.textTheme.bodyMedium,
      hintStyle: theme.textTheme.bodyMedium?.copyWith(
        color: scheme.onSurface.withValues(alpha: 0.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = _resolveStyle(theme);

    final hasText = _controller.text.isNotEmpty;
    // The flat family field draws its quiet icons in the muted role, the same
    // colour the plain flat field (`kubusFlatFieldDecoration`) gives them.
    final idleIconColor = style.flat
        ? KubusColorRoles.of(context).foregroundMuted
        : scheme.onSurface.withValues(alpha: 0.5);

    final leading = widget.leading ??
        Icon(
          Icons.search,
          color: _isFocused ? style.focusedBorderColor : idleIconColor,
        );

    Widget? trailing;
    if (widget.trailingBuilder != null) {
      trailing = widget.trailingBuilder!(context, hasText);
    } else if (widget.trailing != null) {
      trailing = widget.trailing;
    } else if (widget.showClearButton && hasText) {
      trailing = IconButton(
        tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
        // A flat field's controls are square, not Material's round ink.
        style: style.flat
            ? const ButtonStyle(
                shape: WidgetStatePropertyAll<OutlinedBorder>(
                  RoundedRectangleBorder(),
                ),
              )
            : null,
        icon: Icon(Icons.clear, color: idleIconColor),
        onPressed: widget.enabled ? _handleClear : null,
      );
    }

    final effectiveBorderColor =
        _isFocused ? style.focusedBorderColor : style.borderColor;
    final effectiveBorderWidth =
        _isFocused ? style.focusedBorderWidth : style.borderWidth;

    final mouseCursor = widget.mouseCursor ??
        (widget.enabled ? SystemMouseCursors.text : SystemMouseCursors.basic);

    final textField = TextField(
      controller: _controller,
      focusNode: _focusNode,
      textAlignVertical: TextAlignVertical.center,
      readOnly: widget.readOnly,
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      onTap: widget.onTap,
      onChanged: _emitChanged,
      onSubmitted: widget.onSubmitted,
      // The flat field keeps its own ink text and the focus-role cursor, as
      // the group search and the comment field do.
      style: style.flat
          ? style.textStyle
          : style.textStyle?.copyWith(color: scheme.onSurface),
      cursorColor: style.flat ? style.focusedBorderColor : null,
      decoration: InputDecoration(
        hintText: widget.hintText,
        hintStyle: style.hintStyle,
        prefixIcon: leading,
        suffixIcon: trailing,
        prefixIconConstraints: style.prefixIconConstraints,
        suffixIconConstraints: style.suffixIconConstraints,
        // The field's boundary is the box painted around it. The app theme
        // sets state-specific outlines, which would otherwise draw a second
        // rounded hairline inside the field.
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        isDense: true,
        contentPadding: style.contentPadding,
      ),
    );

    // Map chrome is one flat, near-opaque surface with a single hairline: no
    // backdrop blur, sheen or shadow (blur-over-blur was the stacking defect).
    // On the map the fill is painted by the outer AnimatedContainer below, so
    // the fill and the hairline share one box. A DecoratedBox around the field
    // would size to the field's intrinsic height and leave a second outline
    // offset from the first.
    // The flat family field has no glass panel: the box below paints its
    // ground fill and its one edge.
    // It is one semantics node that keeps its name while it holds text; the
    // other looks are named by the container below.
    final Widget surface = style.flat
        ? Align(
            alignment: Alignment.centerLeft,
            child: KubusFlatFieldNode(
              controller: _controller,
              name: widget.semanticsLabel ?? widget.hintText,
              child: textField,
            ),
          )
        : widget.useMapGlassSurface
            ? Align(alignment: Alignment.centerLeft, child: textField)
            : LiquidGlassPanel(
                padding: EdgeInsets.zero,
                margin: EdgeInsets.zero,
                borderRadius: style.borderRadius,
                blurSigma: style.blurSigma ?? KubusGlassEffects.blurSigmaLight,
                showBorder: false,
                backgroundColor: style.backgroundColor,
                fallbackMinOpacity: KubusGlassEffects.fallbackOpaqueOpacity,
                enableBlur: widget.enableBlur,
                child: wrapWithKubusMapGlassSheen(
                  show: false,
                  borderRadius: style.borderRadius,
                  isDark: theme.brightness == Brightness.dark,
                  showRim: false,
                  child: textField,
                ),
              );

    // The field is its own semantics container: its label and rect are the field
    // alone. Without a boundary, a neighbouring header label is merged into this
    // node and the engine sizes the text input to the whole map area.
    final field = MouseRegion(
      cursor: mouseCursor,
      child: KubusFocusRing(
        borderRadius: style.borderRadius,
        enabled: widget.enabled,
        child: AnimatedContainer(
          duration: widget.animationDuration,
          curve: widget.animationCurve,
          decoration: BoxDecoration(
            color: widget.useMapGlassSurface || style.flat
                ? style.backgroundColor
                : null,
            borderRadius: style.borderRadius,
            boxShadow: _isFocused ? style.focusedBoxShadow : style.boxShadow,
          ),
          // The boundary is painted over the field rather than laid out around
          // it, so the 1px -> 2px focus ring never moves the text or the icons.
          foregroundDecoration: BoxDecoration(
            borderRadius: style.borderRadius,
            border: Border.all(
              color: effectiveBorderColor,
              width: effectiveBorderWidth,
            ),
          ),
          child: surface,
        ),
      ),
    );
    if (style.flat) return field;
    return Semantics(
      container: true,
      label: widget.semanticsLabel,
      textField: widget.semanticsLabel != null,
      child: field,
    );
  }
}
