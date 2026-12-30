import 'dart:async';
import 'dart:convert';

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
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/account_closure_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:art_kubus/widgets/account_closure_flow.dart';
import 'package:art_kubus/widgets/security/recent_sign_in_sheet.dart';
import '../support/settings_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  Future<int> deleteMyAccount({AccountClosureStageListener? onStage}) async {
    calls += 1;
    onStage?.call(AccountClosureStage.preparing, authSessionEpoch);
    onStage?.call(AccountClosureStage.deleting, authSessionEpoch);
    throw TimeoutException('synthetic lost response');
  }
}

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);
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
        '/account-closure': (_) =>
            const Scaffold(body: Text(_closureRouteText)),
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
  // A pending outcome ends the session, and its bounded cleanup timers must
  // finish inside the test rather than be left pending.
  await tester.pump(const Duration(seconds: 4));
}

void main() {
  // A signed-in surface has a live session behind its held profile.
  setUp(() => AccountSessionFixture.start(accountId: 'closure-entry-account'));
  tearDown(AccountSessionFixture.end);

  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = AppLocalizationsEn();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installEmptySecureStorage();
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
      final api = _CountingClosureApi();
      debugAccountClosureCoordinator = AccountClosureCoordinator(api: api);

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
    },
  );

  for (final confirmed in [true, false]) {
    testWidgets(
        'an old sign-in is confirmed before the account closes '
        '(confirmed: $confirmed)', (tester) async {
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
        await tester.pump(const Duration(seconds: 4));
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
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(seconds: 1));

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
        // The lost telemetry rotation is bounded by logout. Let its deadline
        // expire here so this widget test also verifies no work remains queued.
        await tester.pump(const Duration(seconds: 3));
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
  Future<int> deleteMyAccount({AccountClosureStageListener? onStage}) async {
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
  Future<int> deleteMyAccount({AccountClosureStageListener? onStage}) async {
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
