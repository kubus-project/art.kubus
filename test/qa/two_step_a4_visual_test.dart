import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/account_security_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/auth/two_factor_challenge_screen.dart';
import 'package:art_kubus/screens/security/two_step_manage_screen.dart';
import 'package:art_kubus/screens/security/two_step_setup_screen.dart';
import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/security/recent_sign_in_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_security_answers.dart';
import '../support/qa_font_loader.dart';
import '../support/settings_fixture.dart';
import '../support/settings_navigation.dart';
import '../support/two_factor_answers.dart';

/// Made-up values only.
const String _secret = 'MADEUPSECRETAAAAMADEUPSECRETBBBB';
const List<String> _codes = [
  'AAAAA-11111',
  'BBBBB-22222',
  'CCCCC-33333',
  'DDDDD-44444',
  'EEEEE-55555',
  'FFFFF-66666',
  'GGGGG-77777',
  'HHHHH-88888',
  'JJJJJ-99999',
  'KKKKK-00000',
];

const _states = <String>[
  'row-off',
  'row-on',
  'row-reset',
  'setup-password',
  'setup-key',
  'setup-codes',
  'new-codes',
  'turn-off',
  'no-phone',
  'reset-pending',
  'sign-in-again',
];

const _frame = Key('two_step_frame');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final output = Platform.environment['KUBUS_VISUAL_OUT'];
  if (output == null || output.trim().isEmpty) {
    test('two-step settings visual frames', () {},
        skip: 'Set KUBUS_VISUAL_OUT to write visual frames.');
    return;
  }

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory(output).createSync(recursive: true);
  });
  setUp(() {
    installEmptySecureStorage();
    SharedPreferences.setMockInitialValues({
      'secure_account_email': 'person@example.test',
      'secure_account_status_cache_v1': confirmationStatus(),
    });
  });

  Future<void> write(WidgetTester tester, Key key, String name) async {
    expect(tester.takeException(), isNull, reason: name);
    final boundary =
        tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$output/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> row(WidgetTester tester, Size size, bool dark, String language,
      double scale, String state, String name) async {
    final provider = AccountSecurityProvider(
        fetch: () async => accountSecurityAnswer(
              sessions: sessionsBlock(),
              twoFactor: twoFactorBlock(
                enabled: state != 'row-off',
                recovery: state == 'row-reset'
                    ? {
                        'requestedAt': '2027-01-01T10:00:00Z',
                        'availableAt': '2027-01-04T10:00:00Z',
                        'expiresAt': '2027-01-05T10:00:00Z',
                      }
                    : null,
              ),
            ))
      ..bindAccount(
          accountId: 'sample', isSignedIn: true, hasAccountToken: true);
    addTearDown(provider.dispose);
    await settingsFixture(tester, size,
        dark: dark,
        language: language,
        scale: scale,
        accountSecurityProvider: provider);
    await openSetting(
        tester,
        size.width >= 1024
            ? 'desktop_settings_sidebar_item_3'
            : 'settings_row_security');
    await tester.pump(const Duration(milliseconds: 400));
    final l =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
    await tester.ensureVisible(find.text(l.securityHubTwoStepTitle));
    await tester.pumpAndSettle();
    await write(tester, frameKey, name);
  }

  Future<void> page(WidgetTester tester, Size size, bool dark, String language,
      double scale, String state, String name) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final api = BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting(
          'eyJhbGciOiJub25lIn0.eyJpZCI6InNhbXBsZSIsImV4cCI6NDEwMjQ0NDgwMH0.x');
    api.setHttpClient(MockClient((request) async => jsonAnswer(200, {
          'success': true,
          'data': request.url.path.endsWith('setup')
              ? {
                  'secret': _secret,
                  'otpauthUri':
                      'otpauth://totp/art.kubus:sample?secret=$_secret',
                }
              : {'recoveryCodes': _codes},
        })));
    final themes = ThemeProvider();
    addTearDown(themes.dispose);
    final locales = LocaleProvider();
    addTearDown(locales.dispose);
    await locales.setLanguageCode(language);
    final waiting = DateTime.now().toUtc();
    final home = switch (state) {
      'setup-password' ||
      'setup-key' ||
      'setup-codes' =>
        const TwoStepSetupScreen(),
      'new-codes' => const TwoStepManageScreen(task: TwoStepTask.newCodes),
      'turn-off' => const TwoStepManageScreen(task: TwoStepTask.turnOff),
      'sign-in-again' => Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showRecentSignInSheet(context),
              child: const Text('open'),
            ),
          ),
        ),
      _ => TwoFactorChallengeScreen(
          challenge: TwoFactorRequiredException(
            pendingToken: samplePendingToken,
            expiresAt: DateTime.now().add(const Duration(minutes: 5)),
            firstFactor: TwoFactorFirstFactor.email,
            methods: const {'totp', 'recovery_code', 'email_reset'},
            recovery: state == 'reset-pending'
                ? {
                    'requestedAt': waiting.toIso8601String(),
                    'availableAt': waiting
                        .add(const Duration(hours: 72))
                        .toIso8601String(),
                    'expiresAt': waiting
                        .add(const Duration(hours: 96))
                        .toIso8601String(),
                  }
                : const <String, dynamic>{},
          ),
        ),
    };
    await tester.pumpWidget(RepaintBoundary(
      key: _frame,
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<ThemeProvider>.value(value: themes),
          ChangeNotifierProvider<LocaleProvider>.value(value: locales),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: Locale(language),
          theme: dark ? themes.darkTheme : themes.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final l =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
    if (state == 'setup-key' || state == 'setup-codes') {
      await tester.enterText(
          find.byKey(const ValueKey('two_step_password')), 'made-up-password');
      await tester.pumpAndSettle();
      await press(tester, find.text(l.commonContinue));
    }
    if (state == 'setup-codes') {
      final field = find.byKey(const ValueKey('two_step_code_field'));
      await tester.ensureVisible(field);
      await tester.enterText(field, '123456');
      await tester.pumpAndSettle();
    }
    if (state == 'no-phone' || state == 'reset-pending') {
      await press(tester, find.text(l.twoStepChallengeNoPhone));
    }
    if (state == 'sign-in-again') {
      await press(tester, find.text('open'));
    }
    await write(tester, _frame, name);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 2));
  }

  for (final state in _states) {
    for (final dark in [false, true]) {
      for (final language in ['en', 'sl']) {
        for (final (label, size, scale) in [
          ('390', const Size(390, 844), 1.0),
          ('900', const Size(900, 844), 1.0),
          ('1440', const Size(1440, 900), 1.0),
          ('320x2', const Size(320, 700), 2.0),
        ]) {
          final name = 'a4-$label-${dark ? 'dark' : 'light'}-$language-$state';
          testWidgets(name, (tester) async {
            await (state.startsWith('row-') ? row : page)(
                tester, size, dark, language, scale, state, name);
          });
        }
      }
    }
  }
}
