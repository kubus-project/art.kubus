import 'dart:async';

import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/features/map/shared/map_entry_camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'providers/profile_provider.dart';
import 'providers/deep_link_provider.dart';
import 'providers/public_entity_takeover_provider.dart';
import 'providers/main_tab_provider.dart';
import 'providers/app_refresh_provider.dart';
import 'providers/chat_provider.dart';
import 'providers/collab_provider.dart';
import 'providers/notification_provider.dart';
import 'providers/presence_provider.dart';
import 'core/mobile_shell_registry.dart';
import 'core/public_entry_navigation.dart';
import 'core/shell_routes.dart';
import 'services/telemetry/telemetry_service.dart';
import 'utils/share_deep_link_navigation.dart';
import 'screens/home_screen.dart';
import 'screens/map_screen.dart';
import 'screens/art/ar_screen.dart';
import 'screens/community/community_screen.dart';
import 'screens/community/profile_screen.dart';
import 'screens/auth/sign_in_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/desktop/desktop_shell.dart';
import 'utils/design_tokens.dart';
import 'utils/keyboard_inset_resolver.dart';
import 'widgets/creator/flat/unsaved_guard.dart';
import 'widgets/common/kubus_family_brand.dart';
import 'utils/kubus_color_roles.dart';
import 'widgets/navigation/kubus_family_header.dart';
import 'widgets/navigation/kubus_island_mount.dart';
import 'widgets/navigation/kubus_place.dart';
import 'widgets/mobile_shell_exit_scope.dart';
import 'widgets/user_persona_onboarding_gate.dart';
import 'widgets/tutorial/tutorial_overlay_controller.dart';
import 'widgets/tutorial/tutorial_overlay_presenter.dart';
import 'widgets/tutorial/tutorial_overlay_scope.dart';
import 'utils/kubus_family_tokens.dart';
import 'widgets/common/kubus_square_button.dart';
import 'widgets/navigation/kubus_page.dart';
import 'widgets/profile/family_page_measure.dart';

class MainApp extends StatefulWidget {
  const MainApp({super.key, this.initialMapCamera});

  final MapEntryCamera? initialMapCamera;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  MainTabProvider? _tabProvider;
  int _lastTelemetryIndex = -1;
  bool _didConsumeInitialDeepLink = false;
  bool _deferInitialMapForEntityEntry = false;
  bool? _previousDesktopLayout;
  bool? _lastObservedDesktopLayout;
  ShareDeepLinkTarget? _phoneEntryDesktopHandoff;
  bool _phoneEntryHandoffWaitingForTop = false;
  bool _phoneEntryHandoffCheckScheduled = false;

  late final TutorialOverlayController _tutorialOverlayController;

  // Lazy-mount tabs to avoid initializing heavy surfaces (MapLibre, marker
  // polling, etc.) before the user actually visits them.
  //
  // NOTE: AR is handled separately and is intentionally NOT kept alive when
  // inactive so camera resources are released.
  final Set<int> _mountedTabs = <int>{};

  @override
  void initState() {
    super.initState();
    _tutorialOverlayController = TutorialOverlayController();
    PublicEntryNavigation.instance
      ..addListener(_handlePublicEntryNavigationChanged)
      ..routeStack.addListener(_handlePublicEntryNavigationChanged);
    CreatorUnsavedGuard.holding.addListener(_handleCreatorHold);
    final pendingTarget = Provider.of<DeepLinkProvider?>(
      context,
      listen: false,
    )?.pending;
    final initialTarget =
        pendingTarget ?? (kIsWeb ? _currentPublicEntityTarget() : null);
    _deferInitialMapForEntityEntry = kIsWeb &&
        ShellRoutes.shouldDeferInitialMapForEntityEntry(initialTarget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // A reload opens the place that was open, whatever the address names.
      // The desktop shell takes it itself.
      final reloaded = DesktopBreakpoints.isDesktop(context)
          ? null
          : PublicEntryNavigation.instance.takeReloadedPlace();
      if (reloaded != null) {
        final tab = _tabNamed(reloaded.name);
        if (tab != null) {
          _firstTab = _tabNamed(reloaded.first);
          context.read<MainTabProvider>().setIndex(tab);
        }
      }
      final index = context.read<MainTabProvider>().currentIndex;
      _syncRefreshVisibility(index);
      _syncTelemetryForIndex(index);
      _lastTelemetryIndex = index;
    });

    // If we arrived via a cold-start deep link, AppInitializer leaves the
    // target pending so the shell can open it using an in-shell context.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Desktop is handled inside DesktopShell (it needs DesktopShellScope).
      if (DesktopBreakpoints.isDesktop(context)) return;
      if (_didConsumeInitialDeepLink) return;
      _didConsumeInitialDeepLink = true;

      ShareDeepLinkTarget? target;
      try {
        target = Provider.of<DeepLinkProvider?>(
          context,
          listen: false,
        )?.consumePending();
      } catch (_) {
        target = null;
      }
      if (target == null && kIsWeb && _deferInitialMapForEntityEntry) {
        target = _currentPublicEntityTarget();
      }
      if (target == null) {
        _resumeMapAfterEntityEntry();
        return;
      }
      if (_deferInitialMapForEntityEntry &&
          !ShellRoutes.shouldDeferInitialMapForEntityEntry(target)) {
        _resumeMapAfterEntityEntry();
      }

      unawaited(_openInitialDeepLink(target));
    });
  }

  /// A saved or left creator no longer holds the layout: lay out again.
  void _handleCreatorHold() {
    if (mounted && !CreatorUnsavedGuard.holding.value) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = Provider.of<MainTabProvider>(context);
    if (_tabProvider != provider) {
      _tabProvider?.removeListener(_handleTabProviderChanged);
      _tabProvider = provider;
      _tabProvider?.addListener(_handleTabProviderChanged);
    }

    final isHolding = CreatorUnsavedGuard.isHolding;
    final isDesktopLayout = isHolding && _previousDesktopLayout != null
        ? _previousDesktopLayout!
        : DesktopBreakpoints.isDesktop(context);
    final wasDesktopLayout = _lastObservedDesktopLayout;
    _lastObservedDesktopLayout = isDesktopLayout;
    if (!kIsWeb || wasDesktopLayout == null) {
      return;
    }
    if (wasDesktopLayout) {
      if (!isDesktopLayout && _phoneEntryDesktopHandoff != null) {
        final pendingHandoff = _phoneEntryDesktopHandoff!;
        final deepLinks = Provider.of<DeepLinkProvider?>(
          context,
          listen: false,
        );
        final entry = Provider.of<PublicEntityTakeoverProvider?>(
          context,
          listen: false,
        )?.target;
        final pendingTarget = deepLinks?.pending;
        final browserUri = PublicEntryNavigation.instance.browserUri;
        if (deepLinks != null &&
            pendingTarget != null &&
            entry != null &&
            matchesLocalizedCanonicalPublicEntryAddress(
              seededTarget: entry,
              requestedTarget: pendingTarget,
              browserUri: browserUri,
            ) &&
            matchesLocalizedCanonicalPublicEntryAddress(
              seededTarget: entry,
              requestedTarget: pendingHandoff,
              browserUri: browserUri,
            )) {
          deepLinks.setPending(null);
        }
        _phoneEntryDesktopHandoff = null;
      }
      if (!isDesktopLayout) {
        _phoneEntryHandoffWaitingForTop = false;
      }
      return;
    }

    if (!isDesktopLayout) {
      _phoneEntryHandoffWaitingForTop = false;
      return;
    }

    final entry = Provider.of<PublicEntityTakeoverProvider?>(
      context,
      listen: false,
    )?.target;
    final browserUri = PublicEntryNavigation.instance.browserUri;
    final target = const ShareDeepLinkParser().parse(browserUri);
    final navigation = PublicEntryNavigation.instance;
    final addressStillNamesEntry = target != null &&
        matchesLocalizedCanonicalPublicEntryAddress(
          seededTarget: entry,
          requestedTarget: target,
          browserUri: browserUri,
        );
    if (!navigation.entryRouteIsActive) {
      _phoneEntryHandoffWaitingForTop = false;
      _phoneEntryDesktopHandoff = null;
      return;
    }
    if (!navigation.entryRouteIsTop) {
      _phoneEntryHandoffWaitingForTop = true;
      _phoneEntryDesktopHandoff = null;
      return;
    }
    if (!addressStillNamesEntry) {
      _phoneEntryHandoffWaitingForTop = false;
      _phoneEntryDesktopHandoff = null;
      return;
    }

    final shouldHandoff = ShellRoutes.shouldHandoffPhonePublicEntryToDesktop(
      isWeb: kIsWeb,
      wasDesktopLayout: wasDesktopLayout,
      isDesktopLayout: isDesktopLayout,
      entryPath: browserUri.path,
      browserPath: browserUri.path,
      entryRouteIsTop: navigation.entryRouteIsTop,
    );
    if (!shouldHandoff || entry == null) {
      _phoneEntryDesktopHandoff = null;
      return;
    }

    _phoneEntryHandoffWaitingForTop = false;
    _phoneEntryDesktopHandoff = _stagePhoneEntryDesktopHandoff(
      entry,
      target,
      browserUri,
    );
  }

  ShareDeepLinkTarget? _stagePhoneEntryDesktopHandoff(
    PublicEntityTakeoverTarget entry,
    ShareDeepLinkTarget target,
    Uri browserUri,
  ) {
    final deepLinks = Provider.of<DeepLinkProvider?>(context, listen: false);
    final pending = deepLinks?.pending;
    if (deepLinks == null ||
        (pending != null &&
            !matchesLocalizedCanonicalPublicEntryAddress(
              seededTarget: entry,
              requestedTarget: pending,
              browserUri: browserUri,
            ))) {
      return null;
    }
    deepLinks.setPending(target);
    return deepLinks.pending;
  }

  void _handlePublicEntryNavigationChanged() {
    if (!mounted ||
        !_phoneEntryHandoffWaitingForTop ||
        _phoneEntryHandoffCheckScheduled) {
      return;
    }
    _phoneEntryHandoffCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _phoneEntryHandoffCheckScheduled = false;
      if (!mounted || !_phoneEntryHandoffWaitingForTop) {
        return;
      }

      final isHolding = CreatorUnsavedGuard.isHolding;
      final isDesktopLayout = isHolding && _previousDesktopLayout != null
          ? _previousDesktopLayout!
          : DesktopBreakpoints.isDesktop(context);
      final browserUri = PublicEntryNavigation.instance.browserUri;
      final entry = Provider.of<PublicEntityTakeoverProvider?>(
        context,
        listen: false,
      )?.target;
      final target = const ShareDeepLinkParser().parse(browserUri);
      final addressStillNamesEntry = target != null &&
          matchesLocalizedCanonicalPublicEntryAddress(
            seededTarget: entry,
            requestedTarget: target,
            browserUri: browserUri,
          );
      final navigation = PublicEntryNavigation.instance;
      if (!isDesktopLayout || !navigation.entryRouteIsActive) {
        _phoneEntryHandoffWaitingForTop = false;
        return;
      }
      if (!navigation.entryRouteIsTop || !addressStillNamesEntry) {
        return;
      }
      if (!navigation.shouldResumeDesktopHandoff(
        waitingForTop: _phoneEntryHandoffWaitingForTop,
        isDesktopLayout: isDesktopLayout,
        addressStillNamesEntry: addressStillNamesEntry,
      )) {
        return;
      }

      _phoneEntryHandoffWaitingForTop = false;
      if (entry == null) {
        return;
      }
      final handoff = _stagePhoneEntryDesktopHandoff(entry, target, browserUri);
      if (handoff == null) {
        return;
      }
      setState(() => _phoneEntryDesktopHandoff = handoff);
    });
  }

  void _handleTabProviderChanged() {
    if (!mounted) return;
    final index = _tabProvider?.currentIndex ?? 0;
    if (_lastTelemetryIndex == 0 && index != 0) {
      _tutorialOverlayController.deactivateOwner(
        'mobile-map',
        reason: 'mobile-shell-tab-change',
      );
    }
    if (index == _lastTelemetryIndex) return;
    _lastTelemetryIndex = index;

    // Track that this tab has been visited so the widget can be mounted.
    if (!_deferInitialMapForEntityEntry || index != 0) {
      _mountedTabs.add(index);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncRefreshVisibility(index);
      _syncTelemetryForIndex(index);
    });
  }

  @override
  void dispose() {
    MobileShellRegistry.instance.unregister(context);
    PublicEntryNavigation.instance
      ..removeListener(_handlePublicEntryNavigationChanged)
      ..routeStack.removeListener(_handlePublicEntryNavigationChanged);
    CreatorUnsavedGuard.holding.removeListener(_handleCreatorHold);
    PublicEntryNavigation.instance
      ..releaseBackStep(_tabStep)
      ..releaseShellPlace(_openPlaceNamed);
    _tabProvider?.removeListener(_handleTabProviderChanged);
    _tabProvider = null;
    _tutorialOverlayController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Use screen-based breakpoints (not platform) so large tablets get desktop
    // UI and mobile browsers on web stay on the phone layout.
    final isHolding = CreatorUnsavedGuard.isHolding;
    final useDesktopLayout = isHolding && _previousDesktopLayout != null
        ? _previousDesktopLayout!
        : DesktopBreakpoints.isDesktop(context);
    final leftDesktopLayout =
        _previousDesktopLayout == true && !useDesktopLayout;
    _previousDesktopLayout = useDesktopLayout;
    if (kIsWeb && leftDesktopLayout) {
      // Desktop details live inside DesktopShell. Removing that shell on a
      // breakpoint change must not leave its canonical URL showing the map.
      // Replay only the exact public entry still owning the browser pathname.
      final entry = Provider.of<PublicEntityTakeoverProvider?>(
        context,
        listen: false,
      )?.target;
      final browserUri = PublicEntryNavigation.instance.browserUri;
      final target = const ShareDeepLinkParser().parse(browserUri);
      if (entry != null &&
          target != null &&
          matchesLocalizedCanonicalPublicEntryAddress(
            seededTarget: entry,
            requestedTarget: target,
            browserUri: browserUri,
          )) {
        if (!PublicEntryNavigation.instance.entryRouteIsActive) {
          _deferInitialMapForEntityEntry =
              kIsWeb && ShellRoutes.shouldDeferInitialMapForEntityEntry(target);
          PublicEntryNavigation.instance.holdEntry();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (DesktopBreakpoints.isDesktop(context)) {
              PublicEntryNavigation.instance.letEntryGo();
              _resumeMapAfterEntityEntry();
              return;
            }
            unawaited(_openInitialDeepLink(target, ensureShell: false));
          });
        }
      } else {
        _deferInitialMapForEntityEntry = false;
      }
    }

    if (useDesktopLayout) {
      MobileShellRegistry.instance.unregister(context);
      final handoffTarget = _phoneEntryDesktopHandoff;
      return DesktopShell(
        onPublicEntryResizeHandoffReady: handoffTarget == null
            ? null
            : () => _removePhoneEntryRouteForDesktopHandoff(handoffTarget),
      );
    }

    MobileShellRegistry.instance.register(context);

    final currentIndex = context.watch<MainTabProvider>().currentIndex;
    _noteTab(currentIndex);
    final keyboardVisible = KeyboardInsetResolver.isKeyboardVisible(context);

    // Ensure the currently visible tab is mounted.
    if (!_deferInitialMapForEntityEntry || currentIndex != 0) {
      _mountedTabs.add(currentIndex);
    }

    final mapNeedsPlatformViewBackgroundPassthrough =
        kIsWeb && currentIndex == 0;

    final scaffold = Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      resizeToAvoidBottomInset: true,
      body: IndexedStack(
        index: currentIndex,
        // Keep heavy AR resources out of the tree unless the AR tab is active.
        children: _buildScreens(currentIndex),
      ),
      bottomNavigationBar: keyboardVisible || currentIndex == 1
          ? null
          : KubusPhoneIsland(
              current: KubusPlace.main[currentIndex],
              onMainPlace: (place) =>
                  _handleNavTap(KubusPlace.main.indexOf(place)),
            ),
    );

    // Keep the IndexedStack at the same depth across tabs. Inserting a
    // background wrapper only on Home disposed the whole stack, including
    // MapLibre. Only the paint changes for the web platform view.
    final shell = UserPersonaOnboardingGate(
      child: MobileShellExitScope(
        onBack: _firstTab == null || currentIndex == _firstTab
            ? null
            : () => _handleNavTap(_firstTab!),
        child: KubusFamilyPull(
          map: currentIndex == 0,
          child: ColoredBox(
            color: mapNeedsPlatformViewBackgroundPassthrough
                ? Colors.transparent
                : KubusColorRoles.of(context).ground,
            child: scaffold,
          ),
        ),
      ),
    );

    return TutorialOverlayScope(
      controller: _tutorialOverlayController,
      child: Stack(
        children: [
          Listener(
            onPointerDown: (_) => _firstTab ??= _notedTab,
            child: shell,
          ),
          Positioned.fill(
            child: TutorialOverlayPresenter(
              controller: _tutorialOverlayController,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildScreens(int currentIndex) {
    final camera = widget.initialMapCamera;
    final screens = <Widget>[
      MapScreen(
        initialCenter: camera?.center,
        initialZoom: camera?.zoom,
        autoFollow: camera == null,
      ),
      ARScreen(),
      CommunityScreen(),
      HomeScreen(),
      ProfileScreenWrapper(),
    ];

    return List<Widget>.generate(screens.length, (tabIndex) {
      // Only build AR when selected so the camera is released when not in use.
      if (tabIndex == 1 && currentIndex != 1) {
        return const SizedBox.shrink(key: ValueKey('ar-placeholder'));
      }

      // For all other tabs: mount lazily to avoid expensive init work at app
      // startup.
      if (!_mountedTabs.contains(tabIndex)) {
        return SizedBox.shrink(
          key: ValueKey<String>('tab-$tabIndex-placeholder'),
        );
      }

      // IndexedStack keeps inactive tabs alive but does NOT mute their
      // tickers: every ambient animation (gradient backgrounds, pulses)
      // on a hidden tab kept running at frame rate, burning CPU/battery
      // with zero visible output. TickerMode silences them while hidden;
      // state is preserved and animations resume when the tab is shown.
      return TickerMode(
        enabled: tabIndex == currentIndex,
        child: screens[tabIndex],
      );
    });
  }

  Future<void> _openInitialDeepLink(
    ShareDeepLinkTarget target, {
    bool ensureShell = true,
  }) async {
    try {
      await ShareDeepLinkNavigation.open(
        context,
        target,
        ensureShell: ensureShell,
        // The address the app was started with, never a press inside it.
        fromOutside: true,
      );
    } finally {
      _resumeMapAfterEntityEntry();
    }
  }

  ShareDeepLinkTarget? _currentPublicEntityTarget() {
    try {
      final entry = Provider.of<PublicEntityTakeoverProvider?>(
        context,
        listen: false,
      )?.target;
      final browserUri = PublicEntryNavigation.instance.browserUri;
      final target = const ShareDeepLinkParser().parse(browserUri);
      if (entry == null ||
          target == null ||
          !matchesLocalizedCanonicalPublicEntryAddress(
            seededTarget: entry,
            requestedTarget: target,
            browserUri: browserUri,
          )) {
        return null;
      }
      return target;
    } catch (_) {
      return null;
    }
  }

  bool _removePhoneEntryRouteForDesktopHandoff(
    ShareDeepLinkTarget expectedTarget,
  ) {
    // One widening, one handoff. A shell that keeps an older callback must not
    // touch the link that a browser Back has just seeded for the next shell.
    if (!mounted || !identical(_phoneEntryDesktopHandoff, expectedTarget)) {
      return false;
    }
    setState(() => _phoneEntryDesktopHandoff = null);
    if (!DesktopBreakpoints.isDesktop(context)) {
      return false;
    }
    final entry = Provider.of<PublicEntityTakeoverProvider?>(
      context,
      listen: false,
    )?.target;
    final browserUri = PublicEntryNavigation.instance.browserUri;
    if (entry == null ||
        !matchesLocalizedCanonicalPublicEntryAddress(
          seededTarget: entry,
          requestedTarget: expectedTarget,
          browserUri: browserUri,
        )) {
      return false;
    }
    final deepLinks = Provider.of<DeepLinkProvider?>(context, listen: false);
    final pendingTarget = deepLinks?.pending;
    if (deepLinks == null ||
        pendingTarget == null ||
        !matchesLocalizedCanonicalPublicEntryAddress(
          seededTarget: entry,
          requestedTarget: pendingTarget,
          browserUri: browserUri,
        )) {
      return false;
    }
    final navigation = PublicEntryNavigation.instance;
    if (navigation.entryRouteIsActive && !navigation.entryRouteIsTop) {
      _phoneEntryHandoffWaitingForTop = true;
      return false;
    }
    final removed = PublicEntryNavigation.instance.removeTopEntryRoute(
      type: expectedTarget.type,
      entityId: expectedTarget.id,
      entryPath: entry.path,
      addressStillNamesEntry: true,
    );
    return removed;
  }

  void _resumeMapAfterEntityEntry() {
    if (!mounted || !_deferInitialMapForEntityEntry) return;
    final wasDeferred = _deferInitialMapForEntityEntry;
    setState(() {
      _deferInitialMapForEntityEntry = false;
      if (ShellRoutes.shouldMountMapAfterEntityEntryReturn(
        wasDeferred: wasDeferred,
        currentTab: _tabProvider?.currentIndex ?? 0,
      )) {
        _mountedTabs.add(0);
      }
    });
  }

  /// The place that stood open at the visitor's first touch; before it, links
  /// and the address still choose. Another place is one step for Back.
  int? _firstTab;
  int? _notedTab;
  Object? _tabStep;

  static int? _tabNamed(String? name) {
    final tab = KubusPlace.main.indexWhere((place) => place.name == name);
    return tab < 0 ? null : tab;
  }

  void _openPlaceNamed(String name) {
    final tab = mounted ? _tabNamed(name) : null;
    if (tab != null) _handleNavTap(tab);
  }

  void _noteTab(int index) {
    _tabStep ??= PublicEntryNavigation.instance.claimBackStep(
      ModalRoute.of(context),
      () =>
          mounted &&
          _firstTab != null &&
          !DesktopBreakpoints.isDesktop(context) &&
          _notedTab != _firstTab,
    );
    final first = _firstTab;
    PublicEntryNavigation.instance.openShellPlace = _openPlaceNamed;
    PublicEntryNavigation.instance.shellPlace = (
      name: KubusPlace.main[index].name,
      first: first == null ? null : KubusPlace.main[first].name,
      below: null,
    );
    if (_notedTab == index) return;
    _notedTab = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) PublicEntryNavigation.instance.visibilityChanged();
    });
  }

  void _handleNavTap(int index) {
    final tabs = context.read<MainTabProvider>();
    if (tabs.currentIndex == index) return;
    _firstTab ??= tabs.currentIndex;

    if (tabs.currentIndex == 0 && index != 0) {
      _tutorialOverlayController.deactivateOwner(
        'mobile-map',
        reason: 'mobile-shell-nav-tap',
      );
    }
    tabs.setIndex(index);
  }

  void _syncTelemetryForIndex(int index) {
    if (DesktopBreakpoints.isDesktop(context)) return;
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );

    String name;
    String route;

    switch (index) {
      case 0:
        name = 'MainTabMap';
        route = '/main/tab/map';
        break;
      case 1:
        name = 'MainTabAR';
        route = '/main/tab/ar';
        break;
      case 2:
        name = 'MainTabCommunity';
        route = '/main/tab/community';
        break;
      case 3:
        name = 'MainTabHome';
        route = '/main/tab/home';
        break;
      case 4:
        if (!profileProvider.isSignedIn) {
          name = 'GuestAccount';
          route = '/main/tab/account';
        } else {
          name = 'MainTabProfile';
          route = '/main/tab/profile';
        }
        break;
      default:
        name = 'MainTabUnknown';
        route = '/main/tab/unknown';
    }

    TelemetryService().setActiveScreen(screenName: name, screenRoute: route);
  }

  void _syncRefreshVisibility(int index) {
    if (DesktopBreakpoints.isDesktop(context)) return;
    try {
      final refreshProvider = Provider.of<AppRefreshProvider>(
        context,
        listen: false,
      );
      final chatProvider = Provider.of<ChatProvider>(context, listen: false);
      final notificationProvider = Provider.of<NotificationProvider>(
        context,
        listen: false,
      );
      final presenceProvider = Provider.of<PresenceProvider>(
        context,
        listen: false,
      );
      final collabProvider = Provider.of<CollabProvider>(
        context,
        listen: false,
      );
      final isCommunity = index == 2;
      final isProfile = index == 4;

      refreshProvider.setViewActive(
        AppRefreshProvider.viewCommunity,
        isCommunity,
      );
      refreshProvider.setViewActive(AppRefreshProvider.viewChat, isCommunity);
      refreshProvider.setViewActive(
        AppRefreshProvider.viewNotifications,
        isCommunity,
      );
      refreshProvider.setViewActive(AppRefreshProvider.viewProfile, isProfile);
      chatProvider.handleViewVisibilityChanged();
      notificationProvider.handleViewVisibilityChanged();
      presenceProvider.handleViewVisibilityChanged();
      collabProvider.handleViewVisibilityChanged();
    } catch (_) {}
  }
}

/// Wrapper widget that checks authentication before showing profile screen
class ProfileScreenWrapper extends StatelessWidget {
  const ProfileScreenWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    final profileProvider = Provider.of<ProfileProvider>(context);

    if (!profileProvider.isSignedIn) {
      return const GuestAccountScreen();
    }

    return const ProfileScreen();
  }
}

/// Wrapper widget for sign-in screen with proper theming
class SignInScreenWrapper extends StatelessWidget {
  const SignInScreenWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return const SignInScreen();
  }
}

/// A real account destination for guests. It deliberately retains the fifth
/// tab so primary navigation indexes and deep-link contracts stay stable.
class GuestAccountScreen extends StatelessWidget {
  const GuestAccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations)!;
    return FamilyPageMeasure(
      child: KubusPage(
        title: l10n.mobileNavAccount,
        place: KubusPlace.profile,
        isTab: true,
        slivers: [
          SliverToBoxAdapter(
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 554),
                child: const ContentRise(child: _GuestAccountBody()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GuestAccountBody extends StatelessWidget {
  const _GuestAccountBody();

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final signIn = KubusSquareButton(
      key: const Key('guest_account_sign_in'),
      label: l10n.commonSignIn,
      minHeight: 55,
      onPressed: () => Navigator.of(
        context,
      ).push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/sign-in'),
          builder: (_) => const SignInScreen(),
        ),
      ),
    );
    final create = KubusSquareButton(
      key: const Key('guest_account_create_account'),
      label: l10n.commonCreateAccount,
      minHeight: 55,
      outlined: true,
      onPressed: () => Navigator.of(context).pushNamed('/register'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          headingLevel: 2,
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Where large text leaves too little room for the brand's name,
              // the heading steps down instead of breaking the word.
              final room = constraints.maxWidth /
                  (MediaQuery.textScalerOf(context).scale(34) / 34);
              final size = room < 200 ? 24.0 : 34.0;
              return KubusFamilyBrandText(
                l10n.authSignInTitle,
                style: KubusTypography.content(
                  fontSize: size,
                  height: (size + 4) / size,
                  fontWeight: FontWeight.w800,
                  color: colors.ink,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: KubusSpace.s13),
        Text(l10n.activationGateBody, style: type.body),
        const SizedBox(height: KubusSpace.s21),
        LayoutBuilder(builder: (context, constraints) {
          final buttonWidth = ((constraints.maxWidth - KubusSpace.s13) / 2)
              .clamp(1.0, double.infinity)
              .toDouble();
          final textStyle = KubusTypography.content(
            fontSize: 17,
            height: 21 / 17,
            fontWeight: FontWeight.w800,
          );
          bool wraps(String label) {
            final painter = TextPainter(
              text: TextSpan(text: label, style: textStyle),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: 1,
            )..layout(
                maxWidth:
                    (buttonWidth - 26).clamp(1.0, double.infinity).toDouble(),
              );
            return painter.didExceedMaxLines;
          }

          final stacked =
              wraps(l10n.commonSignIn) || wraps(l10n.commonCreateAccount);
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                signIn,
                const SizedBox(height: KubusSpace.s13),
                create,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: signIn),
              const SizedBox(width: KubusSpace.s13),
              Expanded(child: create),
            ],
          );
        }),
        const SizedBox(height: KubusSpace.s13),
        Text(l10n.activationGateKeepBrowsingHint, style: type.small),
        const SizedBox(height: KubusSpace.s8),
        // Language, appearance, accessibility and analytics consent apply
        // without an account, so settings stay reachable.
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: const Key('guest_account_settings'),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 44),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: const RoundedRectangleBorder(),
              alignment: Alignment.centerLeft,
            ),
            child: Text(l10n.settingsTitle, style: type.link),
          ),
        ),
      ],
    );
  }
}
