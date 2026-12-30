import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/providers/account_security_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/screens/web3/wallet/mnemonic_reveal_screen.dart';
import 'package:art_kubus/services/account_closure_coordinator.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/services/wallet_recovery_flow_service.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:art_kubus/widgets/account_closure_flow.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:art_kubus/widgets/security/security_hub_view.dart';
import 'package:art_kubus/widgets/security_gate_overlay.dart';
import 'package:art_kubus/widgets/wallet_backup_prompts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/qa_platform_provider.dart';
import '../support/settings_navigation.dart';

const _address = 'wallet123wallet123wallet123wallet123';

/// A wallet account whose phrase lies on this device.
class _Wallet extends WalletProvider {
  _Wallet({this.saved = false}) : super(deferInit: true);

  final bool saved;
  int asked = 0;
  String? replacedBy;
  int disconnects = 0;
  int restores = 0;
  int imports = 0;

  @override
  Future<CachedMnemonicDeletionRisk> getCachedMnemonicDeletionRisk({
    String? replacedBy,
  }) async {
    asked++;
    this.replacedBy = replacedBy;
    return CachedMnemonicDeletionRisk(
        mayBeLost: !saved, walletAddress: _address);
  }

  @override
  String? get currentWalletAddress => _address;
  @override
  bool get hasWalletIdentity => true;
  @override
  bool get canTransact => true;
  @override
  Future<bool> hasPin() async => true;
  @override
  Future<bool> hasPinOrThrow() async => true;
  @override
  Future<bool> canUseBiometrics() async => false;
  @override
  Future<bool> cachedMnemonicMayRemain() async => false;
  @override
  Future<String?> readCachedMnemonic() async => 'made up words';

  @override
  Future<void> disconnectWallet({
    bool preserveAuthenticatedWallet = true,
    bool withinCleanup = false,
  }) async {
    disconnects++;
  }
}

/// A device that holds another wallet than the account's own.
class _RecoveringWallet extends _Wallet {
  bool failBackupLookup = false;
  EncryptedWalletBackupDefinition? backupDefinition;
  int passkeyAttempts = 0;
  int passwordAttempts = 0;

  @override
  Future<String> deriveWalletAddressFromMnemonic(String mnemonic) async =>
      _address;

  @override
  Future<String> importWalletFromMnemonic(
    String mnemonic, {
    DerivedKeyPairResult? preDerived,
    bool markBackedUp = true,
    bool syncBackend = true,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    imports++;
    return _address;
  }

  @override
  bool get canTransact => false;
  @override
  Future<EncryptedWalletBackupDefinition?> getEncryptedWalletBackup({
    String? walletAddress,
    bool refresh = false,
  }) async {
    restores++;
    if (failBackupLookup) throw StateError('backup lookup unavailable');
    return backupDefinition;
  }

  @override
  Future<bool> restoreSignerFromEncryptedWalletBackupPasskey({
    String? walletAddress,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    passkeyAttempts++;
    return false;
  }

  @override
  Future<bool> restoreSignerFromEncryptedWalletBackup({
    required String recoveryPassword,
    String? walletAddress,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    passwordAttempts++;
    return false;
  }
}

EncryptedWalletBackupDefinition _backupFor(
  String walletAddress, {
  List<WalletBackupPasskeyDefinition> passkeys =
      const <WalletBackupPasskeyDefinition>[],
}) =>
    EncryptedWalletBackupDefinition(
      walletAddress: walletAddress,
      version: 1,
      kdfName: 'argon2id',
      kdfParams: const <String, dynamic>{},
      salt: 'salt',
      wrappedDekNonce: 'wrapped-nonce',
      wrappedDekCiphertext: 'wrapped-ciphertext',
      mnemonicNonce: 'mnemonic-nonce',
      mnemonicCiphertext: 'mnemonic-ciphertext',
      passkeys: passkeys,
    );

class _Gate extends SecurityGateProvider {
  int logouts = 0;
  bool locked = false;

  @override
  bool get isLocked => locked;
  @override
  bool get isLockDecisionPending => false;
  @override
  Future<bool> requireSensitiveActionVerification() async => true;
  @override
  Future<void> logout({bool preserveWallet = false}) async => logouts++;
}

class _SaveRedirectCoordinator extends PostAuthCoordinator {
  _SaveRedirectCoordinator(
    this.wallet, {
    this.passkeySupportCheckForTesting,
  });

  final _RecoveringWallet wallet;
  final Future<bool> Function()? passkeySupportCheckForTesting;
  final Completer<void> _otherReads = Completer<void>();
  WalletRecoveryResult? recoveryResult;

  bool get otherReadsCompleted => _otherReads.isCompleted;

  void finishOtherReads() {
    if (!_otherReads.isCompleted) _otherReads.complete();
  }

  @override
  Future<PostAuthResult> complete({
    required BuildContext context,
    required AuthOrigin origin,
    required Map<String, dynamic> payload,
    String? redirectRoute,
    Object? redirectArguments,
    String? walletAddress,
    Object? userId,
    bool embedded = false,
    bool modalReauth = false,
    bool requiresWalletBackup = false,
    bool requiresWalletSetup = false,
    bool registrationOpenedFromSignIn = false,
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
    Future<void> Function()? onBeforeSavedItemsSync,
    required ValueChanged<PostAuthStage> onStageChanged,
  }) async {
    final recovery =
        const WalletRecoveryFlowService().recoverSignerForAccountWallet(
      context: context,
      walletAddress: _address,
      walletProvider: wallet,
      securityGateProvider: context.read<SecurityGateProvider>(),
      origin: WalletRecoveryOrigin.postAuth,
      passkeySupportCheckForTesting: passkeySupportCheckForTesting,
    );
    await _otherReads.future;
    recoveryResult = await recovery;
    return PostAuthResult(
      completed: true,
      accountKey: 'account-a',
      isSessionCurrent: () => true,
      routeName: '/done',
    );
  }
}

class _ClosureApi implements AccountClosureApi {
  int calls = 0;

  @override
  int get authSessionEpoch => 0;
  @override
  Future<int> deleteMyAccount({
    AccountClosureReceiptListener? onReceipt,
    AccountClosureStageListener? onStage,
  }) async =>
      ++calls;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l = AppLocalizationsEn();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    installEmptySecureStorage();
    BackendApiService()
        .setHttpClient(MockClient((_) async => http.Response('{}', 404)));
    AccountSessionFixture.start(accountId: 'account-a', wallet: _address);
  });
  tearDown(() {
    debugAccountClosureCoordinator = null;
    AccountSessionFixture.end();
  });

  Future<void> pump(
    WidgetTester tester,
    Widget home,
    _Wallet wallet, {
    _Gate? gate,
    AccountSecurityProvider? security,
    TransitionBuilder? builder,
    Map<String, WidgetBuilder> routes = const <String, WidgetBuilder>{},
  }) async {
    tester.view.physicalSize = const Size(600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ConfigProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => GlassCapabilitiesProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => CollabProvider()),
        ChangeNotifierProvider(create: (_) => NavigationProvider()),
        ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
        ChangeNotifierProvider(create: (_) => EmailPreferencesProvider()),
        ChangeNotifierProvider(
            create: (_) => SupportCenterProvider(supportEnabled: true)),
        ChangeNotifierProvider<PlatformProvider>.value(
            value: qaPlatformProvider()),
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider(
            create: (_) => Web3Provider()..bindWalletProvider(wallet)),
        ChangeNotifierProvider<SecurityGateProvider>.value(
            value: gate ?? _Gate()),
        if (security != null)
          ChangeNotifierProvider<AccountSecurityProvider>.value(
              value: security),
        ChangeNotifierProvider(
          create: (_) => ProfileProvider()
            ..setCurrentUser(UserProfile(
              id: 'account-a',
              userId: 'account-a',
              walletAddress: _address,
              username: 'tester',
              displayName: 'Tester',
              bio: '',
              avatar: '',
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            )),
        ),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: builder,
        routes: routes,
        home: home,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pump();
    await tester.tap(find.text(text).last);
    await settle(tester);
  }

  /// Opens the question a second time after Cancel, and goes through it.
  /// [started] counts what the entry does once it may go on.
  Future<void> expectAsked(
    WidgetTester tester,
    Future<void> Function() open,
    int Function() started,
  ) async {
    await open();
    expect(find.text(l.walletPhraseLossWarningTitle), findsOneWidget);
    expect(
        find.textContaining(WalletUtils.shortAddress(_address)), findsWidgets);
    expect(started(), 0);
    await tap(tester, l.commonCancel);
    expect(find.text(l.walletPhraseLossWarningTitle), findsNothing);
    expect(started(), 0);

    await open();
    await tap(tester, l.walletPhraseLossContinueAction);
    expect(find.text(l.walletPhraseLossConfirmTitle), findsOneWidget);
    expect(started(), 0, reason: 'the first yes is not the confirmation');
    await tap(tester, l.commonCancel);
    expect(started(), 0);

    await open();
    await tap(tester, l.walletPhraseLossContinueAction);
    await tap(tester, l.walletPhraseLossDeleteAction);
    // Signing out first tells the server, for a bounded time.
    for (var i = 0; i < 100 && started() == 0; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(started(), 1);
  }

  Widget host(Future<void> Function(BuildContext) run) => Scaffold(
        body: Builder(
          builder: (context) => TextButton(
              onPressed: () => unawaited(run(context)),
              child: const Text('go')),
        ),
      );

  group('the question', () {
    testWidgets('is not asked for a phrase that is saved', (tester) async {
      bool? answer;
      final wallet = _Wallet(saved: true);
      await pump(
          tester,
          host((context) async => answer =
              await showRecoveryPhraseDeletionConfirmation(context, wallet)),
          wallet);
      await tap(tester, 'go');
      expect(answer, isTrue);
      expect(find.text(l.walletPhraseLossWarningTitle), findsNothing);
    });

    testWidgets('offers to save the phrase first', (tester) async {
      bool? answer;
      final wallet = _Wallet();
      await pump(
          tester,
          host((context) async => answer =
              await showRecoveryPhraseDeletionConfirmation(context, wallet)),
          wallet);
      await tap(tester, 'go');
      await tap(tester, l.walletPhraseLossSaveAction);
      expect(
        answer,
        isNull,
        reason: 'the caller waits while the phrase is open',
      );
      expect(find.byType(MnemonicRevealScreen), findsOneWidget);
      await tap(tester, l.commonClose);
      expect(answer, isFalse, reason: 'nothing is deleted after Close either');
    });

    testWidgets('is asked once for two presses', (tester) async {
      final answers = <bool>[];
      final wallet = _Wallet();
      await pump(tester, host((context) async {
        for (var press = 0; press < 2; press++) {
          unawaited(showRecoveryPhraseDeletionConfirmation(context, wallet)
              .then(answers.add));
        }
      }), wallet);
      await tap(tester, 'go');
      expect(wallet.asked, 1);
      expect(answers, [false]);
      expect(find.text(l.walletPhraseLossWarningTitle), findsOneWidget);
    });
  });

  group('is asked before', () {
    testWidgets('disconnecting in Settings', (tester) async {
      final wallet = _Wallet();
      await pump(tester, const SettingsScreen(), wallet);
      await openWalletSettings(tester);
      await expectAsked(tester, () async {
        if (find.text(l.desktopSettingsDisconnectButton).evaluate().isEmpty) {
          await openSetting(tester, 'settings_tile_wallet_connection');
        }
        await tap(tester, l.desktopSettingsDisconnectButton);
      }, () => wallet.disconnects);
    });

    for (final (name, row, action) in [
      ('signing out', null, l.settingsLogoutTileTitle),
      ('resetting the app', 'settings_row_reset', l.settingsResetAppTileTitle),
    ]) {
      testWidgets(name, (tester) async {
        final wallet = _Wallet();
        await pump(tester, const SettingsScreen(), wallet);
        await openSetting(tester, 'settings_row_exit');
        if (row == null) {
          await tap(tester, action);
        } else {
          await openSetting(tester, row);
        }
        await expectAsked(
            tester, () => tap(tester, action), () => wallet.disconnects);
        // Signing out opens the way in, which reads the device for a moment.
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
      });
    }

    testWidgets('signing out everywhere', (tester) async {
      var requests = 0;
      final security = AccountSecurityProvider(
        fetch: () async => {
          'success': true,
          'data': {
            'capabilities': {'sessionControls': true},
            'sessions': {
              'lifetime': 'standard',
              'options': ['standard', '1d'],
              'pendingLifetime': null,
              'pendingFrom': null,
              'signedOutEverywhereAt': null,
            },
          },
        },
        signOutEverywhere: () async {
          requests++;
          throw const AccountSecurityHttpException(503);
        },
      )..bindAccount(
          accountId: 'account-a', isSignedIn: true, hasAccountToken: true);
      addTearDown(security.dispose);
      await pump(tester, const SettingsScreen(), _Wallet(), security: security);
      await openSetting(tester, 'settings_row_security');
      await expectAsked(tester, () async {
        await tap(tester, l.securityHubSignOutEverywhereAction);
        await tap(tester, l.securityHubSignOutEverywhereAction);
      }, () => requests);
    });

    for (final inline in [false, true]) {
      testWidgets('disconnecting on the wallet page (inline: $inline)',
          (tester) async {
        final wallet = _Wallet();
        await pump(
            tester,
            Scaffold(body: ConnectWallet(embedded: true, authInline: inline)),
            wallet);
        await expectAsked(
            tester,
            () => tap(tester, l.connectWalletConnectedDisconnectButton),
            () => wallet.disconnects);
      });
    }

    testWidgets('signing out while securing the device', (tester) async {
      final gate = _Gate();
      await pump(
          tester,
          const Scaffold(
              body: SecurityHubView(mode: SecurityHubMode.requiredSetup)),
          _Wallet(),
          gate: gate);
      await expectAsked(tester, () => tap(tester, l.settingsLogoutButton),
          () => gate.logouts);
    });

    testWidgets('closing the account', (tester) async {
      final api = _ClosureApi();
      debugAccountClosureCoordinator = AccountClosureCoordinator(api: api);
      await pump(tester, host(confirmAndCloseAccount), _Wallet());
      await tap(tester, 'go');
      await tap(tester, l.commonContinue);
      expect(find.text(l.walletPhraseLossWarningTitle), findsOneWidget);
      await tap(tester, l.commonCancel);
      expect(find.text(l.settingsDeleteAccountFinalConfirmationBody),
          findsNothing);

      await tap(tester, 'go');
      await tap(tester, l.commonContinue);
      await tap(tester, l.walletPhraseLossContinueAction);
      await tap(tester, l.walletPhraseLossDeleteAction);
      expect(find.text(l.settingsDeleteAccountFinalConfirmationBody),
          findsOneWidget);
      expect(api.calls, 0);
    });

    testWidgets("read-only recovery does not ask to delete the phrase",
        (tester) async {
      final wallet = _RecoveringWallet();
      const own = _address;
      final results = <WalletRecoveryResultKind>[];
      await pump(
          tester,
          host((context) async => results.add(
                (await const WalletRecoveryFlowService()
                        .recoverSignerForAccountWallet(
                  context: context,
                  walletAddress: own,
                  walletProvider: wallet,
                  securityGateProvider: context.read<SecurityGateProvider>(),
                  origin: WalletRecoveryOrigin.postAuth,
                ))
                    .kind,
              )),
          wallet);
      await tap(tester, 'go');
      expect(find.text(l.walletPhraseLossWarningTitle), findsNothing);
      expect(wallet.asked, 0);
      expect(find.text(l.walletRecoveryContinueReadOnlyAction), findsOneWidget);
      await tap(tester, l.walletRecoveryContinueReadOnlyAction);
      expect(results, [WalletRecoveryResultKind.readOnlyChosen]);
      expect(wallet.asked, 0);
      expect(wallet.disconnects, 0);
    });

    testWidgets('a failed backup lookup keeps the read-only choice available',
        (tester) async {
      final wallet = _RecoveringWallet()..failBackupLookup = true;
      const own = 'own123own123own123own123own123own123';
      final results = <WalletRecoveryResultKind>[];
      await pump(
          tester,
          host((context) async => results.add(
                (await const WalletRecoveryFlowService()
                        .recoverSignerForAccountWallet(
                  context: context,
                  walletAddress: own,
                  walletProvider: wallet,
                  securityGateProvider: context.read<SecurityGateProvider>(),
                  origin: WalletRecoveryOrigin.postAuth,
                ))
                    .kind,
              )),
          wallet);
      await tap(tester, 'go');

      expect(find.text(l.walletRecoveryBackupLookupFailed), findsOneWidget);
      expect(find.text(l.walletRecoveryContinueReadOnlyAction), findsOneWidget);
      expect(find.text(l.walletRecoveryImportPhraseAction), findsOneWidget);
      expect(find.text(l.walletPhraseLossWarningTitle), findsNothing);
      await tap(tester, l.commonCancel);
      expect(results, [WalletRecoveryResultKind.cancelled]);
      expect(wallet.asked, 0);
      expect(wallet.disconnects, 0);
    });

    testWidgets('cancelling the deletion question does not import a phrase',
        (tester) async {
      final wallet = _RecoveringWallet();
      const own = _address;
      final results = <WalletRecoveryResultKind>[];
      await pump(
          tester,
          host((context) async => results.add(
                (await const WalletRecoveryFlowService()
                        .recoverSignerForAccountWallet(
                  context: context,
                  walletAddress: own,
                  walletProvider: wallet,
                  securityGateProvider: context.read<SecurityGateProvider>(),
                  origin: WalletRecoveryOrigin.postAuth,
                ))
                    .kind,
              )),
          wallet);

      await tap(tester, 'go');
      await tap(tester, l.walletRecoveryImportPhraseAction);
      await tester.enterText(
        find.byType(TextFormField),
        'abandon abandon abandon abandon abandon abandon '
        'abandon abandon abandon abandon abandon about',
      );
      await tap(tester, l.walletRecoveryImportPhraseAction);
      expect(find.text(l.walletPhraseLossWarningTitle), findsOneWidget);

      await tap(tester, l.commonCancel);
      expect(wallet.imports, 0);
      expect(wallet.disconnects, 0);
      expect(wallet.asked, 1);
      expect(await wallet.readCachedMnemonic(), 'made up words');
      expect(find.text(l.walletRecoveryImportPhraseAction), findsOneWidget);
      await tap(tester, l.commonCancel);
      expect(results, [WalletRecoveryResultKind.noBackupAvailable]);
    });

    for (final path in <String>['password', 'phrase']) {
      testWidgets('saving from $path waits for the reveal page before redirect',
          (tester) async {
        final wallet = _RecoveringWallet()
          ..backupDefinition = _backupFor(_address);
        final coordinator = _SaveRedirectCoordinator(wallet);
        var redirectCount = 0;
        await pump(
          tester,
          PostAuthLoadingScreen(
            payload: const <String, dynamic>{},
            origin: AuthOrigin.emailPassword,
            coordinator: coordinator,
            embedded: false,
          ),
          wallet,
          routes: <String, WidgetBuilder>{
            '/done': (_) {
              redirectCount++;
              return const Scaffold(body: Text('redirected'));
            },
          },
        );

        if (path == 'password') {
          await tap(tester, l.walletRecoveryUsePasswordAction);
        } else {
          await tap(tester, l.walletRecoveryImportPhraseAction);
          await tester.enterText(
            find.byType(TextFormField),
            'abandon abandon abandon abandon abandon abandon '
            'abandon abandon abandon abandon abandon about',
          );
          await tap(tester, l.walletRecoveryImportPhraseAction);
        }
        expect(find.text(l.walletPhraseLossWarningTitle), findsOneWidget);

        await tap(tester, l.walletPhraseLossSaveAction);
        expect(find.byType(MnemonicRevealScreen), findsOneWidget);
        expect(find.text(l.mnemonicRevealShowButton), findsOneWidget);
        expect(coordinator.recoveryResult, isNull);
        expect(redirectCount, 0);

        coordinator.finishOtherReads();
        await settle(tester);
        expect(coordinator.otherReadsCompleted, isTrue);
        expect(coordinator.recoveryResult, isNull);
        // Still in place under the words, not replaced by the redirect.
        expect(find.byType(PostAuthLoadingScreen, skipOffstage: false),
            findsOneWidget);
        expect(find.byType(MnemonicRevealScreen), findsOneWidget);
        await tap(tester, l.mnemonicRevealShowButton);
        // The page numbers the words and shows each on its own.
        for (final word in const <String>['made', 'up', 'words']) {
          expect(find.text(word), findsOneWidget);
        }
        expect(wallet.imports, 0);
        expect(redirectCount, 0);

        await tap(tester, l.commonClose);
        expect(find.text('redirected'), findsOneWidget);
        expect(coordinator.recoveryResult?.kind,
            WalletRecoveryResultKind.cancelled);
        expect(redirectCount, 1);
      });
    }

    testWidgets('passkey Save waits for reveal when browser support exists',
        (tester) async {
      final passkey = const WalletBackupPasskeyDefinition(
        credentialId: 'credential',
        transports: <String>['internal'],
      );
      final wallet = _RecoveringWallet()
        ..backupDefinition = _backupFor(_address, passkeys: [passkey]);
      final coordinator = _SaveRedirectCoordinator(
        wallet,
        passkeySupportCheckForTesting: () async => true,
      );
      var redirectCount = 0;
      await pump(
        tester,
        PostAuthLoadingScreen(
          payload: const <String, dynamic>{},
          origin: AuthOrigin.emailPassword,
          coordinator: coordinator,
          embedded: false,
        ),
        wallet,
        routes: <String, WidgetBuilder>{
          '/done': (_) {
            redirectCount++;
            return const Scaffold(body: Text('redirected'));
          },
        },
      );

      final supported =
          kIsWeb && AppConfig.isFeatureEnabled('walletBackupPasskeyWeb');
      if (!supported) {
        expect(find.text(l.walletRecoveryUsePasskeyAction), findsNothing);
        expect(wallet.asked, 0);
        coordinator.finishOtherReads();
        await tap(tester, l.walletRecoveryContinueReadOnlyAction);
        expect(find.text('redirected'), findsOneWidget);
        expect(redirectCount, 1);
        return;
      }

      await tap(tester, l.walletRecoveryUsePasskeyAction);
      expect(find.text(l.walletPhraseLossWarningTitle), findsOneWidget);
      await tap(tester, l.walletPhraseLossSaveAction);
      expect(find.byType(MnemonicRevealScreen), findsOneWidget);
      expect(coordinator.recoveryResult, isNull);
      coordinator.finishOtherReads();
      await settle(tester);
      expect(coordinator.recoveryResult, isNull);
      expect(
        find.byType(PostAuthLoadingScreen, skipOffstage: false),
        findsOneWidget,
      );
      await tap(tester, l.mnemonicRevealShowButton);
      // The page numbers the words and shows each on its own.
      for (final word in const <String>['made', 'up', 'words']) {
        expect(find.text(word), findsOneWidget);
      }
      expect(wallet.imports, 0);
      expect(redirectCount, 0);
      await tap(tester, l.commonClose);
      expect(find.text('redirected'), findsOneWidget);
      expect(redirectCount, 1);
    });

    testWidgets('read-only stays available before a stored passkey is used',
        (tester) async {
      final passkey = const WalletBackupPasskeyDefinition(
        credentialId: 'credential',
        transports: <String>['internal'],
      );
      final wallet = _RecoveringWallet()
        ..backupDefinition = _backupFor(_address, passkeys: [passkey]);
      final results = <WalletRecoveryResultKind>[];
      await pump(
          tester,
          host((context) async => results.add(
                (await const WalletRecoveryFlowService()
                        .recoverSignerForAccountWallet(
                  context: context,
                  walletAddress: _address,
                  walletProvider: wallet,
                  securityGateProvider: context.read<SecurityGateProvider>(),
                  origin: WalletRecoveryOrigin.postAuth,
                  passkeySupportCheckForTesting: () async => true,
                ))
                    .kind,
              )),
          wallet);

      await tap(tester, 'go');
      expect(find.text(l.walletRecoveryContinueReadOnlyAction), findsOneWidget);
      expect(wallet.asked, 0);
      expect(wallet.passkeyAttempts, 0);
      final passkeyAvailable =
          kIsWeb && AppConfig.isFeatureEnabled('walletBackupPasskeyWeb');
      if (passkeyAvailable) {
        expect(find.text(l.walletRecoveryUsePasskeyAction), findsOneWidget);
      } else {
        expect(find.text(l.walletRecoveryUsePasskeyAction), findsNothing);
      }
      await tap(tester, l.walletRecoveryContinueReadOnlyAction);
      expect(results, [WalletRecoveryResultKind.readOnlyChosen]);
      expect(wallet.asked, 0);
      expect(wallet.passkeyAttempts, 0);
      expect(wallet.disconnects, 0);
    });

    testWidgets('unsupported passkey is omitted from recovery choices',
        (tester) async {
      final wallet = _RecoveringWallet()
        ..backupDefinition = _backupFor(_address, passkeys: const [
          WalletBackupPasskeyDefinition(
            credentialId: 'credential',
            transports: <String>['internal'],
          ),
        ]);
      final results = <WalletRecoveryResultKind>[];
      await pump(
          tester,
          host((context) async => results.add(
                (await const WalletRecoveryFlowService()
                        .recoverSignerForAccountWallet(
                  context: context,
                  walletAddress: _address,
                  walletProvider: wallet,
                  securityGateProvider: context.read<SecurityGateProvider>(),
                  origin: WalletRecoveryOrigin.postAuth,
                  passkeySupportCheckForTesting: () async => false,
                ))
                    .kind,
              )),
          wallet);

      await tap(tester, 'go');
      expect(find.text(l.walletRecoveryUsePasskeyAction), findsNothing);
      expect(find.text(l.walletRecoveryUsePasswordAction), findsOneWidget);
      expect(find.text(l.walletRecoveryImportPhraseAction), findsOneWidget);
      expect(find.text(l.walletRecoveryContinueReadOnlyAction), findsOneWidget);
      await tap(tester, l.commonCancel);
      expect(results, [WalletRecoveryResultKind.cancelled]);
      expect(wallet.asked, 0);
      expect(wallet.passkeyAttempts, 0);
      expect(wallet.imports, 0);
      expect(wallet.disconnects, 0);
      expect(await wallet.readCachedMnemonic(), 'made up words');
    });

    testWidgets('cancelling before password restore leaves the phrase',
        (tester) async {
      final wallet = _RecoveringWallet()
        ..backupDefinition = _backupFor(_address);
      final results = <WalletRecoveryResultKind>[];
      await pump(
          tester,
          host((context) async => results.add(
                (await const WalletRecoveryFlowService()
                        .recoverSignerForAccountWallet(
                  context: context,
                  walletAddress: _address,
                  walletProvider: wallet,
                  securityGateProvider: context.read<SecurityGateProvider>(),
                  origin: WalletRecoveryOrigin.postAuth,
                ))
                    .kind,
              )),
          wallet);

      await tap(tester, 'go');
      await tap(tester, l.walletRecoveryUsePasswordAction);
      expect(find.text(l.walletPhraseLossWarningTitle), findsOneWidget);
      await tap(tester, l.commonCancel);
      expect(results, [WalletRecoveryResultKind.cancelled]);
      expect(wallet.passkeyAttempts, 0);
      expect(wallet.passwordAttempts, 0);
      expect(wallet.imports, 0);
      expect(wallet.disconnects, 0);
      expect(await wallet.readCachedMnemonic(), 'made up words');
    });
  });

  group('the lock screen', () {
    Future<_Gate> lock(WidgetTester tester, _Wallet wallet) async {
      final gate = _Gate()..locked = true;
      await pump(tester, const Scaffold(body: Text('app')), wallet,
          gate: gate,
          builder: (_, child) => SecurityGateOverlay(child: child!));
      return gate;
    }

    testWidgets('asks before signing out, and shows no phrase', (tester) async {
      final gate = await lock(tester, _Wallet());

      await tap(tester, l.settingsLogoutButton);
      expect(find.text(l.walletPhraseLossWarningTitle), findsOneWidget);
      expect(find.text(l.walletPhraseLossUnlockFirst), findsOneWidget);
      expect(find.textContaining('made up words'), findsNothing);
      await tap(tester, l.commonUnlock);
      expect(find.text(l.walletPhraseLossWarningTitle), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      expect(gate.logouts, 0);

      await tap(tester, l.settingsLogoutButton);
      await tap(tester, l.walletPhraseLossContinueAction);
      await tap(tester, l.commonCancel);
      expect(gate.logouts, 0);

      await tap(tester, l.settingsLogoutButton);
      await tap(tester, l.walletPhraseLossContinueAction);
      await tap(tester, l.walletPhraseLossDeleteAction);
      expect(gate.logouts, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('signs out at once with a saved phrase', (tester) async {
      final gate = await lock(tester, _Wallet(saved: true));
      await tap(tester, l.settingsLogoutButton);
      expect(gate.logouts, 1);
    });
  });

  test('English and Slovenian recovery copy says the same thing', () {
    final en = AppLocalizationsEn();
    final sl = AppLocalizationsSl();
    const address = '12345678...abcdef';

    expect(en.walletRecoveryPhraseOtherWalletTitle, 'Recovery phrase');
    expect(sl.walletRecoveryPhraseOtherWalletTitle, 'Obnovitvena fraza');
    expect(
      en.walletRecoveryPhraseOtherWalletNotice(address),
      'This phrase opens wallet $address. On a shared device, continue only if you recognise it as yours.',
    );
    expect(
      sl.walletRecoveryPhraseOtherWalletNotice(address),
      'Ta fraza odpre denarnico $address. Če napravo uporablja še kdo, '
      'nadaljuj samo, če prepoznaš svojo denarnico.',
    );
    expect(
      en.connectWalletSignOutFirst,
      'To use another wallet, sign out first.',
    );
    expect(
      sl.connectWalletSignOutFirst,
      'Če želiš uporabiti drugo denarnico, se najprej odjavi.',
    );
    expect(
      en.walletPhraseLossWarningBody(address),
      'We do not know whether you have the phrase for wallet $address saved '
      'anywhere else. If you continue, we will delete it from this device. '
      'Without it, you could lose access to the wallet.',
    );
    expect(
      sl.walletPhraseLossWarningBody(address),
      'Ne vemo, ali imaš frazo za denarnico $address shranjeno še kje. Če '
      'nadaljuješ, jo bomo izbrisali s te naprave. Brez nje lahko izgubiš '
      'dostop do denarnice.',
    );
    expect(
      en.walletSetupUnsavedPhraseError,
      'This device holds the phrase for another wallet. Save it in Settings '
      'first.',
    );
    expect(
      sl.walletSetupUnsavedPhraseError,
      'Na napravi je fraza za drugo denarnico. Najprej jo shrani v nastavitvah.',
    );
    expect(
      en.connectWalletImportInvalidMnemonicWordCountError(3),
      'Expected 12 or 24 words, got 3.',
    );
    expect(
      sl.connectWalletImportInvalidMnemonicWordCountError(3),
      'Pričakovanih je 12 ali 24 besed, vnesenih je 3.',
    );
  });
}
