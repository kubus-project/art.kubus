import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/isometric_pulse.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Finds [words] as a visitor reads them: in a text, or in a title drawn from
/// squares, which holds its word without a text widget.
Finder saidOnPage(String words) => find.byWidgetPredicate((widget) {
      if (widget is KubusSquareTitle) return widget.title.contains(words);
      if (widget is Text) {
        return (widget.data ?? widget.textSpan?.toPlainText() ?? '')
            .contains(words);
      }
      return false;
    }, description: 'the words "$words" in a text or a square title');

/// Where each unique title, text and named control stands, and how wide it is.
/// Words that appear more than once are left out: they cannot be told apart.
Map<String, ({double left, double width})> columnsOf(
  WidgetTester tester,
  Finder page, {
  required String pageName,
  required String stateName,
  required Finder stateAnchor,
}) {
  expect(stateAnchor, findsWidgets,
      reason: '$pageName ($stateName) has its expected content');
  final seen = <String, List<({double left, double width})>>{};
  void add(String name, Finder what) {
    for (final element in what.evaluate()) {
      final box = element.renderObject;
      if (box is! RenderBox || !box.hasSize) continue;
      seen.putIfAbsent(name, () => <({double left, double width})>[]).add((
        left: box.localToGlobal(Offset.zero).dx,
        width: box.size.width,
      ));
    }
  }

  Finder within(Type type) =>
      find.descendant(of: page, matching: find.byType(type));
  add('the title', within(KubusSquareTitle));
  add('the loading sign', within(IsometricPulse));
  for (final element in within(Text).evaluate()) {
    final text = element.widget as Text;
    final words = text.data ?? text.textSpan?.toPlainText() ?? '';
    if (words.trim().isNotEmpty) add('"$words"', find.byWidget(text));
  }
  for (final element in within(Tooltip).evaluate()) {
    final tooltip = element.widget as Tooltip;
    add('the control ${tooltip.message}', find.byWidget(tooltip));
  }
  return <String, ({double left, double width})>{
    for (final MapEntry(:key, :value) in seen.entries)
      for (var index = 0; index < value.length; index++)
        '$key [${index + 1}]': value[index],
  };
}

/// The page of a wider window is the page at 1440, centred: everything on it
/// moved to the right by the same [step].
void expectCentred(
  Map<String, ({double left, double width})> drawn,
  Map<String, ({double left, double width})> wide,
  double step, {
  required String pageName,
  required String stateName,
  bool commonOnly = false,
  Set<String> requiredCommonKeys = const <String>{},
  String? reason,
}) {
  final name = '$pageName ($stateName)';
  if (!commonOnly) {
    final missing = drawn.keys.where((key) => !wide.containsKey(key)).toList();
    final extra = wide.keys.where((key) => !drawn.containsKey(key)).toList();
    expect(missing, isEmpty, reason: '${reason ?? name}: elements disappeared');
    expect(extra, isEmpty, reason: '${reason ?? name}: elements appeared');
  }
  final common = drawn.keys.where(wide.containsKey).toSet();
  expect(common, isNotEmpty, reason: '${reason ?? name}: no measured content');
  expect(common.containsAll(requiredCommonKeys), isTrue,
      reason: '${reason ?? name}: required content is not common');
  for (final key in common) {
    final value = drawn[key]!;
    final now = wide[key]!;
    expect(now.left, closeTo(value.left + step, .6),
        reason: '${reason ?? name}: $key left edge');
    expect(now.width, closeTo(value.width, .6),
        reason: '${reason ?? name}: $key width');
  }
}
