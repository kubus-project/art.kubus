import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../utils/kubus_family_tokens.dart';
import 'record_opening.dart';

/// The two left edges under a record opening, taken from the opening itself:
/// words stand on the hanging square's left edge, content on the opening's
/// inner column.
class RecordColumnsData {
  const RecordColumnsData({
    required this.wordLeft,
    required this.contentLeft,
    required this.end,
    required this.squareKey,
  });

  final double wordLeft;
  final double contentLeft;

  /// Room right of the content.
  final double end;

  /// Marks the hanging square, so that a chapter word can stand clear of it.
  final GlobalKey squareKey;

  double get inset => contentLeft - wordLeft;
}

/// Gives a record page its columns, where its opening has its desktop ones.
class RecordColumns extends StatefulWidget {
  const RecordColumns({
    super.key,
    required this.child,
    this.contentEdge,
  });

  final Widget child;

  /// An opening with its own existing reading edge, such as a flat post page.
  final double? contentEdge;

  static RecordColumnsData? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RecordColumnsScope>()?.data;

  /// The opening's content edge at every width, including its single-column
  /// phone layout where [maybeOf] intentionally has no two-column data.
  static double? readingEdgeOf(
    BuildContext context, {
    required double width,
  }) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<_RecordColumnsScope>();
    if (scope == null) return null;
    if (scope.contentEdge != null) return scope.contentEdge;
    return scope.data?.contentLeft ??
        RecordOpeningGeometry.phone(
          width: width,
          aspectRatio: 16 / 9,
          artwork: false,
        ).contentLeft;
  }

  /// Whether [context] stands on a record page, on any width.
  static bool isRecordPage(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RecordColumnsScope>() != null;

  /// Told by the opening when its photograph did not load, so that the page's
  /// Back goes back to plain with the other tools.
  static ValueNotifier<bool>? pictureFailedOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<_RecordColumnsScope>()
      ?.pictureFailed;

  @override
  State<RecordColumns> createState() => _RecordColumnsState();
}

class _RecordColumnsState extends State<RecordColumns> {
  final _square = GlobalKey();
  final _pictureFailed = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _pictureFailed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          RecordColumnsData? data;
          final width = constraints.maxWidth;
          if (width >= RecordOpeningGeometry.desktopFrom) {
            // The edges do not depend on the picture's shape.
            final opening = RecordOpeningGeometry.desktop(
              width: width,
              aspectRatio: 16 / 9,
              artwork: false,
            );
            data = RecordColumnsData(
              wordLeft: opening.squareLeft,
              contentLeft: opening.contentLeft,
              end: opening.endMargin,
              squareKey: _square,
            );
          }
          return _RecordColumnsScope(
            data: data,
            contentEdge: widget.contentEdge,
            pictureFailed: _pictureFailed,
            child: widget.child,
          );
        },
      );
}

class _RecordColumnsScope extends InheritedWidget {
  const _RecordColumnsScope({
    required this.data,
    required this.contentEdge,
    required this.pictureFailed,
    required super.child,
  });

  final RecordColumnsData? data;
  final double? contentEdge;
  final ValueNotifier<bool> pictureFailed;

  @override
  bool updateShouldNotify(_RecordColumnsScope oldWidget) =>
      data?.wordLeft != oldWidget.data?.wordLeft ||
      data?.contentLeft != oldWidget.data?.contentLeft ||
      data?.end != oldWidget.data?.end ||
      contentEdge != oldWidget.contentEdge;
}

/// A part of the page that stands in the content column.
class RecordContent extends StatelessWidget {
  const RecordContent({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsetsDirectional.only(
          start: RecordColumns.maybeOf(context)?.inset ?? 0,
        ),
        child: child,
      );
}

/// A chapter under a record opening: its word in the left column beside its
/// content, or over it where the page has one column. The word never stands
/// under the hanging square.
class RecordChapter extends StatelessWidget {
  const RecordChapter({super.key, required this.head, required this.body});

  final Widget head;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final columns = RecordColumns.maybeOf(context);
    return _ChapterLayout(
      inset: columns?.inset,
      squareKey: columns?.squareKey,
      children: [head, body],
    );
  }
}

class _ChapterLayout extends MultiChildRenderObjectWidget {
  const _ChapterLayout({
    required this.inset,
    required this.squareKey,
    required super.children,
  });

  final double? inset;
  final GlobalKey? squareKey;

  @override
  _RenderChapter createRenderObject(BuildContext context) =>
      _RenderChapter(inset, squareKey);

  @override
  void updateRenderObject(BuildContext context, _RenderChapter renderObject) =>
      renderObject.update(inset, squareKey);
}

class _ChapterParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderChapter extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ChapterParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ChapterParentData> {
  _RenderChapter(this._inset, this._squareKey);

  double? _inset;
  GlobalKey? _squareKey;
  double _drop = 0;
  bool _measuring = false;

  void update(double? inset, GlobalKey? squareKey) {
    _squareKey = squareKey;
    if (inset == _inset) return;
    _inset = inset;
    if (inset == null) _drop = 0;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ChapterParentData) {
      child.parentData = _ChapterParentData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final head = firstChild!;
    final body = lastChild!;
    final inset = _inset;
    final headData = head.parentData! as _ChapterParentData;
    final bodyData = body.parentData! as _ChapterParentData;
    if (inset == null) {
      head.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
      body.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
      headData.offset = Offset.zero;
      bodyData.offset = Offset(0, head.size.height);
      size = constraints.constrain(
        Size(width, head.size.height + body.size.height),
      );
      return;
    }
    head.layout(
      BoxConstraints.tightFor(width: math.max(0, inset - KubusSpace.s21)),
      parentUsesSize: true,
    );
    body.layout(
      BoxConstraints.tightFor(width: math.max(0, width - inset)),
      parentUsesSize: true,
    );
    headData.offset = Offset(0, _drop);
    bodyData.offset = Offset(inset, 0);
    size = constraints.constrain(
      Size(
        width,
        math.max(
          head.size.height == 0 ? 0 : _drop + head.size.height,
          body.size.height,
        ),
      ),
    );
  }

  /// Where the square ends is known only once both are placed.
  void _measure() {
    _measuring = false;
    if (!attached || _inset == null) return;
    final square = _squareKey?.currentContext?.findRenderObject();
    final viewport = RenderAbstractViewport.maybeOf(this);
    var drop = 0.0;
    if (viewport != null &&
        square is RenderBox &&
        square.attached &&
        square.hasSize &&
        firstChild!.size.height > 0 &&
        RenderAbstractViewport.maybeOf(square) == viewport) {
      final squareBottom =
          viewport.getOffsetToReveal(square, 0).offset + square.size.height;
      final top = viewport.getOffsetToReveal(this, 0).offset;
      drop = math.max(0, squareBottom + KubusSpace.s34 - top);
    }
    if ((drop - _drop).abs() < .5) return;
    _drop = drop;
    markNeedsLayout();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
    if (_inset != null && !_measuring) {
      _measuring = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
