import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// The type family of each run of text the one line [finder] finds is drawn in.
Map<String, String?> drawnFamilies(WidgetTester tester, Finder finder) {
  final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: finder, matching: find.byType(RichText)));
  final families = <String, String?>{};
  void walk(InlineSpan span, String? inherited) {
    if (span is! TextSpan) return;
    final family = span.style?.fontFamily ?? inherited;
    if (span.text != null) families[span.text!] = family;
    for (final child in span.children ?? const <InlineSpan>[]) {
      walk(child, family);
    }
  }

  walk(paragraph.text, null);
  return families;
}
