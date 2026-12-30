import '../../support/settings_navigation.dart';
import 'package:art_kubus/widgets/settings_confirmation.dart';
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/email_preferences.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/onboarding/onboarding_flow_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/browser_session/browser_session_api.dart';
import 'package:art_kubus/services/browser_session/browser_session_controller.dart';
import 'package:art_kubus/services/telemetry/telemetry_service.dart';
import 'package:art_kubus/utils/user_profile_navigation.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../support/account_session_fixture.dart';
import '../../support/qa_platform_provider.dart';
import '../../support/semantics_tree.dart';

/// A wallet account: the wallet identity is on this device.
class _WalletAccountWallet extends WalletProvider {
  _WalletAccountWallet() : super(deferInit: true);

  @override
  String? get currentWalletAddress => 'wallet123';

  @override
  bool get hasWalletIdentity => true;

  @override
  Future<bool> hasPin() async => true;

  @override
  Future<bool> hasPinOrThrow() async => true;

  @override
  Future<bool> canUseBiometrics() async => true;
}

/// A walletless account (#437): no wallet identity on this device.
class _WalletlessWallet extends WalletProvider {
  _WalletlessWallet() : super(deferInit: true);

  @override
  String? get currentWalletAddress => null;

  @override
  bool get hasWalletIdentity => false;

  @override
  Future<bool> hasPin() async => true;

  @override
  Future<bool> hasPinOrThrow() async => true;

  @override
  Future<bool> canUseBiometrics() async => true;
}

class _FailingDisconnectWallet extends _WalletAccountWallet {
  int disconnectCalls = 0;

  @override
  Future<void> disconnectWallet({
    bool preserveAuthenticatedWallet = true,
    bool withinCleanup = false,
  }) async {
    disconnectCalls += 1;
    throw StateError('fixture disconnect failed');
  }
}

class _GatedDisconnectWallet extends _WalletAccountWallet {
  final Completer<void> disconnectStarted = Completer<void>();
  final Completer<void> allowDisconnect = Completer<void>();
  int disconnectCalls = 0;

  @override
  Future<void> disconnectWallet({
    bool preserveAuthenticatedWallet = true,
    bool withinCleanup = false,
  }) async {
    disconnectCalls += 1;
    disconnectStarted.complete();
    await allowDisconnect.future;
  }
}

class _ResetWallet extends _WalletlessWallet {
  @override
  Future<void> disconnectWallet({
    bool preserveAuthenticatedWallet = true,
    bool withinCleanup = false,
  }) async {}

  @override
  Future<bool> cachedMnemonicMayRemain() async => false;

  @override
  Future<void> clearPin({Duration? timeout}) async {}
}

class _HeldClearCredentialStore extends AuthCredentialStore {
  _HeldClearCredentialStore() : super(web: true);

  final started = Completer<void>();
  final release = Completer<CredentialCleanupResult>();

  @override
  Future<CredentialCleanupResult> clear() {
    if (!started.isCompleted) started.complete();
    return release.future;
  }
}

class _ResetBrowserSessionApi implements BrowserSessionApi {
  _ResetBrowserSessionApi(
    this.revoke, {
    this.logoutGate,
    this.logoutStarted,
  });

  final bool revoke;
  final Completer<void>? logoutGate;
  final Completer<void>? logoutStarted;
  int logoutCalls = 0;

  @override
  Future<BrowserSessionResult> issue({required String loginToken}) async =>
      BrowserSessionResult.failure(BrowserSessionOutcome.disabled);

  @override
  Future<BrowserSessionResult> restore() async =>
      BrowserSessionResult.failure(BrowserSessionOutcome.disabled);

  @override
  Future<BrowserSessionResult> logout() async {
    logoutCalls += 1;
    if (logoutStarted != null && !logoutStarted!.isCompleted) {
      logoutStarted!.complete();
    }
    if (logoutGate != null) await logoutGate!.future;
    return revoke
        ? BrowserSessionResult.success(<String, dynamic>{'success': true})
        : BrowserSessionResult.failure(BrowserSessionOutcome.unavailable);
  }
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var attempt = 0; attempt < 200 && !condition(); attempt++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(condition(), isTrue, reason: 'the held operation should settle');
}

class _FakeEmailPreferencesProvider extends EmailPreferencesProvider {
  _FakeEmailPreferencesProvider() : super();

  @override
  bool get initialized => true;

  @override
  bool get isLoading => false;

  @override
  EmailPreferences get preferences => EmailPreferences.defaults();
}

Widget _app({
  required bool walletless,
  required bool mobile,
  WalletProvider? walletOverride,
}) {
  final wallet = walletOverride ??
      (walletless ? _WalletlessWallet() : _WalletAccountWallet());
  final web3Provider = Web3Provider()..bindWalletProvider(wallet);
  // The held account is the one behind the live session.
  AccountSessionFixture.start(
    accountId: 'settings-logout-profile',
    wallet: walletless ? null : 'wallet123',
  );
  final profile = ProfileProvider()
    ..setCurrentUser(
      UserProfile(
        id: 'settings-logout-profile',
        userId: 'settings-logout-profile',
        walletAddress: walletless ? '' : 'wallet123',
        username: 'tester',
        displayName: 'Tester',
        bio: '',
        avatar: '',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ConfigProvider>(create: (_) => ConfigProvider()),
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
      ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
      ChangeNotifierProvider<GlassCapabilitiesProvider>(
        create: (_) => GlassCapabilitiesProvider(),
      ),
      ChangeNotifierProvider<NotificationProvider>(
        create: (_) => NotificationProvider(),
      ),
      ChangeNotifierProvider<WalletProvider>.value(value: wallet),
      ChangeNotifierProvider<Web3Provider>.value(value: web3Provider),
      ChangeNotifierProvider<PlatformProvider>.value(
        value: qaPlatformProvider(),
      ),
      ChangeNotifierProvider<ProfileProvider>.value(value: profile),
      ChangeNotifierProvider<NavigationProvider>(
        create: (_) => NavigationProvider(),
      ),
      ChangeNotifierProvider<SavedItemsProvider>(
        create: (_) => SavedItemsProvider(),
      ),
      ChangeNotifierProvider<SecurityGateProvider>(
        create: (_) => SecurityGateProvider(),
      ),
      ChangeNotifierProvider<EmailPreferencesProvider>(
        create: (_) => _FakeEmailPreferencesProvider(),
      ),
      ChangeNotifierProvider<SupportCenterProvider>(
        create: (_) => SupportCenterProvider(supportEnabled: true),
      ),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
    ),
  );
}

void main() {
  // A signed-in surface has a live session behind its held profile.
  setUp(() => AccountSessionFixture.start(accountId: 'test-account'));
  tearDown(AccountSessionFixture.end);

  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = AppLocalizationsEn();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // Sign-out now waits for the credential clear itself (ruling F), and an
    // unmocked plugin call never answers under the widget test's fake clock.
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    // Its queue belongs to the zone of the test that last used it, and sign-out
    // and reset now wait for it.
    TelemetryService.resetForTesting();
    BackendApiService()
      ..resetCredentialStoreForTesting(
        store: AuthCredentialStore(web: true),
      )
      ..setAuthTokenForTesting(null)
      ..debugSetBrowserSessionForTesting(null);
    BackendApiService().setHttpClient(
      MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{'success': false}),
          404,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
  });

  Future<void> openDesktopLogoutDialog(
    WidgetTester tester, {
    required bool walletless,
    WalletProvider? walletOverride,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _app(
        walletless: walletless,
        mobile: false,
        walletOverride: walletOverride,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    await openSetting(tester, 'settings_category_exit');
    await tester.tap(find.text(l10n.commonContinue));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> openMobileLogoutDialog(
    WidgetTester tester, {
    required bool walletless,
    WalletProvider? walletOverride,
  }) async {
    // The default test surface, as the mobile settings harness uses: a 390 px
    // surface overflows a settings row unrelated to the logout copy.
    await tester.pumpWidget(
      _app(
        walletless: walletless,
        mobile: true,
        walletOverride: walletOverride,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    await openSetting(tester, 'settings_row_exit');
    final tile = find.text(l10n.settingsLogoutTileTitle);
    await tester.scrollUntilVisible(
      tile,
      300,
      scrollable: find
          .descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    // scrollUntilVisible can leave a fling running; a tap during it is lost.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(tile);
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('desktop walletless logout dialog does not mention a wallet',
      (tester) async {
    await openDesktopLogoutDialog(tester, walletless: true);

    expect(find.text(l10n.settingsLogoutDialogBody), findsNothing);
    expect(
      find.descendant(
        of: find.byType(SettingsConfirmation),
        matching: find.text(l10n.settingsLogoutDialogBodyAccountOnly),
      ),
      findsOneWidget,
    );
  });

  testWidgets('desktop wallet account logout dialog still discloses the wallet',
      (tester) async {
    await openDesktopLogoutDialog(tester, walletless: false);

    expect(find.text(l10n.settingsLogoutDialogBody), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SettingsConfirmation),
        matching: find.text(l10n.settingsLogoutDialogBodyAccountOnly),
      ),
      findsNothing,
    );
  });

  testWidgets('mobile walletless logout dialog does not mention a wallet',
      (tester) async {
    await openMobileLogoutDialog(tester, walletless: true);

    expect(find.text(l10n.settingsLogoutDialogBody), findsNothing);
    expect(
      find.text(l10n.settingsLogoutDialogBodyAccountOnly),
      findsOneWidget,
    );
  });

  testWidgets('mobile wallet account logout dialog still discloses the wallet',
      (tester) async {
    await openMobileLogoutDialog(tester, walletless: false);

    expect(find.text(l10n.settingsLogoutDialogBody), findsOneWidget);
    expect(
      find.text(l10n.settingsLogoutDialogBodyAccountOnly),
      findsNothing,
    );
  });

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} sign-out is single-flight while disconnecting the wallet',
      (tester) async {
        final wallet = _GatedDisconnectWallet();
        if (mobile) {
          await openMobileLogoutDialog(
            tester,
            walletless: false,
            walletOverride: wallet,
          );
        } else {
          await openDesktopLogoutDialog(
            tester,
            walletless: false,
            walletOverride: wallet,
          );
        }

        final confirm = find.widgetWithText(
          TextButton,
          l10n.settingsLogoutTileTitle,
        );
        await tester.tap(confirm);
        for (var i = 0; i < 50 && wallet.disconnectCalls == 0; i += 1) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(wallet.disconnectCalls, 1);

        final dialog = find.byType(SettingsConfirmation);
        expect(dialog, findsOneWidget);
        expect(tester.widget<TextButton>(confirm).onPressed, isNull);
        expect(
          tester
              .widget<TextButton>(
                  find.widgetWithText(TextButton, l10n.commonCancel))
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<PopScope>(
                  find.descendant(of: dialog, matching: find.byType(PopScope)))
              .canPop,
          isFalse,
        );
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(dialog, findsOneWidget);
        expect(wallet.disconnectCalls, 1);

        wallet.allowDisconnect.complete();
        for (var i = 0; i < 300 && dialog.evaluate().isNotEmpty; i += 1) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(dialog, findsNothing);
        expect(wallet.disconnectCalls, 1);
        // Sign-out opens the onboarding surface, whose startup credential read
        // has a short bounded wait in widget tests.
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('desktop wallet disconnect reports only the provider result',
      (tester) async {
    final wallet = _FailingDisconnectWallet();
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _app(walletless: false, mobile: false, walletOverride: wallet),
    );
    await tester.pump(const Duration(seconds: 2));

    await openWalletSettings(tester);
    final disconnectTile =
        find.byKey(const Key('settings_tile_wallet_connection'));
    await tester.tap(disconnectTile);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(l10n.commonCancel));
    await tester.pump(const Duration(milliseconds: 300));
    expect(wallet.disconnectCalls, 0, reason: 'cancel has no side effect');

    await tester.tap(disconnectTile);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(l10n.desktopSettingsDisconnectButton));
    await tester.pump(const Duration(milliseconds: 300));
    expect(wallet.disconnectCalls, 1);
    expect(find.text(l10n.commonActionFailedToast), findsOneWidget);
    expect(
        find.text(l10n.desktopSettingsWalletDisconnectedToast), findsNothing);
  });

  testWidgets('desktop wallet disconnect reports success after the call ends',
      (tester) async {
    final wallet = _GatedDisconnectWallet();
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _app(walletless: false, mobile: false, walletOverride: wallet),
    );
    await tester.pump(const Duration(seconds: 2));

    await openWalletSettings(tester);
    await tester.tap(
      find.byKey(const Key('settings_tile_wallet_connection')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(l10n.desktopSettingsDisconnectButton));
    await tester.pump();
    await wallet.disconnectStarted.future;

    // One spoken thing while it runs: what is being done, not also "Loading".
    final semantics = tester.ensureSemantics();
    await tester.pump(const Duration(milliseconds: 300));
    final spoken = [for (final node in spokenNodes(tester)) node.label];
    expect(spoken.where((s) => s.contains(l10n.settingsPreferenceSaving)),
        hasLength(1));
    expect(spoken, isNot(contains(l10n.commonLoading)));
    semantics.dispose();

    final confirm = find.widgetWithText(
      ElevatedButton,
      l10n.desktopSettingsDisconnectButton,
    );
    final dialog = find.byType(KubusAlertDialog);
    expect(dialog, findsOneWidget);
    expect(tester.widget<ElevatedButton>(confirm).onPressed, isNull);
    expect(
      tester
          .widget<TextButton>(
              find.widgetWithText(TextButton, l10n.commonCancel))
          .onPressed,
      isNull,
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(dialog, findsOneWidget);
    expect(
        find.text(l10n.desktopSettingsWalletDisconnectedToast), findsNothing);
    expect(find.text(l10n.commonActionFailedToast), findsNothing);

    wallet.allowDisconnect.complete();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(wallet.disconnectCalls, 1);
    expect(
        find.text(l10n.desktopSettingsWalletDisconnectedToast), findsOneWidget);
    expect(find.text(l10n.commonActionFailedToast), findsNothing);
  });

  for (final (mobile, revoke) in <(bool, bool)>[
    (true, true),
    (true, false),
    (false, true),
    (false, false),
  ]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} reset app shows the '
      '${revoke ? 'confirmed' : 'pending'} browser sign-out message',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final logoutGate = Completer<void>();
        final logoutStarted = Completer<void>();
        final sessionApi = _ResetBrowserSessionApi(
          revoke,
          logoutGate: logoutGate,
          logoutStarted: logoutStarted,
        );
        final backend = BackendApiService()
          ..resetCredentialStoreForTesting(
            store: AuthCredentialStore(web: true),
          );
        backend.debugSetBrowserSessionForTesting(
          BrowserSessionController(
            api: sessionApi,
          ),
          isWeb: () => true,
        );
        addTearDown(() {
          backend.debugSetBrowserSessionForTesting(null);
          AccountSessionFixture.end();
        });

        tester.view.devicePixelRatio = 1.0;
        await tester.binding.setSurfaceSize(
          mobile ? const Size(430, 1100) : const Size(1600, 1200),
        );
        addTearDown(() async => tester.binding.setSurfaceSize(null));
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _app(
            walletless: true,
            mobile: mobile,
            walletOverride: _ResetWallet(),
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        await openSetting(
            tester, mobile ? 'settings_row_exit' : 'settings_category_exit');
        await openSetting(tester, 'settings_row_reset');
        if (!mobile) {
          await tester.tap(find.text(l10n.commonContinue));
          await tester.pump(const Duration(milliseconds: 300));
        }
        final resetButton =
            find.widgetWithText(TextButton, l10n.settingsResetAppTileTitle);
        final resetDialog = find.byType(SettingsConfirmation);
        expect(resetButton, findsOneWidget);
        expect(resetDialog, findsOneWidget);
        await tester.ensureVisible(resetButton);
        await tester.tap(resetButton);
        await logoutStarted.future;
        await tester.pump();
        final resetConfirm = find.widgetWithText(
          TextButton,
          l10n.settingsResetAppTileTitle,
        );
        expect(resetDialog, findsOneWidget);
        expect(tester.widget<TextButton>(resetConfirm).onPressed, isNull);
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, l10n.commonCancel),
              )
              .onPressed,
          isNull,
        );
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(resetDialog, findsOneWidget);
        expect(sessionApi.logoutCalls, 1);
        logoutGate.complete();
        for (var i = 0; i < 300 && resetDialog.evaluate().isNotEmpty; i += 1) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text(l10n.commonActionFailedToast), findsNothing);
        expect(resetDialog, findsNothing);
        expect(find.byType(SnackBar), findsOneWidget);

        expect(
          find.text(
            revoke
                ? l10n.settingsAppResetSuccessToast
                : l10n.settingsAppResetSessionPendingToast,
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            revoke
                ? l10n.settingsAppResetSessionPendingToast
                : l10n.settingsAppResetSuccessToast,
          ),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final reset in <bool>[false, true]) {
    testWidgets(
      '${reset ? 'reset' : 'sign-out'} leaves Settings after five seconds while cleanup continues',
      (tester) async {
        AccountIdentity.resetForTesting();
        TelemetryService.resetForTesting();
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final heldStore = _HeldClearCredentialStore();
        final backend = BackendApiService()
          ..resetCredentialStoreForTesting(store: heldStore)
          ..debugSetBrowserSessionForTesting(null);
        addTearDown(() {
          if (!heldStore.release.isCompleted) {
            heldStore.release.complete(
              const CredentialCleanupResult(
                complete: true,
                restartBlocked: true,
              ),
            );
          }
          AccountSessionFixture.end();
        });

        tester.view.devicePixelRatio = 1.0;
        await tester.binding.setSurfaceSize(const Size(1600, 1200));
        addTearDown(() async => tester.binding.setSurfaceSize(null));
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _app(
            walletless: true,
            mobile: false,
            walletOverride: _ResetWallet(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        if (reset) {
          await openSetting(tester, 'settings_category_exit');
          await openSetting(tester, 'settings_row_reset');
          await tester.tap(find.text(l10n.commonContinue));
          await tester.pump(const Duration(milliseconds: 300));
          final confirm = find.widgetWithText(
            TextButton,
            l10n.settingsResetAppTileTitle,
          );
          await tester.ensureVisible(confirm);
          await tester.tap(confirm);
        } else {
          await openSetting(tester, 'settings_category_exit');
          await tester.tap(find.text(l10n.commonContinue));
          await tester.pump(const Duration(milliseconds: 400));
          await tester.tap(
            find.widgetWithText(TextButton, l10n.settingsLogoutTileTitle),
          );
        }
        await heldStore.started.future.timeout(const Duration(seconds: 1));
        await tester.pump();
        expect(backend.authAccountKey, isEmpty);

        var signInCompleted = false;
        final signIn = backend
            .setAuthToken(
              AccountSessionFixture.jwt(accountId: 'settings-timeout-b'),
            )
            .then<void>((_) => signInCompleted = true);
        final signInTimeout = expectLater(
          signIn,
          throwsA(isA<TimeoutException>()),
        );
        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byType(SettingsConfirmation), findsNothing);
        expect(find.byType(OnboardingFlowScreen), findsOneWidget);
        expect(signInCompleted, isFalse);
        expect(
          find.text(
            reset
                ? l10n.settingsAppResetSessionPendingToast
                : l10n.settingsBrowserLogoutPending,
          ),
          findsOneWidget,
        );

        final publicProfileId = '88888888-8888-4888-8888-888888888888';
        final requests = <http.Request>[];
        backend.setHttpClient(MockClient((request) async {
          requests.add(request);
          if (request.url.path == '/api/profiles/$publicProfileId') {
            return http.Response(
              jsonEncode({
                'data': {
                  'id': publicProfileId,
                  'userId': '99999999-9999-4999-8999-999999999999',
                  'username': 'guest-public',
                  'displayName': 'Guest public profile',
                  'bio': '',
                  'avatar': '',
                  'followersCount': 3,
                  'followingCount': 2,
                  'postsCount': 1,
                  'isFollowing': false,
                },
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        }));
        final guestContext = tester.element(find.byType(OnboardingFlowScreen));
        // The future of a pushed page completes when the page is left.
        unawaited(UserProfileNavigation.open(
          guestContext,
          userId: publicProfileId,
        ));
        // Two seconds, well inside the sign-in's wait: nothing here may need
        // the held clean-up.
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('Guest public profile'), findsOneWidget,
            reason: 'guest navigation renders before credential cleanup ends');
        expect(
          requests.any((request) =>
              request.url.path == '/api/profiles/$publicProfileId'),
          isTrue,
        );
        expect(
          requests.any((request) =>
              request.url.path.toLowerCase().contains('follow') ||
              request.headers.keys.any(
                (key) => key.toLowerCase() == 'authorization',
              )),
          isFalse,
        );
        expect(signInCompleted, isFalse,
            reason: 'public content cannot release B while cleanup is held');

        await tester.pump(const Duration(seconds: 15));
        await signInTimeout;
        expect(signInCompleted, isFalse);
        expect(backend.authAccountKey, isEmpty);

        heldStore.release.complete(
          const CredentialCleanupResult(
            complete: true,
            restartBlocked: true,
          ),
        );
        await _pumpUntil(tester, () => !AccountIdentity.cleanupPending);
        await backend.setAuthToken(
          AccountSessionFixture.jwt(accountId: 'settings-timeout-b'),
        );
        expect(backend.authAccountKey, 'settings-timeout-b');
      },
    );
  }
}
