import 'dart:async';

import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../common/kubus_focus_ring.dart';
import '../forms/kubus_form.dart'
    show KubusFlatFieldNode, kubusFlatFieldEdgeWidth;
import '../common/kubus_icon.dart';

@immutable
class KubusSearchBarStyle {
  const KubusSearchBarStyle({
    required this.borderRadius,
    required this.backgroundColor,
    required this.borderColor,
    required this.focusedBorderColor,
    required this.borderWidth,
    required this.focusedBorderWidth,
    required this.contentPadding,
    required this.prefixIconConstraints,
    required this.suffixIconConstraints,
    this.textStyle,
    this.hintStyle,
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
        contentPadding: const EdgeInsets.symmetric(horizontal: 13),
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
      );

  final BorderRadius borderRadius;
  final Color backgroundColor;
  final Color borderColor;
  final Color focusedBorderColor;
  final double borderWidth;
  final double focusedBorderWidth;
  final EdgeInsets contentPadding;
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

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final style = widget.style ?? KubusSearchBarStyle.flat(roles);
    final hasText = _controller.text.isNotEmpty;

    final leading = widget.leading ??
        Center(
          widthFactor: 1,
          heightFactor: 1,
          child: KubusIcon(
            KubusGlyph.search,
            size: 20,
            color:
                _isFocused ? style.focusedBorderColor : roles.foregroundMuted,
          ),
        );

    Widget? trailing;
    if (widget.trailingBuilder != null) {
      trailing = widget.trailingBuilder!(context, hasText);
    } else if (widget.trailing != null) {
      trailing = widget.trailing;
    } else if (widget.showClearButton && hasText) {
      trailing = IconButton(
        tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
        // Square, not Material's round ink.
        style: const ButtonStyle(
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(),
          ),
        ),
        icon:
            KubusIcon(KubusGlyph.close, size: 20, color: roles.foregroundMuted),
        onPressed: widget.enabled ? _handleClear : null,
      );
    }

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
      style: style.textStyle,
      cursorColor: style.focusedBorderColor,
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

    // One flat box: the ground fill and one edge, no panel, blur or shadow.
    // The field is one semantics node that keeps its name while it holds text,
    // so a neighbouring header label is not merged into it.
    return MouseRegion(
      cursor: mouseCursor,
      child: KubusFocusRing(
        borderRadius: style.borderRadius,
        enabled: widget.enabled,
        child: AnimatedContainer(
          duration: widget.animationDuration,
          curve: widget.animationCurve,
          decoration: BoxDecoration(
            color: style.backgroundColor,
            borderRadius: style.borderRadius,
          ),
          // The boundary is painted over the field rather than laid out around
          // it, so a wider focus edge never moves the text or the icons.
          foregroundDecoration: BoxDecoration(
            borderRadius: style.borderRadius,
            border: Border.all(
              color: _isFocused ? style.focusedBorderColor : style.borderColor,
              width: _isFocused ? style.focusedBorderWidth : style.borderWidth,
            ),
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: KubusFlatFieldNode(
              controller: _controller,
              name: widget.semanticsLabel ?? widget.hintText,
              child: textField,
            ),
          ),
        ),
      ),
    );
  }
}
