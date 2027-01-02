import 'dart:async';
import 'package:art_kubus/services/device_identity_service.dart';
import '../support/two_factor_answers.dart';
import '../support/account_session_fixture.dart';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/secure_account_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/secure_storage_absent.dart';

class _SigningWallet extends WalletProvider {
  _SigningWallet(this.onSign) : super(deferInit: true) {
    setCurrentWalletAddressForTesting('wallet1');
  }

  final void Function() onSign;

  @override
  bool get canTransact => true;

  @override
  Future<String> signMessage(String message) async {
    onSign();
    return 'made-up-signature';
  }
}

Widget _buildHarness({
  bool pushed = false,
  String language = 'en',
  required WalletProvider walletProvider,
  required ProfileProvider profileProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<WalletProvider>.value(value: walletProvider),
      ChangeNotifierProvider<ProfileProvider>.value(value: profileProvider),
    ],
    child: MaterialApp(
      locale: Locale(language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      initialRoute: pushed ? '/secure' : '/',
      home: pushed ? const Scaffold() : const SecureAccountScreen(),
      routes: {'/secure': (_) => const SecureAccountScreen()},
    ),
  );
}

Finder _heading(String title) =>
    find.byWidgetPredicate((w) => w is KubusSquareTitle && w.title == title);

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
  });

  for (final language in ['en', 'sl']) {
    for (final owner in [null, 'other', 'sample']) {
      testWidgets('failed protection read, cache $owner ($language)',
          (tester) async {
        SharedPreferences.setMockInitialValues({
          if (owner != null)
            'secure_account_status_cache_v1': jsonEncode({
              'accountId': owner,
              'hasEmail': true,
              'email': 'old@example.test',
              'hasPassword': true,
            }),
        });
        AccountSessionFixture.start(accountId: 'sample');
        var failed = true;
        BackendApiService().setHttpClient(MockClient((_) async => failed
            ? jsonAnswer(500, {'success': false})
            : jsonAnswer(200, {
                'data': {'hasEmail': false, 'hasPassword': false}
              })));
        await tester.pumpWidget(_buildHarness(
          language: language,
          walletProvider: WalletProvider(deferInit: true),
          profileProvider: ProfileProvider(),
        ));
        await tester.pumpAndSettle();
        final l = AppLocalizations.of(
            tester.element(find.byType(SecureAccountScreen)))!;
        expect(find.text(l.commonDidNotLoad), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(find.text(l.commonSkipForNow), findsNothing);
        failed = false;
        await tester.ensureVisible(find.text(l.commonRetry));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l.commonRetry));
        await tester.pumpAndSettle();
        expect(find.text(l.commonDidNotLoad), findsNothing);
        expect(find.text(l.commonSkipForNow), findsOneWidget);
      });
    }
  }

  testWidgets('secure account: the family page, no atmosphere and no panel',
      (tester) async {
    final walletProvider = WalletProvider(deferInit: true)
      ..setCurrentWalletAddressForTesting('wallet1');
    final profileProvider = ProfileProvider();
    final api = BackendApiService();
    api.setAuthTokenForTesting('cached-token');
    api.setHttpClient(
      MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'hasEmail': false,
              'hasPassword': false,
              'emailVerified': false,
              'emailAuthEnabled': true,
            },
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );

    await tester.pumpWidget(
      _buildHarness(
        walletProvider: walletProvider,
        profileProvider: profileProvider,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // R47 and the family look: one heading and one Back on flat ground.
    expect(find.byType(KubusSquareTitle), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets(
      'secure account resend for a verified address shows it as verified',
      (tester) async {
    final walletProvider = WalletProvider(deferInit: true)
      ..setCurrentWalletAddressForTesting('wallet1');
    final profileProvider = ProfileProvider();
    final api = BackendApiService();
    api.setAuthTokenForTesting('cached-token');

    var registerRequests = 0;
    var resendRequests = 0;
    api.setHttpClient(
      MockClient((request) async {
        if (request.url.path == '/api/auth/account-security-status') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                'hasEmail': false,
                'hasPassword': false,
                'emailVerified': false,
                'emailAuthEnabled': true,
              },
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/api/auth/register/email') {
          registerRequests += 1;
          expect(request.headers['Authorization'], 'Bearer cached-token');
          return http.Response(
            jsonEncode(<String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                'requiresEmailVerification': true,
                'emailVerificationSent': true,
                'user': <String, dynamic>{
                  'email': 'wallet@example.com',
                  'emailVerified': false,
                },
              },
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }

        if (request.url.path == '/api/auth/resend-verification') {
          resendRequests += 1;
          expect(request.headers['Authorization'], 'Bearer cached-token');
          return http.Response(
            jsonEncode(<String, dynamic>{
              'success': true,
              'message': 'Email is already verified.',
              'data': <String, dynamic>{
                'emailVerificationSent': false,
                'requiresEmailVerification': false,
              },
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }

        return http.Response('Not Found', 404);
      }),
    );

    await tester.pumpWidget(
      _buildHarness(
        walletProvider: walletProvider,
        profileProvider: profileProvider,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.enterText(
      find.widgetWithText(TextField, 'Email'),
      'wallet@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password'),
      'Password123',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm password'),
      'Password123',
    );

    await tester.ensureVisible(find.text('Secure account'));
    await tester.pump();
    await tester.tap(find.text('Secure account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(registerRequests, 1);
    // R47: the page's one heading is the family title, drawn in squares.
    expect(_heading('Almost there'), findsOneWidget);

    await tester.ensureVisible(find.text('Resend verification email'));
    await tester.pump();
    await tester.tap(find.text('Resend verification email'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(resendRequests, 1);
    expect(
      find.text('Could not resend verification email. Please try again.'),
      findsNothing,
    );
    // Second review, 7: never the server's sentence; the page says it itself.
    expect(find.text('Email is already verified.'), findsNothing);
    expect(_heading('Done'), findsOneWidget);
    expect(find.text('Your email and password are ready for recovery sign-in.'),
        findsOneWidget);
    expect(find.text('Resend verification email'), findsNothing);
  });

  // Second review, 7: a delivery failure and a refusal look like failures.
  for (final status in [200, 400]) {
    testWidgets(
        'a resend answered $status with server words shows none of them',
        (tester) async {
      final api = BackendApiService()..setAuthTokenForTesting('cached-token');
      api.setHttpClient(MockClient((request) async {
        final resend = request.url.path == '/api/auth/resend-verification';
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': !resend || status == 200,
            if (resend) 'message': 'Server words in English.',
            if (resend && status != 200) 'error': 'Server words in English.',
            'data': <String, dynamic>{
              'hasEmail': true,
              'hasPassword': true,
              'email': 'person@example.invalid',
              'emailVerified': false,
              'emailAuthEnabled': true,
              'emailVerificationSent': false,
              'requiresEmailVerification': true,
            },
          }),
          resend ? status : 200,
          headers: const {'content-type': 'application/json'},
        );
      }));
      await tester.pumpWidget(_buildHarness(
        walletProvider: WalletProvider(deferInit: true),
        profileProvider: ProfileProvider(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.ensureVisible(find.text('Resend verification email'));
      await tester.pump();
      await tester.tap(find.text('Resend verification email'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Server words in English.'), findsNothing);
      expect(
          find.text('Could not resend verification email. Please try again.'),
          findsOneWidget);
    });
  }

  for (final requiresVerification in [false, true]) {
    testWidgets(
        'email registration treats requiresEmailVerification=$requiresVerification by fields',
        (tester) async {
      final api = BackendApiService()..setAuthTokenForTesting('cached-token');
      api.setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/auth/account-security-status') {
          return jsonAnswer(200, {
            'success': true,
            'data': {
              'hasEmail': false,
              'hasPassword': false,
              'emailVerified': false,
              'emailAuthEnabled': true,
            },
          });
        }
        if (request.url.path == '/api/auth/register/email') {
          expect(request.headers['Authorization'], 'Bearer cached-token');
          return jsonAnswer(200, {
            'success': true,
            'message': requiresVerification
                ? 'Password added; verification required.'
                : 'No verification is needed.',
            'data': {
              'emailVerificationSent': false,
              'requiresEmailVerification': requiresVerification,
              'securityStatus': {
                'hasEmail': true,
                'hasPassword': true,
                'email': 'person@example.invalid',
                'emailVerified': !requiresVerification,
                'emailAuthEnabled': true,
              },
            },
          });
        }
        return http.Response('Not Found', 404);
      }));

      await tester.pumpWidget(_buildHarness(
        walletProvider: WalletProvider(deferInit: true),
        profileProvider: ProfileProvider(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(
          find.widgetWithText(TextField, 'Email'), 'person@example.invalid');
      await tester.enterText(
          find.widgetWithText(TextField, 'Password'), 'Password123');
      await tester.enterText(
          find.widgetWithText(TextField, 'Confirm password'), 'Password123');
      final submit = find.text('Secure account');
      await tester.ensureVisible(submit);
      await tester.pump();
      await tester.tap(submit);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      if (requiresVerification) {
        expect(find.text('The mail was not sent. Try again.'), findsOneWidget);
        expect(find.text('Password added to your account.'), findsNothing);
      } else {
        expect(find.text('The mail was not sent. Try again.'), findsNothing);
        expect(find.text('Password added to your account.'), findsOneWidget);
        expect(
            find.text(
                'Your email and password are ready for recovery sign-in.'),
            findsOneWidget);
        expect(find.byType(TextField), findsNothing);
      }
    });
  }

  testWidgets(
      'secure account uses password-only mode when email already exists',
      (tester) async {
    final walletProvider = WalletProvider(deferInit: true)
      ..setCurrentWalletAddressForTesting('wallet1');
    final profileProvider = ProfileProvider();
    final api = BackendApiService();
    api.setAuthTokenForTesting('cached-token');

    var addPasswordRequests = 0;
    api.setHttpClient(
      MockClient((request) async {
        if (request.url.path == '/api/auth/account-security-status') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                'hasEmail': true,
                'hasPassword': false,
                'email': 'google@example.com',
                'emailVerified': true,
                'emailAuthEnabled': true,
              },
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/api/auth/account-security/password') {
          addPasswordRequests += 1;
          expect(request.headers['Authorization'], 'Bearer cached-token');
          return http.Response(
            jsonEncode(<String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                'user': <String, dynamic>{
                  'email': 'google@example.com',
                  'emailVerified': true,
                },
                'securityStatus': <String, dynamic>{
                  'hasEmail': true,
                  'hasPassword': true,
                  'email': 'google@example.com',
                  'emailVerified': true,
                  'emailAuthEnabled': true,
                },
              },
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        return http.Response('Not Found', 404);
      }),
    );

    await tester.pumpWidget(
      _buildHarness(
        walletProvider: walletProvider,
        profileProvider: profileProvider,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // R47: the page's one heading is the family title, drawn in squares.
    expect(_heading('Password'), findsOneWidget);
    expect(find.text('google@example.com'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Email'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Password'),
      'Password123',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm password'),
      'Password123',
    );

    await tester.ensureVisible(find.text('Add password'));
    await tester.pump();
    await tester.tap(find.text('Add password'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(addPasswordRequests, 1);
    expect(_heading('Done'), findsOneWidget);
  });

  // Review of 23 December, 8.
  for (final sent in [true, false]) {
    testWidgets(
        'a resend that fails is shown in the ${sent ? 'sent' : 'secured'} state',
        (tester) async {
      final api = BackendApiService()..setAuthTokenForTesting('cached-token');
      api.setHttpClient(MockClient((request) async {
        Object body = {
          'success': true,
          'data': <String, dynamic>{
            'hasEmail': !sent,
            'hasPassword': !sent,
            if (!sent) 'email': 'person@example.invalid',
            'emailVerified': false,
            'emailAuthEnabled': true,
            'emailVerificationSent': true,
          },
        };
        final failing = request.url.path == '/api/auth/resend-verification';
        return http.Response(failing ? '{"success":false}' : jsonEncode(body),
            failing ? 500 : 200,
            headers: const {'content-type': 'application/json'});
      }));
      await tester.pumpWidget(_buildHarness(
        walletProvider: WalletProvider(deferInit: true),
        profileProvider: ProfileProvider(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      if (sent) {
        await tester.enterText(
            find.widgetWithText(TextField, 'Email'), 'person@example.invalid');
        await tester.enterText(
            find.widgetWithText(TextField, 'Password'), 'Password123');
        await tester.enterText(
            find.widgetWithText(TextField, 'Confirm password'), 'Password123');
        await tester.ensureVisible(find.text('Secure account'));
        await tester.pump();
        await tester.tap(find.text('Secure account'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await tester.ensureVisible(find.text('Resend verification email'));
      await tester.pump();
      await tester.tap(find.text('Resend verification email'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(
          find.text('Could not resend verification email. Please try again.'),
          findsOneWidget);
      // Review 5, 5: above the main button, never below (R68).
      expect(
          tester.getRect(find.byType(KubusProblemLine)).bottom,
          lessThanOrEqualTo(tester
              .getRect(
                  find.widgetWithText(KubusButton, sent ? 'Done' : 'Continue'))
              .top));
    });
  }

  // Third review, 2: the server's sentence is never shown, and nothing says
  // that an address is taken.
  for (final (name, mode, status, line) in const [
    (
      'a taken address',
      'add',
      409,
      'We could not add that email and password. Check the email, or try a '
          'different one.'
    ),
    (
      'a refused request',
      'add',
      400,
      'We could not add that email and password. Check the email, or try a '
          'different one.'
    ),
    ('a server fault', 'add', 500, 'Something went wrong. Try again.'),
    ('undelivered mail', 'add', 200, 'The mail was not sent. Try again.'),
    ('a server fault', 'password', 500, 'Something went wrong. Try again.'),
    (
      'a password already set',
      'password',
      409,
      'Something went wrong. Try again.'
    ),
    (
      'a limit',
      'password',
      429,
      'Too many requests. Try again in about 2 min.'
    ),
  ]) {
    testWidgets('secure account $mode: $name is told in our words',
        (tester) async {
      final api = BackendApiService()..setAuthTokenForTesting('cached-token');
      api.setHttpClient(MockClient((request) async {
        final statusAsked =
            request.url.path == '/api/auth/account-security-status';
        final body = statusAsked
            ? {
                'success': true,
                'data': <String, dynamic>{
                  'hasEmail': mode == 'password',
                  'hasPassword': false,
                  if (mode == 'password') 'email': 'person@example.invalid',
                  'emailVerified': false,
                  'emailAuthEnabled': true,
                },
              }
            : {
                'success': status == 200,
                'message': 'Server words in English.',
                if (status != 200)
                  'error': 'User already exists. Server words in English.',
                if (status == 200)
                  'data': <String, dynamic>{
                    'emailVerificationSent': false,
                    'emailDeliveryMessage': 'Server words in English.',
                  },
              };
        return http.Response(jsonEncode(body), statusAsked ? 200 : status,
            headers: const {
              'content-type': 'application/json',
              'retry-after': '120',
            });
      }));
      await tester.pumpWidget(_buildHarness(
        walletProvider: WalletProvider(deferInit: true),
        profileProvider: ProfileProvider(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      if (mode == 'add') {
        await tester.enterText(
            find.widgetWithText(TextField, 'Email'), 'person@example.invalid');
      }
      await tester.enterText(
          find.widgetWithText(TextField, 'Password'), 'Password123');
      await tester.enterText(
          find.widgetWithText(TextField, 'Confirm password'), 'Password123');
      final button =
          find.text(mode == 'add' ? 'Secure account' : 'Add password');
      await tester.ensureVisible(button.last);
      await tester.pump();
      await tester.tap(button.last);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.textContaining('Server words'), findsNothing);
      expect(find.textContaining('already exists'), findsNothing);
      expect(find.text(line), findsOneWidget);
    });
  }

  testWidgets('a status that cannot be read says nothing about a reset link',
      (tester) async {
    // No session: neither the request nor the cache can answer.
    BackendApiService()
        .setHttpClient(MockClient((_) async => http.Response('not json', 500)));
    await tester.pumpWidget(_buildHarness(
      walletProvider: WalletProvider(deferInit: true),
      profileProvider: ProfileProvider(),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('reset your password'), findsNothing);
  });

  // Fourth sign-in review, 2: a request is out.
  testWidgets('secure account cannot be left while its request is out',
      (tester) async {
    final held = Completer<void>();
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    final api = BackendApiService()..setAuthTokenForTesting('cached-token');
    api.setHttpClient(MockClient((request) async {
      final register = request.url.path.endsWith('/register/email');
      if (register) await held.future;
      return http.Response(
        jsonEncode(<String, dynamic>{
          'success': !register,
          'data': <String, dynamic>{'hasEmail': false, 'hasPassword': false},
        }),
        register ? 500 : 200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    }));
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => WalletProvider(deferInit: true)),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ],
      child: const MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: Text('below')),
      ),
    ));
    unawaited(Navigator.of(tester.element(find.byType(Scaffold))).push(
        MaterialPageRoute<void>(builder: (_) => const SecureAccountScreen())));
    await settle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'person@example.invalid');
    await tester.enterText(fields.at(1), 'Password123');
    await tester.enterText(fields.at(2), 'Password123');
    await tester.ensureVisible(find.text(l.authSecureAccountButton));
    await tester.pump();
    await tester.tap(find.text(l.authSecureAccountButton));
    await settle();

    await tester.ensureVisible(find.byKey(const Key('page_back')));
    await tester.tap(find.byKey(const Key('page_back')));
    await tester.binding.handlePopRoute();
    await settle();
    expect(find.byType(SecureAccountScreen), findsOneWidget);

    held.complete();
    await settle();
    await tester.ensureVisible(find.byKey(const Key('page_back')));
    await tester.tap(find.byKey(const Key('page_back')));
    await settle();
    expect(find.byType(SecureAccountScreen), findsNothing);
    await tester.pump(const Duration(seconds: 20));
  });

  Future<void> fill(WidgetTester tester, Map<String, String> fields) async {
    for (final entry in fields.entries) {
      await tester.enterText(
          find.widgetWithText(TextField, entry.key), entry.value);
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  setUp(() {
    DeviceIdentityService.instance = DeviceIdentityService();
    BackendApiService().resetCredentialStoreForTesting();
  });

  testWidgets('a late password refusal cannot open confirmation for B',
      (tester) async {
    final late = Completer<http.Response>();
    final sent = <String?>[];
    final api = BackendApiService();
    AccountSessionFixture.start(accountId: 'A');
    addTearDown(AccountSessionFixture.end);
    api.setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/password')) {
        sent.add(request.headers['Authorization']);
        return late.future;
      }
      return jsonAnswer(200, {
        'success': true,
        'data': {
          'hasEmail': true,
          'email': '${api.authAccountKey}@example.test',
          'hasPassword': false,
          'emailVerified': true,
          'emailAuthEnabled': true,
        },
      });
    }));
    await tester.pumpWidget(_buildHarness(
      pushed: true,
      walletProvider: WalletProvider(deferInit: true),
      profileProvider: ProfileProvider(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final l =
        AppLocalizations.of(tester.element(find.byType(SecureAccountScreen)))!;

    await fill(tester, {
      l.commonPassword: 'Password123',
      l.commonConfirmPassword: 'Password123',
    });
    final submit = find.text(l.authSecureAccountAddPasswordButton);
    await tester.ensureVisible(submit);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(submit);
    await tester.pump(const Duration(milliseconds: 400));
    expect(sent.single, 'Bearer ${api.getAuthToken()}');
    await api.setAuthToken(AccountSessionFixture.jwt(accountId: 'B'));
    late.complete(reauthRequired());
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text(l.authReauthDialogTitle), findsNothing);
    expect(sent, hasLength(1));
    expect(find.text('Password123'), findsNothing);
  });

  testWidgets('adding a password confirms an old sign-in and goes on',
      (tester) async {
    SharedPreferences.setMockInitialValues(
        {'secure_account_email': 'person@example.test'});
    final token = AccountSessionFixture.jwt(accountId: 'sample');
    var tries = 0;
    final api = BackendApiService()..setAuthTokenForTesting(token);
    api.setHttpClient(MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/auth/account-security-status') {
        return jsonAnswer(200, {
          'success': true,
          'data': {
            'hasEmail': true,
            'email': 'person@example.test',
            'hasPassword': false,
            'emailVerified': true,
            'emailAuthEnabled': true,
          },
        });
      }
      if (path == '/api/auth/account-security/password') {
        return ++tries == 1
            ? reauthRequired()
            : jsonAnswer(200, {'success': true, 'data': <String, dynamic>{}});
      }
      if (path == '/api/auth/login/email') {
        return jsonAnswer(200, {
          'success': true,
          'data': {
            'token': token,
            'user': {'id': 'sample'},
          },
        });
      }
      return jsonAnswer(404, {'success': false});
    }));
    await tester.pumpWidget(_buildHarness(
      walletProvider: WalletProvider(deferInit: true),
      profileProvider: ProfileProvider(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final l =
        AppLocalizations.of(tester.element(find.byType(SecureAccountScreen)))!;

    await fill(tester, {
      l.commonPassword: 'Password123',
      l.commonConfirmPassword: 'Password123',
    });
    final submit = find.text(l.authSecureAccountAddPasswordButton);
    await tester.ensureVisible(submit);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(submit);
    await confirmWithPassword(tester);

    expect(tries, 2);
    expect(find.text(l.authSecureAccountPasswordAddedToast), findsOneWidget);
  });

  testWidgets('adding an email confirms with the wallet and goes on',
      (tester) async {
    final token =
        AccountSessionFixture.jwt(accountId: 'sample', wallet: 'wallet1');
    var tries = 0;
    var signed = 0;
    final api = BackendApiService()..setAuthTokenForTesting(token);
    api.setHttpClient(MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/auth/account-security-status') {
        return jsonAnswer(200, {
          'success': true,
          'data': {
            'hasEmail': false,
            'hasPassword': false,
            'emailVerified': false,
            'emailAuthEnabled': true,
          },
        });
      }
      if (path == '/api/auth/register/email') {
        return ++tries == 1
            ? reauthRequired()
            : jsonAnswer(200, {
                'success': true,
                'data': {
                  'requiresEmailVerification': true,
                  'emailVerificationSent': true,
                },
              });
      }
      if (path == '/api/auth/challenge') {
        return jsonAnswer(200, {'success': true, 'message': 'made-up message'});
      }
      if (path == '/api/auth/login') {
        return jsonAnswer(200, {
          'success': true,
          'data': {
            'token': token,
            'user': {'id': 'sample'},
          },
        });
      }
      return jsonAnswer(404, {'success': false});
    }));
    await tester.pumpWidget(_buildHarness(
      walletProvider: _SigningWallet(() => signed++),
      profileProvider: ProfileProvider(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final l =
        AppLocalizations.of(tester.element(find.byType(SecureAccountScreen)))!;

    await fill(tester, {
      'Email': 'person@example.test',
      l.commonPassword: 'Password123',
      l.commonConfirmPassword: 'Password123',
    });
    final submit = find.text('Secure account');
    await tester.ensureVisible(submit);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(submit);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final sign = find.text(l.reauthSheetWalletAction);
    await tester.ensureVisible(sign);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(sign);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(signed, 1);
    expect(tries, 2);
    expect(find.textContaining(l.authVerifyEmailSentTo('person@example.test')),
        findsOneWidget);
  });
}
