import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/community/community_post_token_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // V3 point 6: the gap follows the words; a short tag is as narrow as its
  // word and is still pressed across 44 px.
  testWidgets('a short tag is not widened and keeps its press room',
      (tester) async {
    var tapped = 0;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: [KubusColorRoles.light]),
      home: Scaffold(
        body: Center(
          child: Wrap(spacing: 12, children: [
            for (final label in ['#a', '#b', '#muralpainting'])
              CommunityPostTokenChip(label: label, onTap: () => tapped++),
          ]),
        ),
      ),
    ));
    Rect chip(int index) =>
        tester.getRect(find.byType(CommunityPostTokenChip).at(index));
    expect(chip(0).width, lessThan(44));
    expect(chip(0).height, greaterThanOrEqualTo(44));
    expect(chip(1).left - chip(0).right, 12);
    // Beside the drawn word, on either side, still its own.
    await tester.tapAt(Offset(chip(1).left - 3, chip(1).center.dy));
    await tester.tapAt(Offset(chip(1).right + 3, chip(1).center.dy));
    expect(tapped, 2);
  });

  testWidgets('beside a short tag the visible edge of its neighbour is its own',
      (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: [KubusColorRoles.light]),
      home: Scaffold(
        body: Center(
          // The full line, as on the post card.
          child: SizedBox(
            width: 300,
            child: Wrap(spacing: KubusSpacing.sm, children: [
              for (final label in ['#a', '#b'])
                CommunityPostTokenChip(
                    label: label, onTap: () => opened.add(label)),
            ]),
          ),
        ),
      ),
    ));
    Rect chip(int index) =>
        tester.getRect(find.byType(CommunityPostTokenChip).at(index));
    await tester.tapAt(Offset(chip(0).right - 1, chip(0).center.dy));
    await tester.tapAt(Offset(chip(0).right + 2, chip(0).center.dy));
    await tester.tapAt(Offset(chip(1).left - 2, chip(1).center.dy));
    await tester.tapAt(Offset(chip(1).right + 3, chip(1).center.dy));
    expect(opened, ['#a', '#a', '#b', '#b']);
  });

  testWidgets('a post tag draws the family name bold italic', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: CommunityPostTokenChip(label: '#art.kubus'),
      ),
    ));

    final rich = tester.widget<RichText>(find.byType(RichText).first);
    final familyNames = <TextSpan>[];
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.text == 'kubus') familyNames.add(span);
      return true;
    });
    expect(rich.text.toPlainText(), '#art.kubus');
    expect(familyNames, hasLength(1));
    expect(familyNames.single.style?.fontStyle, FontStyle.italic);
    expect(familyNames.single.style?.fontWeight, FontWeight.w800);
  });
}
