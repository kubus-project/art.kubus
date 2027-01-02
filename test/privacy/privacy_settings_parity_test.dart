import 'dart:async';

import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/community/profile_edit_screen.dart'
    as mobile_profile_edit;
import 'package:art_kubus/screens/desktop/community/desktop_profile_edit_screen.dart'
    as desktop_profile_edit;
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import '../support/settings_navigation.dart';
import '../support/qa_font_loader.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../support/account_session_fixture.dart';
import '../support/held_session_credential_store.dart';
import '../support/qa_platform_provider.dart';

UserProfile _signedInProfile({
  String privacy = 'public',
  String accountId = 'privacy-settings-profile',
}) =>
    UserProfile(
      id: accountId,
      userId: accountId,
      walletAddress: 'privacy-settings-wallet',
      username: 'tester',
      displayName: 'Tester',
      bio: '',
      avatar: '',
      preferences: ProfilePreferences(
        privacy: privacy,
        showActivityStatus: true,
        shareLastVisitedLocation: true,
      ),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

/// Keeps this widget parity test focused on the local preference state.
///
/// [ProfileProvider.updatePreferences] persists a signed-in profile to the
/// backend. A real client never settles under the widget-test HTTP binding,
/// which made the test time out instead of testing the settings surfaces.
class _PrivacyProfileApi implements ProfileBackendApi {
  final List<Map<String, dynamic>> updates = <Map<String, dynamic>>[];
  bool failNextUpdate = false;
  Completer<void>? nextUpdateGate;
  bool failNextProfileRead = false;
  Completer<void>? nextProfileReadGate;
  String profilePrivacy = 'public';

  @override
  String get baseUrl => 'https://api.kubus.site';

  @override
  Future<void> followUser(String walletAddress) async {}

  @override
  Future<Map<String, dynamic>> getMyProfile() async {
    final gate = nextProfileReadGate;
    nextProfileReadGate = null;
    if (gate != null) await gate.future;
    if (failNextProfileRead) {
      failNextProfileRead = false;
      return <String, dynamic>{'success': false, 'status': 503};
    }
    final accountId = BackendApiService().authAccountKey;
    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'id': 'profile-$accountId',
        'user_id': accountId,
        'wallet_address': 'privacy-settings-wallet',
        'username': 'tester',
        'display_name': 'Tester',
        'bio': '',
        'preferences': <String, dynamic>{
          'privacy': profilePrivacy,
          'showActivityStatus': true,
          'shareLastVisitedLocation': true
        },
      },
    };
  }

  @override
  Future<Map<String, dynamic>> getProfileByWallet(String walletAddress) async =>
      <String, dynamic>{
        'walletAddress': walletAddress,
        'preferences': <String, dynamic>{'privacy': profilePrivacy},
      };

  @override
  Future<bool> isFollowing(String walletAddress) async => false;

  @override
  Future<Map<String, dynamic>> registerWallet({
    required String walletAddress,
    String? username,
  }) async =>
      <String, dynamic>{'success': true};

  @override
  Future<Map<String, dynamic>> saveProfile(
    Map<String, dynamic> profileData,
  ) async =>
      profileData;

  @override
  Future<void> unfollowUser(String walletAddress) async {}

  @override
  Future<Map<String, dynamic>> updateProfile(
    String walletAddress,
    Map<String, dynamic> updates,
  ) async {
    this.updates.add(updates);
    final gate = nextUpdateGate;
    nextUpdateGate = null;
    if (gate != null) await gate.future;
    if (failNextUpdate) {
      failNextUpdate = false;
      throw StateError('fixture rejected preference write');
    }
    return <String, dynamic>{'success': true};
  }

  @override
  Future<Map<String, dynamic>> uploadAvatarToProfile({
    required List<int> fileBytes,
    required String fileName,
    required String fileType,
    Map<String, String>? metadata,
  }) async =>
      <String, dynamic>{
        'uploadedUrl': '/uploads/profiles/avatars/$fileName',
      };

  @override
  Future<bool> verifyImageUrl(String url) async => true;
}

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
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ConfigProvider()),
      ChangeNotifierProvider(create: (_) => GlassCapabilitiesProvider()),
      ChangeNotifierProvider(create: (_) => TaskProvider()),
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
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: home,
    ),
  );
}

/// Refuses to store the answer to the earlier private choice, either with a
/// plain "no" or with an error, until [refuses] is switched off.
class _RefusingAnswerStore extends InMemorySharedPreferencesStore {
  _RefusingAnswerStore({required this.throws})
      : super.withData(
          <String, Object>{'flutter.profileVisibility': 'friends'},
        );

  final bool throws;
  bool refuses = true;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (refuses && key == 'flutter.profileVisibilityResolvedAccounts') {
      if (throws) throw PlatformException(code: 'storage-full');
      return false;
    }
    return super.setValue(valueType, key, value);
  }
}

/// The accounts for which the device's earlier private choice is settled.
List<String> _settledAccounts(SharedPreferences prefs) =>
    prefs.getStringList('profileVisibilityResolvedAccounts') ??
    const <String>[];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets(
    'Mobile privacy toggles persist via ProfileProvider and reflect in Edit Profile',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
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
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() async => tester.binding.setSurfaceSize(null));
      addTearDown(tester.view.resetDevicePixelRatio);

      final themeProvider = ThemeProvider();
      final api = _PrivacyProfileApi();
      final profileProvider = ProfileProvider(apiService: api);
      await profileProvider.initialize();
      // The account is signed in: a live session behind its held profile.
      AccountSessionFixture.start(accountId: 'privacy-settings-profile');
      addTearDown(AccountSessionFixture.end);
      profileProvider.setCurrentUser(_signedInProfile(privacy: 'friends'));
      api.profilePrivacy = 'friends';
      await profileProvider.loadAuthenticatedProfile();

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
        ),
      );

      // Open Settings -> Privacy settings dialog
      final privacyTile = find.byKey(
        const Key('settings_tile_privacy_settings'),
      );
      await tester.scrollUntilVisible(privacyTile, 500);
      await tester.tap(privacyTile);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester
            .widget<SettingsCheck>(
              find.byKey(const Key('settings_privacy_private_profile')),
            )
            .value,
        isTrue,
        reason: 'legacy friends-only privacy must remain private',
      );

      await tester.tap(
        find.byKey(const Key('settings_privacy_private_profile')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(api.updates, hasLength(1));
      expect(profileProvider.preferences.privacy, 'public');
      expect(
        tester
            .widget<SettingsCheck>(
              find.byKey(const Key('settings_privacy_private_profile')),
            )
            .value,
        isFalse,
      );
      expect(find.text('Setting updated.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));

      // Toggle "Show activity status" off; it should disable and clear "Share last visited location".
      await tester.tap(
        find.byKey(const Key('settings_privacy_show_activity_status')),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final shareTile = tester.widget<SettingsCheck>(
        find.byKey(const Key('settings_privacy_share_last_visited_location')),
      );
      expect(shareTile.value, false);
      expect(shareTile.onChanged, isNull);

      expect(profileProvider.preferences.showActivityStatus, false);
      expect(profileProvider.preferences.shareLastVisitedLocation, false);
      expect(
        api.updates,
        hasLength(2),
        reason: 'privacy changes are sent to the profile endpoint at once',
      );
      expect(find.text('Save'), findsNothing);
      expect(find.text('Cancel'), findsNothing);
      expect(find.byKey(const Key('page_back')), findsOneWidget);
      expect(find.text('Setting updated.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));

      // A rejected account preference write restores the server-backed value
      // and reports failure instead of leaving an optimistic switch behind.
      api.failNextUpdate = true;
      await tester.tap(
        find.byKey(const Key('settings_privacy_private_profile')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(api.updates, hasLength(3));
      expect(profileProvider.preferences.privacy, 'public');
      expect(
        tester
            .widget<SettingsCheck>(
              find.byKey(const Key('settings_privacy_private_profile')),
            )
            .value,
        isFalse,
      );
      expect(
        find.text('Could not save this setting. Try again.'),
        findsOneWidget,
      );

      await tester.pump(const Duration(seconds: 5));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SettingsScreen)),
      )!;
      await tester.tap(find.byKey(const Key('page_back')));
      await tester.pump(const Duration(milliseconds: 300));
      final accountManagement = find.byKey(
        const Key('settings_tile_account_management'),
      );
      await tester.ensureVisible(accountManagement);
      await tester.tap(accountManagement);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Save'), findsNothing);
      expect(find.text('Cancel'), findsNothing);
      expect(find.byKey(const Key('page_back')), findsOneWidget);

      api.failNextUpdate = true;
      final artNotificationRow = find.ancestor(
        of: find.text(l10n.settingsInAppNotificationsArtTitle),
        matching: find.byType(SettingsCheck),
      );
      final dialogScrollable = find
          .ancestor(
            of: artNotificationRow,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        artNotificationRow,
        250,
        scrollable: dialogScrollable,
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(
        artNotificationRow,
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        api.updates,
        hasLength(4),
        reason: 'account notification changes are sent immediately',
      );
      expect(
        profileProvider.preferences.notificationPreferences.art,
        isTrue,
        reason: 'a rejected write restores the server-backed value',
      );
      expect(
        tester
            .widget<SettingsCheck>(
              artNotificationRow,
            )
            .value,
        isTrue,
      );
      expect(
        find.text(l10n.settingsPreferenceUpdateFailedToast),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(const Key('page_back')));
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('page_back')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.byKey(const Key('settings_detail_notifications')),
        findsNothing,
      );

      // Rebuild the Edit Profile screen and ensure it reflects the same canonical prefs.
      await tester.pumpWidget(
        _wrapWithApp(
          home: const mobile_profile_edit.ProfileEditScreen(),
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
      await tester.pump();

      final activitySwitch = tester.widget<KubusCheckSquare>(find.descendant(
          of: find
              .byKey(const Key('profile_edit_privacy_show_activity_status')),
          matching: find.byType(KubusCheckSquare)));
      final shareSwitch = tester.widget<KubusCheckSquare>(find.descendant(
          of: find.byKey(
            const Key('profile_edit_privacy_share_last_visited_location'),
          ),
          matching: find.byType(KubusCheckSquare)));
      expect(activitySwitch.value, false);
      expect(shareSwitch.value, false);
      expect(shareSwitch.enabled, isFalse);
    },
  );

  testWidgets(
    'Desktop privacy toggles persist via ProfileProvider and reflect in Desktop Edit Profile',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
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
      await tester.binding.setSurfaceSize(const Size(1600, 1200));
      addTearDown(() async => tester.binding.setSurfaceSize(null));
      addTearDown(tester.view.resetDevicePixelRatio);

      final themeProvider = ThemeProvider();
      final api = _PrivacyProfileApi();
      final profileProvider = ProfileProvider(apiService: api);
      await profileProvider.initialize();
      // The account is signed in: a live session behind its held profile.
      AccountSessionFixture.start(accountId: 'privacy-settings-profile');
      addTearDown(AccountSessionFixture.end);
      profileProvider.setCurrentUser(_signedInProfile(privacy: 'friends'));
      api.profilePrivacy = 'friends';
      await profileProvider.loadAuthenticatedProfile();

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
      await tester.pump(const Duration(milliseconds: 200));

      // Select "Privacy settings" on the left navigation.
      final privacyNav = find.byKey(
        const ValueKey('desktop_settings_sidebar_item_4'),
      );
      await tester.tap(privacyNav.first);
      await tester.pump();
      expect(
        tester
            .widget<SettingsCheck>(
              find.byKey(const Key('desktop_settings_privacy_private_profile')),
            )
            .value,
        isTrue,
        reason: 'legacy friends-only privacy must remain private',
      );

      await tester.tap(
        find.byKey(const Key('desktop_settings_privacy_private_profile')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(api.updates, hasLength(1));
      expect(profileProvider.preferences.privacy, 'public');
      expect(find.text('Setting updated.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));

      // Toggle "Show activity status" off.
      await tester.tap(
        find.byKey(const Key('desktop_settings_privacy_show_activity_status')),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(profileProvider.preferences.showActivityStatus, false);
      expect(profileProvider.preferences.shareLastVisitedLocation, false);
      expect(
        api.updates,
        hasLength(2),
        reason: 'desktop changes are sent to the profile endpoint at once',
      );
      expect(find.text('Setting updated.'), findsOneWidget);

      // Rebuild the Desktop Edit Profile screen and ensure it reflects the same canonical prefs.
      await tester.pumpWidget(
        _wrapWithApp(
          home: const desktop_profile_edit.ProfileEditScreen(),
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
      await tester.pump();

      final activitySwitch = tester.widget<KubusCheckSquare>(find.descendant(
          of: find.byKey(
            const Key('desktop_profile_edit_privacy_show_activity_status'),
          ),
          matching: find.byType(KubusCheckSquare)));
      final shareSwitch = tester.widget<KubusCheckSquare>(find.descendant(
          of: find.byKey(
            const Key(
                'desktop_profile_edit_privacy_share_last_visited_location'),
          ),
          matching: find.byType(KubusCheckSquare)));
      expect(activitySwitch.value, false);
      expect(shareSwitch.value, false);
      expect(shareSwitch.enabled, isFalse);
    },
  );
  Future<void> pumpSettingsHome(
    WidgetTester tester,
    Widget home,
    Size size, {
    Map<String, Object> initialPreferences = const <String, Object>{},
    String initialPrivacy = 'public',
    _PrivacyProfileApi? profileApi,
    bool loadInitialProfile = true,
  }) async {
    SharedPreferences.setMockInitialValues(initialPreferences);
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(
      MockClient((_) async => http.Response('{}', 404)),
    );
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(size);
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = profileApi ?? _PrivacyProfileApi();
    api.profilePrivacy = initialPrivacy;
    final profileProvider = ProfileProvider(apiService: api);
    await profileProvider.initialize();
    // The account is signed in: a live session behind its held profile.
    AccountSessionFixture.start(accountId: 'privacy-settings-profile');
    addTearDown(AccountSessionFixture.end);
    profileProvider.setCurrentUser(_signedInProfile(privacy: initialPrivacy));
    if (loadInitialProfile) await profileProvider.loadAuthenticatedProfile();
    final solana = SolanaWalletService();
    await tester.pumpWidget(
      _wrapWithApp(
        home: home,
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
    await tester.pump(const Duration(milliseconds: 200));
  }

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} reports a saved privacy choice when the legacy key is already absent',
      (tester) async {
        final api = _PrivacyProfileApi();
        await pumpSettingsHome(
          tester,
          mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          mobile ? const Size(1200, 900) : const Size(1600, 1200),
          initialPreferences: <String, Object>{'profileVisibility': 'friends'},
          profileApi: api,
        );
        if (mobile) {
          final tile = find.byKey(const Key('settings_tile_privacy_settings'));
          await tester.ensureVisible(tile);
          await tester.tap(tile);
        } else {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
          );
        }
        await tester.pump(const Duration(milliseconds: 300));

        final screen = find.byType(
          mobile ? SettingsScreen : DesktopSettingsScreen,
        );
        final l10n = AppLocalizations.of(tester.element(screen))!;
        final profileProvider = Provider.of<ProfileProvider>(
          tester.element(screen),
          listen: false,
        );
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('profileVisibility'), 'friends');
        expect(
            find.text(l10n.settingsLegacyPrivateProfileNotice), findsOneWidget);

        // Simulate another window clearing the device-only key while the
        // server account remains public.
        await prefs.remove('profileVisibility');
        await tester.tap(
          find.text(l10n.settingsLegacyPrivateProfileMakePrivateButton),
        );
        await tester.pump(const Duration(milliseconds: 400));

        expect(api.updates, hasLength(1));
        expect(profileProvider.preferences.isPrivate, isTrue);
        expect(profileProvider.hasPendingPreferenceSync, isFalse);
        expect(find.text(l10n.settingsLegacyPrivateProfileNotice), findsNothing,
            reason: 'a private account no longer needs the warning banner');
        expect(find.text(l10n.settingsPreferenceUpdatedToast), findsOneWidget,
            reason: 'the server write succeeded');
        expect(
          tester
              .widget<SettingsCheck>(
                find.byKey(
                  Key(mobile
                      ? 'settings_privacy_private_profile'
                      : 'desktop_settings_privacy_private_profile'),
                ),
              )
              .onChanged,
          isNotNull,
          reason: 'the privacy controls leave their pending state',
        );

        final privateSwitch = find.byKey(
          Key(mobile
              ? 'settings_privacy_private_profile'
              : 'desktop_settings_privacy_private_profile'),
        );
        await tester.tap(privateSwitch);
        await tester.pump(const Duration(milliseconds: 400));
        expect(profileProvider.preferences.isPrivate, isFalse);
        expect(api.updates, hasLength(2));
        expect(find.text(l10n.settingsLegacyPrivateProfileNotice), findsNothing,
            reason: 'the device choice was cleared successfully');
      },
    );
  }

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} rejects a second rapid privacy tap',
      (tester) async {
        final api = _PrivacyProfileApi();
        final writeGate = Completer<void>();
        api.nextUpdateGate = writeGate;
        await pumpSettingsHome(
          tester,
          mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          mobile ? const Size(1200, 900) : const Size(1600, 1200),
          profileApi: api,
        );
        if (mobile) {
          final tile = find.byKey(const Key('settings_tile_privacy_settings'));
          await tester.ensureVisible(tile);
          await tester.tap(tile);
        } else {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
          );
        }
        await tester.pump(const Duration(milliseconds: 300));

        final switchFinder = find.byKey(
          Key(mobile
              ? 'settings_privacy_private_profile'
              : 'desktop_settings_privacy_private_profile'),
        );
        final onChanged = tester.widget<SettingsCheck>(switchFinder).onChanged!;
        onChanged(true);
        onChanged(false);
        for (var i = 0; i < 6 && api.updates.isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 40));
        }

        expect(api.updates, hasLength(1));
        writeGate.complete();
        await tester.pump(const Duration(milliseconds: 300));
        expect(api.updates, hasLength(1));
      },
    );
  }

  for (final (mobile, makePrivate) in <(bool, bool)>[
    (true, true),
    (true, false),
    (false, true),
    (false, false),
  ]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} legacy privacy notice '
      '${makePrivate ? 'writes private to the account' : 'keeps the account public'}',
      (tester) async {
        final home =
            mobile ? const SettingsScreen() : const DesktopSettingsScreen();
        await pumpSettingsHome(
          tester,
          home,
          mobile ? const Size(1200, 900) : const Size(1600, 1200),
          initialPreferences: <String, Object>{'profileVisibility': 'friends'},
        );
        await tester.pump(const Duration(seconds: 1));
        if (mobile) {
          final tile = find.byKey(const Key('settings_tile_privacy_settings'));
          await tester.ensureVisible(tile);
          await tester.tap(tile);
        } else {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
          );
        }
        await tester.pump(const Duration(milliseconds: 300));

        final l10n = AppLocalizations.of(
          tester.element(mobile
              ? find.byType(SettingsScreen)
              : find.byType(DesktopSettingsScreen)),
        )!;
        expect(
            find.text(l10n.settingsLegacyPrivateProfileNotice), findsOneWidget);
        final action = makePrivate
            ? l10n.settingsLegacyPrivateProfileMakePrivateButton
            : l10n.settingsLegacyPrivateProfileKeepPublicButton;
        final actionFinder = find.text(action);
        await tester.ensureVisible(actionFinder);
        await tester.tap(actionFinder);
        await tester.pump(const Duration(milliseconds: 400));

        final provider = Provider.of<ProfileProvider>(
          tester.element(mobile
              ? find.byType(SettingsScreen)
              : find.byType(DesktopSettingsScreen)),
          listen: false,
        );
        expect(provider.preferences.isPrivate, makePrivate);
        final prefs = await SharedPreferences.getInstance();
        expect(_settledAccounts(prefs), <String>['privacy-settings-profile']);
        if (makePrivate) {
          expect(
              find.text(l10n.settingsPreferenceUpdatedToast), findsOneWidget);
        }
        expect(
            find.text(l10n.settingsLegacyPrivateProfileNotice), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final (mobile, throws) in <(bool, bool)>[
    (true, true),
    (true, false),
    (false, true),
    (false, false),
  ]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} says so when the answer to the earlier '
      'choice ${throws ? 'fails to store' : 'is not stored'}, and keeps asking',
      (tester) async {
        await pumpSettingsHome(
          tester,
          mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          mobile ? const Size(1200, 900) : const Size(1600, 1200),
          initialPreferences: <String, Object>{'profileVisibility': 'friends'},
        );
        await tester.pump(const Duration(seconds: 1));
        if (mobile) {
          final tile = find.byKey(const Key('settings_tile_privacy_settings'));
          await tester.ensureVisible(tile);
          await tester.tap(tile);
        } else {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
          );
        }
        await tester.pump(const Duration(milliseconds: 300));
        final l10n = AppLocalizations.of(
          tester.element(mobile
              ? find.byType(SettingsScreen)
              : find.byType(DesktopSettingsScreen)),
        )!;
        final store = _RefusingAnswerStore(throws: throws);
        SharedPreferencesStorePlatform.instance = store;
        final prefs = await SharedPreferences.getInstance();
        final keepPublic =
            find.text(l10n.settingsLegacyPrivateProfileKeepPublicButton);
        await tester.ensureVisible(keepPublic);
        await tester.tap(keepPublic);
        await tester.pump(const Duration(milliseconds: 400));

        expect(
          find.text(l10n.settingsPreferenceUpdateFailedToast),
          findsOneWidget,
        );
        expect(
            find.text(l10n.settingsLegacyPrivateProfileNotice), findsOneWidget);
        expect(_settledAccounts(prefs), isEmpty,
            reason: 'an answer that was not stored does not count');

        store.refuses = false;
        await tester.tap(keepPublic);
        await tester.pump(const Duration(milliseconds: 400));
        expect(
            find.text(l10n.settingsLegacyPrivateProfileNotice), findsNothing);
        expect(_settledAccounts(prefs), <String>['privacy-settings-profile']);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} offers Retry when the account is private '
      'but the answer was not stored',
      (tester) async {
        await pumpSettingsHome(
          tester,
          mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          mobile ? const Size(1200, 900) : const Size(1600, 1200),
          initialPreferences: <String, Object>{'profileVisibility': 'friends'},
        );
        await tester.pump(const Duration(seconds: 1));
        final tile = find.byKey(Key(mobile
            ? 'settings_tile_privacy_settings'
            : 'desktop_settings_sidebar_item_4'));
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        await tester.pump(const Duration(milliseconds: 300));
        final l10n = AppLocalizations.of(
          tester.element(find.byType(SettingsScreen)),
        )!;
        final store = _RefusingAnswerStore(throws: false);
        SharedPreferencesStorePlatform.instance = store;
        final prefs = await SharedPreferences.getInstance();
        final makePrivate =
            find.text(l10n.settingsLegacyPrivateProfileMakePrivateButton);
        await tester.ensureVisible(makePrivate);
        await tester.tap(makePrivate);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));

        final provider = Provider.of<ProfileProvider>(
          tester.element(find.byType(SettingsScreen)),
          listen: false,
        );
        expect(provider.confirmedPrivateProfile, isTrue);
        expect(_settledAccounts(prefs), isEmpty);
        expect(find.text(l10n.settingsPreferenceUpdateFailedToast),
            findsOneWidget);

        store.refuses = false;
        final retry = find.text(l10n.commonRetry);
        await tester.ensureVisible(retry);
        await tester.tap(retry);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        expect(_settledAccounts(prefs), <String>['privacy-settings-profile']);
        expect(
            find.text(l10n.settingsPreferenceUpdateFailedToast), findsNothing);
        expect(find.text(l10n.commonRetry), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} keeps legacy privacy choice after rejected account write',
      (tester) async {
        final writeGate = Completer<void>();
        final api = _PrivacyProfileApi()
          ..failNextUpdate = true
          ..nextUpdateGate = writeGate;
        await pumpSettingsHome(
          tester,
          mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          mobile ? const Size(1200, 900) : const Size(1600, 1200),
          initialPreferences: <String, Object>{'profileVisibility': 'friends'},
          profileApi: api,
        );
        await tester.pump(const Duration(seconds: 1));
        if (mobile) {
          final tile = find.byKey(const Key('settings_tile_privacy_settings'));
          await tester.ensureVisible(tile);
          await tester.tap(tile);
        } else {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
          );
        }
        await tester.pump(const Duration(milliseconds: 300));
        final l10n = AppLocalizations.of(
          tester.element(mobile
              ? find.byType(SettingsScreen)
              : find.byType(DesktopSettingsScreen)),
        )!;
        final makePrivate =
            find.text(l10n.settingsLegacyPrivateProfileMakePrivateButton);
        await tester.ensureVisible(makePrivate);
        await tester.tap(makePrivate);
        await tester.pump(const Duration(milliseconds: 400));

        final prefs = await SharedPreferences.getInstance();
        final profileProvider = Provider.of<ProfileProvider>(
          tester.element(mobile
              ? find.byType(SettingsScreen)
              : find.byType(DesktopSettingsScreen)),
          listen: false,
        );
        expect(api.updates, hasLength(1));
        expect(_settledAccounts(prefs), isEmpty,
            reason: 'an optimistic private value cannot remove the choice');
        expect(
          find.text(l10n.settingsLegacyPrivateProfileNotice),
          findsOneWidget,
          reason: 'the notice remains while the write is pending',
        );

        writeGate.complete();
        await tester.pump(const Duration(milliseconds: 400));
        expect(profileProvider.preferences.isPrivate, isFalse);
        expect(_settledAccounts(prefs), isEmpty);
        expect(
          find.text(l10n.settingsPreferenceUpdateFailedToast),
          findsOneWidget,
        );
        expect(
            find.text(l10n.settingsLegacyPrivateProfileNotice), findsOneWidget);
      },
    );
  }

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} settles a legacy choice for an account that is already private',
      (tester) async {
        await pumpSettingsHome(
          tester,
          mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          mobile ? const Size(1200, 900) : const Size(1600, 1200),
          initialPreferences: <String, Object>{'profileVisibility': 'private'},
          initialPrivacy: 'private',
        );
        if (mobile) {
          final tile = find.byKey(const Key('settings_tile_privacy_settings'));
          await tester.ensureVisible(tile);
          await tester.tap(tile);
        } else {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
          );
        }
        await tester.pump(const Duration(milliseconds: 400));

        final l10n = AppLocalizations.of(
          tester.element(mobile
              ? find.byType(SettingsScreen)
              : find.byType(DesktopSettingsScreen)),
        )!;
        expect(
            find.text(l10n.settingsLegacyPrivateProfileNotice), findsNothing);
        final prefs = await SharedPreferences.getInstance();
        expect(_settledAccounts(prefs), <String>['privacy-settings-profile']);
      },
    );
  }

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} keeps privacy unknown after a failed profile read',
      (tester) async {
        final api = _PrivacyProfileApi()..failNextProfileRead = true;
        await pumpSettingsHome(
          tester,
          mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          mobile ? const Size(1200, 900) : const Size(1600, 1200),
          initialPreferences: <String, Object>{'profileVisibility': 'friends'},
          profileApi: api,
          loadInitialProfile: false,
        );
        final screen = find.byType(
          mobile ? SettingsScreen : DesktopSettingsScreen,
        );
        final provider = Provider.of<ProfileProvider>(
          tester.element(screen),
          listen: false,
        );
        await expectLater(
          provider.loadAuthenticatedProfile(),
          throwsA(isA<Exception>()),
        );
        await tester.pump();
        expect(provider.isSignedIn, isTrue);
        expect(provider.confirmedPrivateProfile, isNull);

        if (mobile) {
          final tile = find.byKey(const Key('settings_tile_privacy_settings'));
          await tester.ensureVisible(tile);
          await tester.tap(tile);
        } else {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
          );
        }
        await tester.pump(const Duration(milliseconds: 300));
        final l10n = AppLocalizations.of(tester.element(screen))!;
        expect(
          find.text(l10n.settingsLegacyPrivateProfileNotice),
          findsNothing,
        );
        expect(
          find.text(l10n.settingsLegacyPrivateProfileKeepPublicButton),
          findsNothing,
        );
        expect(
          _settledAccounts(await SharedPreferences.getInstance()),
          isEmpty,
        );
      },
    );
  }

  for (final mobile in <bool>[true, false]) {
    for (final failRead in <bool>[false, true]) {
      testWidgets(
        '${mobile ? 'phone' : 'desktop'} privacy controls recover after a ${failRead ? 'failed' : 'successful'} same-account re-read',
        (tester) async {
          final api = _PrivacyProfileApi();
          await pumpSettingsHome(
            tester,
            mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
            mobile ? const Size(1200, 900) : const Size(1600, 1200),
            profileApi: api,
          );
          final screen = find.byType(
            mobile ? SettingsScreen : DesktopSettingsScreen,
          );
          final provider = Provider.of<ProfileProvider>(
            tester.element(screen),
            listen: false,
          );
          if (mobile) {
            final tile =
                find.byKey(const Key('settings_tile_privacy_settings'));
            await tester.ensureVisible(tile);
            await tester.tap(tile);
          } else {
            await tester.tap(
              find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
            );
          }
          await tester.pump(const Duration(milliseconds: 300));

          final gate = Completer<void>();
          api.nextProfileReadGate = gate;
          api.failNextProfileRead = failRead;
          final read = provider.loadAuthenticatedProfile();
          await tester.pump();
          expect(provider.isLoading, isTrue);
          final toggle = find.byKey(
            Key(mobile
                ? 'settings_privacy_private_profile'
                : 'desktop_settings_privacy_private_profile'),
          );
          expect(tester.widget<SettingsCheck>(toggle).onChanged, isNull);
          expect(
            find.byWidgetPredicate(
              (widget) => widget.runtimeType.toString() == 'InlineLoading',
            ),
            findsOneWidget,
          );

          gate.complete();
          if (failRead) {
            await expectLater(read, throwsA(isA<Exception>()));
          } else {
            await read;
          }
          await tester.pump(const Duration(milliseconds: 300));
          expect(provider.isLoading, isFalse);
          expect(tester.widget<SettingsCheck>(toggle).onChanged, isNotNull);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} keeps the device choice while a new account is unhydrated, then settles it only after private loads',
      (tester) async {
        final api = _PrivacyProfileApi();
        await pumpSettingsHome(
          tester,
          mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          mobile ? const Size(1200, 900) : const Size(1600, 1200),
          initialPreferences: <String, Object>{'profileVisibility': 'friends'},
          profileApi: api,
        );
        await tester.pump(const Duration(seconds: 1));
        final screen = find.byType(
          mobile ? SettingsScreen : DesktopSettingsScreen,
        );
        final provider = Provider.of<ProfileProvider>(
          tester.element(screen),
          listen: false,
        );

        AccountSessionFixture.start(accountId: 'privacy-settings-account-b');
        await tester.pump();
        expect(provider.confirmedPrivateProfile, isNull,
            reason: 'account switch clears the old profile before B loads');
        expect(provider.isSignedIn, isFalse);
        final prefs = await SharedPreferences.getInstance();
        expect(_settledAccounts(prefs), isEmpty,
            reason: 'the old device choice survives while B is unhydrated');

        if (!mobile) {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
          );
          await tester.pump(const Duration(milliseconds: 300));
        }
        final l10n = AppLocalizations.of(tester.element(screen))!;
        expect(find.text(l10n.settingsLegacyPrivateProfileNotice), findsNothing,
            reason: 'an unhydrated account cannot trigger the notice');

        api.profilePrivacy = 'private';
        await provider.loadAuthenticatedProfile();
        await tester.pump(const Duration(milliseconds: 300));
        if (mobile) {
          final tile = find.byKey(const Key('settings_tile_privacy_settings'));
          await tester.ensureVisible(tile);
          await tester.tap(tile);
          await tester.pump(const Duration(milliseconds: 300));
        }

        expect(find.text(l10n.settingsLegacyPrivateProfileNotice), findsNothing,
            reason: 'a loaded private account silently resolves the choice');
        expect(_settledAccounts(prefs), <String>['privacy-settings-account-b'],
            reason: 'the choice is settled only after private loads');
      },
    );
  }

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} shows legacy privacy only after a new public profile loads',
      (tester) async {
        final api = _PrivacyProfileApi();
        await pumpSettingsHome(
          tester,
          mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          mobile ? const Size(1200, 900) : const Size(1600, 1200),
          initialPreferences: <String, Object>{'profileVisibility': 'friends'},
          profileApi: api,
        );
        await tester.pump(const Duration(seconds: 1));
        final screen = find.byType(
          mobile ? SettingsScreen : DesktopSettingsScreen,
        );
        final provider = Provider.of<ProfileProvider>(
          tester.element(screen),
          listen: false,
        );

        AccountSessionFixture.start(accountId: 'privacy-settings-account-b');
        await tester.pump();
        expect(provider.confirmedPrivateProfile, isNull);
        final prefs = await SharedPreferences.getInstance();
        expect(_settledAccounts(prefs), isEmpty);
        final l10n = AppLocalizations.of(tester.element(screen))!;
        expect(
            find.text(l10n.settingsLegacyPrivateProfileNotice), findsNothing);
        if (!mobile) {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
          );
          await tester.pump(const Duration(milliseconds: 300));
        }

        api.profilePrivacy = 'public';
        await provider.loadAuthenticatedProfile();
        await tester.pump(const Duration(milliseconds: 300));
        if (mobile) {
          expect(provider.isSignedIn, isTrue);
          expect(provider.confirmedPrivateProfile, isFalse);
          expect(provider.preferences.isPrivate, isFalse);
          expect(_settledAccounts(prefs), isEmpty);
          expect(
            find.descendant(
                of: find.byKey(const Key('settings_tile_privacy_settings')),
                matching:
                    find.text(l10n.settingsLegacyPrivateProfileRowSubtitle)),
            findsOneWidget,
            reason:
                'the root privacy row only mentions the loaded public account',
          );
        } else {
          expect(find.text(l10n.settingsLegacyPrivateProfileNotice),
              findsOneWidget,
              reason:
                  'the desktop notice appears for the loaded public account');
        }
        expect(_settledAccounts(prefs), isEmpty,
            reason: 'a public profile leaves the device choice for its action');
      },
    );
  }

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} one account never settles the earlier choice for the next',
      (tester) async {
        final api = _PrivacyProfileApi();
        await pumpSettingsHome(
          tester,
          mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          mobile ? const Size(1200, 900) : const Size(1600, 1200),
          initialPreferences: <String, Object>{'profileVisibility': 'friends'},
          initialPrivacy: 'private',
          profileApi: api,
        );
        await tester.pump(const Duration(seconds: 1));
        final screen = find.byType(
          mobile ? SettingsScreen : DesktopSettingsScreen,
        );
        final l10n = AppLocalizations.of(tester.element(screen))!;
        final provider = Provider.of<ProfileProvider>(
          tester.element(screen),
          listen: false,
        );
        Future<void> openPrivacy() async {
          final entry = find.byKey(
            mobile
                ? const Key('settings_tile_privacy_settings')
                : const ValueKey('desktop_settings_sidebar_item_4'),
          );
          await tester.ensureVisible(entry);
          await tester.tap(entry);
          await tester.pump(const Duration(milliseconds: 400));
        }

        await openPrivacy();
        final prefs = await SharedPreferences.getInstance();
        expect(_settledAccounts(prefs), <String>['privacy-settings-profile']);

        AccountSessionFixture.start(accountId: 'privacy-settings-account-b');
        AccountIdentity.notifyListenersChanged();
        api.profilePrivacy = 'public';
        await provider.loadAuthenticatedProfile();
        await tester.pump(const Duration(milliseconds: 400));
        if (mobile) await openPrivacy();
        expect(
          find.text(l10n.settingsLegacyPrivateProfileNotice),
          findsOneWidget,
          reason: 'the next account is public and was never asked',
        );
        final keep =
            find.text(l10n.settingsLegacyPrivateProfileKeepPublicButton);
        await tester.ensureVisible(keep);
        await tester.tap(keep);
        await tester.pump(const Duration(milliseconds: 400));
        expect(
            find.text(l10n.settingsLegacyPrivateProfileNotice), findsNothing);
        expect(
          _settledAccounts(prefs),
          <String>['privacy-settings-profile', 'privacy-settings-account-b'],
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('signed-out Settings leaves the device-only privacy choice alone',
      (tester) async {
    await pumpSettingsHome(
      tester,
      const DesktopSettingsScreen(),
      const Size(1600, 1200),
      initialPreferences: <String, Object>{'profileVisibility': 'private'},
    );
    AccountSessionFixture.end();
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final prefs = await SharedPreferences.getInstance();
    expect(_settledAccounts(prefs), isEmpty);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DesktopSettingsScreen)),
    )!;
    expect(
      find.text(l10n.settingsLegacyPrivateProfileNotice),
      findsNothing,
    );
  });

  testWidgets(
    'phone privacy dialog closes and ignores a late write after account switch',
    (tester) async {
      final api = _PrivacyProfileApi();
      await pumpSettingsHome(
        tester,
        const SettingsScreen(),
        const Size(1200, 900),
        profileApi: api,
      );
      final screen = find.byType(SettingsScreen);
      final tile = find.byKey(const Key('settings_tile_privacy_settings'));
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pump(const Duration(milliseconds: 300));

      final l10n = AppLocalizations.of(tester.element(screen))!;
      final privacyDialog = find.byKey(const Key('settings_detail_privacy'));
      expect(privacyDialog, findsOneWidget);
      final gate = Completer<void>();
      api.nextUpdateGate = gate;
      await tester.tap(
        find.byKey(const Key('settings_privacy_private_profile')),
      );
      await tester.pump();
      expect(api.updates, hasLength(1));

      final provider = Provider.of<ProfileProvider>(
        tester.element(screen),
        listen: false,
      );
      AccountSessionFixture.start(accountId: 'privacy-settings-next-account');
      provider.setCurrentUser(
        _signedInProfile(accountId: 'privacy-settings-next-account'),
      );
      await tester.pump();
      expect(privacyDialog, findsNothing);

      gate.complete();
      await tester.pump(const Duration(milliseconds: 400));
      expect(privacyDialog, findsNothing);
      expect(find.text(l10n.settingsPreferenceUpdatedToast), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} keeps a privacy write result across same-account sign-in refresh',
      (tester) async {
        final api = _PrivacyProfileApi();
        await pumpSettingsHome(
          tester,
          mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          mobile ? const Size(1200, 900) : const Size(1600, 1200),
          profileApi: api,
        );
        final screen = find.byType(
          mobile ? SettingsScreen : DesktopSettingsScreen,
        );
        final l10n = AppLocalizations.of(tester.element(screen))!;
        if (mobile) {
          final tile = find.byKey(const Key('settings_tile_privacy_settings'));
          await tester.ensureVisible(tile);
          await tester.tap(tile);
        } else {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
          );
        }
        await tester.pump(const Duration(milliseconds: 300));

        final gate = Completer<void>();
        api.nextUpdateGate = gate;
        final toggle = find.byKey(
          Key(mobile
              ? 'settings_privacy_private_profile'
              : 'desktop_settings_privacy_private_profile'),
        );
        if (mobile) {
          await tester.tap(toggle);
        } else {
          tester.widget<SettingsCheck>(toggle).onChanged!(true);
        }
        await tester.pump();
        expect(api.updates, hasLength(1));

        AccountSessionFixture.start(accountId: 'privacy-settings-profile');
        gate.complete();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text(l10n.settingsPreferenceUpdatedToast), findsOneWidget);
        if (mobile) {
          expect(
              find.byKey(const Key('settings_detail_privacy')), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final mobile in <bool>[true, false]) {
    for (final failWrite in <bool>[false, true]) {
      testWidgets(
        '${mobile ? 'phone' : 'desktop'} keeps the app notification result and rollback across same-account refresh (${failWrite ? 'failure' : 'success'})',
        (tester) async {
          final api = _PrivacyProfileApi()..failNextUpdate = failWrite;
          await pumpSettingsHome(
            tester,
            mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
            mobile ? const Size(1200, 900) : const Size(1600, 1200),
            profileApi: api,
          );
          final screen = find.byType(
            mobile ? SettingsScreen : DesktopSettingsScreen,
          );
          final l10n = AppLocalizations.of(tester.element(screen))!;
          if (mobile) {
            final accountTile =
                find.byKey(const Key('settings_tile_account_management'));
            await tester.ensureVisible(accountTile);
            await tester.tap(accountTile);
          } else {
            await tester.tap(
              find.byKey(const ValueKey('desktop_settings_sidebar_item_2')),
            );
          }
          await tester.pump(const Duration(milliseconds: 300));

          final artRow = find.ancestor(
            of: find.text(l10n.settingsInAppNotificationsArtTitle),
            matching: find.byType(SettingsCheck),
          );
          if (mobile) {
            final dialogScrollable = find
                .ancestor(of: artRow, matching: find.byType(Scrollable))
                .first;
            await tester.scrollUntilVisible(
              artRow,
              240,
              scrollable: dialogScrollable,
            );
          }
          final gate = Completer<void>();
          api.nextUpdateGate = gate;
          tester
              .widget<SettingsCheck>(
                artRow,
              )
              .onChanged!(false);
          await tester.pump();
          expect(api.updates, hasLength(1));

          final profileProvider = Provider.of<ProfileProvider>(
            tester.element(screen),
            listen: false,
          );
          final previousEpoch = BackendApiService().authSessionEpoch;
          BackendApiService().refreshAuthSessionForTesting(
            AccountSessionFixture.jwt(
              accountId: 'privacy-settings-profile',
              wallet: 'privacy-settings-wallet',
              email: 'refreshed@example.test',
            ),
          );
          expect(
              BackendApiService().authSessionEpoch, greaterThan(previousEpoch));
          gate.complete();
          await tester.pump(const Duration(milliseconds: 400));

          final expectedArt = failWrite;
          expect(
            profileProvider.preferences.notificationPreferences.art,
            expectedArt,
          );
          final prefs = await SharedPreferences.getInstance();
          expect(
            prefs.getBool(
              'notification_preference_art_privacy-settings-wallet',
            ),
            expectedArt,
            reason: 'rollback or save persists for the same account',
          );
          expect(
            find.text(
              failWrite
                  ? l10n.settingsPreferenceUpdateFailedToast
                  : l10n.settingsPreferenceUpdatedToast,
            ),
            findsOneWidget,
          );
          if (mobile) {
            expect(
              find.byKey(const Key('settings_detail_notifications')),
              findsOneWidget,
            );
          } else {
            expect(find.text(l10n.permissionsNotificationsTitle), findsWidgets);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} ignores an app notification result after sign-out',
      (tester) async {
        final api = _PrivacyProfileApi();
        await pumpSettingsHome(
          tester,
          mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          mobile ? const Size(1200, 900) : const Size(1600, 1200),
          profileApi: api,
        );
        final screen = find.byType(
          mobile ? SettingsScreen : DesktopSettingsScreen,
        );
        final l10n = AppLocalizations.of(tester.element(screen))!;
        if (mobile) {
          final accountTile =
              find.byKey(const Key('settings_tile_account_management'));
          await tester.ensureVisible(accountTile);
          await tester.tap(accountTile);
        } else {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_2')),
          );
        }
        await tester.pump(const Duration(milliseconds: 300));
        final artRow = find.ancestor(
          of: find.text(l10n.settingsInAppNotificationsArtTitle),
          matching: find.byType(SettingsCheck),
        );
        if (mobile) {
          final dialogScrollable = find
              .ancestor(of: artRow, matching: find.byType(Scrollable))
              .first;
          await tester.scrollUntilVisible(
            artRow,
            240,
            scrollable: dialogScrollable,
          );
        }
        final gate = Completer<void>();
        api.nextUpdateGate = gate;
        tester
            .widget<SettingsCheck>(
              artRow,
            )
            .onChanged!(false);
        await tester.pump();
        expect(api.updates, hasLength(1));

        AccountSessionFixture.end();
        await tester.pump();
        gate.complete();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(l10n.settingsPreferenceUpdatedToast), findsNothing);
        expect(
            find.text(l10n.settingsPreferenceUpdateFailedToast), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'phone account and notification dialog closes and ignores late writes after account switch',
    (tester) async {
      final api = _PrivacyProfileApi();
      await pumpSettingsHome(
        tester,
        const SettingsScreen(),
        const Size(1200, 900),
        profileApi: api,
      );
      final screen = find.byType(SettingsScreen);
      final accountTile =
          find.byKey(const Key('settings_tile_account_management'));
      await tester.ensureVisible(accountTile);
      await tester.tap(accountTile);
      await tester.pump(const Duration(milliseconds: 300));

      final l10n = AppLocalizations.of(tester.element(screen))!;
      final artRow = find.ancestor(
        of: find.text(l10n.settingsInAppNotificationsArtTitle),
        matching: find.byType(SettingsCheck),
      );
      final dialogScrollable =
          find.ancestor(of: artRow, matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(
        artRow,
        250,
        scrollable: dialogScrollable,
      );
      final gate = Completer<void>();
      api.nextUpdateGate = gate;
      await tester.tap(
        artRow,
      );
      await tester.pump();
      expect(api.updates, hasLength(1));

      final provider = Provider.of<ProfileProvider>(
        tester.element(screen),
        listen: false,
      );
      AccountSessionFixture.start(accountId: 'privacy-settings-next-account');
      provider.setCurrentUser(
        _signedInProfile(accountId: 'privacy-settings-next-account'),
      );
      await tester.pump();
      expect(
        find.byKey(const Key('settings_detail_notifications')),
        findsNothing,
      );

      gate.complete();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text(l10n.settingsPreferenceUpdatedToast),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final section in <String>['privacy', 'notifications']) {
    testWidgets(
      'desktop $section ignores a late account write after account switch',
      (tester) async {
        final api = _PrivacyProfileApi();
        await pumpSettingsHome(
          tester,
          const DesktopSettingsScreen(),
          const Size(1600, 1200),
          profileApi: api,
        );
        final screen = find.byType(DesktopSettingsScreen);
        final l10n = AppLocalizations.of(tester.element(screen))!;
        await tester.tap(
          find.byKey(ValueKey(
            section == 'privacy'
                ? 'desktop_settings_sidebar_item_4'
                : 'desktop_settings_sidebar_item_2',
          )),
        );
        await tester.pump(const Duration(milliseconds: 300));

        final Finder toggle;
        if (section == 'privacy') {
          toggle = find.byKey(
            const Key('desktop_settings_privacy_private_profile'),
          );
        } else {
          final row = find.ancestor(
            of: find.text(l10n.settingsInAppNotificationsArtTitle),
            matching: find.byType(SettingsCheck),
          );
          toggle = row;
        }
        final gate = Completer<void>();
        api.nextUpdateGate = gate;
        final control = tester.widget<SettingsCheck>(toggle);
        control.onChanged!(section == 'privacy' ? true : false);
        await tester.pump();
        expect(api.updates, hasLength(1));

        final provider = Provider.of<ProfileProvider>(
          tester.element(screen),
          listen: false,
        );
        AccountSessionFixture.start(
          accountId: 'privacy-settings-next-account',
        );
        // A stored sign-in announces the change, which drops the old profile.
        AccountIdentity.notifyListenersChanged();
        provider.setCurrentUser(
          _signedInProfile(accountId: 'privacy-settings-next-account'),
        );
        await provider.loadAuthenticatedProfile();
        await tester.pump();
        expect(
          tester.widget<SettingsCheck>(toggle).onChanged,
          isNotNull,
          reason: 'the next account does not wait for the earlier one\'s save',
        );

        gate.complete();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(l10n.settingsPreferenceUpdatedToast), findsNothing);
        if (section == 'privacy') {
          expect(provider.preferences.isPrivate, isFalse);
        } else {
          expect(provider.preferences.notificationPreferences.art, isTrue);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  Future<void> openDialogAndFollowLink(
    WidgetTester tester, {
    required String tileTitle,
    required String actionLabel,
    required String expectedUrl,
  }) async {
    final launcher = _RecordingUrlLauncher();
    final original = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = original);
    final tile = find.text(tileTitle);
    if (tile.evaluate().isEmpty) {
      await tester.scrollUntilVisible(tile, 300);
    }
    await tester.ensureVisible(tile.first);
    await tester.pump();
    await tester.tap(tile.first);
    await tester.pump(const Duration(milliseconds: 300));
    if (find
        .byKey(const Key('settings_category_about'))
        .evaluate()
        .isNotEmpty) {
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(milliseconds: 300));
    }
    // TextButton.icon builds a TextButton subclass, so match by `is`.
    final action = find.ancestor(
      of: find.text(actionLabel),
      matching: find.byWidgetPredicate((widget) => widget is TextButton),
    );
    expect(action, findsOneWidget);
    await tester.tap(action);
    await tester.pump();
    expect(launcher.launchedUrls, <String>[expectedUrl]);
  }

  testWidgets('Mobile Terms and Privacy dialogs link to the published pages', (
    tester,
  ) async {
    await pumpSettingsHome(
      tester,
      const SettingsScreen(),
      const Size(1200, 900),
    );
    await openSetting(tester, 'settings_row_about');
    await openDialogAndFollowLink(
      tester,
      tileTitle: 'Terms of service',
      actionLabel: 'Read full terms',
      expectedUrl: 'https://art.kubus.site/terms-of-use.html',
    );
    await tester.tap(find.widgetWithText(TextButton, 'Close'));
    await tester.pump(const Duration(milliseconds: 300));
    await openDialogAndFollowLink(
      tester,
      tileTitle: 'Privacy policy',
      actionLabel: 'Read full privacy policy',
      expectedUrl: 'https://art.kubus.site/privacy-policy.html',
    );
  });

  // Another account's sign-in has started and its credential is still being
  // stored: the earlier account is no longer the one this device belongs to.
  Future<HeldSessionCredentialStore> startNextAccountSignIn(
    WidgetTester tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final token = AccountSessionFixture.jwt(
      accountId: 'privacy-settings-next-account',
    );
    final store = HeldSessionCredentialStore(token);
    BackendApiService().resetCredentialStoreForTesting(store: store);
    addTearDown(BackendApiService().resetCredentialStoreForTesting);
    unawaited(
      BackendApiService().setAuthToken(token).then((_) {}, onError: (_) {}),
    );
    await tester.pump();
    expect(BackendApiService().hasPendingAccountSwitch, isTrue);
    return store;
  }

  testWidgets(
    'desktop keeps the earlier device privacy choice once another sign-in starts',
    (tester) async {
      await pumpSettingsHome(
        tester,
        const DesktopSettingsScreen(),
        const Size(1600, 1200),
        initialPreferences: <String, Object>{'profileVisibility': 'friends'},
        initialPrivacy: 'private',
      );
      final store = await startNextAccountSignIn(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
        findsNothing,
        reason: 'the settings of the account that has ended are off the screen',
      );

      final prefs = await SharedPreferences.getInstance();
      final settled = _settledAccounts(prefs);
      // Let the sign-in finish before any check can end the test.
      store.release.complete();
      await tester.pump(const Duration(seconds: 4));
      expect(
        settled,
        isEmpty,
        reason: 'the next account must still be asked about it',
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final section in <String>['privacy', 'notifications']) {
    testWidgets(
      'an open desktop $section page holds its account switches once another sign-in starts',
      (tester) async {
        final api = _PrivacyProfileApi();
        await pumpSettingsHome(
          tester,
          const DesktopSettingsScreen(),
          const Size(1600, 1200),
          profileApi: api,
        );
        final l10n = AppLocalizations.of(
          tester.element(find.byType(DesktopSettingsScreen)),
        )!;
        await tester.tap(
          find.byKey(ValueKey(
            section == 'privacy'
                ? 'desktop_settings_sidebar_item_4'
                : 'desktop_settings_sidebar_item_2',
          )),
        );
        await tester.pump(const Duration(milliseconds: 300));
        final titles = section == 'privacy'
            ? <String>[
                l10n.settingsPrivateProfileTitle,
                l10n.settingsShowActivityStatusTitle,
              ]
            : <String>[
                l10n.settingsInAppNotificationsMasterTitle,
                l10n.settingsInAppNotificationsArtTitle,
              ];
        List<bool> usable() => [
              for (final title in titles)
                tester
                    .widgetList<SettingsCheck>(settingsCheck(title))
                    .any((check) => check.onChanged != null),
            ];
        final before = usable();

        final store = await startNextAccountSignIn(tester);
        final during = usable();
        store.release.complete();
        await tester.pump(const Duration(seconds: 4));

        expect(before, everyElement(isTrue));
        expect(during, everyElement(isFalse));
        expect(api.updates, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final dialog in <String>['privacy_settings', 'account_management']) {
    testWidgets(
      'phone $dialog dialog closes as soon as another sign-in starts',
      (tester) async {
        await pumpSettingsHome(
          tester,
          const SettingsScreen(),
          const Size(1200, 900),
        );
        final tile = find.byKey(Key('settings_tile_$dialog'));
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        await tester.pump(const Duration(milliseconds: 300));
        expect(
            find.byKey(Key(dialog == 'privacy_settings'
                ? 'settings_detail_privacy'
                : 'settings_detail_notifications')),
            findsOneWidget);

        final store = await startNextAccountSignIn(tester);
        await tester.pump(const Duration(milliseconds: 300));
        final closed = find
            .byKey(Key(dialog == 'privacy_settings'
                ? 'settings_detail_privacy'
                : 'settings_detail_notifications'))
            .evaluate()
            .isEmpty;

        store.release.complete();
        await tester.pump(const Duration(seconds: 4));
        expect(closed, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final height in <double>[900, 600]) {
    testWidgets(
      'every desktop Settings page fits a window ${height.round()} px high',
      (tester) async {
        // The earlier choice brings the notice, the tallest privacy page.
        await pumpSettingsHome(
          tester,
          const DesktopSettingsScreen(),
          Size(1440, height),
          initialPreferences: <String, Object>{'profileVisibility': 'friends'},
        );
        var opened = 0;
        for (final index in ['you', 'looks', 'data', 'about', 'exit']) {
          await openSetting(tester, 'settings_category_$index');
          final keys = tester
              .widgetList<Semantics>(find.byType(Semantics))
              .map((w) => w.key)
              .whereType<ValueKey<String>>()
              .where((k) =>
                  k.value.startsWith('settings_row_') ||
                  k.value.startsWith('desktop_settings_sidebar_item_'))
              .toList();
          for (final key in keys) {
            final item = find.byKey(key);
            await tester.ensureVisible(item.first);
            await tester.pump();
            await tester.tap(item.first);
            await tester.pump(const Duration(milliseconds: 300));
            expect(
              tester.takeException(),
              isNull,
              reason: 'Settings page $index at $height px',
            );
            opened++;
          }
        }
        expect(opened, greaterThanOrEqualTo(8));
      },
    );
  }

  testWidgets('Desktop Terms and Privacy dialogs link to the published pages', (
    tester,
  ) async {
    await pumpSettingsHome(
      tester,
      const DesktopSettingsScreen(),
      const Size(1600, 1200),
    );
    await tester.tap(
      find.byKey(const ValueKey('settings_category_about')).first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await openDialogAndFollowLink(
      tester,
      tileTitle: 'Terms of service',
      actionLabel: 'Read full terms',
      expectedUrl: 'https://art.kubus.site/terms-of-use.html',
    );
    await tester.tap(find.widgetWithText(TextButton, 'Close'));
    await tester.pump(const Duration(milliseconds: 300));
    await openDialogAndFollowLink(
      tester,
      tileTitle: 'Privacy policy',
      actionLabel: 'Read full privacy policy',
      expectedUrl: 'https://art.kubus.site/privacy-policy.html',
    );
  });
  for (final desktop in [false, true]) {
    for (final privacy in [false, true]) {
      testWidgets(
          'Each profile switch rejects, rolls back and retries desktop=$desktop privacy=$privacy',
          (t) async {
        final api = _PrivacyProfileApi();
        await pumpSettingsHome(
            t,
            desktop ? const DesktopSettingsScreen() : const SettingsScreen(),
            desktop ? const Size(1440, 900) : const Size(390, 844),
            profileApi: api);
        await t.pump(const Duration(seconds: 1));
        await openSetting(
            t,
            desktop
                ? 'desktop_settings_sidebar_item_${privacy ? 4 : 2}'
                : privacy
                    ? 'settings_tile_privacy_settings'
                    : 'settings_tile_account_management');
        final l = AppLocalizations.of(t.element(find.byType(SettingsScreen)))!;
        final prefix = privacy
            ? '${desktop ? "desktop_" : ""}settings_privacy_'
            : 'settings_switch_app_';
        final names = t
            .widgetList<SettingsCheck>(find.byType(SettingsCheck))
            .map((w) => w.key)
            .whereType<ValueKey<String>>()
            .map((k) => k.value)
            .where((k) => k.startsWith(prefix))
            .toList();
        expect(names.length, greaterThanOrEqualTo(privacy ? 5 : 7));
        // Change dependent controls before their master.
        for (final key in names.reversed) {
          final control = find.byKey(Key(key));
          SettingsCheck read() => t.widget<SettingsCheck>(control);
          final old = read().value!;
          final gate = Completer<void>();
          api.nextUpdateGate = gate;
          api.failNextUpdate = true;
          final count = api.updates.length;
          read().onChanged!(!old);
          await t.pump();
          expect(read().onChanged, isNull, reason: key);
          expect(find.text(l.settingsPreferenceSaving), findsOneWidget);
          gate.complete();
          await t.pump(const Duration(milliseconds: 300));
          expect(read().value, old, reason: key);
          expect(
              find.text(l.settingsPreferenceUpdateFailedToast), findsOneWidget);
          final retry = find.text(l.commonRetry);
          await t.ensureVisible(retry);
          await t.pump();
          await t.tap(retry);
          await t.pump(const Duration(milliseconds: 300));
          expect(api.updates.length, count + 2, reason: key);
          expect(read().value, !old, reason: key);
          expect(
              find.text(l.settingsPreferenceUpdateFailedToast), findsNothing);
          await t.pump(const Duration(seconds: 6));
          await t.pump(const Duration(seconds: 1));
        }
      });
    }
  }
}

class _RecordingUrlLauncher extends UrlLauncherPlatform {
  final List<String> launchedUrls = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launch(
    String url, {
    required bool useSafariVC,
    required bool useWebView,
    required bool enableJavaScript,
    required bool enableDomStorage,
    required bool universalLinksOnly,
    required Map<String, String> headers,
    String? webOnlyWindowName,
  }) async {
    launchedUrls.add(url);
    return true;
  }
}
