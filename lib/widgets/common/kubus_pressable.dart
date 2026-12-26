import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';

import '../../utils/kubus_family_tokens.dart';
import 'kubus_side_tooltip_scope.dart';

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
    this.checked,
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

  /// Whether this control is checked, for a row that turns something on/off.
  final bool? checked;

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

  /// Positions the side tooltip using the rail's pinned gap and safe bounds.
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
  final Object _tooltipToken = Object();
  final GlobalKey _targetKey = GlobalKey();

  bool _focused = false;
  bool _hasFocus = false;
  KubusSideTooltipHost? _tooltipHost;

  bool get _hasSideTooltip => widget.sideTooltip && widget.tooltip != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final host = KubusSideTooltipScope.maybeOf(context);
    if (identical(host, _tooltipHost)) return;
    _tooltipHost?.cellDisposed(_tooltipToken);
    _tooltipHost = host;
    _updateHostCell();
  }

  @override
  void didUpdateWidget(covariant KubusPressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sideTooltip != widget.sideTooltip ||
        oldWidget.tooltip != widget.tooltip ||
        (oldWidget.onPressed == null) != (widget.onPressed == null)) {
      _updateHostCell();
    }
  }

  RenderBox? _viewport() {
    final scrollable = Scrollable.maybeOf(context);
    final renderObject = scrollable?.context.findRenderObject();
    return renderObject is RenderBox ? renderObject : null;
  }

  void _updateHostCell() {
    _tooltipHost?.updateCell(
      identity: _tooltipToken,
      targetKey: _targetKey,
      viewport: _viewport(),
      text: _hasSideTooltip ? widget.tooltip : null,
      enabled: _hasSideTooltip && widget.onPressed != null,
    );
  }

  bool get _hasHostedSideTooltip => _hasSideTooltip && _tooltipHost != null;

  void _onPointerEnter(PointerEnterEvent event) {
    if (!_hasHostedSideTooltip) return;
    _tooltipHost!.pointerEntered(
      identity: _tooltipToken,
      targetKey: _targetKey,
      viewport: _viewport(),
      text: widget.tooltip!,
      waitDuration: TooltipTheme.of(context).waitDuration ?? Duration.zero,
    );
  }

  void _onPointerExit(PointerExitEvent event) {
    if (!_hasHostedSideTooltip) return;
    _tooltipHost!.pointerLeft(
      identity: _tooltipToken,
      exitDuration: TooltipTheme.of(context).exitDuration ??
          const Duration(milliseconds: 100),
    );
  }

  void _onPointerHover(PointerHoverEvent event) {
    if (!_hasHostedSideTooltip) return;
    _tooltipHost!.pointerMoved(
      identity: _tooltipToken,
      targetKey: _targetKey,
      viewport: _viewport(),
      text: widget.tooltip!,
      waitDuration: TooltipTheme.of(context).waitDuration ?? Duration.zero,
    );
  }

  void _highlightFocus(bool focused) {
    setState(() => _focused = focused);
    if (!_hasHostedSideTooltip) return;
    if (focused) {
      _tooltipHost!.focusShown(
        identity: _tooltipToken,
        targetKey: _targetKey,
        viewport: _viewport(),
        text: widget.tooltip!,
      );
    } else {
      _tooltipHost!.focusGone(_tooltipToken);
    }
  }

  void _onControlFocusChange(bool focused) {
    if (!mounted) return;
    setState(() => _hasFocus = focused);
  }

  void _handlePressed() {
    if (_hasHostedSideTooltip) _tooltipHost!.pressed(_tooltipToken);
    widget.onPressed?.call();
  }

  void _handleHold() {
    if (_hasHostedSideTooltip) _tooltipHost!.held(_tooltipToken);
    widget.onHold?.call();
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
  void dispose() {
    _tooltipHost?.cellDisposed(_tooltipToken);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasFocus) {
      MediaQuery.maybeOf(context);
      _reveal();
    }
    final enabled = widget.onPressed != null;
    final hasHostedSideTooltip = _hasHostedSideTooltip;
    Widget control = FocusableActionDetector(
      enabled: enabled,
      focusNode: widget.focusNode,
      onFocusChange: _onControlFocusChange,
      mouseCursor:
          enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onShowFocusHighlight: _highlightFocus,
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            if (hasHostedSideTooltip) {
              _handlePressed();
            } else {
              widget.onPressed?.call();
            }
            return null;
          },
        ),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
          onInvoke: (_) {
            if (hasHostedSideTooltip) {
              _handlePressed();
            } else {
              widget.onPressed?.call();
            }
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapDown: hasHostedSideTooltip
            ? (_) => _tooltipHost!.pressed(_tooltipToken)
            : null,
        onTap: hasHostedSideTooltip ? _handlePressed : widget.onPressed,
        onLongPress: widget.onHold == null
            ? null
            : (hasHostedSideTooltip ? _handleHold : widget.onHold),
        onSecondaryTapDown: hasHostedSideTooltip
            ? (_) => _tooltipHost!.pressed(_tooltipToken)
            : null,
        onSecondaryTap: widget.onHold == null
            ? null
            : (hasHostedSideTooltip ? _handleHold : widget.onHold),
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

    if (hasHostedSideTooltip) {
      control = MouseRegion(
        onEnter: _onPointerEnter,
        onHover: _onPointerHover,
        onExit: _onPointerExit,
        child: KeyedSubtree(key: _targetKey, child: control),
      );
    } else if (widget.tooltip != null) {
      control = Tooltip(
        message: widget.tooltip,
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
        checked: widget.checked,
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
