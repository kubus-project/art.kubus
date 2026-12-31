import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/introduction/profile_page.dart';
import 'package:art_kubus/screens/introduction/you_page.dart';
import 'package:art_kubus/widgets/common/kubus_whole_words.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/introduction_page_fixtures.dart';
import '../../support/qa_font_loader.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  required Size size,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final themes = ThemeProvider();
  addTearDown(themes.dispose);
  final locales = LocaleProvider();
  addTearDown(locales.dispose);
  await locales.initialize(overrideLanguageCode: 'sl');
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: themes),
        ChangeNotifierProvider<LocaleProvider>.value(value: locales),
      ],
      child: MaterialApp(
        locale: const Locale('sl'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: themes.lightTheme,
        builder: (context, content) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: content!,
        ),
        home: page,
      ),
    ),
  );
  await tester.pump();
}

/// No word of [words] is broken: the widest one has room on its line.
void _expectWholeWords(WidgetTester tester, String words) {
  final finder =
      find.descendant(of: find.text(words), matching: find.byType(RichText));
  final paragraph = tester.renderObject<RenderParagraph>(finder);
  final style = (paragraph.text as TextSpan).style!;
  expect(
    kubusWidestWord(tester.element(finder), words, style),
    lessThanOrEqualTo(paragraph.constraints.maxWidth),
    reason: words,
  );
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final (width, scale) in const [
    (375.0, 1.0),
    (390.0, 1.0),
    (402.0, 1.0),
    (390.0, 1.15),
    (390.0, 1.4),
  ]) {
    testWidgets('the three choices keep their words whole at $width, $scale',
        (tester) async {
      await _pump(
        tester,
        YouPage(
          title: 'Ti',
          groupLabel: 'Izberi, kako sodeluješ',
          choices: introductionChoices('sl'),
          selectedId: 'show',
          settingsNote: 'To lahko spremeniš v Nastavitvah.',
          requiredReason: 'Za nadaljevanje izberi eno možnost.',
          continueLabel: 'Nadaljuj',
          saveFailureFallback: 'Izbire ni bilo mogoče shraniti.',
          onSelectionChanged: (_) {},
          onContinue: () async => null,
        ),
        size: Size(width, 844),
        textScale: scale,
      );
      for (final words in const ['Gledam', 'Ustvarjam', 'Razstavljam']) {
        _expectWholeWords(tester, words);
      }
      final sizes = {
        for (final words in const ['Gledam', 'Ustvarjam', 'Razstavljam'])
          tester.widget<Text>(find.text(words)).style!.fontSize,
      };
      expect(sizes, hasLength(1), reason: 'the three titles keep one size');
    });
  }

  for (final width in const [360.0, 390.0]) {
    testWidgets('the photo link keeps its words whole at $width, 200 percent',
        (tester) async {
      await _pump(
        tester,
        introductionProfile('sl', kind: IntroductionProfileKind.artist),
        size: Size(width, 844),
        textScale: 2,
      );
      _expectWholeWords(tester, 'Dodaj fotografijo');
      expect(tester.takeException(), isNull);
    });
  }
}
