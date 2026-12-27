import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('art.kubus/secure_screen');

  testWidgets(
      'confirming with a password holds the secure screen and offers no reset',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.start(accountId: 'account-a');
    addTearDown(AccountSessionFixture.end);
    final secure = <Object?>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      secure.add(call.arguments);
      return null;
    });
    addTearDown(() =>
        binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final l10n = lookupAppLocalizations(const Locale('en'));

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: SignInScreen(confirmingOnly: true, confirmation: AuthAttempt()),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text(l10n.authContinueWithEmail).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(secure, [true]);
    expect(find.text(l10n.authForgotPasswordLink), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(secure, [true, false]);
  });
}
