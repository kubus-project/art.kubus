import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The controls whose hover, press and keyboard marks nobody sees: they are
/// painted on the nearest [Material], and an opaque ground stands between.
List<String> coveredMarks(WidgetTester tester) => [
      for (final control in tester.elementList(
          find.byWidgetPredicate((w) => w is InkResponse && w.onTap != null)))
        if (_covered(control)) '${control.widget.key ?? control.widget}',
    ];

bool _covered(Element control) {
  var covered = false;
  control.visitAncestorElements((above) {
    final widget = above.widget;
    if (widget is Material) return false;
    if (widget is ColoredBox && widget.color.a > 0.9) covered = true;
    return !covered;
  });
  return covered;
}
