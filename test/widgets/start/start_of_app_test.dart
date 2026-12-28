// The boot loader and the last-resort error box (small pages S5, S6; faults F5, F6).
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/widgets/app_loading.dart';
import 'package:art_kubus/widgets/kubus_build_error.dart';
import 'package:art_kubus/widgets/kubus_mark.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final themes = ThemeProvider();

  Widget app(ThemeData theme, Widget child,
          {Locale locale = const Locale('en')}) =>
      MaterialApp(
        theme: theme,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: child,
      );

  for (final (name, theme, ground) in [
    ('light', themes.lightTheme, const Color(0xFFF4F5F2)),
    ('dark', themes.darkTheme, const Color(0xFF11181B)),
  ]) {
    testWidgets('boot loader is the mark alone on the $name ground, at rest',
        (tester) async {
      await tester.pumpWidget(app(theme, const AppLoading()));
      // Nothing loops: the frame settles.
      await tester.pumpAndSettle();

      expect(find.byType(KubusBootMark), findsOneWidget);
      expect(tester.getCenter(find.byType(KubusBootMark)),
          tester.getCenter(find.byType(AppLoading)));
      expect(tester.getSize(find.byType(KubusBootMark)).height, 96);
      expect(find.byType(Text), findsNothing);
      final box = tester.widget<ColoredBox>(find.descendant(
          of: find.byType(AppLoading), matching: find.byType(ColoredBox)));
      expect(box.color, ground);
    });
  }

  testWidgets('boot loader shrinks into a low place instead of overflowing',
      (tester) async {
    await tester.pumpWidget(app(themes.lightTheme,
        const Center(child: SizedBox(height: 40, child: AppLoading()))));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed part says so in the app language, with Back',
      (tester) async {
    await tester.pumpWidget(app(
        themes.lightTheme, const Scaffold(body: Text('below')),
        locale: const Locale('sl')));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: KubusBuildError())));
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('sl'));
    expect(find.text(l10n.stateUnknownTitle), findsOneWidget);
    expect(find.text(l10n.errorBuildPartFailed), findsOneWidget);
    await tester.tap(find.text(l10n.commonBack));
    await tester.pumpAndSettle();
    expect(find.text('below'), findsOneWidget);
  });

  testWidgets('a failed part with nothing behind it offers no Back, on dark',
      (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    // No app, theme, text direction or localizations above it at all.
    await tester.pumpWidget(const KubusBuildError());
    expect(tester.takeException(), isNull);
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.errorBuildPartFailed), findsOneWidget);
    expect(find.text(l10n.commonBack), findsNothing);
    final text = tester.widget<Text>(find.text(l10n.stateUnknownTitle));
    expect(text.style!.color, const Color(0xFFEAECE7));
  });

  testWidgets('a failed part inside a low row does not throw', (tester) async {
    await tester.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: Column(children: [
        Row(children: [KubusBuildError()]),
        SizedBox(height: 32, width: 120, child: KubusBuildError()),
        IntrinsicHeight(child: KubusBuildError()),
      ]),
    ));
    expect(tester.takeException(), isNull);
  });

  test('the app installs that box and shows no version lines at start', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('return const KubusBuildError();'));
    expect(main, isNot(contains('An unexpected error occurred')));
    final start = File('lib/core/app_initializer.dart').readAsStringSync();
    expect(start, contains('body: AppLoading(),'));
    expect(start, isNot(contains("'App: ")));
    final loading = File('lib/widgets/app_loading.dart').readAsStringSync();
    expect(loading, isNot(contains('Server:')));
    expect(loading, isNot(contains('Random')));
  });
}
