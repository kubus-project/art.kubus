import 'package:flutter/semantics.dart';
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

/// No control is left without a name: every node with a tap says something.
void expectNoUnnamedControl(WidgetTester tester) {
  for (final node in spokenNodes(tester)) {
    if (!node.hasAction(SemanticsAction.tap)) continue;
    expect('${node.label}${node.tooltip}${node.value}'.trim(), isNotEmpty,
        reason: 'an unnamed control at ${node.rect}');
  }
}
