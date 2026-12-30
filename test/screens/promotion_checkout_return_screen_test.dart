import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/main.dart' show ArtKubus;
import 'package:art_kubus/screens/auth/email_verification_success_screen.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/web3/promotions/promotion_checkout_return_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_registry.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens [address] the way a link does, through the app's own route table.
Future<AppLocalizations> _open(
  WidgetTester tester,
  String address, {
  required String language,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: const SizedBox.shrink(),
    ),
  );
  unawaited(tester.state<NavigatorState>(find.byType(Navigator)).push<dynamic>(
      ArtKubus.buildRouteForTesting(RouteSettings(name: address))));
  await tester.pumpAndSettle();
  return AppLocalizations.delegate.load(Locale(language));
}

void main() {
  setUp(() {
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting(null);
  });

  for (final language in const ['en', 'sl']) {
    for (final query in const [
      '',
      '?status=pending',
      '?status=success&session_id=made-up-session',
      '?status=cancelled&session_id=made-up-session',
    ]) {
      testWidgets('a return with "$query" claims no payment ($language)',
          (tester) async {
        final l = await _open(tester, '/promotions$query', language: language);

        expect(find.byType(PromotionCheckoutReturnScreen), findsOneWidget);
        expect(find.byType(AppBar), findsNothing);
        expect(
          tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle)).title,
          l.promotionCheckoutReturnAppBarTitle,
        );
        expect(find.text(l.promotionCheckoutReturnDefaultBody), findsOneWidget);
        expect(find.text(l.promotionCheckoutReturnSuccessTitle), findsNothing);
        expect(
            find.text(l.promotionCheckoutReturnCancelledTitle), findsNothing);
        expect(find.textContaining('made-up-session'), findsNothing);
        expect(find.byType(SelectableText), findsNothing);
        expect(find.byType(KubusButton), findsOneWidget);
        expect(find.text(l.promotionCheckoutOpenAppButton), findsOneWidget);
        expect(find.text(l.commonSignIn), findsNothing);
      });
    }
  }

  test('the body names where to look, and claims nothing', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final sl = await AppLocalizations.delegate.load(const Locale('sl'));
    expect(en.promotionCheckoutReturnDefaultBody,
        'Check your promotion request to see whether payment went through.');
    expect(sl.promotionCheckoutReturnDefaultBody,
        'Pri zahtevi za promocijo preveri, ali je bilo plačilo uspešno.');
  });

  for (final language in const ['en', 'sl']) {
    for (final query in const ['', '?email=made-up@example.invalid']) {
      testWidgets(
          'a direct success address asks for sign-in without a claim '
          '($language, ${query.isEmpty ? 'no query' : 'query'})',
          (tester) async {
        final l = await _open(
          tester,
          '/verify-email/success$query',
          language: language,
        );

        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.byType(EmailVerificationSuccessScreen), findsNothing);
        expect(find.bySemanticsLabel(l.commonSignIn), findsOneWidget);
        expect(find.text(l.authVerifyEmailSuccessBodyManual), findsNothing);
        expect(find.textContaining('made-up@example.invalid'), findsNothing);
      });
    }
  }

  for (final width in const <double>[390, 1440]) {
    for (final cold in const <bool>[true, false]) {
      testWidgets(
          '${cold ? 'cold return' : 'return above Community'} selects Home at $width',
          (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final places = <KubusPlace>[];
        late BuildContext shell;
        var current = cold ? 'checkout' : 'community';
        await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: StatefulBuilder(
            builder: (context, setState) => DesktopShellScope(
              pushScreen: (_) {},
              popScreen: () {},
              navigateToRoute: (_) {},
              openPlace: (place) {
                places.add(place);
                setState(() => current = 'home');
              },
              openNotifications: () {},
              openFunctionsPanel: (_, {content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: true,
              child: Builder(
                builder: (context) {
                  shell = context;
                  DesktopShellRegistry.instance.register(context);
                  if (cold && current == 'checkout') {
                    return const PromotionCheckoutReturnScreen();
                  }
                  if (!cold && current == 'community') {
                    return TextButton(
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => const PromotionCheckoutReturnScreen(),
                        ),
                      ),
                      child: Text(current),
                    );
                  }
                  return Text(current);
                },
              ),
            ),
          ),
        ));
        addTearDown(() => DesktopShellRegistry.instance.unregister(shell));

        if (!cold) {
          await tester.tap(find.text('community'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
        }
        expect(find.byType(PromotionCheckoutReturnScreen), findsOneWidget);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(PromotionCheckoutReturnScreen)),
        )!;
        await tester.tap(find.text(l10n.promotionCheckoutOpenAppButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));

        expect(places, <KubusPlace>[KubusPlace.home]);
        expect(find.byType(PromotionCheckoutReturnScreen), findsNothing);
        expect(find.text('home'), findsOneWidget);
        await Navigator.of(shell).maybePop();
        await tester.pump();
        expect(find.byType(PromotionCheckoutReturnScreen), findsNothing);
      });
    }
  }
}
