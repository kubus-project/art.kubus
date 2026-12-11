import 'dart:async';

import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/features/map/shared/map_entry_camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../core/public_entry_navigation.dart';
import '../../providers/app_refresh_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/collab_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/presence_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/recent_activity_provider.dart';
import '../../providers/deep_link_provider.dart';
import '../../providers/deferred_onboarding_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../config/config.dart';
import '../../utils/activity_navigation.dart';
import '../../services/backend_api_service.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/telemetry/telemetry_service.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_labs_feature.dart';
import '../../features/web3/web3_entry_gate.dart';
import '../../widgets/glass_components.dart';
import 'desktop_home_screen.dart';
import 'desktop_map_screen.dart';
import 'community/desktop_community_screen.dart';
import 'web3/desktop_marketplace_screen.dart';
import '../node/kubus_node_screen.dart';
import 'web3/desktop_wallet_screen.dart';
import 'web3/desktop_artist_studio_screen.dart';
import 'web3/desktop_institution_hub_screen.dart';
import 'web3/desktop_governance_hub_screen.dart';
import 'desktop_settings_screen.dart';
import 'components/desktop_navigation.dart';
import 'desktop_shell_registry.dart';
import 'desktop_shell_scope.dart';
import 'community/desktop_profile_screen.dart';
import '../auth/sign_in_screen.dart';
import '../collab/invites_inbox_screen.dart';
import '../../widgets/user_persona_onboarding_gate.dart';
import '../../utils/share_deep_link_navigation.dart';
import '../../services/share/share_deep_link_parser.dart';
import 'components/desktop_notifications_panel.dart';
import '../../widgets/tutorial/tutorial_overlay_controller.dart';
import '../../widgets/tutorial/tutorial_overlay_presenter.dart';
import '../../widgets/tutorial/tutorial_overlay_scope.dart';

export 'desktop_shell_scope.dart';

/// Responsive breakpoints for layout switching
class DesktopBreakpoints {
  static const double compact = 600;
  static const double medium = 900;
  static const double expanded = 1200;
  static const double large = 1600;

  static bool isCompact(BuildContext context) =>
      MediaQuery.of(context).size.width < compact;
  static bool isMedium(BuildContext context) =>
      MediaQuery.of(context).size.width >= compact &&
      MediaQuery.of(context).size.width < medium;
  static bool isExpanded(BuildContext context) =>
      MediaQuery.of(context).size.width >= medium &&
      MediaQuery.of(context).size.width < expanded;
  static bool isLarge(BuildContext context) =>
      MediaQuery.of(context).size.width >= expanded;
  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= medium;
}

/// The destinations the navigation offers for this account state. Pure, so
/// the capability/rollout rules can be asserted without pumping the shell.
@visibleForTesting
List<DesktopNavItem> resolveDesktopNavItems(
  bool isSignedIn, {
  required bool isArtist,
  required bool isInstitution,
}) {
  // Creator and institution participation are independent. Destinations stay
  // discoverable for every account; each workspace enforces its own access.
  var items = List<DesktopNavItem>.of(_DesktopShellState._signedInNavItems);

  // A signed-out visitor sees the same destinations. Home, Explore and Connect
  // are open; every gated one carries a lock and opens the sign-in gate.
  if (!isSignedIn) {
    items = items
        .map((item) => _DesktopShellState._guestOpenRoutes.contains(item.route)
            ? item
            : item.withSignInRequired())
        .toList();
  }

  // Node follows its own rollout flag, like every other Node entry point.
  if (!AppConfig.isFeatureEnabled('availabilityNodes')) {
    items = items
        .where((item) => item.route != _DesktopShellState._nodeRoute)
        .toList();
  }

  return items;
}

/// How the shell loads the signed-in profile when it is not loaded yet.
enum DesktopProfileHydration { none, wallet, session }

/// A wallet session loads the wallet's profile. An email session without a
/// wallet loads the profile from the session itself, once: a failed attempt is
/// not retried on every rebuild. Pure, so it can be asserted without the shell.
@visibleForTesting
DesktopProfileHydration resolveDesktopProfileHydration({
  required bool isSignedIn,
  required String authWallet,
  required bool hasAuthSession,
  required bool sessionHydrationAttempted,
}) {
  if (isSignedIn) return DesktopProfileHydration.none;
  if (authWallet.isNotEmpty) return DesktopProfileHydration.wallet;
  if (hasAuthSession && !sessionHydrationAttempted) {
    return DesktopProfileHydration.session;
  }
  return DesktopProfileHydration.none;
}

/// Main desktop shell that provides the sidebar navigation
class DesktopShell extends StatefulWidget {
  final int initialIndex;
  final MapEntryCamera? initialMapCamera;

  const DesktopShell({
    super.key,
    this.initialIndex = 0,
    this.initialMapCamera,
  });

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell>
    with TickerProviderStateMixin {
  static const String _walletRoute = '/wallet';
  static const String _web3EntryRoute = '/web3';
  late String _activeRoute;
  bool _isNavigationExpanded = true;

  /// Set once the viewer explicitly expands the rail below the large
  /// breakpoint, so the automatic narrow-width collapse never fights them.
  bool _userExpandedNarrowRail = false;
  late AnimationController _navExpandController;
  late Animation<double> _navExpandAnimation;

  DesktopFunctionsPanel _functionsPanel = DesktopFunctionsPanel.none;
  Widget? _functionsPanelContent;

  late final TutorialOverlayController _tutorialOverlayController;

  /// Stack of screens pushed via DesktopShellScope.pushScreen
  /// When empty, shows the route-based screen from _buildCurrentScreen
  final List<Widget> _screenStack = [];

  BuildContext? _shellScopeContext;
  String? _lastDeepLinkSignature;
  DateTime? _lastDeepLinkHandledAt;
  bool _pendingRouteCorrection = false;
  bool _pendingNavCollapse = false;
  bool _pendingProfileHydration = false;
  bool _sessionProfileHydrationAttempted = false;
  PublicEntityTakeoverTarget? _canonicalPublicEntryTarget;
  bool _dispatchingInitialCanonicalEntry = false;
  String? _openingPublicEntrySignature;
  bool? _lastCommunityViewActive;
  bool? _lastChatViewActive;
  bool? _lastNotificationsViewActive;
  bool? _lastProfileViewActive;

  static final List<DesktopNavItem> _allSignedInNavItems = [
    DesktopNavItem(
      icon: Icons.home_outlined,
      activeIcon: Icons.home,
      labelKey: DesktopNavLabelKey.home,
      route: '/home',
    ),
    DesktopNavItem(
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore,
      labelKey: DesktopNavLabelKey.explore,
      route: '/explore',
    ),
    DesktopNavItem(
      icon: Icons.people_outline,
      activeIcon: Icons.people,
      labelKey: DesktopNavLabelKey.connect,
      route: '/community',
    ),
    DesktopNavItem(
      icon: Icons.palette_outlined,
      activeIcon: Icons.palette,
      labelKey: DesktopNavLabelKey.create,
      route: '/artist-studio',
    ),
    DesktopNavItem(
      icon: Icons.apartment_outlined,
      activeIcon: Icons.apartment,
      labelKey: DesktopNavLabelKey.organize,
      route: '/institution',
    ),
    DesktopNavItem(
      icon: KubusLabsFeature.dao.navIcon,
      activeIcon: KubusLabsFeature.dao.navActiveIcon,
      labelKey: DesktopNavLabelKey.govern,
      route: '/governance',
      labsFeature: KubusLabsFeature.dao,
    ),
    DesktopNavItem(
      icon: KubusLabsFeature.marketplace.navIcon,
      activeIcon: KubusLabsFeature.marketplace.navActiveIcon,
      labelKey: DesktopNavLabelKey.trade,
      route: '/marketplace',
      labsFeature: KubusLabsFeature.marketplace,
    ),
    // kubus Node belongs beside the other advanced capability destinations
    // and shares their Labs identity (the marker only, never a gate). It is
    // runtime ownership, not a financial capability, so it has no wallet
    // requirement of its own: the Node surface's own rollout flag and the
    // backend ownership contract decide what it shows.
    DesktopNavItem(
      icon: KubusLabsFeature.node.navIcon,
      activeIcon: KubusLabsFeature.node.navActiveIcon,
      labelKey: DesktopNavLabelKey.node,
      route: _nodeRoute,
      labsFeature: KubusLabsFeature.node,
    ),
  ];

  static List<DesktopNavItem> get _signedInNavItems {
    if (Web3EntryGate.enabled) return _allSignedInNavItems;
    return _allSignedInNavItems
        .where((item) => Web3EntryGate.canOpenRoute(item.route))
        .where((item) => item.labsFeature?.isAvailable != false)
        .toList(growable: false);
  }

  /// In-shell route for the kubus Node dashboard.
  static const String _nodeRoute = '/kubus-node';

  /// Destinations a signed-out visitor can enter without an account.
  static const Set<String> _guestOpenRoutes = {
    '/home',
    '/explore',
    '/community'
  };

  @override
  void initState() {
    super.initState();
    _tutorialOverlayController = TutorialOverlayController();
    _activeRoute = _signedInNavItems[widget.initialIndex.clamp(
      0,
      _signedInNavItems.length - 1,
    )]
        .route;
    _navExpandController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );
    _navExpandAnimation = CurvedAnimation(
      parent: _navExpandController,
      curve: Curves.easeOutCubic,
    );
    if (_isNavigationExpanded) {
      _navExpandController.value = 1.0;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncTelemetry();
      _syncRefreshVisibility(force: true);
    });
  }

  @override
  void dispose() {
    _deactivateExploreTutorial(reason: 'desktop-shell-dispose');
    final ctx = _shellScopeContext;
    if (ctx != null) {
      DesktopShellRegistry.instance.unregister(ctx);
    }
    _shellScopeContext = null;
    _tutorialOverlayController.dispose();
    _navExpandController.dispose();
    super.dispose();
  }

  /// Push a screen onto the in-shell stack (stays within main content area)
  void _pushScreenToStack(Widget screen) {
    // If we are leaving the Explore map surface, make sure the map-specific
    // functions panel (Nearby) does not linger.
    if (_activeRoute == '/explore') {
      _deactivateExploreTutorial(reason: 'desktop-shell-push-screen');
      if (_functionsPanel == DesktopFunctionsPanel.exploreNearby) {
        _closeFunctionsPanel();
      }
    }
    final canonicalWithoutRail = _dispatchingInitialCanonicalEntry &&
        !context.read<PublicEntityTakeoverProvider>().restoreDesktopShell;
    PublicEntryNavigation.instance.recordShellRouteNavigation(
      canonicalWithoutRail
          ? ShellRouteNavigation.canonicalForward
          : ShellRouteNavigation.forward,
    );
    setState(() {
      _screenStack.add(screen);
      if (!_dispatchingInitialCanonicalEntry) {
        _canonicalPublicEntryTarget = null;
      }
    });
    _syncTelemetry();
    _syncRefreshVisibility();
  }

  /// Pop a screen from the in-shell stack
  void _popScreenFromStack() {
    if (_screenStack.isNotEmpty) {
      PublicEntryNavigation.instance.recordShellRouteNavigation(
        ShellRouteNavigation.back,
      );
      setState(() {
        _screenStack.removeLast();
        _canonicalPublicEntryTarget = null;
      });
      _syncTelemetry();
      _syncRefreshVisibility();
    }
  }

  /// Navigate to a specific route within the shell (clears screen stack)
  void _navigateToRoute(String route) {
    final targetRoute = Web3EntryGate.canOpenRoute(route) ? route : '/home';
    if (route != _activeRoute || _screenStack.isNotEmpty) {
      PublicEntryNavigation.instance.recordShellRouteNavigation(
        ShellRouteNavigation.forward,
      );
    }
    final leavingExplore =
        _activeRoute == '/explore' && targetRoute != '/explore';
    if (leavingExplore) {
      _deactivateExploreTutorial(reason: 'desktop-shell-route-change');
      if (_functionsPanel == DesktopFunctionsPanel.exploreNearby) {
        _closeFunctionsPanel();
      }
    }
    setState(() {
      _activeRoute = targetRoute;
      _screenStack.clear();
      if (!_dispatchingInitialCanonicalEntry) {
        _canonicalPublicEntryTarget = null;
      }
    });
    _syncTelemetry();
    _syncRefreshVisibility();
  }

  void _toggleNavigation({bool userInitiated = false}) {
    setState(() {
      _isNavigationExpanded = !_isNavigationExpanded;
      if (userInitiated && !DesktopBreakpoints.isLarge(context)) {
        _userExpandedNarrowRail = _isNavigationExpanded;
      }
    });
    if (_isNavigationExpanded) {
      _navExpandController.forward();
    } else {
      _navExpandController.reverse();
    }
  }

  void _closeFunctionsPanel() {
    if (_functionsPanel == DesktopFunctionsPanel.none) return;
    setState(() {
      _functionsPanel = DesktopFunctionsPanel.none;
      _functionsPanelContent = null;
    });
    try {
      context.read<RecentActivityProvider>().markAllReadLocally();
    } catch (_) {}
    _syncRefreshVisibility();
  }

  Future<void> _toggleNotificationsPanel() async {
    if (_functionsPanel == DesktopFunctionsPanel.notifications) {
      _closeFunctionsPanel();
      return;
    }

    final activityProvider = context.read<RecentActivityProvider>();
    final notificationProvider = context.read<NotificationProvider>();

    if (activityProvider.initialized) {
      await activityProvider.refresh(force: true);
    } else {
      await activityProvider.initialize(force: true);
    }

    if (!mounted) return;
    await notificationProvider.markViewed();
    if (!mounted) return;

    setState(() {
      _functionsPanel = DesktopFunctionsPanel.notifications;
      _functionsPanelContent = null;
      _canonicalPublicEntryTarget = null;
    });
    _syncRefreshVisibility();
  }

  void _openFunctionsPanel(DesktopFunctionsPanel panel, {Widget? content}) {
    if (panel == DesktopFunctionsPanel.none) {
      _closeFunctionsPanel();
      return;
    }

    final nextContent = panel == DesktopFunctionsPanel.exploreNearby
        ? (content ?? _functionsPanelContent)
        : null;
    if (_functionsPanel == panel) {
      if (panel != DesktopFunctionsPanel.exploreNearby || nextContent == null) {
        return;
      }
      final newKey = nextContent.key;
      final oldKey = _functionsPanelContent?.key;
      if (newKey != null && oldKey != null && newKey == oldKey) {
        return;
      }
    }

    setState(() {
      _functionsPanel = panel;
      _functionsPanelContent = nextContent;
      _canonicalPublicEntryTarget = null;
    });
    _syncRefreshVisibility();
  }

  void _setFunctionsPanelContent(Widget content) {
    if (_functionsPanel != DesktopFunctionsPanel.exploreNearby) return;
    if (identical(content, _functionsPanelContent)) return;
    final newKey = content.key;
    final oldKey = _functionsPanelContent?.key;
    if (newKey != null && oldKey != null && newKey == oldKey) {
      return;
    }
    setState(() {
      _functionsPanelContent = content;
    });
    _syncRefreshVisibility();
  }

  void _onNavItemSelected(
    int index,
    List<DesktopNavItem> navItems,
    bool isSignedIn,
  ) {
    if (index < 0 || index >= navItems.length) return;
    final item = navItems[index];

    if (!isSignedIn && item.route == _web3EntryRoute) {
      unawaited(_activateWeb3Capability());
      return;
    }
    if (!isSignedIn && item.requiresSignIn) {
      unawaited(_promptSignInFor(item));
      return;
    }

    if (_activeRoute != item.route || _screenStack.isNotEmpty) {
      PublicEntryNavigation.instance.recordShellRouteNavigation(
        ShellRouteNavigation.forward,
      );
    }

    final leavingExplore =
        _activeRoute == '/explore' && item.route != '/explore';
    if (leavingExplore) {
      _deactivateExploreTutorial(reason: 'desktop-shell-nav-change');
      if (_functionsPanel == DesktopFunctionsPanel.exploreNearby) {
        _closeFunctionsPanel();
      }
    }

    setState(() {
      _activeRoute = item.route;
      // Clear any pushed subscreens when navigating to a new main tab
      _screenStack.clear();
      _canonicalPublicEntryTarget = null;
    });
    _syncTelemetry();
    _syncRefreshVisibility();
  }

  void _syncRefreshVisibility({bool force = false}) {
    if (!mounted) return;
    try {
      final refreshProvider = context.read<AppRefreshProvider>();
      final chatProvider = context.read<ChatProvider>();
      final notificationProvider = context.read<NotificationProvider>();
      final presenceProvider = context.read<PresenceProvider>();
      final collabProvider = context.read<CollabProvider>();

      final isCommunity =
          _activeRoute == '/community' || _activeRoute == '/messages';
      final isProfileSubscreen =
          _screenStack.isNotEmpty && _screenStack.last is ProfileScreen;
      final notificationsOpen =
          _functionsPanel == DesktopFunctionsPanel.notifications;

      final nextCommunityViewActive = isCommunity;
      final nextChatViewActive = isCommunity;
      final nextNotificationsViewActive = notificationsOpen || isCommunity;
      final nextProfileViewActive = isProfileSubscreen;

      if (!force &&
          _lastCommunityViewActive == nextCommunityViewActive &&
          _lastChatViewActive == nextChatViewActive &&
          _lastNotificationsViewActive == nextNotificationsViewActive &&
          _lastProfileViewActive == nextProfileViewActive) {
        return;
      }

      _lastCommunityViewActive = nextCommunityViewActive;
      _lastChatViewActive = nextChatViewActive;
      _lastNotificationsViewActive = nextNotificationsViewActive;
      _lastProfileViewActive = nextProfileViewActive;

      refreshProvider.setViewActive(
        AppRefreshProvider.viewCommunity,
        nextCommunityViewActive,
      );
      refreshProvider.setViewActive(
        AppRefreshProvider.viewChat,
        nextChatViewActive,
      );
      refreshProvider.setViewActive(
        AppRefreshProvider.viewNotifications,
        nextNotificationsViewActive,
      );
      refreshProvider.setViewActive(
        AppRefreshProvider.viewProfile,
        nextProfileViewActive,
      );

      chatProvider.handleViewVisibilityChanged();
      notificationProvider.handleViewVisibilityChanged();
      presenceProvider.handleViewVisibilityChanged();
      collabProvider.handleViewVisibilityChanged();
    } catch (_) {}
  }

  void _deactivateExploreTutorial({required String reason}) {
    _tutorialOverlayController.deactivateOwner(
      'desktop-explore-map',
      reason: reason,
    );
  }

  bool _isInvitesScreenActive() {
    if (_screenStack.isEmpty) return false;
    final top = _screenStack.last;
    if (top is InvitesInboxScreen) return true;
    if (top is DesktopSubScreen && top.child is InvitesInboxScreen) {
      return true;
    }
    return false;
  }

  Widget _buildCurrentScreen(String route) {
    if (!Web3EntryGate.canOpenRoute(route)) {
      return const DesktopHomeScreen();
    }
    switch (route) {
      case '/explore':
        final camera = widget.initialMapCamera;
        return DesktopMapScreen(
          initialCenter: camera?.center,
          initialZoom: camera?.zoom,
          autoFollow: camera == null,
        );
      case '/community':
        return const DesktopCommunityScreen();
      case '/messages':
        return const DesktopCommunityScreen(initialShowMessages: true);
      case '/artist-studio':
        return const DesktopArtistStudioScreen();
      case '/institution':
        return const DesktopInstitutionHubScreen();
      case '/governance':
        return const DesktopGovernanceHubScreen();
      case '/marketplace':
        return const DesktopMarketplaceScreen();
      case _nodeRoute:
        return const KubusNodeScreen(embedded: true);
      case _walletRoute:
        return const DesktopWalletScreen();
      case '/home':
      default:
        return const DesktopHomeScreen();
    }
  }

  String _telemetryScreenNameForRoute(String route) {
    switch (route) {
      case '/home':
        return 'DesktopHome';
      case '/explore':
        return 'DesktopExplore';
      case '/community':
        return 'DesktopCommunity';
      case '/messages':
        return 'DesktopMessages';
      case '/artist-studio':
        return 'DesktopArtistStudio';
      case '/institution':
        return 'DesktopInstitutionHub';
      case '/governance':
        return 'DesktopGovernanceHub';
      case '/marketplace':
        return 'DesktopMarketplace';
      case _nodeRoute:
        return 'DesktopKubusNode';
      case _walletRoute:
        return 'DesktopWallet';
      case _web3EntryRoute:
        return 'DesktopWeb3';
      default:
        return 'DesktopShell';
    }
  }

  void _syncTelemetry() {
    final hasStack = _screenStack.isNotEmpty;
    final screenRoute = hasStack ? '$_activeRoute#sub' : _activeRoute;
    final screenName = hasStack
        ? _screenStack.last.runtimeType.toString()
        : _telemetryScreenNameForRoute(_activeRoute);
    TelemetryService().setActiveScreen(
      screenName: screenName,
      screenRoute: screenRoute,
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    final navState = context.select<ProfileProvider,
        ({bool isSignedIn, bool isArtist, bool isInstitution})>((p) {
      final user = p.currentUser;
      return (
        isSignedIn: p.isSignedIn,
        isArtist: user?.isArtist ?? false,
        isInstitution: user?.isInstitution ?? false,
      );
    });
    final authWallet =
        (BackendApiService().getCurrentAuthWalletAddress() ?? '').trim();
    final hasAuthSession = BackendApiService().hasAuthSession;
    if (!hasAuthSession) {
      _sessionProfileHydrationAttempted = false;
    }
    final hydration = resolveDesktopProfileHydration(
      isSignedIn: navState.isSignedIn,
      authWallet: authWallet,
      hasAuthSession: hasAuthSession,
      sessionHydrationAttempted: _sessionProfileHydrationAttempted,
    );
    final canHydrateAuthenticatedProfile =
        hydration != DesktopProfileHydration.none;

    if (canHydrateAuthenticatedProfile && !_pendingProfileHydration) {
      _pendingProfileHydration = true;
      if (hydration == DesktopProfileHydration.session) {
        _sessionProfileHydrationAttempted = true;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          if (hydration == DesktopProfileHydration.wallet) {
            await profileProvider.loadProfile(authWallet);
          } else {
            await profileProvider.loadAuthenticatedProfile();
          }
        } catch (_) {
        } finally {
          _pendingProfileHydration = false;
        }
      });
    } else if (!canHydrateAuthenticatedProfile) {
      _pendingProfileHydration = false;
    }

    final isSignedIn = navState.isSignedIn;
    final isArtist = navState.isArtist;
    final isInstitution = navState.isInstitution;
    final navItems = resolveDesktopNavItems(
      isSignedIn,
      isArtist: isArtist,
      isInstitution: isInstitution,
    );
    final isWalletRoute = _activeRoute == _walletRoute;
    final hasActiveRoute = navItems.any((item) => item.route == _activeRoute);
    final effectiveRoute =
        hasActiveRoute || isWalletRoute ? _activeRoute : navItems.first.route;
    if (!hasActiveRoute &&
        !isWalletRoute &&
        _activeRoute != navItems.first.route) {
      if (!_pendingRouteCorrection) {
        _pendingRouteCorrection = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _pendingRouteCorrection = false;
          if (!mounted) return;
          setState(() {
            _activeRoute = navItems.first.route;
          });
          _syncTelemetry();
        });
      }
    }
    // Messages has no rail entry of its own: it lives inside Community, so
    // the internal /messages route keeps Connect selected.
    final selectedRoute =
        effectiveRoute == '/messages' ? '/community' : effectiveRoute;
    final selectedIndex = navItems.indexWhere(
      (item) => item.route == selectedRoute,
    );
    // Navigation selection uses the family active role on every route; data
    // and feature colours stay inside their own screens.
    final activeAccent = KubusColorRoles.of(context).active;
    final isProfileSelected =
        _screenStack.isNotEmpty && _screenStack.last is ProfileScreen;
    final isNotificationsSelected =
        _functionsPanel == DesktopFunctionsPanel.notifications;
    final isSettingsSelected =
        _screenStack.isNotEmpty && _screenStack.last is DesktopSettingsScreen;
    final isCollabInvitesSelected = _isInvitesScreenActive();
    final isCanonicalPublicEntry = _canonicalPublicEntryTarget != null &&
        !context.read<PublicEntityTakeoverProvider>().restoreDesktopShell;

    final isCompact = DesktopBreakpoints.isCompact(context);
    final isLarge = DesktopBreakpoints.isLarge(context);
    final isExpanded = DesktopBreakpoints.isExpanded(context);
    const functionsPanelWidthLarge = 380.0;
    const functionsPanelWidthExpanded = 320.0;
    const functionsPanelWidthMedium = 300.0;

    void openCanonicalPublicEntryNavigation() {
      showKubusDialog<void>(
        context: context,
        builder: (dialogContext) {
          final roles = KubusColorRoles.of(dialogContext);
          void closeThen(VoidCallback action) {
            Navigator.of(dialogContext).pop();
            action();
          }

          return Dialog(
            backgroundColor: roles.surfaceRaised,
            child: SizedBox(
              width: DesktopNavigation.expandedWidthLarge,
              height: MediaQuery.sizeOf(dialogContext).height * 0.84,
              child: DesktopNavigation(
                items: navItems,
                activeAccent: activeAccent,
                selectedIndex: selectedIndex < 0 ? 0 : selectedIndex,
                onItemSelected: (index) {
                  Navigator.of(dialogContext).pop();
                  _onNavItemSelected(index, navItems, isSignedIn);
                },
                isExpanded: true,
                expandAnimation: const AlwaysStoppedAnimation<double>(1),
                onToggleExpand: () {},
                isProfileSelected: isProfileSelected,
                isNotificationsSelected: isNotificationsSelected,
                isSettingsSelected: isSettingsSelected,
                isCollabInvitesSelected: isCollabInvitesSelected,
                onProfileTap: () => closeThen(() => _showProfileMenu(context)),
                onSettingsTap: () =>
                    closeThen(() => _showSettingsScreen(context)),
                onNotificationsTap: () =>
                    closeThen(() => unawaited(_toggleNotificationsPanel())),
                onWalletTap: () =>
                    closeThen(() => _handleWalletTap(isSignedIn)),
                onCollabInvitesTap:
                    isSignedIn && AppConfig.isFeatureEnabled('collabInvites')
                        ? () => closeThen(_showCollabInvites)
                        : null,
              ),
            ),
          );
        },
      );
    }

    // Below the large breakpoint (900–1199 px) an expanded 180 px rail
    // squeezes both its own labels and the content column, so the rail
    // starts collapsed there unless the viewer explicitly expanded it.
    if (!isLarge && _isNavigationExpanded && !_userExpandedNarrowRail) {
      if (!_pendingNavCollapse) {
        _pendingNavCollapse = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _pendingNavCollapse = false;
          if (mounted && _isNavigationExpanded) {
            _toggleNavigation();
          }
        });
      }
    }

    return PopScope<Object?>(
      canPop: _screenStack.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _popScreenFromStack();
      },
      child: UserPersonaOnboardingGate(
        child: TutorialOverlayScope(
          controller: _tutorialOverlayController,
          child: DesktopShellScope(
            pushScreen: _pushScreenToStack,
            popScreen: _popScreenFromStack,
            navigateToRoute: _navigateToRoute,
            openNotifications: () => unawaited(_toggleNotificationsPanel()),
            openFunctionsPanel: _openFunctionsPanel,
            setFunctionsPanelContent: _setFunctionsPanelContent,
            closeFunctionsPanel: _closeFunctionsPanel,
            canPop: _screenStack.isNotEmpty,
            isCanonicalPublicEntry:
                isCanonicalPublicEntry && _screenStack.isNotEmpty,
            onOpenPublicEntryNavigation: isCanonicalPublicEntry
                ? openCanonicalPublicEntryNavigation
                : null,
            child: Builder(
              builder: (shellContext) {
                _shellScopeContext = shellContext;
                DesktopShellRegistry.instance.register(shellContext);
                final openingPublicEntry =
                    _maybeConsumePendingDeepLink(shellContext);
                final Widget mainScreen;
                if (_screenStack.isNotEmpty) {
                  mainScreen = _screenStack.last;
                } else if (openingPublicEntry) {
                  // The requested detail owns this entry. Mounting Home for
                  // the startup frame would start requests for a hidden page.
                  mainScreen = const SizedBox.expand();
                } else {
                  mainScreen = _buildCurrentScreen(effectiveRoute);
                }

                return Stack(
                  children: [
                    Positioned.fill(
                      child: ColoredBox(
                        key: const ValueKey<String>(
                          'desktop-shell-fallback-backdrop',
                        ),
                        color: isCanonicalPublicEntry
                            ? KubusColorRoles.of(context).surface
                            : KubusColorRoles.of(context).ground,
                      ),
                    ),
                    Scaffold(
                      backgroundColor: Colors.transparent,
                      body: Row(
                        children: [
                          // Primary navigation rail anchored to the LEFT edge.
                          if (!isCanonicalPublicEntry)
                            AnimatedBuilder(
                              animation: _navExpandAnimation,
                              builder: (context, child) {
                                final expandedWidth = isLarge
                                    ? DesktopNavigation.expandedWidthLarge
                                    : DesktopNavigation.expandedWidthMedium;
                                final collapsedWidth =
                                    DesktopNavigation.collapsedWidth;
                                final currentWidth = collapsedWidth +
                                    (expandedWidth - collapsedWidth) *
                                        _navExpandAnimation.value;
                                final expandedContentWidth =
                                    _isNavigationExpanded
                                        ? expandedWidth - KubusSizes.hairline
                                        : null;

                                final roles = KubusColorRoles.of(context);

                                return ClipRect(
                                  child: Container(
                                    width: currentWidth,
                                    decoration: BoxDecoration(
                                      color: roles.surface,
                                      border: Border(
                                        right: BorderSide(
                                          color: roles.rule,
                                          width: KubusSizes.hairline,
                                        ),
                                      ),
                                    ),
                                    child: OverflowBox(
                                      alignment: Alignment.centerLeft,
                                      // Reveal full-width labels inside the animated rail.
                                      minWidth: expandedContentWidth,
                                      maxWidth: expandedContentWidth,
                                      child: RepaintBoundary(
                                        child: DesktopNavigation(
                                          items: navItems,
                                          activeAccent: activeAccent,
                                          selectedIndex: selectedIndex < 0
                                              ? 0
                                              : selectedIndex,
                                          onItemSelected: (index) =>
                                              _onNavItemSelected(
                                            index,
                                            navItems,
                                            isSignedIn,
                                          ),
                                          isExpanded: _isNavigationExpanded,
                                          expandAnimation: _navExpandAnimation,
                                          onToggleExpand: () =>
                                              _toggleNavigation(
                                            userInitiated: true,
                                          ),
                                          isProfileSelected: isProfileSelected,
                                          isNotificationsSelected:
                                              isNotificationsSelected,
                                          isSettingsSelected:
                                              isSettingsSelected,
                                          isCollabInvitesSelected:
                                              isCollabInvitesSelected,
                                          onProfileTap: () =>
                                              _showProfileMenu(context),
                                          onSettingsTap: () =>
                                              _showSettingsScreen(context),
                                          onNotificationsTap: () => unawaited(
                                            _toggleNotificationsPanel(),
                                          ),
                                          onWalletTap: () =>
                                              _handleWalletTap(isSignedIn),
                                          onCollabInvitesTap: isSignedIn &&
                                                  AppConfig.isFeatureEnabled(
                                                    'collabInvites',
                                                  )
                                              ? () => _showCollabInvites()
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),

                          // Main content area (dominant workspace)
                          Expanded(
                            child: isCanonicalPublicEntry
                                ? Center(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 1216,
                                      ),
                                      child: mainScreen,
                                    ),
                                  )
                                : mainScreen,
                          ),

                          // Functions sidebar (contextual panels like Notifications)
                          // Keep available on medium widths too, otherwise notification
                          // actions can appear to do nothing on narrower desktop windows.
                          if (!isCompact && !isCanonicalPublicEntry)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              width:
                                  _functionsPanel == DesktopFunctionsPanel.none
                                      ? 0
                                      : (isLarge
                                          ? functionsPanelWidthLarge
                                          : (isExpanded
                                              ? functionsPanelWidthExpanded
                                              : functionsPanelWidthMedium)),
                              child: ClipRect(
                                child: IgnorePointer(
                                  ignoring: _functionsPanel ==
                                      DesktopFunctionsPanel.none,
                                  child: AnimatedOpacity(
                                    opacity: _functionsPanel ==
                                            DesktopFunctionsPanel.none
                                        ? 0
                                        : 1,
                                    duration: const Duration(milliseconds: 150),
                                    child: Builder(
                                      builder: (context) {
                                        final panel = AnimatedSwitcher(
                                          duration: const Duration(
                                            milliseconds: 220,
                                          ),
                                          switchInCurve: Curves.easeOutCubic,
                                          switchOutCurve: Curves.easeInCubic,
                                          child: switch (_functionsPanel) {
                                            DesktopFunctionsPanel
                                                  .notifications =>
                                              DesktopNotificationsPanel(
                                                key: const ValueKey<String>(
                                                  'functions_notifications',
                                                ),
                                                onClose: _closeFunctionsPanel,
                                                onRefresh: () => context
                                                    .read<
                                                        RecentActivityProvider>()
                                                    .refresh(force: true),
                                                onMarkAllRead: () async {
                                                  final activityProvider =
                                                      context.read<
                                                          RecentActivityProvider>();
                                                  await context
                                                      .read<
                                                          NotificationProvider>()
                                                      .markViewed(
                                                        syncServer: true,
                                                      );
                                                  activityProvider
                                                      .markAllReadLocally();
                                                },
                                                onActivitySelected:
                                                    (activity) async {
                                                  final parentContext = context;
                                                  _closeFunctionsPanel();
                                                  await ActivityNavigation.open(
                                                    parentContext,
                                                    activity,
                                                  );
                                                },
                                              ),
                                            DesktopFunctionsPanel
                                                  .exploreNearby =>
                                              _functionsPanelContent ??
                                                  const SizedBox.shrink(
                                                    key: ValueKey<String>(
                                                      'functions_explore_nearby_empty',
                                                    ),
                                                  ),
                                            DesktopFunctionsPanel.none =>
                                              const SizedBox.shrink(
                                                key: ValueKey<String>(
                                                  'functions_empty',
                                                ),
                                              ),
                                          },
                                        );

                                        if (!kIsWeb ||
                                            _functionsPanel ==
                                                DesktopFunctionsPanel.none) {
                                          return RepaintBoundary(child: panel);
                                        }
                                        return RepaintBoundary(
                                          child: PointerInterceptor(
                                            child: panel,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Positioned.fill(
                      child: TutorialOverlayPresenter(
                        controller: _tutorialOverlayController,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  bool _maybeConsumePendingDeepLink(BuildContext shellContext) {
    final pending = shellContext.read<DeepLinkProvider?>()?.pending;
    if (pending == null) return _openingPublicEntrySignature != null;

    final signature = const ShareDeepLinkCodec().canonicalPathForTarget(
      pending,
      includeProofTokens: false,
    );
    final now = DateTime.now();
    final lastAt = _lastDeepLinkHandledAt;
    if (_lastDeepLinkSignature == signature &&
        lastAt != null &&
        now.difference(lastAt) < const Duration(seconds: 2)) {
      return _openingPublicEntrySignature == signature;
    }
    _lastDeepLinkSignature = signature;
    _lastDeepLinkHandledAt = now;

    final takeover = shellContext.read<PublicEntityTakeoverProvider?>();
    final openingPublicEntry = kIsWeb &&
        takeover != null &&
        !takeover.restoreDesktopShell &&
        matchesCanonicalPublicEntry(
          seededTarget: takeover.target,
          requestedTarget: pending,
        );
    if (openingPublicEntry) _openingPublicEntrySignature = signature;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      var dispatchedCanonical = false;
      try {
        if (!shellContext.mounted) return;
        final target = shellContext.read<DeepLinkProvider?>()?.consumePending();
        if (target == null) return;

        final seededTarget =
            shellContext.read<PublicEntityTakeoverProvider?>()?.target;
        dispatchedCanonical = matchesCanonicalPublicEntry(
          seededTarget: seededTarget,
          requestedTarget: target,
        );
        if (dispatchedCanonical && seededTarget != null) {
          setState(() {
            _canonicalPublicEntryTarget = seededTarget;
          });
          _dispatchingInitialCanonicalEntry = true;
        }

        await ShareDeepLinkNavigation.open(shellContext, target);
      } finally {
        if (dispatchedCanonical) _dispatchingInitialCanonicalEntry = false;
        if (_openingPublicEntrySignature == signature) {
          _openingPublicEntrySignature = null;
          if (mounted && _screenStack.isEmpty) {
            setState(() {
              if (dispatchedCanonical) _canonicalPublicEntryTarget = null;
            });
          }
        }
      }
    });
    return openingPublicEntry;
  }

  void _showProfileMenu(BuildContext context) {
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    final shellScope = DesktopShellScope.of(context);

    if (!profileProvider.isSignedIn) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (context) => const SignInScreen()));
      return;
    }

    // The profile owns its single header row (Back, title and utilities),
    // so the shell pushes it bare rather than inside a titled sub-screen.
    if (shellScope != null) {
      shellScope.pushScreen(const ProfileScreen());
      return;
    }

    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (context) => const ProfileScreen()));
  }

  void _showSettingsScreen(BuildContext context) {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(const DesktopSettingsScreen(embeddedInShell: true));
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const DesktopSettingsScreen()),
    );
  }

  // Notifications are handled in the functions sidebar via [_toggleNotificationsPanel].

  void _showCollabInvites() {
    final l10n = AppLocalizations.of(context)!;
    _pushScreenToStack(
      DesktopSubScreen(
        title: l10n.profileInvitesTooltip,
        child: const InvitesInboxScreen(embedded: true),
      ),
    );
  }

  void _handleWalletTap(bool isSignedIn) {
    if (!Web3EntryGate.canOpenRoute(_walletRoute)) return;
    if (!isSignedIn) {
      unawaited(_activateWeb3Capability());
      return;
    }

    if (_activeRoute == '/explore') {
      _deactivateExploreTutorial(reason: 'desktop-shell-wallet-route');
    }
    PublicEntryNavigation.instance.recordShellRouteNavigation(
      ShellRouteNavigation.forward,
    );
    setState(() {
      _activeRoute = _walletRoute;
      _screenStack.clear();
    });
    _syncTelemetry();
  }

  /// Canonical guest entry into Web3/Infrastructure/wallet capability.
  ///
  /// This used to push an informational `Web3OnboardingScreen` straight into
  /// `SignInScreen(openWalletFlowOnStart: true)` — a parallel acquisition
  /// path that bypassed the contextual account/role/profile/wallet gate the
  /// rest of the app uses. The gate now owns capability acquisition; it opens
  /// Google/email/wallet/existing-account choice, then routes into structured
  /// onboarding with wallet capability requested, landing back on `/web3`
  /// once the visitor is signer-capable. The educational Web3 tutorial screen
  /// is intentionally no longer part of this path — it never owned auth or
  /// wallet acquisition and dropping it here removes the double-flow, not an
  /// unrelated feature.
  /// Opens the account gate for a locked destination and returns to it after
  /// sign-in. Account only: a wallet is never required just to enter.
  Future<void> _promptSignInFor(DesktopNavItem item) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonSignIn,
      returnRoute: item.route,
      sourceScreen: 'desktop_shell_guest_rail',
    );
    if (!mounted) return;
    // A resumed deferred onboarding journey is pushed without blocking the
    // gate, which then returns before the visitor has signed in. Wait for that
    // journey to close before deciding.
    final resumedJourney = _resumedOnboardingJourney();
    if (resumedJourney != null) {
      await resumedJourney;
      if (!mounted) return;
    }
    // The account journey has closed, and onboarding returns to the tab the
    // visitor left. Land on the destination they asked for, but only if the
    // journey actually produced a session: dismissing it must leave them where
    // they were.
    if (context.read<ProfileProvider>().isSignedIn) {
      _navigateToRoute(item.route);
    }
  }

  Future<void>? _resumedOnboardingJourney() {
    try {
      return context.read<DeferredOnboardingProvider>().resumedJourney;
    } catch (_) {
      // The provider is optional outside the application tree.
      return null;
    }
  }

  Future<void> _activateWeb3Capability() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.authConnectWalletButton,
      returnRoute: _web3EntryRoute,
      sourceScreen: 'desktop_shell',
      requirements: ProtectedActionRequirements.wallet,
    );
  }
}
