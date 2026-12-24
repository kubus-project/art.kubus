import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_notification_preference.dart';
import 'package:art_kubus/services/settings_service.dart';
import '../support/settings_navigation.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/services.dart'
    show MethodCall, MethodChannel, PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import '../support/account_session_fixture.dart';
import '../support/qa_platform_provider.dart';

class _FalsePushPreferenceStore extends InMemorySharedPreferencesStore {
  _FalsePushPreferenceStore()
      : super.withData(<String, Object>{'flutter.pushNotifications': true});

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (valueType == 'Bool' && key == 'flutter.pushNotifications') {
      return false;
    }
    return super.setValue(valueType, key, value);
  }
}

/// Stores "off" but refuses to go back to "on".
class _NoWayBackPushPreferenceStore extends InMemorySharedPreferencesStore {
  _NoWayBackPushPreferenceStore()
      : super.withData(<String, Object>{'flutter.pushNotifications': true});

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.pushNotifications' && value == true) return false;
    return super.setValue(valueType, key, value);
  }
}

class _SwitchingPromotionProvider extends PromotionProvider {
  _SwitchingPromotionProvider(this.open);

  bool open;

  @override
  bool get isOpen => open;

  @override
  Future<void> loadConfig({bool force = false}) async {}

  void setOpen(bool value) {
    open = value;
    notifyListeners();
  }
}

UserProfile _signedInProfile() => UserProfile(
      id: 'notification-settings-profile',
      walletAddress: 'notification-settings-wallet',
      username: 'tester',
      displayName: 'Tester',
      bio: '',
      avatar: '',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

Widget _wrapWithApp({
  required Widget home,
  required ThemeProvider themeProvider,
  required ProfileProvider profileProvider,
  required Web3Provider web3Provider,
  required WalletProvider walletProvider,
  required PlatformProvider platformProvider,
  required NotificationProvider notificationProvider,
  required NavigationProvider navigationProvider,
  required LocaleProvider localeProvider,
  required StatsProvider statsProvider,
  PromotionProvider? promotionProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ConfigProvider()),
      ChangeNotifierProvider.value(value: themeProvider),
      ChangeNotifierProvider.value(value: profileProvider),
      ChangeNotifierProvider.value(value: web3Provider),
      ChangeNotifierProvider.value(value: walletProvider),
      ChangeNotifierProvider.value(value: platformProvider),
      ChangeNotifierProvider.value(value: notificationProvider),
      ChangeNotifierProvider.value(value: navigationProvider),
      ChangeNotifierProvider.value(value: localeProvider),
      ChangeNotifierProvider.value(value: statsProvider),
      ChangeNotifierProvider(
        create: (_) =>
            EmailPreferencesProvider(backendApi: BackendApiService()),
      ),
      if (promotionProvider != null)
        ChangeNotifierProvider<PromotionProvider>.value(
          value: promotionProvider,
        ),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: home,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpFrames(WidgetTester tester, {int count = 6}) async {
    for (var i = 0; i < count; i += 1) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  test('settings service persists push notification state', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final defaults = await SettingsService.loadSettings();
    await SettingsService.saveSettings(
      defaults.copyWith(pushNotifications: false),
    );
    final disabled = await SettingsService.loadSettings();
    expect(disabled.pushNotifications, isFalse);

    await SettingsService.saveSettings(
      disabled.copyWith(pushNotifications: true),
    );
    final enabled = await SettingsService.loadSettings();
    expect(enabled.pushNotifications, isTrue);
  });

  test('device notification write rejects a false SharedPreferences answer',
      () async {
    SharedPreferences.resetStatic();
    final store = _FalsePushPreferenceStore();
    SharedPreferencesStorePlatform.instance = store;

    await expectLater(
      SettingsService.setPushNotificationsEnabled(false),
      throwsStateError,
    );
    expect((await store.getAll())['flutter.pushNotifications'], isTrue);
    expect(await isDeviceNotificationEnabled(), isTrue);
  });

  testWidgets('desktop settings still exposes notifications section',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);

    final themeProvider = ThemeProvider();
    final profileProvider = ProfileProvider()
      ..setCurrentUser(_signedInProfile());
    await profileProvider.initialize();
    // The account is signed in: a live session behind its held profile. It
    // starts after initialize(), which would otherwise load it over the network.
    AccountSessionFixture.start(
      accountId: 'notification-settings-profile',
      wallet: 'notification-settings-wallet',
    );
    addTearDown(AccountSessionFixture.end);

    final solana = SolanaWalletService();
    final web3Provider = Web3Provider(solanaWalletService: solana);
    final walletProvider = WalletProvider(
      solanaWalletService: solana,
      deferInit: true,
    );
    final platformProvider = qaPlatformProvider();
    final notificationProvider = NotificationProvider();
    final navigationProvider = NavigationProvider();
    final localeProvider = LocaleProvider();
    final statsProvider = StatsProvider();

    await tester.pumpWidget(
      _wrapWithApp(
        home: const DesktopSettingsScreen(),
        themeProvider: themeProvider,
        profileProvider: profileProvider,
        web3Provider: web3Provider,
        walletProvider: walletProvider,
        platformProvider: platformProvider,
        notificationProvider: notificationProvider,
        navigationProvider: navigationProvider,
        localeProvider: localeProvider,
        statsProvider: statsProvider,
      ),
    );
    await pumpFrames(tester, count: 8);

    final notificationsNav =
        find.byKey(const ValueKey('desktop_settings_sidebar_item_2'));
    expect(notificationsNav, findsOneWidget);
    await tester.tap(notificationsNav);
    await pumpFrames(tester, count: 6);

    expect(find.text('Device notifications'), findsWidgets);
    expect(find.text('Promotion activity'), findsNothing);
    expect(find.text('Promotion notifications'), findsNothing);
  });

  testWidgets(
      'mobile account management exposes email preferences and the root keeps device alerts',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(
      MockClient(
        (_) async => http.Response(
          '{}',
          404,
          headers: const {'content-type': 'application/json'},
        ),
      ),
    );
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);

    final themeProvider = ThemeProvider();
    final profileProvider = ProfileProvider()
      ..setCurrentUser(_signedInProfile());
    await profileProvider.initialize();
    // The account is signed in: a live session behind its held profile. It
    // starts after initialize(), which would otherwise load it over the network.
    AccountSessionFixture.start(
      accountId: 'notification-settings-profile',
      wallet: 'notification-settings-wallet',
    );
    addTearDown(AccountSessionFixture.end);

    final solana = SolanaWalletService();
    final web3Provider = Web3Provider(solanaWalletService: solana);
    final walletProvider = WalletProvider(
      solanaWalletService: solana,
      deferInit: true,
    );
    final platformProvider = qaPlatformProvider();
    final notificationProvider = NotificationProvider();
    final navigationProvider = NavigationProvider();
    final localeProvider = LocaleProvider();
    final statsProvider = StatsProvider();
    final promotionProvider = _SwitchingPromotionProvider(false);
    addTearDown(promotionProvider.dispose);
    final profileWithStoredPromotionChoice = _signedInProfile().copyWith(
      preferences: ProfilePreferences(
        notificationPreferences: const NotificationPreferenceSettings(
          promotion: false,
        ),
      ),
    );
    profileProvider.setCurrentUser(profileWithStoredPromotionChoice);

    await tester.pumpWidget(
      _wrapWithApp(
        home: const SettingsScreen(),
        themeProvider: themeProvider,
        profileProvider: profileProvider,
        web3Provider: web3Provider,
        walletProvider: walletProvider,
        platformProvider: platformProvider,
        notificationProvider: notificationProvider,
        navigationProvider: navigationProvider,
        localeProvider: localeProvider,
        statsProvider: statsProvider,
        promotionProvider: promotionProvider,
      ),
    );
    await pumpFrames(tester, count: 8);

    final accountManagementTile =
        find.byKey(const Key('settings_tile_account_management'));
    await tester.scrollUntilVisible(accountManagementTile, 400);
    await tester.ensureVisible(accountManagementTile);
    await tester.pumpAndSettle();
    await tester.tap(accountManagementTile);
    await pumpFrames(tester, count: 6);

    expect(
        find.byKey(const Key('settings_detail_notifications')), findsWidgets);
    expect(find.text('Promotion activity'), findsNothing);
    expect(find.text('Promotion notifications'), findsNothing);

    final emailProvider = Provider.of<EmailPreferencesProvider>(
      tester.element(find.byType(SettingsScreen)),
      listen: false,
    );
    expect(emailProvider.preferences.activityPromotion, isTrue);
    expect(
      profileProvider.preferences.notificationPreferences.promotion,
      isFalse,
    );

    promotionProvider.setOpen(true);
    await pumpFrames(tester, count: 4);
    expect(find.text('Promotion activity'), findsOneWidget);
    expect(find.text('Promotion notifications'), findsOneWidget);
    final appPromotionSwitch = tester.widget<SettingsCheck>(
      find.byKey(const Key('settings_switch_app_promotion')),
    );
    expect(appPromotionSwitch.value, isFalse);

    promotionProvider.setOpen(false);
    await pumpFrames(tester, count: 4);
    expect(find.text('Promotion activity'), findsNothing);
    expect(find.text('Promotion notifications'), findsNothing);
    expect(emailProvider.preferences.activityPromotion, isTrue);
    expect(
      profileProvider.preferences.notificationPreferences.promotion,
      isFalse,
    );

    promotionProvider.setOpen(true);
    await pumpFrames(tester, count: 4);
    expect(find.text('Promotion activity'), findsOneWidget);
    expect(find.text('Promotion notifications'), findsOneWidget);
    await tester.tap(
      find.byKey(const Key('page_back')),
    );
    await pumpFrames(tester, count: 6);

    const channel = MethodChannel(
      'dexterous.com/flutter/local_notifications',
    );
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await openSetting(tester, 'settings_tile_account_management');
    final deviceSwitch = find.byKey(const Key('settings_device_notifications'));
    await tester.ensureVisible(deviceSwitch);
    final visibleDeviceToggle = tester.widget<SettingsCheck>(deviceSwitch);
    expect(visibleDeviceToggle.value, isTrue);
    expect(visibleDeviceToggle.onChanged, isNotNull);
    visibleDeviceToggle.onChanged!(false);
    await pumpFrames(tester, count: 8);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('pushNotifications'), isFalse);
    expect(tester.widget<SettingsCheck>(deviceSwitch).value, isFalse);

    expect(
      calls.where((call) => call.method == 'cancelAll'),
      hasLength(1),
      reason: 'plugin calls: ${calls.map((call) => call.method).toList()}',
    );
    expect(
      find.text(
          AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!
              .commonActionFailedToast),
      findsNothing,
    );
    expect(
      find.text(
        'Show alerts on this device. Turning this off stops new alerts here '
        'and clears the scheduled ones. Your notifications stay in the app.',
      ),
      findsOneWidget,
    );
  });

  for (final (mobile, stuckOff) in <(bool, bool)>[
    (true, false),
    (false, false),
    (true, true),
    (false, true),
  ]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} '
      '${stuckOff ? 'shows the stored value when alerts cannot be restored' : 'restores device alerts after false preference writes'}',
      (tester) async {
        SharedPreferences.resetStatic();
        SharedPreferencesStorePlatform.instance = stuckOff
            ? _NoWayBackPushPreferenceStore()
            : _FalsePushPreferenceStore();
        if (stuckOff) AndroidFlutterLocalNotificationsPlugin.registerWith();
        BackendApiService().setAuthTokenForTesting(null);
        tester.view.devicePixelRatio = 1.0;
        await tester.binding.setSurfaceSize(
          mobile ? const Size(430, 900) : const Size(1600, 1200),
        );
        addTearDown(() async => tester.binding.setSurfaceSize(null));
        addTearDown(tester.view.resetDevicePixelRatio);

        final solana = SolanaWalletService();
        final profileProvider = ProfileProvider();
        await profileProvider.initialize();
        addTearDown(profileProvider.dispose);
        await tester.pumpWidget(
          _wrapWithApp(
            home:
                mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
            themeProvider: ThemeProvider(),
            profileProvider: profileProvider,
            web3Provider: Web3Provider(solanaWalletService: solana),
            walletProvider: WalletProvider(
              solanaWalletService: solana,
              deferInit: true,
            ),
            platformProvider: qaPlatformProvider(),
            notificationProvider: NotificationProvider(),
            navigationProvider: NavigationProvider(),
            localeProvider: LocaleProvider(),
            statsProvider: StatsProvider(),
          ),
        );
        await pumpFrames(tester, count: 8);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(
            mobile ? SettingsScreen : DesktopSettingsScreen,
          )),
        )!;

        final MethodChannel channel = const MethodChannel(
          'dexterous.com/flutter/local_notifications',
        );
        final calls = <MethodCall>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (stuckOff && call.method == 'cancelAll') {
            throw PlatformException(code: 'cancel-failed');
          }
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final Finder deviceSwitch;
        if (mobile) {
          await openSetting(
              tester,
              find
                      .byKey(const Key('settings_tile_account_management'))
                      .evaluate()
                      .isEmpty
                  ? 'settings_row_data'
                  : 'settings_tile_account_management');
          deviceSwitch = find.byKey(const Key('settings_device_notifications'));
        } else {
          await openSetting(
              tester,
              find
                      .byKey(const Key('desktop_settings_sidebar_item_2'))
                      .evaluate()
                      .isEmpty
                  ? 'settings_category_data'
                  : 'desktop_settings_sidebar_item_2');
          deviceSwitch = settingsCheck(l10n.settingsPushNotificationsTitle);
        }
        await tester.ensureVisible(deviceSwitch);
        final toggle = tester.widget<SettingsCheck>(deviceSwitch);
        expect(toggle.value, isTrue);
        toggle.onChanged!(false);
        await pumpFrames(tester, count: 8);

        expect(await isDeviceNotificationEnabled(), !stuckOff);
        expect(tester.widget<SettingsCheck>(deviceSwitch).value, !stuckOff);
        expect(tester.widget<SettingsCheck>(deviceSwitch).onChanged, isNotNull);
        expect(find.text(l10n.commonActionFailedToast), findsOneWidget);
        expect(
          calls.where((call) => call.method == 'cancelAll'),
          hasLength(stuckOff ? 1 : 0),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
