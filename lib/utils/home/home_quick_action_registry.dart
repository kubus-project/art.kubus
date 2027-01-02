import 'package:flutter/material.dart';

import '../../features/web3/web3_entry_gate.dart';
import '../../screens/activity/advanced_analytics_screen.dart';
import '../../screens/activity/advanced_stats_screen.dart';
import '../../screens/desktop/community/desktop_profile_screen.dart';
import '../../screens/desktop/desktop_settings_screen.dart';
import '../../screens/settings_screen.dart';
import '../../config/config.dart';
import '../../screens/web3/achievements/achievements_page.dart';
import '../../screens/web3/artist/artist_studio.dart';
import '../../screens/web3/dao/governance_hub.dart';
import '../../screens/web3/institution/institution_hub.dart';
import '../../screens/web3/marketplace/marketplace.dart';
import '../../screens/web3/wallet/wallet_home.dart';
import '../../screens/node/kubus_node_screen.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../providers/navigation_provider.dart';
import '../kubus_labs_feature.dart';
import 'home_quick_action_models.dart';

class HomeQuickActionRegistry {
  HomeQuickActionRegistry._();

  static final Map<String, HomeQuickActionDefinition> _definitions =
      <String, HomeQuickActionDefinition>{
    'ar': HomeQuickActionDefinition(
      key: 'ar',
      labelKey: NavigationScreenLabelKey.createAr,
      capabilities: const <HomeQuickActionCapability>{
        HomeQuickActionCapability.arSupportedOnDevice,
      },
      mobileTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.mobileTab,
        mobileTabIndex: 1,
      ),
      desktopTarget: const HomeQuickActionTarget(
        type: HomeQuickActionTargetType.infoDialog,
        title: 'AR experience',
        message:
            'Augmented Reality features require native device capabilities.',
      ),
    ),
    'map': HomeQuickActionDefinition(
      key: 'map',
      labelKey: NavigationScreenLabelKey.exploreMap,
      mobileTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.mobileTab,
        mobileTabIndex: 0,
      ),
      desktopTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.desktopShellRoute,
        desktopShellRoute: KubusPlace.map.route,
      ),
    ),
    'community': HomeQuickActionDefinition(
      key: 'community',
      labelKey: NavigationScreenLabelKey.community,
      mobileTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.mobileTab,
        mobileTabIndex: 2,
      ),
      desktopTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.desktopShellRoute,
        desktopShellRoute: KubusPlace.community.route,
      ),
    ),
    'profile': HomeQuickActionDefinition(
      key: 'profile',
      labelKey: NavigationScreenLabelKey.profile,
      mobileTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.mobileTab,
        mobileTabIndex: 4,
      ),
      desktopTarget: HomeQuickActionTarget(
        // The desktop page draws its own head, as when the shell opens it.
        type: HomeQuickActionTargetType.pushScreen,
        screenBuilder: _buildProfileScreen,
        // The owner's profile screen opens only with a live session. The mobile
        // tab shows the guest account screen itself, so it needs no gate.
        requiresSignedIn: true,
      ),
    ),
    if (AppConfig.web3Enabled)
      'marketplace': HomeQuickActionDefinition(
        key: 'marketplace',
        labelKey: NavigationScreenLabelKey.marketplace,
        labsFeature: KubusLabsFeature.marketplace,
        mobileTarget: HomeQuickActionTarget(
          type: HomeQuickActionTargetType.pushScreen,
          screenBuilder: _buildMarketplace,
        ),
        desktopTarget: HomeQuickActionTarget(
          type: HomeQuickActionTargetType.desktopShellRoute,
          desktopShellRoute: KubusPlace.editions.route,
        ),
      ),
    if (AppConfig.web3Enabled)
      'wallet': HomeQuickActionDefinition(
        key: 'wallet',
        labelKey: NavigationScreenLabelKey.wallet,
        mobileTarget: HomeQuickActionTarget(
          type: HomeQuickActionTargetType.pushScreen,
          screenBuilder: _buildWalletHome,
        ),
        desktopTarget: HomeQuickActionTarget(
          type: HomeQuickActionTargetType.desktopShellRoute,
          desktopShellRoute: KubusPlace.wallet.route,
        ),
      ),
    'events': HomeQuickActionDefinition(
      key: 'events',
      labelKey: NavigationScreenLabelKey.events,
      mobileTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.homeSection,
        initialSection: HomeSectionFocusTarget.programme,
      ),
      desktopTarget: const HomeQuickActionTarget(
        type: HomeQuickActionTargetType.homeSection,
        initialSection: HomeSectionFocusTarget.programme,
      ),
    ),
    if (!Web3EntryGate.enabled)
      'kubus_node': HomeQuickActionDefinition(
        key: 'kubus_node',
        labelKey: NavigationScreenLabelKey.kubusNode,
        labsFeature: KubusLabsFeature.node,
        mobileTarget: HomeQuickActionTarget(
          type: HomeQuickActionTargetType.pushScreen,
          screenBuilder: _buildKubusNode,
        ),
        desktopTarget: HomeQuickActionTarget(
          type: HomeQuickActionTargetType.desktopShellRoute,
          desktopShellRoute: KubusPlace.node.route,
        ),
      ),
    'analytics': HomeQuickActionDefinition(
      key: 'analytics',
      labelKey: NavigationScreenLabelKey.analytics,
      mobileTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.pushScreen,
        screenBuilder: _buildAnalyticsScreen,
      ),
      desktopTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.pushDesktopSubscreen,
        screenBuilder: _buildEmbeddedAnalyticsScreen,
        title: 'Analytics',
      ),
    ),
    'settings': HomeQuickActionDefinition(
      key: 'settings',
      labelKey: NavigationScreenLabelKey.settings,
      mobileTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.pushScreen,
        screenBuilder: _buildSettingsScreen,
      ),
      desktopTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.pushDesktopSubscreen,
        screenBuilder: _buildDesktopSettingsScreen,
        title: 'Settings',
      ),
    ),
    'stats': HomeQuickActionDefinition(
      key: 'stats',
      labelKey: NavigationScreenLabelKey.myStats,
      mobileTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.pushScreen,
        screenBuilder: _buildStatsScreen,
      ),
      desktopTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.pushDesktopSubscreen,
        screenBuilder: _buildEmbeddedAnalyticsScreen,
        title: 'Stats',
      ),
    ),
    'achievements': HomeQuickActionDefinition(
      key: 'achievements',
      labelKey: NavigationScreenLabelKey.achievements,
      mobileTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.pushScreen,
        screenBuilder: _buildAchievementsPage,
      ),
      desktopTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.pushScreen,
        screenBuilder: _buildAchievementsPage,
      ),
    ),
    if (AppConfig.web3Enabled)
      'dao_hub': HomeQuickActionDefinition(
        key: 'dao_hub',
        labelKey: NavigationScreenLabelKey.daoHub,
        labsFeature: KubusLabsFeature.dao,
        mobileTarget: HomeQuickActionTarget(
          type: HomeQuickActionTargetType.pushScreen,
          screenBuilder: _buildGovernanceHub,
        ),
        desktopTarget: HomeQuickActionTarget(
          type: HomeQuickActionTargetType.desktopShellRoute,
          desktopShellRoute: KubusPlace.governance.route,
        ),
      ),
    'studio': HomeQuickActionDefinition(
      key: 'studio',
      labelKey: NavigationScreenLabelKey.artistStudio,
      mobileTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.pushScreen,
        screenBuilder: _buildArtistStudio,
      ),
      desktopTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.desktopShellRoute,
        desktopShellRoute: KubusPlace.studio.route,
      ),
    ),
    'institution_hub': HomeQuickActionDefinition(
      key: 'institution_hub',
      labelKey: NavigationScreenLabelKey.institutionHub,
      mobileTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.pushScreen,
        screenBuilder: _buildInstitutionHub,
      ),
      desktopTarget: HomeQuickActionTarget(
        type: HomeQuickActionTargetType.desktopShellRoute,
        desktopShellRoute: KubusPlace.institution.route,
      ),
    ),
  };

  static bool contains(String key) => maybeOf(key) != null;

  static HomeQuickActionDefinition? maybeOf(String key) {
    if (!Web3EntryGate.canShowScreenKey(key) ||
        !AppConfig.allowsDestination(key)) {
      return null;
    }
    final definition = _definitions[key];
    if (definition?.labsFeature?.isAvailable == false) return null;
    return definition;
  }

  static HomeQuickActionDefinition of(String key) {
    final definition = maybeOf(key);
    if (definition == null) {
      throw ArgumentError.value(key, 'key', 'Unknown home quick action key');
    }
    return definition;
  }

  @visibleForTesting
  static List<String> knownKeys() => List<String>.unmodifiable(
        _definitions.keys.where(contains),
      );
}

Widget _buildProfileScreen(BuildContext context) => const ProfileScreen();

Widget _buildMarketplace(BuildContext context) => const Marketplace();

Widget _buildWalletHome(BuildContext context) => const WalletHome();

Widget _buildAnalyticsScreen(BuildContext context) =>
    const AdvancedAnalyticsScreen(statType: 'Engagement');

Widget _buildEmbeddedAnalyticsScreen(BuildContext context) =>
    const AdvancedAnalyticsScreen(
      statType: 'Engagement',
      embedded: true,
    );

Widget _buildSettingsScreen(BuildContext context) => const SettingsScreen();

Widget _buildDesktopSettingsScreen(BuildContext context) =>
    const DesktopSettingsScreen(embeddedInShell: true);

Widget _buildStatsScreen(BuildContext context) => const AdvancedStatsScreen();

Widget _buildAchievementsPage(BuildContext context) => const AchievementsPage();

Widget _buildGovernanceHub(BuildContext context) => const GovernanceHub();

Widget _buildArtistStudio(BuildContext context) => const ArtistStudio();

Widget _buildInstitutionHub(BuildContext context) => const InstitutionHub();
Widget _buildKubusNode(BuildContext context) => const KubusNodeScreen();
