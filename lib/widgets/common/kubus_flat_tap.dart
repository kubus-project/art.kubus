import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../utils/kubus_color_roles.dart';

/// A tappable area of the family's flat surfaces (the phone Feed): square ink
/// and the Feed's focus colour (contract 12), spoken as one button that also
/// holds the tap and the keyboard focus. A `Semantics` beside an `InkWell`
/// splits them instead: the name lands on one node and the action on another.
class KubusFlatTap extends StatelessWidget {
  const KubusFlatTap({
    super.key,
    required this.onTap,
    required this.child,
    this.semanticLabel,
    this.semanticValue,
    this.selected,
    this.toggled,
    this.inkKey,
    this.focusColor,
    this.splashColor,
    this.highlightColor,
  }) : holdsControls = false;

  /// An area that opens something and holds controls of its own (a quoted post
  /// with its author, "more" and pictures): those stay separate nodes, and the
  /// plain text inside names this one.
  const KubusFlatTap.around({
    super.key,
    required this.onTap,
    required this.child,
  })  : holdsControls = true,
        semanticLabel = null,
        semanticValue = null,
        selected = null,
        toggled = null,
        inkKey = null,
        focusColor = null,
        splashColor = null,
        highlightColor = null;

  final VoidCallback onTap;
  final Widget child;

  /// The spoken name. Unset, the text inside is the name.
  final String? semanticLabel;
  final String? semanticValue;
  final bool? selected;
  final bool? toggled;
  final Key? inkKey;

  /// Unset, the focus role at the Feed's strength; a filled control passes its
  /// own so the state shows on the fill.
  final Color? focusColor;
  final Color? splashColor;
  final Color? highlightColor;
  final bool holdsControls;

  @override
  Widget build(BuildContext context) {
    final button = Semantics(
      // MergeSemantics is a node of its own already.
      container: holdsControls,
      button: true,
      selected: selected,
      toggled: toggled,
      label: semanticLabel,
      value: semanticValue,
      child: InkWell(
        key: inkKey,
        onTap: onTap,
        focusColor: focusColor ??
            KubusColorRoles.of(context).focus.withValues(alpha: 0.16),
        splashColor: splashColor,
        highlightColor: highlightColor,
        child: semanticLabel == null ? child : ExcludeSemantics(child: child),
      ),
    );
    return holdsControls ? button : MergeSemantics(child: button);
  }
}

/// Lets the hover and press tint reach [extent] past each side of [child]
/// without moving what is inside: the child is laid out that much wider and
/// pads its own content back.
class KubusTintBleed extends SingleChildRenderObjectWidget {
  const KubusTintBleed({super.key, required this.extent, super.child});

  final double extent;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTintBleed(extent);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderTintBleed).extent = extent;
}

class _RenderTintBleed extends RenderShiftedBox {
  _RenderTintBleed(this._extent) : super(null);

  double _extent;
  set extent(double value) {
    if (value == _extent) return;
    _extent = value;
    markNeedsLayout();
  }

  BoxConstraints _wider(BoxConstraints constraints) => BoxConstraints(
        minWidth: constraints.minWidth + 2 * _extent,
        maxWidth: constraints.maxWidth + 2 * _extent,
        minHeight: constraints.minHeight,
        maxHeight: constraints.maxHeight,
      );

  Size _inner(Size child) => Size(child.width - 2 * _extent, child.height);

  @override
  Size computeDryLayout(BoxConstraints constraints) => child == null
      ? constraints.smallest
      : constraints.constrain(_inner(child!.getDryLayout(_wider(constraints))));

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(_wider(constraints), parentUsesSize: true);
    (child.parentData! as BoxParentData).offset = Offset(-_extent, 0);
    size = constraints.constrain(_inner(child.size));
  }
}

/// Keeps a narrow control pressable across [width] px while it takes only its
/// own width in the layout.
class KubusPressRoom extends SingleChildRenderObjectWidget {
  const KubusPressRoom({super.key, this.width = 44, super.child});

  final double width;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPressRoom(width);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderPressRoom).room = width;
}

class _RenderPressRoom extends RenderProxyBox {
  _RenderPressRoom(this.room);

  double room;

  /// The room before this control ends half-way to the one beside it: the
  /// visible edge of a neighbour never answers for this one.
  double _before(double extra) {
    final data = parentData;
    if (data is! ContainerBoxParentData<RenderBox>) return extra;
    final before = data.previousSibling;
    if (before == null) return extra;
    final at = (before.parentData! as BoxParentData).offset;
    final gap = data.offset.dx - at.dx - before.size.width;
    final besideIt = at.dy < data.offset.dy + size.height &&
        data.offset.dy < at.dy + before.size.height;
    return besideIt && gap >= 0 ? math.min(extra, gap / 2) : extra;
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final extra = math.max(0.0, (room - size.width) / 2);
    if (position.dx < -_before(extra) ||
        // At the start of a column the left share is outside the parent, so
        // the whole [room] counts from the child's left edge as well.
        position.dx >= math.max(size.width + extra, room) ||
        position.dy < 0 ||
        position.dy >= size.height) {
      return false;
    }
    child?.hitTest(result,
        position: Offset(
            position.dx.clamp(0.0, math.max(0.0, size.width - 0.5)),
            position.dy));
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}
