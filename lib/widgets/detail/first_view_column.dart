import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// One way to divide a phone's first view: the [gaps] under the square and
/// between the parts below it, and how large the square may then be.
typedef FirstViewStep = ({List<double> gaps, double least, double most});

/// A large square (a portrait, a date, a sign) over the parts that should be in
/// sight with it: the name, its lines, the two actions.
///
/// The parts are laid out first. What they leave above [end] decides which of
/// [steps] is taken, so nothing about them is estimated: not the reader's text
/// size, not a name on two lines, not two actions under each other. Where even
/// the last step has no room the square takes its least, so that the page
/// opens on as much of the words as it can.
class FirstViewColumn extends MultiChildRenderObjectWidget {
  FirstViewColumn({
    super.key,
    required this.top,
    required this.end,
    required this.inset,
    required this.steps,
    required Widget square,
    required List<Widget> parts,
  })  : assert(steps.every((step) => step.gaps.length == parts.length)),
        super(children: [square, ...parts]);

  /// Where the square begins, and where what must be in sight ends.
  final double top;
  final double end;

  /// The page's margin on both sides.
  final double inset;
  final List<FirstViewStep> steps;

  /// Three, and two, of a phone's four columns.
  static double threeColumns(double column) =>
      (column - (column + 13) / 4).roundToDouble();
  static double twoColumns(double column) =>
      ((column - 13) / 2).roundToDouble();

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFirstViewColumn(this);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderFirstViewColumn).config = this;
}

/// In a browser the window's height when the page was first laid out at its
/// width, so that a bar that slides away does not move the page under the
/// finger. An installed app has no such bar: there the height is the live one.
mixin FirstHeightAtWidth<T extends StatefulWidget> on State<T> {
  @visibleForTesting
  static bool? inBrowserForTesting;

  double? _width;
  double _height = 0;

  double firstHeightAt(double width) {
    if (_width != width || !(inBrowserForTesting ?? kIsWeb)) {
      _width = width;
      _height = MediaQuery.sizeOf(context).height;
    }
    return _height;
  }
}

class _FirstViewParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderFirstViewColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FirstViewParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FirstViewParentData> {
  _RenderFirstViewColumn(this._config);

  FirstViewColumn _config;
  set config(FirstViewColumn value) {
    _config = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FirstViewParentData) {
      child.parentData = _FirstViewParentData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final inner = BoxConstraints.tightFor(
      width: math.max(0.0, width - 2 * _config.inset),
    );
    final square = firstChild!;
    var parts = 0.0;
    for (var part = childAfter(square); part != null; part = childAfter(part)) {
      part.layout(inner, parentUsesSize: true);
      parts += part.size.height;
    }
    var gaps = _config.steps.last.gaps;
    var side = _config.steps.last.least;
    for (final step in _config.steps) {
      final room = _config.end -
          _config.top -
          parts -
          step.gaps.fold(0.0, (sum, gap) => sum + gap);
      if (room < step.least) continue;
      gaps = step.gaps;
      side = math.min(room, step.most);
      break;
    }
    square.layout(BoxConstraints.tight(Size.square(side)));
    (square.parentData! as _FirstViewParentData).offset =
        Offset(_config.inset, _config.top);
    var y = _config.top + side;
    var index = 0;
    for (var part = childAfter(square); part != null; part = childAfter(part)) {
      y += gaps[index++];
      (part.parentData! as _FirstViewParentData).offset =
          Offset(_config.inset, y);
      y += part.size.height;
    }
    size = constraints.constrain(Size(width, y));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
