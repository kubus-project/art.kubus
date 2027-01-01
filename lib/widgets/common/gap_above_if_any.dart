import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Room above [child] only when it draws something: a map action may turn out
/// to have nothing to offer, and a section may be empty.
class GapAboveIfAny extends SingleChildRenderObjectWidget {
  const GapAboveIfAny({super.key, required this.gap, required super.child});

  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGapAboveIfAny(gap);

  @override
  void updateRenderObject(
          BuildContext context, covariant RenderObject renderObject) =>
      (renderObject as _RenderGapAboveIfAny).gap = gap;
}

class _RenderGapAboveIfAny extends RenderShiftedBox {
  _RenderGapAboveIfAny(this._gap) : super(null);

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    child!.layout(constraints, parentUsesSize: true);
    final height = child!.size.height;
    final above = height == 0 ? 0.0 : _gap;
    (child!.parentData! as BoxParentData).offset = Offset(0, above);
    size = constraints.constrain(Size(child!.size.width, height + above));
  }
}
