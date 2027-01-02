import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/achievement_progress.dart';
import 'package:art_kubus/models/achievements.dart' hide AchievementProgress;
import 'package:art_kubus/providers/account_security_provider.dart';
import 'package:art_kubus/providers/account_passkey_provider.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/settings_dev_controls.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/achievement_service.dart' as local;
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/secure_storage_absent.dart';
import 'account_session_fixture.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import 'quiet_promotions.dart';

class _BoardProfile extends ProfileProvider {
  _BoardProfile(this.confirmed);
  final bool? confirmed;
  @override
  bool? get confirmedPrivateProfile => confirmed;
}

/// The platform's fingerprint check never answers in a widget test.
class _BoardWallet extends WalletProvider {
  _BoardWallet(this._sent) : super(deferInit: true);
  final List<WalletTransaction> _sent;
  @override
  List<WalletTransaction> getRecentTransactions({int limit = 10}) =>
      _sent.take(limit).toList();
  @override
  Future<bool> canUseBiometrics() async => false;
}

class _BoardTasks extends TaskProvider {
  @override
  AchievementHydrationStatus get achievementHydrationStatus =>
      AchievementHydrationStatus.ready;
  @override
  List<AchievementDefinition> get achievementDefinitions =>
      local.AchievementService.achievementDefinitions.values
          .take(24)
          .map((a) => AchievementDefinition(
              code: a.id,
              title: a.title,
              description: a.description,
              category: 'test',
              rarity: 'test'))
          .toList();
  @override
  List<AchievementProgress> get achievementProgress => [
        for (final a in achievementDefinitions.take(6))
          AchievementProgress(
              achievementId: a.code, currentProgress: 1, isCompleted: true)
      ];
}

const frameKey = Key('settings_frame');

Future<void> settingsFixture(WidgetTester t, Size size,
    {bool guest = false,
    bool dark = false,
    String language = 'en',
    double scale = 1,
    bool? confirmed = true,
    bool verified = true,
    bool email = true,
    bool walletOnly = false,
    AccountSecurityProvider? accountSecurityProvider,
    AccountPasskeyProvider? accountPasskeyProvider,
    SecurityGateProvider? securityGateProvider,
    bool sparseStats = false,
    bool rail = true,
    bool promotionsOpen = true,
    bool endedSession = false,
    List<WalletTransaction> transactions = const []}) async {
  installEmptySecureStorage();
  SettingsDevControls.debugOverride = false;
  addTearDown(() => SettingsDevControls.debugOverride = null);
  SharedPreferences.setMockInitialValues({
    // The device remembers an account whose session is over.
    if (endedSession) ...{
      PreferenceKeys.hasCompletedAuthOnboarding: true,
      'user_id': 'sample',
    },
  });
  final gate = securityGateProvider ?? SecurityGateProvider();
  if (endedSession) await gate.initialize();
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  BackendApiService().setHttpClient(MockClient((req) async => req.url.path
          .endsWith('/account-security-status')
      ? http.Response(
          '{"success":true,"data":{"hasEmail":${email && !walletOnly},"email":"${email && !walletOnly ? 'test@example.test' : ''}","emailVerified":$verified}}',
          200,
          headers: {'content-type': 'application/json'})
      : http.Response('{}', 404)));
  final profile = _BoardProfile(confirmed);
  if (!guest) {
    AccountSessionFixture.start(
        accountId: 'sample',
        wallet: walletOnly ? 'sample-wallet' : null,
        email: walletOnly || !email ? null : 'test@example.test');
    addTearDown(AccountSessionFixture.end);
    profile.setCurrentUser(UserProfile(
        id: 'sample',
        userId: 'sample',
        walletAddress: walletOnly ? 'sample-wallet' : '',
        username: 'maja',
        displayName: 'Maja Novak',
        bio: language == 'sl'
            ? 'Fotografiram mesto, preden se zbudi.'
            : 'I photograph the city before it wakes up.',
        avatar: '',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        preferences: ProfilePreferences(privacy: 'private'),
        stats: sparseStats
            ? UserStats.fromJson({})
            : UserStats(
                artworksCreated: 12, followersCount: 86, followingCount: 54)));
  }
  final desktop = size.width >= 1024;
  await t.pumpWidget(RepaintBoundary(
      key: frameKey,
      child: MultiProvider(
          providers: [
            ChangeNotifierProvider<ProfileProvider>(create: (_) => profile),
            if (accountSecurityProvider != null)
              ChangeNotifierProvider<AccountSecurityProvider>.value(
                  value: accountSecurityProvider),
            if (accountPasskeyProvider != null)
              ChangeNotifierProvider<AccountPasskeyProvider>.value(
                  value: accountPasskeyProvider),
            ChangeNotifierProvider<TaskProvider>(create: (_) => _BoardTasks()),
            ChangeNotifierProvider<WalletProvider>(
                create: (_) => _BoardWallet(transactions)),
            ChangeNotifierProvider(create: (_) => NotificationProvider()),
            if (securityGateProvider == null)
              ChangeNotifierProvider<SecurityGateProvider>(create: (_) => gate)
            else
              ChangeNotifierProvider<SecurityGateProvider>.value(value: gate),
            ChangeNotifierProvider(create: (_) => EmailPreferencesProvider()),
            ChangeNotifierProvider(create: (_) => CollabProvider()),
            ChangeNotifierProvider<PromotionProvider>(
                create: (_) => SwitchedPromotions(open: promotionsOpen)),
            ChangeNotifierProvider(create: (_) => ConfigProvider()),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider(create: (_) => LocaleProvider()),
            ChangeNotifierProvider(create: (_) => GlassCapabilitiesProvider()),
          ],
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              locale: Locale(language),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              theme: ThemeData(
                  brightness: dark ? Brightness.dark : Brightness.light),
              builder: (ctx, child) => MediaQuery(
                  data: MediaQuery.of(ctx).copyWith(
                      disableAnimations: true,
                      textScaler: TextScaler.linear(scale)),
                  child: child!),
              home: desktop
                  ? DesktopShellFrame(
                      island: rail
                          ? KubusUprightIslands(
                              selected: const {KubusPlace.settings},
                              onPressed: (_) {},
                              onOpen: () {},
                              onBack: () {})
                          : null,
                      child: DesktopSettingsScreen(embeddedInShell: rail))
                  : const SettingsScreen()))));
  await t.pump();
  await t.pump(const Duration(seconds: 1));
  await t.pump();
}
