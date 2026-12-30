import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/main.dart' show ArtKubus;
import 'package:art_kubus/screens/auth/email_verification_success_screen.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/web3/promotions/promotion_checkout_return_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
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
            find.text(l.promotionCheckoutReturnDefaultTitle), findsOneWidget);
        expect(find.text(l.promotionCheckoutReturnDefaultBody), findsOneWidget);
        expect(find.text(l.promotionCheckoutReturnSuccessTitle), findsNothing);
        expect(find.text(l.promotionCheckoutReturnSuccessBody), findsNothing);
        expect(
            find.text(l.promotionCheckoutReturnCancelledTitle), findsNothing);
        expect(find.text(l.promotionCheckoutReturnCancelledBody), findsNothing);
        expect(find.textContaining('made-up-session'), findsNothing);
        expect(find.text(l.promotionCheckoutOpenAppButton), findsOneWidget);
        expect(find.text(l.commonSignIn), findsOneWidget);
      });
    }
  }

  testWidgets('the return page is Slovenian throughout', (tester) async {
    await _open(tester, '/promotions?status=success', language: 'sl');

    expect(find.text('Plačilo promocije'), findsOneWidget);
    expect(
      find.text(
        'Vrni se v aplikacijo in preveri trenutno stanje zahteve za promocijo.',
      ),
      findsOneWidget,
    );
    expect(find.text('Odpri aplikacijo'), findsOneWidget);
    expect(find.text('Prijava'), findsOneWidget);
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
}
