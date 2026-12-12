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
    this.focusNode,
  });

  /// The accessible name, including a state the drawing shows ("Events, new").
  final String label;

  /// Null switches the control off.
  final VoidCallback? onPressed;

  /// For a control that shows no words.
  final String? tooltip;
  final FocusNode? focusNode;
  final Widget child;

  static const double focusWidth = 2;
  static const double focusGap = 6;

  @override
  State<KubusPressable> createState() => _KubusPressableState();
}

class _KubusPressableState extends State<KubusPressable> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    Widget control = FocusableActionDetector(
      enabled: enabled,
      focusNode: widget.focusNode,
      mouseCursor:
          enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onShowFocusHighlight: (focused) => setState(() => _focused = focused),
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
        child: CustomPaint(
          foregroundPainter: _focused && enabled
              ? _FocusFramePainter(KubusFamilyColors.of(context).active)
              : null,
          child: ExcludeSemantics(child: widget.child),
        ),
      ),
    );
    if (widget.tooltip != null) {
      control = Tooltip(
        message: widget.tooltip,
        excludeFromSemantics: true,
        child: control,
      );
    }
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.label,
        onTap: widget.onPressed,
        child: control,
      ),
    );
  }
}

class _FocusFramePainter extends CustomPainter {
  const _FocusFramePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const out = KubusPressable.focusGap + KubusPressable.focusWidth / 2;
    canvas.drawRect(
      (Offset.zero & size).inflate(out),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = KubusPressable.focusWidth,
    );
  }

  @override
  bool shouldRepaint(_FocusFramePainter old) => old.color != color;
}
