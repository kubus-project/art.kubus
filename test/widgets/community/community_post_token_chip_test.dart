import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/community/community_post_token_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color a, Color b) {
  final values = [a.computeLuminance(), b.computeLuminance()]..sort();
  return (values.last + 0.05) / (values.first + 0.05);
}

void main() {
  // V3 point 6: the gap follows the words; a short tag is as narrow as its
  // word and is still pressed across 44 px.
  testWidgets('a short flat tag is not widened and keeps its press room',
      (tester) async {
    var tapped = 0;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: [KubusColorRoles.light]),
      home: Scaffold(
        body: Center(
          child: Wrap(spacing: 12, children: [
            for (final label in ['#a', '#b', '#muralpainting'])
              CommunityPostTokenChip(
                  flat: true, label: label, onTap: () => tapped++),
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
                    flat: true, label: label, onTap: () => opened.add(label)),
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

  for (final roles in [KubusColorRoles.light, KubusColorRoles.dark]) {
    testWidgets('hashtag remains readable and navigable on ${roles.surface}',
        (tester) async {
      var tapped = 0;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: [roles]),
        home: Scaffold(
          body: CommunityPostTokenChip(
            label: '#Art',
            onTap: () => tapped++,
          ),
        ),
      ));
      final text = tester.widget<Text>(find.text('#Art'));
      final ink = tester.widget<Ink>(find.byType(Ink));
      final fill = (ink.decoration! as BoxDecoration).color!;
      final control = tester.widget<InkWell>(find.byType(InkWell));
      for (final background in [
        fill,
        Color.alphaBlend(control.hoverColor!, fill),
        Color.alphaBlend(control.focusColor!, fill),
      ]) {
        expect(contrast(text.style!.color!, background),
            greaterThanOrEqualTo(4.5));
      }
      await tester.tap(find.text('#Art'));
      expect(tapped, 1);
    });

    testWidgets(
        'a static chip keeps its fill above an opaque card on ${roles.surface}',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: [roles]),
        home: Scaffold(
          body: Container(
            color: roles.surface,
            child: const CommunityPostTokenChip(label: '#Art'),
          ),
        ),
      ));
      // Ink would paint on the Scaffold's Material, behind the card above.
      expect(find.byType(Ink), findsNothing);
      final decorated = tester.widgetList<Container>(find.descendant(
        of: find.byType(CommunityPostTokenChip),
        matching: find.byType(Container),
      ));
      expect(
        decorated.any((box) =>
            (box.decoration as BoxDecoration?)?.color == roles.surfaceRaised),
        isTrue,
      );
    });
  }
}
