import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/introduction_page_fixtures.dart';
import '../support/qa_font_loader.dart';

Future<void> _show(
  WidgetTester tester,
  ThemeProvider themes,
  LocaleProvider locales,
  Widget child, {
  required Size size,
  required String locale,
  double scale = 1,
  Brightness brightness = Brightness.light,
}) async {
  if (locales.languageCode != locale) {
    await locales.setLanguageCode(locale);
  }
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: themes),
        ChangeNotifierProvider<LocaleProvider>.value(value: locales),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: themes.lightTheme,
        darkTheme: themes.darkTheme,
        themeMode:
            brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, content) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: content!,
        ),
        home: child,
      ),
    ),
  );
  await tester.pump();
}

Future<void> _write(WidgetTester tester, String out, String name) async {
  final view = RendererBinding.instance.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & tester.view.physicalSize);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    Directory(out).createSync(recursive: true);
    File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  final out = Platform.environment['KUBUS_VISUAL_OUT'];
  if (out == null || out.isEmpty) {
    test('introduction page pictures', () {},
        skip: 'Set KUBUS_VISUAL_OUT to render page pictures.');
    return;
  }
  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await QaFontLoader.ensureLoaded();
  });

  testWidgets('write each introduction page and desktop composition',
      (tester) async {
    final themes = ThemeProvider();
    addTearDown(themes.dispose);
    final locales = LocaleProvider();
    addTearDown(locales.dispose);
    await locales.initialize(overrideLanguageCode: 'en');
    const names = <String>[
      'hello',
      'hello-action-done',
      'hello-action-waiting',
      'hello-action-failed',
      'you',
      'profile-artist',
      'profile-institution',
      'approval-artist',
      'approval-institution',
      'approval-pending',
      'approval-approved',
      'allow',
      'wallet',
      'backup',
    ];
    final pagesEn = introductionPageFixtures('en');
    final pagesSl = introductionPageFixtures('sl');
    for (var index = 0; index < names.length; index++) {
      await _show(
        tester,
        themes,
        locales,
        pagesEn[index],
        size: const Size(390, 844),
        locale: 'en',
      );
      await _write(tester, out, 'phone-en-light-${names[index]}');
      await _show(
        tester,
        themes,
        locales,
        pagesSl[index],
        size: const Size(390, 844),
        locale: 'sl',
        brightness: Brightness.dark,
      );
      await _write(tester, out, 'phone-sl-dark-${names[index]}');
      await _show(
        tester,
        themes,
        locales,
        pagesEn[index],
        size: const Size(1440, 900),
        locale: 'en',
      );
      await _write(tester, out, 'desktop-en-light-${names[index]}');
      await _show(
        tester,
        themes,
        locales,
        pagesSl[index],
        size: const Size(1440, 900),
        locale: 'sl',
        brightness: Brightness.dark,
      );
      await _write(tester, out, 'desktop-sl-dark-${names[index]}');
      await _show(
        tester,
        themes,
        locales,
        pagesSl[index],
        size: const Size(320, 844),
        locale: 'sl',
        scale: 2,
        brightness: Brightness.dark,
      );
      await _write(tester, out, '320-x2-sl-dark-${names[index]}');
    }
  });
}
