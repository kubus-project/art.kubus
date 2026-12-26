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
import '../support/two_factor_answers.dart';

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
}
