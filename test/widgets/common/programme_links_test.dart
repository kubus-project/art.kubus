// Review round 1: links wrap, look like links and share one height.
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/widgets/common/programme_cover.dart';
import 'package:art_kubus/widgets/common/programme_detail_head.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:art_kubus/widgets/common/programme_place_row.dart';
import 'package:art_kubus/widgets/common/programme_source_credit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {double scale = 1, String locale = 'en'}) =>
    MaterialApp(
      locale: Locale(locale),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(splashFactory: InkSplash.splashFactory),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 21),
              child: SingleChildScrollView(child: child),
            ),
          ),
        ),
      ),
    );

final _credit = EventSourceAttribution.fromJson(const {
  'label': 'museum.example/programme/with/a/long/path/that/keeps/going',
  'sourceUrl': 'https://museum.example/a',
  'datasetUrl': 'https://museum.example/open-data',
  'license': 'ODbL-1.0',
  'licenseUrl': 'https://opendatacommons.org/licenses/odbl/1-0/',
});

void main() {
  for (final scale in [1.0, 1.3, 2.0]) {
    for (final locale in ['en', 'sl']) {
      testWidgets('6 source links wrap at 320, scale $scale, $locale',
          (tester) async {
        tester.view.physicalSize = const Size(320, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_host(
          ProgrammeSourceCredit(credit: _credit),
          scale: scale,
          locale: locale,
        ));
        expect(tester.takeException(), isNull);
        for (final text in tester.widgetList<Text>(find.byType(Text))) {
          expect(text.softWrap, isNot(false), reason: text.data);
          expect(text.maxLines, isNull, reason: text.data);
        }
        for (final box
            in tester.renderObjectList<RenderBox>(find.byType(Text))) {
          final left = box.localToGlobal(Offset.zero).dx;
          expect(left + box.size.width, lessThanOrEqualTo(299.01));
        }
      });
    }
  }

  testWidgets('13 licence line: 21 px apart, one height, links look like links',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(ProgrammeSourceCredit(
      credit: EventSourceAttribution.fromJson(const {
        'sourceUrl': 'https://a.example/',
        'label': 'a',
        'license': 'CC0',
      }),
    )));
    final entries =
        find.byKey(const ValueKey<String>('programme-credit-entry'));
    expect(entries, findsNWidgets(2));
    final first = tester.getRect(entries.at(0));
    final second = tester.getRect(entries.at(1));
    expect(second.left - first.right, 21);
    // Review finding 2: only an entry that can be pressed needs 44 px; a plain
    // label takes its own line.
    expect(first.height, 44);
    expect(second.height, 21);
    expect(tester.getRect(find.text('CC0')).top,
        tester.getRect(find.textContaining('a').first).top);
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('r3 a lone map action starts on the text edge at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(const ProgrammePlaceRow(
        name: '',
        opensVenue: false,
        mapAction:
            SizedBox(key: ValueKey<String>('map'), width: 80, height: 48),
      )));
      expect(tester.getRect(find.byKey(const ValueKey<String>('map'))).left,
          tester.getRect(find.byType(ProgrammePlaceRow)).left);
    });
  }

  testWidgets('r4 a map action that draws nothing adds no gap', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<double> height(Widget? action) async {
      await tester.pumpWidget(_host(ProgrammePlaceRow(
        name: 'Old mill',
        opensVenue: false,
        mapAction: action,
        mapActionWidth: 280,
      )));
      return tester.getSize(find.byType(ProgrammePlaceRow)).height;
    }

    final alone = await height(null);
    expect(await height(const SizedBox.shrink()), alone);
    expect(await height(const SizedBox(width: 80, height: 48)), alone + 56);
  });

  testWidgets('17 the venue link band hugs its text', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(ProgrammePlaceRow(
      name: 'Old mill',
      opensVenue: true,
      venueKey: const ValueKey<String>('venue'),
      onOpenVenue: () {},
    )));
    final button = tester.getRect(find.byKey(const ValueKey<String>('venue')));
    final text = tester.getRect(find.text('Old mill'));
    expect(button.left, text.left);
    expect(button.width, text.width + 8);
  });

  testWidgets('10 a long single word on the phone steps down to 34 first',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        _host(const ProgrammeRecordName('abcdefgh', desktop: false)));
    final title = tester.widget<KubusFamilyBrandText>(
      find.byType(KubusFamilyBrandText),
    );
    expect(title.style!.fontSize, 34);
    expect(find.text('abcdefgh'), findsOneWidget);
  });

  testWidgets('18 a failed photograph keeps the drawing and a named Retry',
      (tester) async {
    await tester.pumpWidget(_host(SizedBox(
      height: 300,
      child: ProgrammePhotoImage(
        imageUrl: 'https://photos.example/missing.jpg',
        fallback: const ColoredBox(
            key: ValueKey<String>('drawing'), color: Color(0xFF000000)),
        onImageSize: (_) {},
      ),
    )));
    for (var frame = 0; frame < 10; frame++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.byKey(const ValueKey<String>('drawing')), findsOneWidget);
    expect(find.text('The photo didn\u2019t load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
