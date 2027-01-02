import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/forgot_password_screen.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/auth/verify_email_screen.dart';
import 'package:art_kubus/screens/introduction/approval_page.dart';
import 'package:art_kubus/screens/introduction/profile_page.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/wallet_action_guard.dart';
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/widgets/auth_entry_controls.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:art_kubus/widgets/google_sign_in_button.dart';
import 'package:art_kubus/widgets/google_sign_in_web_button.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/common/kubus_password_visibility_toggle.dart';
import 'package:art_kubus/widgets/security/security_hub_view.dart';
import 'package:art_kubus/widgets/security/two_step_entry_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';

/// The wallet step on its own.
class _StepHost extends StatefulWidget {
  const _StepHost({super.key});

  @override
  State<_StepHost> createState() => _StepHostState();
}

class _StepHostState extends State<_StepHost> with InlineWalletFlow<_StepHost> {
  @override
  ValueChanged<bool>? get busyListener => null;

  @override
  bool get postAuthActive => false;

  @override
  void hidePassword() {}

  @override
  Widget build(BuildContext context) => const SizedBox();
}

Widget _app(Widget child) => MaterialApp(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: child),
    );

final _routes = <RouteSettings>[];

Widget _authApp(Widget home, {WalletProvider? wallet}) => MultiProvider(
      providers: [
        ChangeNotifierProvider<WalletProvider>(
            create: (_) => wallet ?? WalletProvider(deferInit: true)),
        ChangeNotifierProvider(create: (_) => CacheProvider()),
        ChangeNotifierProvider(create: (_) => ChatProvider()),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
        ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
      ],
      child: MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: home,
        onGenerateRoute: (settings) {
          _routes.add(settings);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => Scaffold(body: Text('route ${settings.name}')),
          );
        },
      ),
    );

class _CooldownProbe extends StatefulWidget {
  const _CooldownProbe();

  @override
  State<_CooldownProbe> createState() => _CooldownProbeState();
}

class _CooldownProbeState extends State<_CooldownProbe> {
  late final _cooldown = PasswordCooldown(
    isMounted: () => mounted,
    updateState: (update) => setState(update),
  );

  @override
  void dispose() {
    _cooldown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(_cooldown.isActive ? 'active' : 'clear'),
          TextButton(
            onPressed: () => setState(() => _cooldown.setDeadline(
                DateTime.now().add(const Duration(milliseconds: 300)))),
            child: const Text('short'),
          ),
          TextButton(
            onPressed: () => setState(() => _cooldown.setDeadline(
                DateTime.now().add(const Duration(milliseconds: 700)))),
            child: const Text('long'),
          ),
        ],
      );
}

/// A restored session that holds no wallet.
class _NoWallet extends WalletProvider {
  _NoWallet() : super(deferInit: true);

  @override
  WalletSessionPhase get sessionPhase => WalletSessionPhase.ready;
}

class _GovernanceWallet extends WalletProvider {
  _GovernanceWallet({required this.signer, required this.accountWallet})
      : super(deferInit: true);

  final bool signer;
  final String? accountWallet;
  var accountReads = 0;
  Completer<String?>? heldAccountWallet;

  @override
  String? get currentWalletAddress => 'wallet123';

  @override
  bool get hasWalletIdentity => true;

  @override
  bool get canTransact => signer;

  @override
  WalletAuthoritySnapshot get authority => WalletAuthoritySnapshot(
        state: signer
            ? WalletAuthorityState.localSignerReady
            : WalletAuthorityState.walletReadOnly,
        signerSource:
            signer ? WalletSignerSource.local : WalletSignerSource.none,
        walletAddress: 'wallet123',
        hasLocalSigner: signer,
        hasExternalSigner: false,
        externalWalletConnected: false,
        externalWalletName: null,
        hasEncryptedBackup: false,
        encryptedBackupStatusKnown: true,
        hasPasskeyProtection: false,
        mnemonicBackupRequired: false,
        recoveryNeeded: false,
      );

  @override
  Future<String?> readAccountWallet() {
    accountReads++;
    return heldAccountWallet?.future ?? Future<String?>.value(accountWallet);
  }

  @override
  Future<bool> isManagedReconnectEligible() async => false;
}

const _accountId = 'wallet-account-parity';

UserProfile _user(String id, String wallet) => UserProfile(
      id: 'profile-$id',
      userId: id,
      walletAddress: wallet,
      username: 'tester',
      displayName: 'Tester',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

class _ReadProfile extends ProfileProvider {
  @override
  bool get hasHydratedProfile => true;
}

ProfileProvider _signedIn({String wallet = 'wallet123'}) {
  AccountSessionFixture.start(accountId: _accountId, wallet: wallet);
  addTearDown(AccountSessionFixture.end);
  return _ReadProfile()..setCurrentUser(_user(_accountId, wallet));
}

/// A page with one button; [press] runs with its context.
Future<void> _press(
  WidgetTester tester,
  ProfileProvider profile,
  WalletProvider wallet,
  Future<void> Function(BuildContext context) press,
) async {
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<ProfileProvider>.value(value: profile),
      ChangeNotifierProvider<WalletProvider>.value(value: wallet),
    ],
    child: MaterialApp(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      onGenerateRoute: (settings) {
        _routes.add(settings);
        return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const Scaffold(body: Text('opened')));
      },
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => press(context),
            child: const Text('act'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('act'));
  await tester.pump();
}

/// Every answer the governance check gave; one press gives at most one.
Future<List<bool>> _askGovernance(
  WidgetTester tester,
  ProfileProvider profile,
  WalletProvider wallet,
) async {
  final answers = <bool>[];
  await _press(tester, profile, wallet, (context) async {
    answers.add(await WalletActionGuard.ensureGovernanceAccess(
      context: context,
      profileProvider: profile,
      walletProvider: wallet,
    ));
  });
  return answers;
}

ProfilePage _profilePage({
  required String initialName,
  String initialUsername = '',
  IntroductionProfileDraft? draft,
}) =>
    ProfilePage(
      title: 'Profile',
      kind: IntroductionProfileKind.person,
      photo: const SizedBox.shrink(),
      photoLabel: 'Photo',
      addPhotoLabel: 'Add photo',
      nameLabel: 'Name',
      usernameLabel: 'Username',
      aboutLabel: 'About',
      aboutHint: 'About hint',
      practiceLabel: 'Practice',
      yearsLabel: 'Years',
      websiteLabel: 'Website',
      saveLabel: 'Save',
      laterLabel: 'Later',
      actionFailureFallback: 'Could not save',
      initialName: initialName,
      initialUsername: initialUsername,
      initialAbout: '',
      initialPractice: '',
      initialYears: '',
      initialWebsite: '',
      onChoosePhoto: () async => null,
      onSave: (_) async => null,
      onLater: () async => null,
      draft: draft,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installEmptySecureStorage();

  setUp(() {
    GoogleAuthService().setSignInOverrideForTesting(null);
    _routes.clear();
    BackendApiService().setAuthTokenForTesting(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // Tall enough that every control the tests press is on screen.
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.single;
    view.physicalSize = const Size(800, 1600);
    view.devicePixelRatio = 1;
    addTearDown(view.reset);
  });

  testWidgets('Google entry reports one successful result and clears busy',
      (tester) async {
    var calls = 0;
    final busy = <bool>[];
    final results = <GoogleAuthResult>[];
    GoogleAuthService().setSignInOverrideForTesting(() async {
      calls++;
      return GoogleAuthResult(
          idToken: 'test-token',
          email: 'person@example.invalid',
          displayName: null);
    });

    await tester.pumpWidget(_app(GoogleSignInWebButton(
      onAuthResult: (result) async => results.add(result),
      onBusyChanged: busy.add,
      isLoading: false,
      colorScheme: const ColorScheme.light(),
    )));
    await tester.tap(find.byType(GoogleSignInButton));
    await tester.pump();
    await tester.pump();

    expect(calls, 1);
    expect(results, hasLength(1));
    expect(results.single.email, 'person@example.invalid');
    expect(busy, [true, false]);
  });

  testWidgets('Google entry distinguishes cancel, timeout, and failure',
      (tester) async {
    final busy = <bool>[];
    final results = <GoogleAuthResult>[];
    final errors = <Object>[];
    final timeouts = <String>[];
    GoogleAuthService().setSignInOverrideForTesting(() async => null);
    await tester.pumpWidget(_app(GoogleSignInWebButton(
      onAuthResult: (result) async => results.add(result),
      onAuthError: errors.add,
      onAuthTimeout: timeouts.add,
      onBusyChanged: busy.add,
      isLoading: false,
      colorScheme: const ColorScheme.light(),
    )));
    await tester.tap(find.byType(GoogleSignInButton));
    await tester.pump();
    expect(busy, [true, false]);
    expect(results, isEmpty);
    expect(errors, isEmpty);
    expect(timeouts, isEmpty);

    final held = Completer<GoogleAuthResult?>();
    GoogleAuthService().setSignInOverrideForTesting(() => held.future);
    busy.clear();
    await tester.tap(find.byType(GoogleSignInButton));
    await tester.pump();
    await tester.pump(GoogleAuthService.interactiveLimit);
    await tester.pump();
    expect(busy, [true, false]);
    expect(timeouts, hasLength(1));
    expect(results, isEmpty);

    GoogleAuthService().setSignInOverrideForTesting(() async {
      throw StateError('test failure');
    });
    busy.clear();
    await tester.tap(find.byType(GoogleSignInButton));
    await tester.pump();
    await tester.pump();
    expect(errors.single, isA<StateError>());
    expect(busy, [true, false]);
  });

  testWidgets('Google entry ignores a result after the widget is removed',
      (tester) async {
    final held = Completer<GoogleAuthResult?>();
    final busy = <bool>[];
    final results = <GoogleAuthResult>[];
    final nextSessionResults = <GoogleAuthResult>[];
    GoogleAuthService().setSignInOverrideForTesting(() => held.future);
    await tester.pumpWidget(_app(GoogleSignInWebButton(
      onAuthResult: (result) async => results.add(result),
      onBusyChanged: busy.add,
      isLoading: false,
      colorScheme: const ColorScheme.light(),
    )));
    await tester.tap(find.byType(GoogleSignInButton));
    await tester.pump();
    final removed = tester.element(find.byType(GoogleSignInButton));
    await tester.pumpWidget(const SizedBox());
    expect(removed.mounted, isFalse);
    await tester.pumpWidget(_app(GoogleSignInWebButton(
      onAuthResult: (result) async => nextSessionResults.add(result),
      isLoading: false,
      colorScheme: const ColorScheme.light(),
    )));
    held.complete(GoogleAuthResult(
        idToken: 'late-token',
        email: 'person@example.invalid',
        displayName: null));
    await tester.pump();
    await tester.pump();

    expect(results, isEmpty);
    expect(nextSessionResults, isEmpty);
    expect(busy, [true, false]);
  });

  testWidgets('sign-in keeps the configured 400 refusal distinct from errors',
      (tester) async {
    var status = 400;
    BackendApiService().setHttpClient(MockClient((_) async => http.Response(
          jsonEncode(<String, Object>{
            'errorCode': 'EMAIL_PASSWORD_NOT_CONFIGURED',
          }),
          status,
          headers: const {'content-type': 'application/json'},
        )));
    await tester.pumpWidget(_authApp(const SignInScreen()));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(SignInScreen)))!;

    await tester.tap(find.text(l10n.authContinueWithEmail));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextField).first, 'person@example.invalid');
    await tester.enterText(find.byType(TextField).last, 'made-up-password');
    tester.widget<TextField>(find.byType(TextField).last).onSubmitted!('');
    await tester.pumpAndSettle();
    expect(
      find.text(AuthEmailSignInAlternatives.fromConfig()
          .refusedEmailSignInMessage(l10n)),
      findsOneWidget,
    );

    status = 500;
    tester.widget<TextField>(find.byType(TextField).last).onSubmitted!('');
    await tester.pumpAndSettle();
    expect(find.text(l10n.authEmailSignInFailed), findsOneWidget);
  });

  testWidgets('sign-in reports one host busy cycle for a cancelled Google run',
      (tester) async {
    final busy = <bool>[];
    final held = Completer<GoogleAuthResult?>();
    GoogleAuthService().setSignInOverrideForTesting(() => held.future);
    await tester.pumpWidget(_authApp(SignInScreen(onBusyChanged: busy.add)));

    await tester.tap(find.byType(GoogleSignInButton));
    await tester.pump();
    expect(busy, [true]);
    held.complete(null);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(busy, [true, false]);
  });

  testWidgets('email password returns hidden after opening and leaving reset',
      (tester) async {
    await tester.pumpWidget(_authApp(const SignInScreen()));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(SignInScreen)))!;
    await tester.tap(find.text(l10n.authContinueWithEmail));
    await tester.pumpAndSettle();
    final password = find.byType(TextField).last;
    await tester.enterText(password, 'made-up-password');
    expect(tester.widget<TextField>(password).obscureText, isTrue);
    await tester.tap(find.byType(KubusPasswordVisibilityToggle));
    await tester.pump();
    expect(tester.widget<TextField>(password).obscureText, isFalse);

    await tester.tap(find.text(l10n.authForgotPasswordLink));
    await tester.pumpAndSettle();
    expect(_routes.single.name, '/forgot-password');
    Navigator.of(tester.element(find.text('route /forgot-password'))).pop();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField).last).obscureText,
        isTrue);
  });

  testWidgets(
      'the later cooldown replaces the earlier timer and dispose clears',
      (tester) async {
    await tester.pumpWidget(_app(const _CooldownProbe()));
    await tester.tap(find.text('short'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('long'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('active'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('clear'), findsOneWidget);

    // The test itself fails on a timer left running after the page has gone.
    await tester.tap(find.text('long'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('two-step page holds Back while busy and confirms leaving codes',
      (tester) async {
    var backCount = 0;
    var doneCount = 0;

    Widget page({required bool busy, List<String>? codes}) =>
        _app(TwoStepEntryPage.withCodes(
          title: 'Two-step sign-in',
          onBack: () => backCount++,
          busy: busy,
          codes: codes,
          onCodesDone: () => doneCount++,
          children: const [Text('entry')],
        ));

    await tester.pumpWidget(page(busy: true));
    await tester.tap(find.byKey(const Key('page_back')));
    expect(backCount, 0);

    await tester.pumpWidget(page(busy: false));
    await tester.tap(find.byKey(const Key('page_back')));
    expect(backCount, 1);

    await tester.pumpWidget(page(busy: false, codes: const ['ABCD-EFGH']));
    await tester.tap(find.byKey(const Key('page_back')));
    await tester.pumpAndSettle();
    expect(find.text(AppLocalizationsEn().twoStepRecoveryCodesLeaveTitle),
        findsOneWidget);
    await tester.tap(find.text(AppLocalizationsEn().commonCancel));
    await tester.pumpAndSettle();
    expect(doneCount, 0);
    expect(backCount, 1);

    await tester.tap(find.byKey(const Key('page_back')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.text(AppLocalizationsEn().twoStepRecoveryCodesLeaveAction));
    await tester.pumpAndSettle();
    expect(doneCount, 1);
    expect(backCount, 1);
  });

  for (final (locale, strings) in <(Locale, AppLocalizations)>[
    (const Locale('en'), AppLocalizationsEn()),
    (const Locale('sl'), AppLocalizationsSl()),
  ]) {
    test('all auto-lock labels keep their stored-key order in $locale', () {
      final labels = autoLockLabels(strings);
      expect(labels.keys,
          orderedEquals(SettingsService.autoLockSecondsByLabel.keys));
      expect(labels.values, <String>[
        strings.settingsAutoLockImmediately,
        strings.settingsAutoLock10Seconds,
        strings.settingsAutoLock30Seconds,
        strings.settingsAutoLock1Minute,
        strings.settingsAutoLock5Minutes,
        strings.settingsAutoLock15Minutes,
        strings.settingsAutoLock30Minutes,
        strings.settingsAutoLock1Hour,
        strings.settingsAutoLock3Hours,
        strings.settingsAutoLock6Hours,
        strings.settingsAutoLock12Hours,
        strings.settingsAutoLock1Day,
        strings.settingsAutoLockNever,
      ]);
    });
  }

  testWidgets('profile draft keeps typed text and takes a late default',
      (tester) async {
    await tester.pumpWidget(_app(_profilePage(initialName: 'First name')));
    final name = find.byType(TextField).first;
    await tester.enterText(name, 'Typed name');
    tester.widget<TextField>(name).controller!.selection =
        const TextSelection.collapsed(offset: 5);
    await tester.pumpWidget(_app(_profilePage(
      initialName: 'Later server name',
      initialUsername: 'later_handle',
      draft: const IntroductionProfileDraft(
        name: 'Typed name',
        username: '',
        about: '',
        practice: '',
        yearsActive: '',
        website: '',
      ),
    )));

    final fields =
        tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields[0].controller!.text, 'Typed name');
    expect(fields[0].controller!.selection,
        const TextSelection.collapsed(offset: 5));
    expect(fields[1].controller!.text, 'later_handle');
  });

  testWidgets('approval draft keeps typed text and takes a late default',
      (tester) async {
    Widget page(String portfolio, String focus,
            [IntroductionApprovalDraft? draft]) =>
        _app(ApprovalPage(
          title: 'Approval',
          role: IntroductionApprovalRole.artist,
          state: IntroductionApprovalState.needsReview,
          statusSentence: 'Status',
          portfolioLabel: 'Portfolio',
          focusLabel: 'Focus',
          focusHint: 'Focus hint',
          statementLabel: 'Statement',
          sendLabel: 'Send',
          continueLabel: 'Continue',
          laterLabel: 'Later',
          failureFallback: 'Could not send',
          retryLabel: 'Retry',
          onSend: (_) async => null,
          onContinue: () async => null,
          onLater: () async => null,
          initialPortfolio: portfolio,
          initialFocus: focus,
          draft: draft,
        ));

    await tester.pumpWidget(page('First portfolio', ''));
    final first = find.byType(TextField).first;
    await tester.enterText(first, 'Typed portfolio');
    tester.widget<TextField>(first).controller!.selection =
        const TextSelection.collapsed(offset: 5);
    await tester.pumpWidget(page(
      'Later portfolio',
      'Later focus',
      const IntroductionApprovalDraft(
          portfolio: 'Typed portfolio', focus: '', statement: ''),
    ));

    final fields =
        tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields[0].controller!.text, 'Typed portfolio');
    expect(fields[0].controller!.selection,
        const TextSelection.collapsed(offset: 5));
    expect(fields[1].controller!.text, 'Later focus');
  });

  testWidgets('forgot-password return sends its trimmed address to sign-in',
      (tester) async {
    BackendApiService().setHttpClient(MockClient((_) async => http.Response(
          jsonEncode(<String, Object>{'success': true}),
          200,
          headers: const {'content-type': 'application/json'},
        )));
    await tester.pumpWidget(_authApp(const ForgotPasswordScreen()));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ForgotPasswordScreen)))!;
    await tester.enterText(find.byType(TextField), ' typed@example.invalid ');
    await tester.tap(find.byType(KubusButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.commonSignIn));
    await tester.pumpAndSettle();

    final route = _routes.singleWhere((entry) => entry.name == '/sign-in');
    expect(route.arguments, {'email': 'typed@example.invalid'});
  });

  for (final (typed, arguments) in <(String, Map<String, Object?>?)>[
    (' typed@example.invalid ', {'email': 'typed@example.invalid'}),
    ('  ', null),
  ]) {
    testWidgets('verification return sends "$typed" to sign-in trimmed',
        (tester) async {
      await tester.pumpWidget(_authApp(const VerifyEmailScreen(
        email: 'first@example.invalid',
        isWebForTesting: false,
      )));
      final l10n =
          AppLocalizations.of(tester.element(find.byType(VerifyEmailScreen)))!;
      await tester.enterText(find.byType(TextField), typed);
      await tester.ensureVisible(find.text(l10n.commonSignIn));
      await tester.tap(find.text(l10n.commonSignIn));
      await tester.pumpAndSettle();

      final route = _routes.singleWhere((entry) => entry.name == '/sign-in');
      expect(route.arguments, arguments);
    });
  }

  testWidgets('leaving with the step open ends its wait without an answer',
      (tester) async {
    var ended = 0;
    var answered = 0;
    final key = GlobalKey<_StepHostState>();
    await tester.pumpWidget(_app(_StepHost(key: key)));
    unawaited(key.currentState!
        .runWalletStep(
          onOpen: () {},
          onResult: (_, __, ___) async => answered++,
        )
        .then((_) => ended++));
    await tester.pump();
    expect(ended, 0);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    expect(ended, 1);
    expect(answered, 0);
  });

  for (final (page, host) in <(String, Widget)>[
    ('sign-in', const SignInScreen()),
    ('registration', const AuthMethodsPanel()),
  ]) {
    testWidgets(
      '$page opens the wallet step again after Back',
      (tester) async {
        await tester.pumpWidget(_authApp(host));
        final l10n =
            AppLocalizations.of(tester.element(find.byType(host.runtimeType)))!;
        final wallet = find.text(l10n.authUseWalletInstead);

        for (var round = 0; round < 2; round++) {
          await tester.ensureVisible(wallet);
          await tester.tap(wallet);
          await tester.pumpAndSettle();
          expect(wallet, findsNothing);
          await tester.tap(find.byKey(const Key('page_back')));
          await tester.pumpAndSettle();
          expect(wallet, findsOneWidget);
        }

        // Leaving the page with the step open answers its waiter quietly.
        await tester.tap(wallet);
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
      skip: !AppConfig.web3Enabled,
    );
  }

  testWidgets(
    'external connect with a wallet identity opens the external step',
    (tester) async {
      final wallet = WalletProvider(deferInit: true);
      await wallet.setReadOnlyWalletIdentity(
        'test-wallet-address',
        persist: false,
        loadData: false,
      );
      await _press(tester, _signedIn(), wallet, (context) async {
        WalletActionGuard.connectExternal(
            context: context, walletProvider: wallet);
      });
      await tester.pumpAndSettle();

      expect(_routes.single.name, '/connect-wallet?step=external');
    },
    skip: !AppConfig.web3Enabled,
  );

  testWidgets(
    'external connect without a wallet identity acquires a wallet first',
    (tester) async {
      final wallet = _NoWallet();
      await _press(tester, _signedIn(wallet: ''), wallet, (context) async {
        WalletActionGuard.connectExternal(
            context: context, walletProvider: wallet);
      });
      await tester.pumpAndSettle();

      expect(_routes.single.name, '/onboarding');
      expect((_routes.single.arguments! as Map)['requiresWalletSetup'], isTrue);
    },
    skip: !AppConfig.web3Enabled,
  );

  for (final (accountWallet, allowed) in <(String, bool)>[
    ('wallet123', true),
    ('other', false),
  ]) {
    testWidgets(
      'governance with account wallet $accountWallet answers $allowed',
      (tester) async {
        final wallet =
            _GovernanceWallet(signer: true, accountWallet: accountWallet);
        final answers = await _askGovernance(tester, _signedIn(), wallet);
        await tester.pumpAndSettle();

        expect(answers, [allowed]);
        expect(wallet.accountReads, 1);
        expect(_routes, isEmpty);
      },
      skip: !AppConfig.web3Enabled,
    );
  }

  testWidgets(
    'governance stops after signer refusal without reading account',
    (tester) async {
      final wallet =
          _GovernanceWallet(signer: false, accountWallet: 'wallet123');
      final answers = await _askGovernance(tester, _signedIn(), wallet);
      await tester.pumpAndSettle();

      expect(answers, [false]);
      expect(wallet.accountReads, 0);
      expect(_routes.single.name, '/connect-wallet');
    },
    skip: !AppConfig.web3Enabled,
  );

  testWidgets('governance stops after its account prompt loses the page',
      (tester) async {
    final wallet = _GovernanceWallet(signer: true, accountWallet: 'wallet123')
      ..heldAccountWallet = Completer<String?>();
    final answers = await _askGovernance(tester, _signedIn(), wallet);
    expect(wallet.accountReads, 1);

    await tester.pumpWidget(const SizedBox());
    wallet.heldAccountWallet!.complete('wallet123');
    await tester.pumpAndSettle();

    expect(answers, [false]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('governance stops when the account changes during its prompt',
      (tester) async {
    final profile = _signedIn();
    final wallet = _GovernanceWallet(signer: true, accountWallet: 'wallet123')
      ..heldAccountWallet = Completer<String?>();
    final answers = await _askGovernance(tester, profile, wallet);

    AccountSessionFixture.start(accountId: 'next-account', wallet: 'wallet123');
    profile.setCurrentUser(_user('next-account', 'wallet123'));
    wallet.heldAccountWallet!.complete('wallet123');
    await tester.pumpAndSettle();

    expect(answers, [false]);
  });
}
