import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/onboarding/web3/web3_onboarding.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(
  WidgetTester tester, {
  required Locale locale,
  double textScale = 1,
  double width = 320,
  bool large = false,
}) async {
  tester.view.physicalSize = Size(width, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData(extensions: const [KubusColorRoles.light]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              Web3OnboardingPageBody(
                icon: KubusGlyph.studio,
                title: 'Welcome to artist studio',
                description: 'Your workspace for managing artworks, creating '
                    'AR markers, and tracking your progress.',
                features: <String>[
                  'Manage your artwork collection',
                  'Create interactive AR markers',
                ],
                large: large,
              ),
              Web3OnboardingProgress(count: 5, current: 1, label: '2 of 5'),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets(
        'family introduction body keeps readable copy (${locale.languageCode})',
        (tester) async {
      await _pump(tester, locale: locale);
      final expected =
          locale.languageCode == 'sl' ? 'ORODJA PLATFORME' : 'PLATFORM TOOLS';
      expect(find.text(expected), findsNothing);
      expect(find.text('$expected:'), findsNothing);
      final heading =
          tester.widget<Text>(find.text('Welcome to artist studio'));
      final iconContext = tester.element(find.byType(KubusIcon));
      final icon = tester.widget<KubusIcon>(find.byType(KubusIcon));
      expect(
        heading.style?.fontSize,
        KubusFamilyType.of(
                tester.element(find.text('Welcome to artist studio')))
            .heading
            .fontSize,
      );
      expect(icon.glyph, KubusGlyph.studio);
      expect(icon.size, 26);
      expect(icon.color, KubusFamilyColors.of(iconContext).ink);
      expect(find.text('Manage your artwork collection'), findsOneWidget);
    });
  }

  testWidgets('onboarding body fits 320 px at 200% text', (tester) async {
    await _pump(tester, locale: const Locale('sl'), textScale: 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('family body fits phone and desktop widths', (tester) async {
    for (final width in <double>[390, 1440]) {
      await _pump(
        tester,
        locale: const Locale('en'),
        width: width,
        large: width >= KubusGrid.tabletFrom,
      );
      expect(find.text('Welcome to artist studio'), findsOneWidget);
      expect(find.text('Manage your artwork collection'), findsOneWidget);
      expect(find.byType(Web3OnboardingProgress), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('progress exposes its position as text, not only dots',
      (tester) async {
    await _pump(tester, locale: const Locale('en'));
    expect(find.text('2 of 5'), findsOneWidget);
  });
}
