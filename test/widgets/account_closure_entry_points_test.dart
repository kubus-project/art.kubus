import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/account_closure.dart';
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
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/account_closure_status_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/account_closure_coordinator.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:art_kubus/services/telemetry/telemetry_service.dart';
import 'package:art_kubus/widgets/account_closure_flow.dart';
import 'package:art_kubus/widgets/security/recent_sign_in_sheet.dart';
import '../support/settings_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/qa_platform_provider.dart';
import '../support/two_factor_answers.dart';

const _closureRouteText = 'closure-status-route';

/// Counts closure attempts. The DELETE response is lost after the stages, so
/// the outcome is pending and the test needs no real storage or sign-out.
class _CountingClosureApi implements AccountClosureApi {
  int calls = 0;

  @override
  int get authSessionEpoch => 1;

  @override
  Future<int> deleteMyAccount({
    AccountClosureStageListener? onStage,
    AccountClosureReceiptListener? onReceipt,
  }) async {
    calls += 1;
    onStage?.call(AccountClosureStage.preparing, authSessionEpoch);
    onStage?.call(AccountClosureStage.deleting, authSessionEpoch);
    throw TimeoutException('synthetic lost response');
  }
}

class _HeldPreferenceRemoveStore extends InMemorySharedPreferencesStore {
  _HeldPreferenceRemoveStore(this.heldKey) : super.withData(<String, Object>{});

  final String heldKey;

  final started = Completer<void>();
  final release = Completer<void>();
  final finished = Completer<void>();

  @override
  Future<bool> remove(String key) async {
    if (key == heldKey) {
      if (!started.isCompleted) started.complete();
      await release.future;
      final result = await super.remove(key);
      if (!finished.isCompleted) finished.complete();
      return result;
    }
    return super.remove(key);
  }
}

class _HeldSecondWalletAddressWriteStore
    extends InMemorySharedPreferencesStore {
  _HeldSecondWalletAddressWriteStore() : super.withData(<String, Object>{});

  bool armed = false;
  String? heldValue;
  int heldValueWrites = 0;
  final secondStarted = Completer<void>();
  final releaseSecond = Completer<void>();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (armed && key == 'flutter.wallet_address' && value == heldValue) {
      heldValueWrites += 1;
      if (heldValueWrites == 2) {
        secondStarted.complete();
        await releaseSecond.future;
      }
    }
    return super.setValue(valueType, key, value);
  }
}

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);
}

class _GatedSecureStorage extends FlutterSecureStorage {
  final Map<String, String> values = <String, String>{};
  Completer<void>? writeGate;
  Completer<void>? writeEntered;
  Completer<void>? deleteGate;
  Completer<void>? deleteEntered;

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key == AuthCredentialStore.closureReceiptKey && writeGate != null) {
      if (!(writeEntered?.isCompleted ?? true)) writeEntered!.complete();
      await writeGate!.future;
      writeGate = null;
    }
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      values[key];

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key == AuthCredentialStore.closureReceiptKey && deleteGate != null) {
      if (!(deleteEntered?.isCompleted ?? true)) deleteEntered!.complete();
      await deleteGate!.future;
      deleteGate = null;
    }
    values.remove(key);
  }
}

Widget _app(Widget home) {
  final wallet = _Wallet();
  final web3Provider = Web3Provider()..bindWalletProvider(wallet);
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
      ChangeNotifierProvider<ProfileProvider>(
        create: (_) => ProfileProvider()
          ..setCurrentUser(
            UserProfile(
              id: 'closure-entry-profile',
              userId: 'closure-entry-account',
              walletAddress: '',
              username: 'tester',
              displayName: 'Tester',
              bio: '',
              avatar: '',
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            ),
          ),
      ),
      ChangeNotifierProvider<NavigationProvider>(
        create: (_) => NavigationProvider(),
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
      routes: {
        '/account-closure': (context) {
          final arguments = ModalRoute.of(context)?.settings.arguments;
          return Stack(
            fit: StackFit.expand,
            children: [
              AccountClosureStatusScreen(
                operation:
                    arguments is AccountClosureStatusRoute ? arguments : null,
              ),
              const Positioned(
                top: 0,
                left: 0,
                child: IgnorePointer(child: Text(_closureRouteText)),
              ),
            ],
          );
        },
        '/onboarding': (_) => const Scaffold(body: Text('onboarding-route')),
      },
      home: home,
    ),
  );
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

/// Opens the account-deletion tile and confirms both dialogs.
///
Future<void> _deleteThroughUi(WidgetTester tester, AppLocalizationsEn l10n,
    {bool mobile = false}) async {
  await openSetting(
      tester, mobile ? 'settings_row_exit' : 'settings_category_exit');
  await openSetting(tester, 'settings_row_delete');
  if (!mobile) {
    await tester.tap(find.text(l10n.commonContinue));
    await tester.pump(const Duration(milliseconds: 500));
  }
  await tester.tap(find.widgetWithText(TextButton, l10n.commonContinue).last);
  await tester.pump(const Duration(milliseconds: 500));

  await tester.tap(
    find.widgetWithText(TextButton, l10n.settingsRequestDeletionButton),
  );
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var attempt = 0; attempt < 200 && !condition(); attempt++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(
    condition(),
    isTrue,
    reason: 'the held operation should have started',
  );
}

void main() {
  void startTestSession() {
    AccountIdentity.resetForTesting();
    TelemetryService.resetForTesting();
    BackendApiService().resetCredentialStoreForTesting();
    AccountSessionFixture.start(accountId: 'closure-entry-account');
  }

  tearDown(AccountSessionFixture.end);

  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = AppLocalizationsEn();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().setHttpClient(
      MockClient(
        (_) async => http.Response(
          jsonEncode(<String, dynamic>{'success': false}),
          404,
          headers: <String, String>{'content-type': 'application/json'},
        ),
      ),
    );
  });

  tearDown(() {
    debugAccountClosureCoordinator = null;
  });

  testWidgets(
    'desktop and mobile deletion entry points run the same coordinator',
    (tester) async {
      startTestSession();
      final api = _CountingClosureApi();
      debugAccountClosureCoordinator = AccountClosureCoordinator(api: api);
      final backend = BackendApiService()
        ..resetCredentialStoreForTesting(
          store: AuthCredentialStore(web: true),
        );
      await backend.loadAccountClosureReceipt();

      // Desktop uses the account category.
      tester.view.devicePixelRatio = 1.0;
      await tester.binding.setSurfaceSize(const Size(1600, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_app(const DesktopSettingsScreen()));
      await tester.pump(const Duration(seconds: 2));

      await tester.pump(const Duration(milliseconds: 300));

      await _deleteThroughUi(tester, l10n);

      expect(api.calls, 1, reason: 'desktop must use the shared coordinator');
      expect(
        find.text(_closureRouteText),
        findsOneWidget,
        reason: 'pending must open the closure status route',
      );

      // Mobile: a fresh tree, the same coordinator instance.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.binding.setSurfaceSize(const Size(430, 932));
      // The first deletion ended the session; the second tree is a fresh
      // signed-in account behind its own session.
      AccountSessionFixture.start(accountId: 'closure-entry-account');
      await tester.pumpWidget(_app(const SettingsScreen()));
      await tester.pump(const Duration(seconds: 2));

      await _deleteThroughUi(
        tester,
        l10n,
        mobile: true,
      );

      expect(api.calls, 2, reason: 'mobile must use the shared coordinator');
      expect(find.text(_closureRouteText), findsOneWidget);
      // The sign-out behind it waits a bounded time for the device's services.
      await tester.pump(const Duration(seconds: 10));
    },
  );

  testWidgets(
      'accepted DELETE opens status while the held cleanup blocks sign-in',
      (tester) async {
    startTestSession();
    final previousStore = SharedPreferencesStorePlatform.instance;
    final heldStore = _HeldPreferenceRemoveStore(
      'flutter.auth_last_sign_in_method_v1',
    );
    SharedPreferencesStorePlatform.instance = heldStore;
    SharedPreferences.resetStatic();
    addTearDown(() {
      if (!heldStore.release.isCompleted) {
        heldStore.release.complete();
      }
      AccountIdentity.resetForTesting();
      SharedPreferencesStorePlatform.instance = previousStore;
      SharedPreferences.resetStatic();
    });
    final backend = BackendApiService()
      ..resetCredentialStoreForTesting(
        store: AuthCredentialStore(web: true),
      )
      ..setAuthTokenForTesting(
        AccountSessionFixture.jwt(accountId: 'closure-entry-account'),
      );
    var deletes = 0;
    backend.setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/prepare')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'closure': {
              'operationId': '00000000-0000-4000-8000-000000000041',
              'statusToken': 'a' * 64,
            },
          }),
          200,
        );
      }
      if (request.method == 'DELETE') {
        deletes++;
        return http.Response('{"success":true}', 200);
      }
      return http.Response('{}', 404);
    }));
    debugAccountClosureCoordinator = null;
    await backend.loadAccountClosureReceipt();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_last_sign_in_method_v1', 'email');
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app(const DesktopSettingsScreen()));
    await tester.pump(const Duration(seconds: 2));

    await _deleteThroughUi(tester, l10n);

    expect(find.text(_closureRouteText), findsOneWidget,
        reason: 'accepted DELETE navigates from the receipt in hand');
    expect(heldStore.started.isCompleted, isTrue,
        reason: 'the real accepted closure reached local preference cleanup');
    expect(deletes, 1);
    expect(find.text(l10n.accountClosureContinue), findsOneWidget);

    final signIn = backend.setAuthToken(
      AccountSessionFixture.jwt(accountId: 'account-after-closure'),
    );
    var signInCompleted = false;
    unawaited(signIn.then<void>(
      (_) {
        signInCompleted = true;
      },
      onError: (Object _, StackTrace __) {},
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(signInCompleted, isFalse);
    expect(backend.authAccountKey, isEmpty);
    expect(heldStore.finished.isCompleted, isFalse);

    heldStore.release.complete();
    await tester.pump(const Duration(milliseconds: 100));
    await _pumpUntil(tester, () => signInCompleted);
    expect(heldStore.finished.isCompleted, isTrue);
    expect(backend.authAccountKey, 'account-after-closure');
    await prefs.setString('user_id', 'account-after-closure');
    await prefs.setBool('private_profile', false);
    await prefs.setBool('allow_messages', true);
    await tester.pump(const Duration(milliseconds: 100));

    expect(prefs.getString('user_id'), 'account-after-closure');
    expect(prefs.getBool('private_profile'), isFalse);
    expect(prefs.getBool('allow_messages'), isTrue);
  });

  testWidgets('a new session cannot overtake the held wallet disconnect',
      (tester) async {
    startTestSession();
    if (!AppConfig.web3Enabled) {
      markTestSkipped('The disconnect stage requires the web3-enabled build.');
      return;
    }
    const firstWallet = 'So11111111111111111111111111111111111111112';
    const nextWallet = 'So22222222222222222222222222222222222222223';
    final previousStore = SharedPreferencesStorePlatform.instance;
    final heldStore = _HeldPreferenceRemoveStore('flutter.wallet_address');
    SharedPreferencesStorePlatform.instance = heldStore;
    SharedPreferences.resetStatic();
    addTearDown(() {
      if (!heldStore.release.isCompleted) heldStore.release.complete();
      AccountIdentity.resetForTesting();
      SharedPreferencesStorePlatform.instance = previousStore;
      SharedPreferences.resetStatic();
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('wallet_address', firstWallet);
    await prefs.setString('wallet', firstWallet);
    await prefs.setString('walletAddress', firstWallet);
    await prefs.setBool('has_wallet', true);
    final backend = BackendApiService()
      ..resetCredentialStoreForTesting(
        store: AuthCredentialStore(web: true),
      )
      ..setAuthTokenForTesting(
        AccountSessionFixture.jwt(
          accountId: 'closure-entry-account',
          wallet: firstWallet,
        ),
      );
    var deletes = 0;
    backend.setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/prepare')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'closure': {
              'operationId': '00000000-0000-4000-8000-000000000042',
              'statusToken': 'b' * 64,
            },
          }),
          200,
        );
      }
      if (request.method == 'DELETE') {
        deletes++;
        return http.Response('{"success":true}', 200);
      }
      return http.Response('{}', 404);
    }));
    await backend.loadAccountClosureReceipt();
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app(const DesktopSettingsScreen()));
    await tester.pump(const Duration(seconds: 2));

    await _deleteThroughUi(tester, l10n);
    await _pumpUntil(tester, () => heldStore.started.isCompleted);
    expect(deletes, 1);
    expect(find.text(_closureRouteText), findsOneWidget);
    expect(find.text(l10n.accountClosureContinue), findsOneWidget);
    await tester.tap(find.text(l10n.accountClosureContinue));
    await tester.pump();
    await tester.pump();
    expect(find.text('onboarding-route'), findsOneWidget);

    var signInCompleted = false;
    unawaited(backend
        .setAuthToken(
      AccountSessionFixture.jwt(
        accountId: 'account-after-closure',
        wallet: nextWallet,
      ),
    )
        .then<void>((_) {
      signInCompleted = true;
    }));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(signInCompleted, isFalse);
    expect(backend.authAccountKey, isEmpty);
    expect(heldStore.finished.isCompleted, isFalse,
        reason: 'the disconnect is still holding A before B is installed');

    heldStore.release.complete();
    await tester.pump(const Duration(milliseconds: 100));
    await _pumpUntil(tester, () => signInCompleted);
    expect(backend.authAccountKey, 'account-after-closure');
    await prefs.setString('wallet_address', nextWallet);
    await prefs.setString('wallet', nextWallet);
    await prefs.setString('walletAddress', nextWallet);
    await prefs.setBool('has_wallet', true);

    expect(prefs.getString('wallet_address'), nextWallet);
    expect(prefs.getString('wallet'), nextWallet);
    expect(prefs.getString('walletAddress'), nextWallet);
    expect(prefs.getBool('has_wallet'), isTrue);
  });

  test('standalone disconnect holds B until B wallet identity is persisted',
      () async {
    startTestSession();
    if (!AppConfig.web3Enabled) {
      markTestSkipped('The disconnect stage requires the web3-enabled build.');
      return;
    }
    const firstWallet = 'So11111111111111111111111111111111111111112';
    const nextWallet = 'So22222222222222222222222222222222222222223';
    final previousStore = SharedPreferencesStorePlatform.instance;
    final heldStore = _HeldPreferenceRemoveStore('flutter.wallet_address');
    SharedPreferencesStorePlatform.instance = heldStore;
    SharedPreferences.resetStatic();
    addTearDown(() {
      if (!heldStore.release.isCompleted) heldStore.release.complete();
      AccountIdentity.resetForTesting();
      SharedPreferencesStorePlatform.instance = previousStore;
      SharedPreferences.resetStatic();
    });

    final backend = BackendApiService()
      ..resetCredentialStoreForTesting(store: AuthCredentialStore(web: true))
      ..setAuthTokenForTesting(
        AccountSessionFixture.jwt(
          accountId: 'disconnect-account-a',
          wallet: firstWallet,
        ),
      );
    final wallet = _Wallet();
    addTearDown(wallet.dispose);
    await wallet.setReadOnlyWalletIdentity(
      firstWallet,
      loadData: false,
      syncBackend: false,
    );
    final prefs = await SharedPreferences.getInstance();

    final disconnect = wallet.disconnectWallet();
    await heldStore.started.future.timeout(const Duration(seconds: 1));
    var sessionAndWalletInstalled = false;
    final signIn = () async {
      await backend.setAuthToken(
        AccountSessionFixture.jwt(
          accountId: 'disconnect-account-b',
          wallet: nextWallet,
        ),
      );
      await wallet.setReadOnlyWalletIdentity(
        nextWallet,
        loadData: false,
        syncBackend: false,
      );
      sessionAndWalletInstalled = true;
    }();

    expect(sessionAndWalletInstalled, isFalse);
    expect(backend.authAccountKey, isEmpty);
    heldStore.release.complete();
    await disconnect;
    await signIn;
    await prefs.reload();

    expect(wallet.currentWalletAddress, nextWallet);
    expect(prefs.getString('wallet_address'), nextWallet);
    expect(prefs.getString('wallet'), nextWallet);
    expect(prefs.getString('walletAddress'), nextWallet);
    expect(prefs.getBool('has_wallet'), isTrue);
  });

  test('disconnect has no late A wallet write after B is installed', () async {
    startTestSession();
    if (!AppConfig.web3Enabled) {
      markTestSkipped('The disconnect stage requires the web3-enabled build.');
      return;
    }
    const firstWallet = 'So11111111111111111111111111111111111111112';
    const nextWallet = 'So22222222222222222222222222222222222222223';
    final previousStore = SharedPreferencesStorePlatform.instance;
    final heldStore = _HeldSecondWalletAddressWriteStore();
    SharedPreferencesStorePlatform.instance = heldStore;
    SharedPreferences.resetStatic();
    addTearDown(() {
      if (!heldStore.releaseSecond.isCompleted) {
        heldStore.releaseSecond.complete();
      }
      AccountIdentity.resetForTesting();
      SharedPreferencesStorePlatform.instance = previousStore;
      SharedPreferences.resetStatic();
    });

    final backend = BackendApiService()
      ..resetCredentialStoreForTesting(store: AuthCredentialStore(web: true))
      ..setAuthTokenForTesting(
        AccountSessionFixture.jwt(
          accountId: 'disconnect-account-a',
          wallet: firstWallet,
        ),
      );
    final wallet = _Wallet();
    addTearDown(wallet.dispose);
    await wallet.setReadOnlyWalletIdentity(
      firstWallet,
      loadData: false,
      syncBackend: false,
    );
    heldStore.heldValue = firstWallet;
    heldStore.armed = true;

    await wallet.disconnectWallet().timeout(const Duration(seconds: 5));
    await Future<void>.delayed(Duration.zero);
    final lateWriteStarted = heldStore.secondStarted.isCompleted;
    expect(backend.authAccountKey, 'disconnect-account-a');

    await backend.setAuthToken(
      AccountSessionFixture.jwt(
        accountId: 'disconnect-account-b',
        wallet: nextWallet,
      ),
    );
    await wallet.setReadOnlyWalletIdentity(
      nextWallet,
      loadData: false,
      syncBackend: false,
    );
    if (lateWriteStarted) heldStore.releaseSecond.complete();
    if (lateWriteStarted) await Future<void>.delayed(Duration.zero);

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(backend.authAccountKey, 'disconnect-account-b');
    expect(prefs.getString('wallet_address'), nextWallet);
    expect(prefs.getString('wallet'), nextWallet);
    expect(prefs.getString('walletAddress'), nextWallet);
    expect(prefs.getBool('has_wallet'), isTrue);
    expect(lateWriteStarted, isFalse,
        reason: 'disconnect must not launch its second unawaited A write');
  });

  testWidgets('a late receipt write ends before sending DELETE',
      (tester) async {
    startTestSession();
    final secure = _GatedSecureStorage()
      ..writeGate = Completer<void>()
      ..writeEntered = Completer<void>();
    final store = AuthCredentialStore(web: false, secureStorage: secure);
    final backend = BackendApiService()
      ..resetCredentialStoreForTesting(store: store)
      ..setAuthTokenForTesting(
        AccountSessionFixture.jwt(accountId: 'closure-entry-account'),
      )
      ..closureReceiptStorageTimeout = const Duration(milliseconds: 100);
    var deletes = 0;
    backend.setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/prepare')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'closure': {
              'operationId': '00000000-0000-4000-8000-000000000031',
              'statusToken': 'a' * 64,
            },
          }),
          200,
        );
      }
      if (request.method == 'DELETE') deletes++;
      return http.Response('{"success":true}', 200);
    }));
    await tester.pumpWidget(_app(_confirmHost()));
    await tester.tap(find.text(_confirmHostLabel));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.widgetWithText(TextButton, l10n.commonContinue));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(
      find.widgetWithText(TextButton, l10n.settingsRequestDeletionButton),
    );
    await tester.pump(const Duration(milliseconds: 20));
    await _pumpUntil(tester, () => secure.writeEntered!.isCompleted);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text(l10n.settingsDeleteAccountFinalConfirmationBody),
        findsNothing);
    expect(find.text(l10n.settingsDeleteAccountBusy), findsNothing);
    expect(deletes, 0,
        reason: 'a receipt write that timed out cannot send DELETE later');

    secure.writeGate!.complete();
    expect(await store.readClosureReceipt(), isNull,
        reason: 'the store queue discards a write that lands after timeout');
  });

  testWidgets('slow receipt settlement does not hold a refused DELETE dialog',
      (tester) async {
    startTestSession();
    final secure = _GatedSecureStorage()
      ..deleteGate = Completer<void>()
      ..deleteEntered = Completer<void>();
    final store = AuthCredentialStore(web: false, secureStorage: secure);
    final backend = BackendApiService()
      ..resetCredentialStoreForTesting(store: store)
      ..setAuthTokenForTesting(
        AccountSessionFixture.jwt(accountId: 'closure-entry-account'),
      );
    var deletes = 0;
    backend.setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/prepare')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'closure': {
              'operationId': '00000000-0000-4000-8000-000000000032',
              'statusToken': 'b' * 64,
            },
          }),
          200,
        );
      }
      if (request.method == 'DELETE') {
        deletes++;
        return http.Response('{"errorCode":"DELETE_REFUSED"}', 403);
      }
      return http.Response('{}', 500);
    }));
    await tester.pumpWidget(_app(_confirmHost()));
    await tester.tap(find.text(_confirmHostLabel));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.widgetWithText(TextButton, l10n.commonContinue));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(
      find.widgetWithText(TextButton, l10n.settingsRequestDeletionButton),
    );
    await tester.pump(const Duration(milliseconds: 20));
    await _pumpUntil(tester, () => secure.deleteEntered!.isCompleted);
    await tester.pump(const Duration(milliseconds: 300));

    expect(deletes, 1);
    expect(find.text(l10n.settingsDeleteAccountBusy), findsNothing);
    expect(find.text(l10n.settingsDeleteAccountFinalConfirmationBody),
        findsNothing);
    expect(find.text(l10n.settingsDeleteAccountRefusedToast), findsOneWidget);

    secure.deleteGate!.complete();
    expect(await store.readClosureReceipt(), isNull);
  });

  for (final confirmed in [true, false]) {
    testWidgets(
        'an old sign-in is confirmed before the account closes '
        '(confirmed: $confirmed)', (tester) async {
      startTestSession();
      installEmptySecureStorage();
      DeviceIdentityService.instance = DeviceIdentityService();
      BackendApiService().resetCredentialStoreForTesting();
      AccountSessionFixture.start(accountId: 'closure-entry-account');
      SharedPreferences.setMockInitialValues(<String, Object>{
        'secure_account_email': 'person@example.test',
        'secure_account_status_cache_v1':
            confirmationStatus('closure-entry-account'),
      });
      BackendApiService().setHttpClient(MockClient(
          (request) async => request.url.path == '/api/auth/login/email'
              ? jsonAnswer(200, {
                  'success': true,
                  'data': {
                    'token': AccountSessionFixture.jwt(
                        accountId: 'closure-entry-account'),
                    'user': {'id': 'closure-entry-account'},
                  },
                })
              : jsonAnswer(404, {'success': false})));
      final api = _OldSignInClosureApi();
      debugAccountClosureCoordinator = AccountClosureCoordinator(api: api);
      await tester.pumpWidget(_app(_confirmHost()));
      await tester.pump();
      await tester.tap(find.text(_confirmHostLabel));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.widgetWithText(TextButton, l10n.commonContinue));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(
          find.widgetWithText(TextButton, l10n.settingsRequestDeletionButton));

      if (confirmed) {
        await confirmWithPassword(tester);
        await _pumpUntil(tester, () => !AccountIdentity.cleanupPending);
        await tester.pump();
        expect(api.calls, 2);
        expect(find.text(_closureRouteText), findsOneWidget);
        return;
      }
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      final sheet = find.byType(RecentSignInSheet);
      final cancel =
          find.descendant(of: sheet, matching: find.text(l10n.commonCancel));
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      // Nothing was closed, and the question still stands.
      expect(api.calls, 1);
      expect(sheet, findsNothing);
      expect(find.text(l10n.settingsDeleteAccountFinalConfirmationBody),
          findsOneWidget);
      expect(BackendApiService().getAuthToken(), isNotNull);
      await BackendApiService()
          .setAuthToken(AccountSessionFixture.jwt(accountId: 'next-account'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.settingsDeleteAccountFinalConfirmationBody),
          findsNothing);
      expect(api.calls, 1);
    });
  }

  testWidgets(
    'final confirmation is a named route with a header, announces its busy '
    'state, and a lost response ends the session at 390 and 1440 widths',
    (tester) async {
      startTestSession();
      // The queue of the credential store starts in this test's own zone.
      BackendApiService().resetCredentialStoreForTesting();
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final size in const [Size(390, 844), Size(1440, 900)]) {
        final gate = Completer<void>();
        final api = _GatedClosureApi(gate);
        debugAccountClosureCoordinator = AccountClosureCoordinator(api: api);
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(_app(_confirmHost()));
        await tester.pump();

        await tester.tap(find.text(_confirmHostLabel));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(
          find.widgetWithText(TextButton, l10n.commonContinue),
        );
        await tester.pump(const Duration(milliseconds: 500));

        // Named route: the dialog is announced by its title.
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                w.properties.namesRoute == true &&
                w.properties.label == l10n.settingsFinalConfirmationTitle,
          ),
          findsOneWidget,
          reason: 'final dialog must be a named route at $size',
        );
        // Header: the title is a heading for assistive technology.
        expect(
          find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.header == true,
          ),
          findsWidgets,
          reason: 'the title must be a heading at $size',
        );
        expect(
          find.text(l10n.settingsDeleteAccountFinalConfirmationBody),
          findsOneWidget,
        );

        await tester.tap(
          find.widgetWithText(TextButton, l10n.settingsRequestDeletionButton),
        );
        await tester.pump(const Duration(milliseconds: 300));

        // Busy: the status is a live region and both actions are disabled.
        expect(find.text(l10n.settingsDeleteAccountBusy), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.liveRegion == true,
          ),
          findsOneWidget,
          reason: 'the busy status must be a live region at $size',
        );
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(
                  TextButton,
                  l10n.settingsRequestDeletionButton,
                ),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, l10n.commonCancel),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester.takeException(),
          isNull,
          reason: 'no layout overflow at $size',
        );

        // A lost response: the session ends and the closure route opens.
        BackendApiService().setAuthTokenForTesting(_syntheticSessionToken);
        gate.complete();
        await _pumpUntil(
          tester,
          () => find.text(_closureRouteText).evaluate().isNotEmpty,
        );
        await _pumpUntil(tester, () => !AccountIdentity.cleanupPending);
        // The page that is leaving stays on the stage while it moves.
        await tester.pump(const Duration(milliseconds: 600));

        expect(api.calls, 1);
        expect(
          find.text(_closureRouteText),
          findsOneWidget,
          reason: 'pending must open the closure status route at $size',
        );
        expect(
          BackendApiService().getAuthToken(),
          isNull,
          reason: 'pending ends the local session at $size',
        );
        expect(
          find.text(_confirmHostLabel),
          findsNothing,
          reason: 'no authenticated surface remains under the closure route',
        );
        // Drain the shared cleanup so the next viewport starts with no work
        // left from this session.
        await _pumpUntil(tester, () => !AccountIdentity.cleanupPending);
        BackendApiService().setAuthTokenForTesting(null);
      }
    },
  );
}

/// Asks for a new sign-in once, then loses the DELETE response.
class _OldSignInClosureApi implements AccountClosureApi {
  int calls = 0;

  @override
  int get authSessionEpoch => BackendApiService().authSessionEpoch;

  @override
  Future<int> deleteMyAccount({
    AccountClosureStageListener? onStage,
    AccountClosureReceiptListener? onReceipt,
  }) async {
    calls += 1;
    onStage?.call(AccountClosureStage.preparing, authSessionEpoch);
    onStage?.call(AccountClosureStage.deleting, authSessionEpoch);
    if (calls == 1) {
      onStage?.call(AccountClosureStage.refused, authSessionEpoch);
      throw const BackendApiRequestException(
          statusCode: 401,
          path: '/api/auth/me',
          body: '{"errorCode":"REAUTH_REQUIRED"}');
    }
    throw TimeoutException('synthetic lost response');
  }
}

const _confirmHostLabel = 'open-closure';

/// Stands in for a signed-in session. It is never validated or sent.
const _syntheticSessionToken = 'synthetic-session-token';

/// Blocks until the test releases it, then reports a lost DELETE response.
class _GatedClosureApi implements AccountClosureApi {
  _GatedClosureApi(this.gate);

  final Completer<void> gate;
  int calls = 0;

  @override
  int get authSessionEpoch => 1;

  @override
  Future<int> deleteMyAccount({
    AccountClosureStageListener? onStage,
    AccountClosureReceiptListener? onReceipt,
  }) async {
    calls += 1;
    onStage?.call(AccountClosureStage.preparing, authSessionEpoch);
    onStage?.call(AccountClosureStage.deleting, authSessionEpoch);
    await gate.future;
    throw TimeoutException('synthetic lost response');
  }
}

Widget _confirmHost() => Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => confirmAndCloseAccount(context),
            child: const Text(_confirmHostLabel),
          ),
        ),
      ),
    );
