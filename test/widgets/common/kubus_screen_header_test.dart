import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_screen_header.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('family brand span styles only standalone kubus words', () {
    const copy = 'art.kubus | kubus Node | kubus | kubus2 | package_kubus';
    const headingStyle = TextStyle(
      fontWeight: FontWeight.w700,
      fontStyle: FontStyle.italic,
    );
    final span = KubusFamilyBrandText.span(copy, style: headingStyle);
    final emphasized = span.children!
        .whereType<TextSpan>()
        .where((part) => part.style?.fontWeight == FontWeight.w800)
        .toList();
    final artPrefix = span.children!.whereType<TextSpan>().singleWhere(
          (part) => part.text == 'art.',
        );
    final nodeSuffix = span.children!.whereType<TextSpan>().singleWhere(
          (part) => part.text == ' Node',
        );

    expect(span.toPlainText(), copy);
    expect(emphasized.map((part) => part.text), ['kubus', 'kubus', 'kubus']);
    expect(
      emphasized.every((part) => part.style?.fontStyle == FontStyle.italic),
      isTrue,
    );
    expect(artPrefix.style?.fontWeight, FontWeight.w400);
    expect(artPrefix.style?.fontStyle, FontStyle.normal);
    expect(nodeSuffix.style?.fontWeight, FontWeight.w400);
    expect(nodeSuffix.style?.fontStyle, FontStyle.normal);
    expect(span.style, headingStyle);
    expect(KubusFamilyBrandText.containsBrandToken('kubus-node'), isFalse);
    expect(KubusFamilyBrandText.containsBrandToken('art.kubus'), isTrue);
  });

  testWidgets('family brand text exposes one complete accessible phrase',
      (tester) async {
    const copy = 'art.kubus | kubus Node | kubus-node';
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: KubusFamilyBrandText(copy)),
      ),
    );

    expect(
      tester.getSemantics(find.byType(KubusFamilyBrandText)).label,
      copy,
    );
    semantics.dispose();
  });

  testWidgets('KubusHeaderText uses section sizing', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: KubusHeaderText(
            title: 'Section Title',
            subtitle: 'Section Subtitle',
          ),
        ),
      ),
    );

    final title = tester.widget<Text>(find.text('Section Title'));
    final subtitle = tester.widget<Text>(find.text('Section Subtitle'));

    expect(title.style?.fontSize, KubusHeaderMetrics.sectionTitle);
    expect(subtitle.style?.fontSize, KubusHeaderMetrics.sectionSubtitle);
    expect(title.maxLines, 1);
  });

  testWidgets(
      'KubusHeaderText allows at most two lines for narrow section headers',
      (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(size: Size(200, 800)),
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 180,
              child: KubusHeaderText(
                title: 'Very Long Compact Section Header Title',
              ),
            ),
          ),
        ),
      ),
    );

    final title = tester
        .widget<Text>(find.text('Very Long Compact Section Header Title'));

    expect(title.maxLines, 2);
  });

  testWidgets('a header title without the name is one plain run',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              KubusHeaderText(title: 'Community Overview'),
              KubusHeaderText(title: 'art.kubus'),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Community Overview'), findsOneWidget);
    final branded = tester
        .widgetList<RichText>(find.byType(RichText))
        .firstWhere((r) => r.text.toPlainText() == 'art.kubus');
    var emphasised = false;
    branded.text.visitChildren((span) {
      if (span is TextSpan && span.style?.fontWeight == FontWeight.w800) {
        emphasised = true;
      }
      return true;
    });
    expect(emphasised, isTrue);
  });

  test('family brand span leaves hosts, package ids and paths plain', () {
    for (final plain in const [
      'art.kubus.site',
      'https://art.kubus.site/app',
      'com.kubus.app',
      'www.kubus.site',
      'api/kubus/v1',
      'support@kubus.site',
    ]) {
      expect(
        KubusFamilyBrandText.containsBrandToken(plain),
        isFalse,
        reason: plain,
      );
      expect(KubusFamilyBrandText.span(plain).toPlainText(), plain);
    }
    // A sentence-ending full stop does not make the brand a host name.
    expect(KubusFamilyBrandText.containsBrandToken('Join art.kubus.'), isTrue);
    expect(KubusFamilyBrandText.containsBrandToken('Open kubus Node'), isTrue);
  });

  test('family brand matcher table preserves only intended name letters', () {
    const cases = <(String, List<String>)>[
      ('a greeting', <String>[]),
      ('kubus starts here', <String>['kubus']),
      ('we use kubus', <String>['kubus']),
      ('(kubus), KUBUS!', <String>['kubus', 'KUBUS']),
      ('KUBUS', <String>['KUBUS']),
      (
        'kubusa kubusu kubusom kubusi kubusov kubuse kubusih',
        <String>[
          'kubus',
          'kubus',
          'kubus',
          'kubus',
          'kubus',
          'kubus',
          'kubus',
        ],
      ),
      ('art.kubus.site node.kubus.site', <String>[]),
      // A handle stays as it is written; a tag names kubus (N217).
      ('@kubus #kubus', <String>['kubus']),
      ('team@kubus.site', <String>[]),
      (
        'art.kubus, node.kubus and kubus',
        <String>['kubus', 'kubus', 'kubus'],
      ),
      ('kubuspark kubus-node', <String>[]),
    ];

    for (final (copy, expected) in cases) {
      final matches = KubusFamilyBrandText.styledRanges(copy)
          .map((range) => copy.substring(range.start, range.end))
          .toList();
      expect(matches, expected, reason: copy);
      expect(KubusFamilyBrandText.span(copy).toPlainText(), copy);
    }
  });
}
