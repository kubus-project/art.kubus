import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/introduction/hello_page.dart';
import 'package:art_kubus/widgets/auth_entry_shell.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/introduction_page_fixtures.dart';
import '../../support/qa_font_loader.dart';

/// The first page (V1 points 12 to 15), measured with the real fonts.
Future<void> _pump(WidgetTester tester, Size size, String locale,
    {Widget? home}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final themes = ThemeProvider();
  addTearDown(themes.dispose);
  final locales = LocaleProvider();
  addTearDown(locales.dispose);
  await locales.initialize(overrideLanguageCode: locale);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>.value(value: themes),
      ChangeNotifierProvider<LocaleProvider>.value(value: locales),
    ],
    child: MaterialApp(
      locale: Locale(locale),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: themes.lightTheme,
      home:
          home ?? introductionPageFixtures(locale).whereType<HelloPage>().first,
    ),
  ));
  await tester.pump(const Duration(seconds: 1));
}

String _make(String locale) =>
    locale == 'sl' ? 'Ustvari račun' : 'Make an account';
String _closing(String locale) => locale == 'sl'
    ? 'Zapiraš račun? Poglej, kako daleč je'
    : 'Closing an account? See how far along it is';

Finder _headline(String locale) => find.byWidgetPredicate((widget) =>
    widget is Text &&
    (widget.data ?? '')
        .startsWith(locale == 'sl' ? 'Umetnost je' : 'Art is everywhere.'));

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final locale in const ['en', 'sl']) {
    testWidgets('390 x 844 $locale: the button and every link are on screen',
        (tester) async {
      await _pump(tester, const Size(390, 844), locale);
      expect(tester.getRect(find.text(_closing(locale))).bottom,
          lessThanOrEqualTo(844));
      expect(tester.getRect(find.byType(KubusSquareTitle)).top, lessThan(90));
    });

    testWidgets('360 x 669 $locale: the button is on the first screen',
        (tester) async {
      await _pump(tester, const Size(360, 669), locale);
      expect(tester.getRect(find.text(_make(locale))).bottom,
          lessThanOrEqualTo(669 - 13));
    });

    for (final size in const [
      Size(390, 844),
      Size(768, 1024),
      Size(834, 1112)
    ]) {
      testWidgets('${size.width} $locale: one thought per line',
          (tester) async {
        await _pump(tester, size, locale);
        final text = tester.widget<Text>(_headline(locale));
        expect(text.data!.split('\n'), hasLength(3));
        final box = tester.getRect(_headline(locale));
        final line = text.style!.fontSize! * text.style!.height!;
        expect(box.height, closeTo(3 * line, 2), reason: 'no line wraps');
      });
    }

    testWidgets('360 x 669 $locale: the corner icons never cross the words',
        (tester) async {
      await _pump(tester, const Size(360, 669), locale);
      final icons = [KubusGlyph.globe, KubusGlyph.dark];
      final page = tester.state<ScrollableState>(find.byType(Scrollable).first);
      final end = page.position.maxScrollExtent;
      expect(end, greaterThan(0));
      for (var at = 0.0; at <= end; at += 8) {
        page.position.jumpTo(at);
        await tester.pump();
        for (final glyph in icons) {
          final icon = find.byWidgetPredicate(
              (widget) => widget is KubusIcon && widget.glyph == glyph);
          expect(icon, findsOneWidget);
          expect(
              tester.getRect(icon).overlaps(tester.getRect(_headline(locale))),
              isFalse,
              reason: 'scrolled $at');
        }
      }
    });
  }

  testWidgets('the account closure link appears in both layouts',
      (tester) async {
    final page = introductionPageFixtures('en').whereType<HelloPage>().single;
    for (final size in const [Size(390, 844), Size(1024, 1200)]) {
      await _pump(tester, size, 'en', home: page);
      expect(find.text(page.accountClosureLabel), findsOneWidget);
    }
  });

  for (final (width, edge) in const [
    (360.0, 21.0),
    (390.0, 21.0),
    (834.0, 40.0)
  ]) {
    testWidgets('$width wide: the corner icons stand on the page\'s edge',
        (tester) async {
      Finder icon(KubusGlyph glyph) => find.byWidgetPredicate(
          (widget) => widget is KubusIcon && widget.glyph == glyph);
      for (final home in const <Widget?>[
        null,
        AuthEntryShell(title: 'Sign in', form: SizedBox(), onBack: null),
      ]) {
        await _pump(tester, Size(width, 844), 'en', home: home);
        final moon = tester.getRect(icon(KubusGlyph.dark));
        expect(moon.right, closeTo(width - edge, 0.1), reason: '$home');
        expect(moon.left - tester.getRect(icon(KubusGlyph.globe)).left,
            closeTo(48, 0.1),
            reason: '$home');
      }
    });
  }

  testWidgets('2560 x 1440: the page stands in the middle of the height',
      (tester) async {
    await _pump(tester, const Size(2560, 1440), 'en');
    final top = tester.getRect(_headline('en')).top;
    final bottom = tester.getRect(find.text(_closing('en'))).bottom;
    expect((top + bottom) / 2, closeTo(720, 110));
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('${size.width}: the button carries the offset block',
        (tester) async {
      await _pump(tester, size, 'en');
      expect(
          find.ancestor(
              of: find.byType(KubusButton),
              matching: find.byType(KubusOffsetBlock)),
          findsOneWidget);
    });
  }
}
