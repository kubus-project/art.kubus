import 'package:art_kubus/widgets/common/kubus_dashed_outline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The box of every dash on a 42 by 22 canvas, in the order drawn. Dashes are
/// 8 long with 13 between them, on a 40 by 20 rectangle.
List<Rect> _dashes({bool bySide = false}) {
  final canvas = TestRecordingCanvas();
  KubusDashedOutline(Colors.black, dash: 8, gap: 13, inset: 1, bySide: bySide)
      .paint(canvas, const Size(42, 22));
  return [
    for (final call in canvas.invocations)
      if (call.invocation.memberName == #drawPath)
        (call.invocation.positionalArguments.first as Path).getBounds(),
  ];
}

void main() {
  test('each dash and gap keeps its length round the edge', () {
    expect(_dashes(), const [
      Rect.fromLTRB(1, 1, 9, 1),
      Rect.fromLTRB(22, 1, 30, 1),
      Rect.fromLTRB(41, 3, 41, 11),
      Rect.fromLTRB(30, 21, 38, 21),
      Rect.fromLTRB(9, 21, 17, 21),
      Rect.fromLTRB(1, 8, 1, 16),
    ]);
  });

  test('dashes by side start at the top or left of each side', () {
    expect(_dashes(bySide: true), const [
      Rect.fromLTRB(1, 1, 9, 1),
      Rect.fromLTRB(22, 1, 30, 1),
      Rect.fromLTRB(1, 21, 9, 21),
      Rect.fromLTRB(22, 21, 30, 21),
      Rect.fromLTRB(1, 1, 1, 9),
      Rect.fromLTRB(41, 1, 41, 9),
    ]);
  });
}
