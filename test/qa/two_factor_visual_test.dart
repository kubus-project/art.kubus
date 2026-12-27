import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/auth/two_factor_challenge_screen.dart';
import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/qa_font_loader.dart';
import '../support/two_factor_answers.dart';

const _states = <String>[
  'asking',
  'wrong',
  'locked-minutes',
  'locked-hours',
  'expired',
  'recovery',
  'no-authenticator',
  'offline',
  'busy',
];

const _frame = Key('two_factor_frame');

http.Response _refused(String code, {int? seconds, bool recovery = false}) =>
    jsonAnswer(seconds == null ? 400 : 429, {
      'errorCode': code,
      'attemptsRemaining': 2,
      if (seconds != null) 'retryAfterSeconds': seconds,
      'recoveryCodeAllowed': recovery,
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final output = Platform.environment['KUBUS_VISUAL_OUT'];
  if (output == null || output.trim().isEmpty) {
    test('two-step challenge visual frames', () {},
        skip: 'Set KUBUS_VISUAL_OUT to write visual frames.');
    return;
  }

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory(output).createSync(recursive: true);
  });
  setUp(() {
    installEmptySecureStorage();
    SharedPreferences.setMockInitialValues({});
    DeviceIdentityService.instance = DeviceIdentityService();
  });

  Future<void> frame(
    WidgetTester tester, {
    required Size size,
    required bool dark,
    required String language,
    required String state,
    required String name,
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final held = Completer<http.Response>();
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting(null)
      ..setHttpClient(MockClient((_) async => switch (state) {
            'wrong' => _refused('TWO_FACTOR_CODE_INVALID'),
            'locked-minutes' =>
              _refused('TWO_FACTOR_LOCKED', seconds: 900, recovery: true),
            'locked-hours' => _refused('TWO_FACTOR_LOCKED', seconds: 86400),
            'expired' => _refused('TWO_FACTOR_PENDING_EXPIRED'),
            'offline' => throw http.ClientException('no network'),
            _ => await held.future,
          }));
    final themes = ThemeProvider();
    addTearDown(themes.dispose);
    final locales = LocaleProvider();
    addTearDown(locales.dispose);
    await locales.setLanguageCode(language);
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
          home: TwoFactorChallengeScreen(
            challenge: TwoFactorRequiredException(
              pendingToken: samplePendingToken,
              expiresAt: DateTime.now().add(const Duration(minutes: 5)),
              firstFactor: TwoFactorFirstFactor.email,
              methods: state == 'no-authenticator'
                  ? const {'recovery_code'}
                  : const {'totp', 'recovery_code'},
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    if (state == 'recovery') {
      final l = AppLocalizations.of(
          tester.element(find.byType(TwoFactorChallengeScreen)))!;
      final other = find.text(l.twoStepChallengeUseRecoveryCode);
      await tester.ensureVisible(other);
      await tester.tap(other);
      await tester.pumpAndSettle();
    } else if (state != 'asking' && state != 'no-authenticator') {
      await tester.enterText(find.byType(TextField), '000000');
      // The busy button spins for as long as the answer is held back.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    expect(tester.takeException(), isNull, reason: name);
    final boundary =
        tester.renderObject<RenderRepaintBoundary>(find.byKey(_frame));
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$output/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
    await tester.pumpWidget(const SizedBox.shrink());
    // Ends the lock timer and the held request.
    await tester.pump(const Duration(days: 2));
  }

  for (final state in _states) {
    for (final dark in [false, true]) {
      for (final language in ['en', 'sl']) {
        for (final width in [390.0, 900.0, 1440.0]) {
          final name =
              'two-step-${width.toInt()}-${dark ? 'dark' : 'light'}-$language-$state';
          testWidgets(name, (tester) async {
            await frame(tester,
                size: Size(width, 844),
                dark: dark,
                language: language,
                state: state,
                name: name);
          });
        }
        final small =
            'two-step-320x2-${dark ? 'dark' : 'light'}-$language-$state';
        testWidgets(small, (tester) async {
          await frame(tester,
              size: const Size(320, 700),
              dark: dark,
              language: language,
              state: state,
              name: small,
              textScale: 2);
        });
      }
    }
  }
}
