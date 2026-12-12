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

  testWidgets(
      'a descending title falls at thirty degrees, starts at the top and '
      'reserves its whole drop; the default title is unchanged',
      (tester) async {
    Future<void> pump({required bool descending}) => tester.pumpWidget(
          MaterialApp(
            home: Align(
              alignment: Alignment.topLeft,
              child: KubusSquareTitle(
                title: 'A',
                stopColor: Colors.purple,
                maxWidth: 400,
                descending: descending,
              ),
            ),
          ),
        );

    await pump(descending: true);
    final title = find.byType(KubusSquareTitle);
    final transform = tester.widget<Transform>(
        find.descendant(of: title, matching: find.byType(Transform)));
    final origin = MatrixUtils.transformPoint(transform.transform, Offset.zero);
    final end =
        MatrixUtils.transformPoint(transform.transform, const Offset(96, 0));
    // Falls to the right (positive dy), where the default title rises.
    expect((end - origin).dy / (end - origin).dx,
        closeTo(math.tan(math.pi / 6), 0.000001));
    final reservation =
        find.byKey(const ValueKey<String>('kubus_square_title_reservation'));
    final size = tester.getSize(reservation);
    // The text sits at the top of the box and the box holds the whole drop:
    // line height plus the ink's width (the span less its 42 px of trailing
    // advance) * tan(30 degrees).
    final text = find.descendant(of: title, matching: find.byType(Text).first);
    expect(tester.getTopLeft(text.first).dy,
        closeTo(tester.getTopLeft(reservation).dy, 0.001));
    final lineHeight = tester.getSize(text.first).height;
    expect(size.height,
        closeTo(lineHeight + (size.width - 42) * math.tan(math.pi / 6), 0.5));

    // The default path still rises: the text sits at the bottom of its box.
    await pump(descending: false);
    final defaultReservation =
        find.byKey(const ValueKey<String>('kubus_square_title_reservation'));
    final defaultText = find.descendant(
        of: find.byType(KubusSquareTitle), matching: find.byType(Text).first);
    expect(tester.getTopLeft(defaultText.first).dy,
        greaterThan(tester.getTopLeft(defaultReservation).dy));
  });
}
