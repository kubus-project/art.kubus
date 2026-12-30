import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/auth/two_factor_challenge_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/two_factor_answers.dart';

Widget _buildApp({
  required Widget child,
  ThemeMode themeMode = ThemeMode.light,
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<WalletProvider>(
        create: (_) => WalletProvider(deferInit: true),
      ),
      ChangeNotifierProvider<CacheProvider>(create: (_) => CacheProvider()),
      ChangeNotifierProvider<ProfileProvider>(create: (_) => ProfileProvider()),
      ChangeNotifierProvider<SavedItemsProvider>(
        create: (_) => SavedItemsProvider(),
      ),
      ChangeNotifierProvider<SecurityGateProvider>(
        create: (_) => SecurityGateProvider(),
      ),
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
      ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      themeMode: themeMode,
      theme: ThemeData.light(useMaterial3: true),
      darkTheme: ThemeData.dark(useMaterial3: true),
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final asked = <String>[];
  late Future<http.Response> Function(http.BaseRequest request) answer;

  setUp(() {
    installEmptySecureStorage();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    DeviceIdentityService.instance = DeviceIdentityService();
    asked.clear();
    answer = (_) async => twoFactorChallenge();
    BackendApiService().setAuthTokenForTesting(null);
    AccountIdentity.resetForTesting();
    BackendApiService().setHttpClient(MockClient((request) async {
      asked.add(request.url.path);
      return answer(request);
    }));
    GoogleAuthService().setSignInOverrideForTesting(null);
  });

  tearDown(() {
    GoogleAuthService().setSignInOverrideForTesting(null);
    BackendApiService().setAuthTokenForTesting(null);
    AccountIdentity.resetForTesting();
  });

  Future<AppLocalizations> open(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildApp(child: const SignInScreen()));
    await tester.pumpAndSettle();
    return AppLocalizations.of(tester.element(find.byType(SignInScreen)))!;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> expectChallenge(WidgetTester tester, String path) async {
    await settle(tester);
    expect(asked, contains(path));
    expect(find.byType(TwoFactorChallengeScreen), findsOneWidget);
    expect(BackendApiService().getAuthToken(), anyOf(isNull, isEmpty));
    final l = AppLocalizations.of(
        tester.element(find.byType(TwoFactorChallengeScreen)))!;
    await tester.tap(find.byTooltip(l.commonBack));
    await settle(tester);
    expect(find.byType(TwoFactorChallengeScreen), findsNothing);
    expect(find.text(l.authEmailSignInFailed), findsNothing);
    expect(find.text(l.authGoogleSignInFailed), findsNothing);
  }

  testWidgets('email and password lead to the challenge', (tester) async {
    final l = await open(tester);
    await tester.tap(find.text(l.authContinueWithEmail));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'person@example.test');
    await tester.enterText(find.byType(TextField).at(1), 'password-for-test');
    await tester.tap(find.text(l.authSignInWithEmail));

    await expectChallenge(tester, '/api/auth/login/email');
  });

  testWidgets('Google leads to the challenge', (tester) async {
    final l = await open(tester);
    GoogleAuthService().setSignInOverrideForTesting(
      () async => GoogleAuthResult(
        idToken: 'fake-google-token',
        email: 'person@example.test',
        displayName: 'Test Person',
      ),
    );
    await tester.tap(find.text(l.authContinueWithGoogleLabel));

    await expectChallenge(tester, '/api/auth/login/google');
  });

  testWidgets('Google on the register panel leads to the challenge',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    GoogleAuthService().setSignInOverrideForTesting(
      () async => GoogleAuthResult(
        idToken: 'fake-google-token',
        email: 'person@example.test',
        displayName: 'Test Person',
      ),
    );
    await tester.pumpWidget(_buildApp(
        child: const SingleChildScrollView(
            child: AuthMethodsPanel(embedded: true))));
    await tester.pumpAndSettle();
    final l =
        AppLocalizations.of(tester.element(find.byType(AuthMethodsPanel)))!;
    final google = find.text(l.authContinueWithGoogleLabel);
    await tester.ensureVisible(google);
    await tester.tap(google);

    await expectChallenge(tester, '/api/auth/login/google');
  });

  testWidgets(
      'B completes two-step sign-in while A credentials stay behind the challenge',
      (tester) async {
    BackendApiService().setAuthTokenForTesting(
      AccountSessionFixture.jwt(accountId: 'account-a'),
    );
    final held = Completer<http.Response>();
    answer = (request) async {
      if (request.url.path == '/api/auth/login/email') {
        return twoFactorChallenge();
      }
      if (request.url.path == '/api/auth/two-factor/sign-in') {
        return held.future;
      }
      return jsonAnswer(200, {'success': true, 'data': <String, Object?>{}});
    };

    final l = await open(tester);
    await tester.tap(find.text(l.authContinueWithEmail));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'b@example.test');
    await tester.enterText(find.byType(TextField).at(1), 'password-for-test');
    await tester.tap(find.text(l.authSignInWithEmail));
    await settle(tester);
    expect(find.byType(TwoFactorChallengeScreen), findsOneWidget);
    expect(BackendApiService().authAccountKey, 'account-a');

    await tester.enterText(find.byType(TextField).last, '123456');
    await tester.pump();
    for (var i = 0;
        i < 20 && !asked.contains('/api/auth/two-factor/sign-in');
        i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(asked.where((path) => path == '/api/auth/two-factor/sign-in'),
        hasLength(1));
    expect(BackendApiService().authAccountKey, 'account-a');

    held.complete(jsonAnswer(200, {
      'success': true,
      'data': {
        'token': AccountSessionFixture.jwt(accountId: 'account-b'),
        'user': {
          'id': 'profile-b',
          'user_id': 'account-b',
          'email': 'b@example.test',
        },
      },
    }));
    await settle(tester);

    expect(BackendApiService().authAccountKey, 'account-b');
    expect(
      asked.where((path) => path == '/api/auth/login/email'),
      hasLength(1),
    );
    expect(
      asked.where((path) => path == '/api/auth/two-factor/sign-in'),
      hasLength(1),
    );
    expect(find.byType(TwoFactorChallengeScreen), findsNothing);
  });
}
