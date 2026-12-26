import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/security/two_step_setup_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/two_factor_answers.dart';
import 'store_profile_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    storeProfileWidgetTest(
        'two-step setup gives the key and speaks of no drawn code $size',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      installEmptySecureStorage();
      DeviceIdentityService.instance = DeviceIdentityService();
      final api = BackendApiService()..resetCredentialStoreForTesting();
      AccountSessionFixture.start(accountId: 'sample');
      addTearDown(AccountSessionFixture.end);
      api.setHttpClient(MockClient(
          (request) async => request.url.path == '/api/auth/two-factor/setup'
              ? jsonAnswer(200, {
                  'success': true,
                  'data': {
                    'secret': 'MADEUPSECRETAAAA',
                    'otpauthUri':
                        'otpauth://totp/art.kubus:sample?secret=MADEUPSECRETAAAA',
                  },
                })
              : jsonAnswer(404, {'success': false})));
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: TwoStepSetupScreen(),
        ),
      ));
      await tester.pumpAndSettle();
      final l =
          AppLocalizations.of(tester.element(find.byType(TwoStepSetupScreen)))!;
      await tester.enterText(
          find.byKey(const ValueKey('two_step_password')), 'made-up-password');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(l.commonContinue));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.commonContinue));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('two_step_secret')), findsOneWidget);
      expect(find.text(l.twoStepSetupKeyBody), findsOneWidget);
      expect(find.byKey(const ValueKey('two_step_qr')), findsNothing);
      expect(find.textContaining('QR'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
