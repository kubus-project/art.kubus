import 'dart:math' as math;

import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a square title paints the same thirty-degree ramp it reserves',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Center(
            child: KubusSquareTitle(
      title: 'A',
      stopColor: Colors.purple,
    ))));
    final title = find.byType(KubusSquareTitle);
    final transform = tester.widget<Transform>(
        find.descendant(of: title, matching: find.byType(Transform)));
    final origin = MatrixUtils.transformPoint(transform.transform, Offset.zero);
    final end =
        MatrixUtils.transformPoint(transform.transform, const Offset(96, 0));
    expect((end - origin).dy / (end - origin).dx,
        closeTo(-math.tan(math.pi / 6), 0.000001));
  });
}
