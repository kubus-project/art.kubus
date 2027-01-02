import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_whole_words.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/common/kubus_dropdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/qa_font_loader.dart';

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets('a narrow phone list title keeps its longest word whole',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const title = 'Supercalifragilistic';
    const width = 150.0;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(extensions: const [KubusColorRoles.light]),
      home: const Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: HomeHeading(title)),
        ),
      ),
    ));

    final heading = tester.widget<KubusFamilyBrandText>(
      find.descendant(
        of: find.byType(HomeHeading),
        matching: find.byType(KubusFamilyBrandText),
      ),
    );
    final context = tester.element(find.byType(HomeHeading));
    final fittedSize = heading.style!.fontSize!;
    expect(fittedSize, greaterThanOrEqualTo(15));
    expect(
      fittedSize,
      lessThan(KubusFamilyType.of(context).subheading.fontSize!),
    );
    expect(
      kubusWidestWord(context, title, heading.style!),
      lessThanOrEqualTo(width),
    );
  });

  testWidgets('a title on two lines keeps the height of its row',
      (tester) async {
    tester.view.physicalSize = const Size(700, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(extensions: const [KubusColorRoles.light]),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 437,
            child: Column(children: [
              HomeRow(HomeEntry('RoboShow', () {},
                  glyph: KubusGlyph.event, detail: 'Ars Electronica Center')),
              HomeRow(HomeEntry('Alicia Viebrock: Magnets in the sun', () {},
                  glyph: KubusGlyph.exhibition,
                  detail: 'Galerie Lisa Kandlhofer')),
            ]),
          ),
        ),
      ),
    ));
    final title = tester.getSize(
        find.text('Alicia Viebrock: Magnets in the sun', findRichText: true));
    expect(title.height, 42, reason: 'the second title stands on two lines');
    expect(tester.getSize(find.byType(HomeRow).at(1)).height,
        tester.getSize(find.byType(HomeRow).at(0)).height);
  });

  for (final width in const [318.0, 348.0]) {
    testWidgets('a long word on Home is parted, never made smaller, at $width',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const titles = [
        'RoboShow',
        'Highlightführung',
        'Jules Carlito Beurrier-Loncan: Lannwit',
      ];
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeData(extensions: const [KubusColorRoles.light]),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: HomeGallery('More events', [
                for (final title in titles) HomeEntry(title, () {}),
              ]),
            ),
          ),
        ),
      ));
      final names = tester
          .widgetList<KubusFamilyBrandText>(find.byType(KubusFamilyBrandText))
          .where((text) => titles.contains(text.semanticsLabel))
          .toList();
      expect(names, hasLength(3));
      for (final name in names) {
        expect(name.style!.fontSize, 15);
        for (final line in name.data.split(RegExp(r'[\s\u200b]+|(?<=-)'))) {
          expect(
              kubusWidestWord(
                  tester.element(find.byWidget(name)), line, name.style!),
              lessThanOrEqualTo((width - 26) / 3));
        }
      }
      expect(names[1].data, 'Highlightfüh-\u200brung');
      expect(names[2].data, titles[2], reason: 'its own hyphen is enough');
    });
  }

  testWidgets('a word is parted only where a syllable begins', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox));
    const style = TextStyle(fontSize: 15, fontFamily: 'Sofia Sans');
    String at(String text, double width) =>
        kubusHyphenated(context, text, style, width);
    expect(at('Umetnost', 200), 'Umetnost');
    for (final (word, halves) in [
      ('Kunsthistorisches', ['Kunsthistori-', 'sches']),
      ('Razstavišče', ['Razsta-', 'višče']),
    ]) {
      final width = kubusWidestWord(context, halves.first, style) + .5;
      expect(at(word, width), halves.join('\u200b'));
    }
    // Nothing to say where a syllable would begin: the word is left alone.
    expect(at('1234567890', 30), '1234567890');
  });

  testWidgets('gallery count keeps its natural one-line width', (tester) async {
    tester.view.physicalSize = const Size(390, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(extensions: const [KubusColorRoles.light]),
      home: const Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 280,
            child: HomeHeading.panel(
              'Gallery',
              trailing: Text('7 photographs'),
            ),
          ),
        ),
      ),
    ));

    final count = find.text('7 photographs');
    expect(count, findsOneWidget);
    final countRect = tester.getRect(count);
    expect(countRect.width, greaterThan(48));
    expect(countRect.height, lessThanOrEqualTo(22));
    expect(tester.takeException(), isNull);
  });

  testWidgets('period menu keeps the selected label and disclosure together',
      (tester) async {
    tester.view.physicalSize = const Size(390, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const label = 'Previous thirty days';
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(extensions: const [KubusColorRoles.light]),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 280,
            child: HomeHeading.panel(
              'Events',
              trailing: KubusDropdown<String>(
                value: label,
                icon: const SizedBox.shrink(),
                selectedItemBuilder: (_) => const [
                  HomeChoiceLabel(label, selected: true, disclosure: true),
                ],
                items: const [
                  DropdownMenuItem(value: label, child: Text(label))
                ],
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    ));

    final menu = find.byType(KubusDropdown<String>);
    expect(menu, findsOneWidget);
    expect(tester.getSize(menu).width, greaterThan(48));
    expect(find.text(label), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'gallery count and period stay on one line in English and Slovene at 1x and 2x',
      (tester) async {
    tester.view.physicalSize = const Size(390, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      for (final scale in const <double>[1, 2]) {
        await tester.pumpWidget(MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: ThemeData(extensions: const [KubusColorRoles.light]),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Builder(builder: (context) {
            final l10n = AppLocalizations.of(context)!;
            final count = l10n.workPhotoCount(7);
            final period = l10n.reachPeriod90d;
            return Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 280,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      HomeHeading.panel(
                        l10n.galleryTitle,
                        // The app's own type: the default one is a system
                        // font, which not every machine has.
                        trailing: Text(count,
                            style: KubusFamilyType.of(context).small),
                      ),
                      HomeHeading.panel(
                        'Events',
                        trailing: KubusDropdown<String>(
                          value: period,
                          icon: const SizedBox.shrink(),
                          selectedItemBuilder: (_) => [
                            HomeChoiceLabel(
                              period,
                              selected: true,
                              disclosure: true,
                            ),
                          ],
                          items: [
                            DropdownMenuItem(
                              value: period,
                              child: Text(period),
                            ),
                          ],
                          onChanged: (_) {},
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ));

        final l10n = lookupAppLocalizations(locale);
        final count = find.text(l10n.workPhotoCount(7));
        final period = find.text(l10n.reachPeriod90d);
        expect(count, findsOneWidget, reason: '${locale.languageCode} x$scale');
        expect(period, findsOneWidget,
            reason: '${locale.languageCode} x$scale');
        expect(_textHasOneLine(tester, count), isTrue,
            reason: '${locale.languageCode} x$scale gallery count');
        expect(_textHasOneLine(tester, period), isTrue,
            reason: '${locale.languageCode} x$scale period');
        expect(tester.takeException(), isNull);
      }
    }
  });

  for (final (label, windowWidth) in const <(String, double)>[
    ('320 phone', 320),
    ('390 phone', 390),
    ('761 reading', 761),
    ('768 reading', 768),
  ]) {
    for (final scale in const <double>[1, 1.3, 2]) {
      testWidgets('headings give the action room first at $label x$scale',
          (tester) async {
        tester.view.physicalSize = Size(windowWidth, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final contentWidth = windowWidth - KubusSpace.s21 * 2;
        await tester.pumpWidget(MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: ThemeData(extensions: const [KubusColorRoles.light]),
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(windowWidth, 844),
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: contentWidth,
                  child: HomeGrid(
                    [
                      SizedBox(
                        key: const ValueKey<String>('institutions-heading-box'),
                        child: HomeHeading(
                          'Institutions',
                          action: 'All',
                          press: () {},
                        ),
                      ),
                      SizedBox(
                        key:
                            const ValueKey<String>('collaborators-heading-box'),
                        child: HomeHeading.panel(
                          'Collaborators',
                          press: () {},
                          trailing: const SizedBox.square(
                            key: ValueKey<String>(
                                'collaborator-heading-control'),
                            dimension: 48,
                          ),
                        ),
                      ),
                    ],
                    count: 2,
                    minimum: 340,
                    gap: KubusSpace.s21,
                    rowGap: KubusSpace.s34,
                  ),
                ),
              ),
            ),
          ),
        ));

        final firstHeading =
            find.byKey(const ValueKey<String>('institutions-heading-box'));
        final secondHeading =
            find.byKey(const ValueKey<String>('collaborators-heading-box'));
        final columns =
            ((contentWidth + KubusSpace.s21) / (scale * 340 + KubusSpace.s21))
                .floor()
                .clamp(1, 2);
        expect(
          tester.getTopLeft(firstHeading).dx ==
              tester.getTopLeft(secondHeading).dx,
          columns == 1,
          reason: 'the real Home grid reflows for $label x$scale',
        );

        for (final title in const <String>['Institutions', 'Collaborators']) {
          final pageHeading = find.byKey(ValueKey<String>(
              title == 'Institutions'
                  ? 'institutions-heading-box'
                  : 'collaborators-heading-box'));
          final painted = find.descendant(
            of: pageHeading,
            matching: find.byType(KubusFamilyBrandText),
          );
          expect(painted, findsOneWidget);
          final style = tester.widget<KubusFamilyBrandText>(painted).style!;
          expect(style.fontSize, greaterThanOrEqualTo(15));
          final titleText = find
              .descendant(
                of: pageHeading,
                matching: find.byType(RichText),
              )
              .first;
          final titleRect = tester.getRect(titleText);
          final headingBox = tester.getRect(pageHeading);
          final control = title == 'Institutions'
              ? find.descendant(of: pageHeading, matching: find.text('All'))
              : find.byKey(
                  const ValueKey<String>('collaborator-heading-control'));
          final controlRect = tester.getRect(control);
          final availableForWord = controlRect.top >= titleRect.bottom
              ? headingBox.width
              : controlRect.left - headingBox.left - KubusSpace.s13;
          expect(
            kubusWidestWord(tester.element(painted), title, style),
            lessThanOrEqualTo(availableForWord + 1),
          );
          expect(
            controlRect.top >= titleRect.bottom ||
                controlRect.left >= headingBox.left + titleRect.width,
            isTrue,
            reason: '$title and its control must not share a broken word line',
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}

bool _textHasOneLine(WidgetTester tester, Finder finder) {
  final context = tester.element(finder);
  final text = tester.widget<Text>(finder);
  final painter = TextPainter(
    text: TextSpan(
      text: text.data ?? text.textSpan?.toPlainText(),
      style: DefaultTextStyle.of(context).style.merge(text.style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: tester.getSize(finder).width);
  final result = painter.computeLineMetrics().length == 1;
  painter.dispose();
  return result;
}
