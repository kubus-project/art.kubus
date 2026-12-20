import 'dart:async';

import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';

/// A whole drawing that acts as one button or link.
///
/// Pointer, touch, Enter and Space all press it; a screen reader hears only
/// [label]. Keyboard focus draws the family frame: 2 px, 6 px outside.
class KubusPressable extends StatefulWidget {
  const KubusPressable({
    super.key,
    required this.label,
    required this.onPressed,
    required this.child,
    this.tooltip,
    this.sideTooltip = false,
    this.focusNode,
    this.selected,
    this.onHold,
    this.holdHint,
    this.hint,
    this.focusGap = defaultFocusGap,
    this.focusColor,
  });

  /// The accessible name, including a state the drawing shows ("Events, new").
  final String label;

  /// Null switches the control off.
  final VoidCallback? onPressed;

  /// For a control that shows no words.
  final String? tooltip;

  /// Stand the tooltip to the right of a stack of icon buttons and show it
  /// immediately when the keyboard focus frame appears.
  final bool sideTooltip;
  final FocusNode? focusNode;

  /// Whether this is the chosen one of a set. Null when it is not in a set.
  final bool? selected;

  /// What holding it, or a right click, does. Never the only way to do it.
  final VoidCallback? onHold;

  /// What [onHold] does, for a screen reader.
  final String? holdHint;
  final String? hint;

  /// How far outside the drawing the focus frame stands. Below zero the frame
  /// is inside, for controls that touch each other.
  final double focusGap;

  /// The frame's colour where [KubusFamilyColors.active] would not be seen.
  final Color? focusColor;
  final Widget child;

  static const double focusWidth = 2;
  static const double defaultFocusGap = 6;

  /// Positions the side tooltip; public for focused placement regression tests.
  @visibleForTesting
  static Offset sideTooltipOffset(TooltipPositionContext box) {
    final y = box.target.dy - box.tooltipSize.height / 2;
    final right = box.target.dx + box.targetSize.width / 2 + KubusSpace.s21;
    final left = box.target.dx -
        box.targetSize.width / 2 -
        KubusSpace.s21 -
        box.tooltipSize.width;
    final fitsRight =
        right >= 0 && right + box.tooltipSize.width <= box.overlaySize.width;
    final fitsLeft =
        left >= 0 && left + box.tooltipSize.width <= box.overlaySize.width;
    final x = fitsRight ? right : (fitsLeft ? left : right);
    final bottom = box.overlaySize.height - box.tooltipSize.height;
    return Offset(
      x,
      y.clamp(0.0, bottom > 0 ? bottom : 0.0).toDouble(),
    );
  }

  @override
  State<KubusPressable> createState() => _KubusPressableState();
}

class _KubusPressableState extends State<KubusPressable> {
  static _KubusPressableState? _openSideTooltip;

  GlobalKey<TooltipState> _tooltipKey = GlobalKey<TooltipState>();
  bool _focused = false;
  bool _hasFocus = false;

  void _replaceTooltip() {
    _tooltipKey = GlobalKey<TooltipState>();
    if (mounted) setState(() {});
  }

  void _highlightFocus(bool focused) {
    setState(() => _focused = focused);
    if (!widget.sideTooltip || widget.tooltip == null) return;
    if (focused) {
      final previous = _openSideTooltip;
      if (previous != null && !identical(previous, this)) {
        previous._replaceTooltip();
      }
      _openSideTooltip = this;
      scheduleMicrotask(() {
        if (mounted && _focused && identical(_openSideTooltip, this)) {
          _tooltipKey.currentState?.ensureTooltipVisible();
        }
      });
    } else if (identical(_openSideTooltip, this)) {
      _openSideTooltip = null;
      _replaceTooltip();
    }
  }

  @override
  void dispose() {
    if (identical(_openSideTooltip, this)) _openSideTooltip = null;
    super.dispose();
  }

  // Directional traversal may wrap or the viewport may shrink around a
  // stationary focus. Reveal either edge after the final layout.
  void _reveal() {
    if (!_hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_hasFocus) return;
      final scroll = Scrollable.maybeOf(context)?.position;
      if (scroll == null) return;
      final box = context.findRenderObject()!;
      scroll.ensureVisible(box,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      scroll.ensureVisible(box,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_hasFocus) {
      MediaQuery.maybeOf(context);
      _reveal();
    }
    final enabled = widget.onPressed != null;
    Widget control = FocusableActionDetector(
      enabled: enabled,
      focusNode: widget.focusNode,
      onFocusChange: (focused) {
        if (!mounted) return;
        setState(() => _hasFocus = focused);
      },
      mouseCursor:
          enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onShowFocusHighlight: _highlightFocus,
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onPressed?.call(),
        ),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
          onInvoke: (_) => widget.onPressed?.call(),
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: widget.onPressed,
        onLongPress: widget.onHold,
        onSecondaryTap: widget.onHold,
        child: CustomPaint(
          foregroundPainter: _focused && enabled
              ? _FocusFramePainter(
                  widget.focusColor ?? KubusFamilyColors.of(context).active,
                  widget.focusGap,
                )
              : null,
          child: ExcludeSemantics(child: widget.child),
        ),
      ),
    );
    if (widget.tooltip != null) {
      control = Tooltip(
        key: widget.sideTooltip ? _tooltipKey : null,
        positionDelegate:
            widget.sideTooltip ? KubusPressable.sideTooltipOffset : null,
        // Flutter also exposes the overlay's painted text as a separate
        // semantics node. Only the button should speak the place name.
        message: widget.sideTooltip ? null : widget.tooltip,
        richMessage: widget.sideTooltip
            ? WidgetSpan(
                // WidgetSpan already scales its child with the paragraph.
                child: ExcludeSemantics(
                  child:
                      Text(widget.tooltip!, textScaler: TextScaler.noScaling),
                ),
              )
            : null,
        ignorePointer: true,
        excludeFromSemantics: true,
        // A long press belongs to onHold; the mouse still shows the words.
        triggerMode: widget.onHold == null ? null : TooltipTriggerMode.manual,
        child: control,
      );
    }
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: widget.selected,
        label: widget.label,
        hint: widget.hint,
        onTap: widget.onPressed,
        onLongPress: widget.onHold,
        onLongPressHint: widget.holdHint,
        child: control,
      ),
    );
  }
}

class _FocusFramePainter extends CustomPainter {
  const _FocusFramePainter(this.color, this.gap);

  final Color color;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final out = gap + KubusPressable.focusWidth / 2;
    canvas.drawRect(
      (Offset.zero & size).inflate(out),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = KubusPressable.focusWidth,
    );
  }

  @override
  bool shouldRepaint(_FocusFramePainter old) =>
      old.color != color || old.gap != gap;
}
