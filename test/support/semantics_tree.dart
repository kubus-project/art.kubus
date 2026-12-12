import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The semantics nodes a screen reader is given, in tree order: merged and
/// invisible ones left out. Needs `tester.ensureSemantics()`.
List<SemanticsData> spokenNodes(WidgetTester tester) {
  final nodes = <SemanticsData>[];
  void walk(SemanticsNode node) {
    if (node.isInvisible) return;
    if (!node.isMergedIntoParent) nodes.add(node.getSemanticsData());
    node.visitChildren((child) {
      walk(child);
      return true;
    });
  }

  for (final view in tester.binding.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) walk(root);
  }
  return nodes;
}

/// The one spoken node whose label is, or matches, [label].
SemanticsData spokenNode(WidgetTester tester, Pattern label) {
  final all = spokenNodes(tester);
  final found = [
    for (final node in all)
      if (label is String
          ? node.label == label
          : label.allMatches(node.label).isNotEmpty)
        node,
  ];
  expect(found, hasLength(1),
      reason: 'nodes called "$label" in ${[for (final n in all) n.label]}');
  return found.single;
}

/// The node called [label] is the control itself: a button that holds the tap
/// and the keyboard focus, not a name beside an unnamed area.
SemanticsData expectSpokenButton(WidgetTester tester, Pattern label) {
  final node = spokenNode(tester, label);
  expect(node.flagsCollection.isButton, isTrue, reason: '"$label" is a button');
  expect(node.hasAction(SemanticsAction.tap), isTrue,
      reason: '"$label" holds the tap');
  expect(node.hasAction(SemanticsAction.focus), isTrue,
      reason: '"$label" takes the keyboard focus');
  return node;
}

/// What a screen reader says, in the order it says it: the name of every spoken
/// node that has one, parents before their children. [spokenNodes] is in tree
/// order instead, which is not the reading order.
List<String> readingOrder(WidgetTester tester) {
  final names = <String>[];
  void walk(SemanticsNode node) {
    if (node.isInvisible) return;
    if (!node.isMergedIntoParent) {
      final data = node.getSemanticsData();
      final name = data.label.isEmpty ? data.tooltip : data.label;
      if (name.trim().isNotEmpty) names.add(name);
    }
    node
        .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
        .forEach(walk);
  }

  for (final view in tester.binding.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) walk(root);
  }
  return names;
}

/// Presses Tab [presses] times and gives the name of what holds the focus after
/// each: an empty name is a stop nobody can tell.
Future<List<String>> tabOrder(WidgetTester tester, int presses) async {
  final names = <String>[];
  for (var i = 0; i < presses; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final focused = [
      for (final node in spokenNodes(tester))
        if (node.flagsCollection.isFocused == Tristate.isTrue) node,
    ];
    names.add(focused.isEmpty
        ? ''
        : focused.last.label.isEmpty
            ? focused.last.tooltip
            : focused.last.label);
  }
  return names;
}

/// [names] are all in [order], one after the other.
void expectInOrder(List<String> order, List<Pattern> names) {
  var from = -1;
  for (final name in names) {
    final at = order.indexWhere(
        (said) =>
            name is String ? said == name : name.allMatches(said).isNotEmpty,
        from + 1);
    expect(at, greaterThan(from), reason: '"$name" in its place in $order');
    from = at;
  }
}

/// No control is left without a name: every node with a tap says something. A
/// value is not a name: a field that holds "mu" still has to say what it is.
void expectNoUnnamedControl(WidgetTester tester) {
  for (final node in spokenNodes(tester)) {
    if (!node.hasAction(SemanticsAction.tap)) continue;
    expect('${node.label}${node.tooltip}'.trim(), isNotEmpty,
        reason: 'an unnamed control at ${node.rect}');
  }
}
