import 'dart:async';

import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/user_profile_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop;
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/isometric_pulse.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Loading, failed and not found sit in one left-aligned reading column.
void main() {
  const id = 'ColumnProfileWallet11111111111111111111';

  Future<Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>> open(
    WidgetTester tester, {
    required bool wide,
    required Size size,
    Brightness brightness = Brightness.light,
    double textScale = 1,
    String locale = 'en',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = ThemeProvider();
    final load = Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>.value(
        value: theme,
        child: MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: brightness == Brightness.dark
              ? theme.darkTheme
              : theme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: wide
              ? desktop.UserProfileScreen(
                  userId: id, initialCriticalPackageFuture: load.future)
              : mobile.UserProfileScreen(
                  userId: id, initialCriticalPackageFuture: load.future),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    return load;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  for (final spec in <(bool, Size, double)>[
    (false, const Size(390, 844), 21),
    (true, const Size(1440, 900), 500.33),
  ]) {
    final (wide, size, left) = spec;
    final name = wide ? 'desktop' : 'phone';

    testWidgets('$name failure says what happened and offers Retry',
        (tester) async {
      final load = await open(tester, wide: wide, size: size);
      load.complete(const PublicEntityTransientFailure(reason: 'offline'));
      await settle(tester);

      final title = find.text('This did not load.');
      expect(title, findsOneWidget);
      expect(tester.getTopLeft(title).dx, closeTo(left, 1));
      // The family's failed read is one sentence and Retry, with no second
      // line under it.
      expect(find.text('Check the connection and try again.'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byIcon(Icons.link_off_outlined), findsNothing);
      // One head (R11): no "Profile" above the sentence.
      expect(find.text('Profile'), findsNothing);
      expect(find.byType(KubusBackSquare), findsNothing);
      final style = tester.widget<Text>(title).style!;
      expect(style.fontSize, 21);
      expect(style.fontWeight, FontWeight.w800);
    });

    // R60.2: gone, private or unknown is the "Oops." page; no Retry.
    testWidgets('$name not found is the Oops page with the map',
        (tester) async {
      final load = await open(tester, wide: wide, size: size);
      load.complete(const PublicEntityNotFound());
      await settle(tester);

      final title = find.textContaining('no longer on', findRichText: true);
      expect(title, findsOneWidget);
      expect(tester.getTopLeft(title).dx, closeTo(left, 1));
      expect(find.text('Open the map'), findsOneWidget);
      expect(find.text('Profile'), findsNothing);
      expect(find.text('Retry'), findsNothing);
      expect(find.byIcon(Icons.person_off_outlined), findsNothing);
    });

    testWidgets('$name pushed: the Back every page uses', (tester) async {
      final load = await open(tester, wide: wide, size: size);
      load.complete(const PublicEntityNotFound());
      await settle(tester);
      final context = tester.element(find.text('Open the map'));
      const back = Key('page_back');
      expect(find.byType(KubusBackSquare), findsNothing);
      expect(find.byKey(back), findsNothing);
      unawaited(Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => wide
              ? const desktop.UserProfileScreen(userId: 'second-profile-wallet')
              : const mobile.UserProfileScreen(
                  userId: 'second-profile-wallet'))));
      await tester.pump();
      await settle(tester);
      // Exactly one Back: the family square on the gutter line on desktop, the
      // app bar's own on the phone.
      expect(find.byType(KubusBackSquare), findsNothing);
      expect(find.byKey(back), wide ? findsOneWidget : findsNothing);
      expect(find.byType(BackButton), wide ? findsNothing : findsOneWidget);
      if (wide) {
        final square = tester.getRect(find.byKey(back));
        expect(
            square.left, closeTo(KubusGrid.forWidth(size.width).gutter, 0.5));
        expect(square.top, closeTo(KubusFamilySquare.top, 0.5));
        expect(square.width, greaterThanOrEqualTo(44));
        expect(square.height, greaterThanOrEqualTo(44));
        expect(find.byTooltip('Back'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('$name loading mark stands in the same column, full strength',
        (tester) async {
      await open(tester, wide: wide, size: size, brightness: Brightness.dark);
      expect(find.byType(KubusPageLoading), findsOneWidget);
      final mark = find.byType(IsometricPulse);
      expect(tester.getTopLeft(mark).dx, closeTo(left, 1));
      expect(tester.widget<IsometricPulse>(mark).fullStrength, isTrue);
      // One head (R60): no title and no texture above the squares.
      expect(find.text('Profile'), findsNothing);
      expect(find.byType(KubusGlassAppBarBackdrop), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('320 at text 2.0 in Slovene has no overflow', (tester) async {
    final load = await open(tester,
        wide: false, size: const Size(320, 568), textScale: 2, locale: 'sl');
    load.complete(const PublicEntityTransientFailure(reason: 'offline'));
    await settle(tester);
    expect(find.text('To se ni naložilo.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
