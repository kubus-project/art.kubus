import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/screens/auth/email_verification_success_screen.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/two_factor_challenge_screen.dart';
import 'package:art_kubus/screens/auth/verify_email_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/two_factor_answers.dart';

/// Counts every run of a waiting action.
class _WaitingActions extends PendingActionProvider {
  int resumed = 0;

  @override
  Future<PendingActionIntent?> resumeAfterAuthentication({
    required bool emailConfirmed,
    required ArtworkProvider artworkProvider,
    required SavedItemsProvider savedItemsProvider,
  }) async {
    resumed++;
    return null;
  }
}

Widget _signedInApp(_WaitingActions actions, Widget home) => MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
        ChangeNotifierProvider<ProfileProvider>(
            create: (_) => ProfileProvider()),
        ChangeNotifierProvider<WalletProvider>(
            create: (_) => WalletProvider(deferInit: true)),
        ChangeNotifierProvider<ArtworkProvider>(
            create: (_) => ArtworkProvider()),
        ChangeNotifierProvider<SavedItemsProvider>(
            create: (_) => SavedItemsProvider()),
        ChangeNotifierProvider<PendingActionProvider>.value(value: actions),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => Text('route:${settings.name}'),
        ),
      ),
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _pageBack(WidgetTester tester) async {
  final back = find.byKey(const Key('page_back'));
  await tester.tap(
      back.evaluate().isNotEmpty ? back.first : find.byTooltip('Back').first);
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    installEmptySecureStorage();
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService()
        .setHttpClient(MockClient((_) async => twoFactorChallenge()));
  });

  testWidgets('a verification link that meets the second step asks for it',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
        ChangeNotifierProvider<ProfileProvider>(
            create: (_) => ProfileProvider()),
        ChangeNotifierProvider<WalletProvider>(
            create: (_) => WalletProvider(deferInit: true)),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: VerifyEmailScreen(token: 'made-up-link-token'),
      ),
    ));
    // The screen spins while it verifies, so it never settles by itself.
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await settle();
    expect(find.byType(TwoFactorChallengeScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('page_back')).evaluate().isNotEmpty
        ? find.byKey(const Key('page_back'))
        : find.byTooltip('Back'));
    await settle();

    expect(find.byType(TwoFactorChallengeScreen), findsNothing);
    expect(BackendApiService().hasAuthSession, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'leaving the second step runs nothing for the person signed in here',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    AccountSessionFixture.start(accountId: 'account-b');
    addTearDown(AccountSessionFixture.end);
    final actions = _WaitingActions();
    addTearDown(actions.dispose);
    await tester.pumpWidget(_signedInApp(
        actions, const VerifyEmailScreen(token: 'made-up-link-token')));
    await _settle(tester);
    expect(find.byType(TwoFactorChallengeScreen), findsOneWidget);
    await _pageBack(tester);
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);

    expect(actions.resumed, 0);
    expect(find.text('route:/main'), findsNothing);
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.widgetWithText(KubusButton, l10n.commonSignIn), findsOneWidget);

    await _pageBack(tester);
    expect(actions.resumed, 0);
    expect(BackendApiService().authAccountKey, 'account-b');
  });

  testWidgets('Back on the other-account page runs nothing', (tester) async {
    AccountSessionFixture.start(accountId: 'account-b');
    addTearDown(AccountSessionFixture.end);
    final actions = _WaitingActions();
    addTearDown(actions.dispose);
    await tester.pumpWidget(_signedInApp(
        actions, const EmailVerificationSuccessScreen(otherAccount: true)));
    await _settle(tester);
    await _pageBack(tester);
    expect(actions.resumed, 0);
  });

  testWidgets('a page for another address runs nothing for this session',
      (tester) async {
    AccountSessionFixture.start(accountId: 'account-b');
    addTearDown(AccountSessionFixture.end);
    final actions = _WaitingActions();
    addTearDown(actions.dispose);
    await tester.pumpWidget(_signedInApp(actions,
        const EmailVerificationSuccessScreen(email: 'a@example.invalid')));
    await _settle(tester);
    await tester.tap(find.byType(KubusButton));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 7));
    expect(actions.resumed, 0);
  });
}
