import 'dart:async';

import 'package:art_kubus/features/map/shared/map_entry_camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../community/messages_screen.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../widgets/creator/flat/unsaved_guard.dart';
import '../../core/place_navigation.dart';
import '../../config/config.dart';
import '../../core/public_entry_navigation.dart';
import '../../providers/app_refresh_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/collab_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/presence_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/deep_link_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/telemetry/telemetry_service.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/restoring_scroll_controller.dart';
import '../../widgets/common/kubus_margin_scroll.dart';
import '../../features/web3/web3_entry_gate.dart';
import 'desktop_home_screen.dart';
import 'desktop_map_screen.dart';
import 'community/desktop_community_screen.dart';
import 'community/desktop_user_profile_screen.dart' as desktop_profile;
import '../community/group_feed_screen.dart';
import '../community/post_detail_screen.dart';
import '../community/profile_posts_screen.dart';
import 'web3/desktop_marketplace_screen.dart';
import '../node/kubus_node_screen.dart';
import 'web3/desktop_wallet_screen.dart';
import 'web3/desktop_artist_studio_screen.dart';
import 'web3/desktop_institution_hub_screen.dart';
import 'web3/desktop_governance_hub_screen.dart';
import 'desktop_settings_screen.dart';
import 'desktop_shell_registry.dart';
import 'desktop_shell_scope.dart';
import 'community/desktop_profile_screen.dart';
import '../auth/sign_in_screen.dart';
import '../activity/saved_items_screen.dart';
import '../art/ar_screen.dart';
import '../collab/invites_inbox_screen.dart';
import '../activity/advanced_analytics_screen.dart';
import '../activity/advanced_stats_screen.dart';
import '../support_center_screen.dart';
import '../web3/wallet/connectwallet_screen.dart';
import '../web3/wallet/mnemonic_reveal_screen.dart';
import '../web3/wallet/wallet_backup_protection_screen.dart';
import '../web3/wallet/wallet_home.dart';
import 'web3/desktop_connect_wallet_screen.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_island_panel.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/navigation/kubus_rail_ground.dart';
import '../../widgets/home/home_search.dart';
import '../../widgets/navigation/kubus_upright_islands.dart';
import '../../widgets/user_persona_onboarding_gate.dart';
import '../../utils/share_deep_link_navigation.dart';
import '../../services/share/share_deep_link_parser.dart';
import '../../widgets/common/kubus_pointer_shield.dart';
import '../home_updates_screen.dart';
import '../../widgets/tutorial/tutorial_overlay_controller.dart';
import '../../widgets/tutorial/tutorial_overlay_presenter.dart';
import '../../widgets/tutorial/tutorial_overlay_scope.dart';

export 'desktop_shell_scope.dart';

/// Responsive breakpoints for layout switching
class DesktopBreakpoints {
  static const double compact = 600;
  static const double medium = KubusIslandMetrics.uprightFrom;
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

/// A pushed page still belongs to Profile until that section is popped.
int desktopProfileIndex(List<Widget> stack) =>
    stack.indexWhere((page) => page is ProfileScreen);

/// The island, page and panel share one grid. The open map owns the viewport.
class DesktopShellFrame extends StatelessWidget {
  const DesktopShellFrame({
    super.key,
    required this.child,
    this.island,
    this.messengerPadding,
    this.fullWidth = false,
  });

  static const maxWidth = KubusGrid.widest;

  /// The page behind the wrappers the shell and its sub-screen put around it.
  static Widget? hostedPage(Widget? screen) => switch (screen) {
        KeyedSubtree(:final child) => hostedPage(child),
        PageStorage(:final child) => hostedPage(child),
        DesktopSubScreen(:final child) => hostedPage(child),
        _ => screen,
      };

  /// A page that centres its own columns takes the whole window.
  static bool fillsWindow(Widget? screen) {
    final page = hostedPage(screen);
    return page is DesktopMapScreen ||
        page is KubusIslandAware && page is DesktopPageHead && page.fillsWindow;
  }

  /// The rail's square is this page's Back.
  static bool usesRailBack(Widget? screen) {
    final page = hostedPage(screen);
    return page is KubusIslandAware &&
        page is DesktopPageHead &&
        page.ownsDesktopBack;
  }

  /// A hosted page without a head of its own takes the whole frame: its title
  /// stands on the family's columns, beside the rail.
  static bool titlesItself(Widget? screen) => switch (screen) {
        KeyedSubtree(:final child) => titlesItself(child),
        PageStorage(:final child) => titlesItself(child),
        DesktopSubScreen(:final child) => child is! DesktopPageHead,
        _ => false,
      };

  final Widget child;
  final Widget? island;
  final EdgeInsets? messengerPadding;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final width =
              fullWidth || box.maxWidth < maxWidth ? box.maxWidth : maxWidth;
          final media = MediaQuery.of(context);
          final railLeft = KubusIslandMetrics.uprightRailLeft(box.maxWidth);
          final content = Stack(
            fit: StackFit.expand,
            children: [
              Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: width,
                  height: box.maxHeight,
                  child: child,
                ),
              ),
              if (island != null)
                Positioned(
                  left: railLeft,
                  top: 0,
                  bottom: 0,
                  width: KubusIslandMetrics.thickness,
                  child: island!,
                ),
            ],
          );
          return MediaQuery(
            data: media.copyWith(
              size: Size(width, box.maxHeight),
              padding: messengerPadding,
            ),
            child: KubusMarginScroll.hasAncestor(context)
                ? content
                : KubusMarginScroll(
                    excludedRect: island == null
                        ? null
                        : Rect.fromLTWH(
                            railLeft,
                            0,
                            KubusIslandMetrics.thickness,
                            box.maxHeight,
                          ),
                    child: content,
                  ),
          );
        },
      );
}

/// Main desktop shell: the upright island over the page, and the contextual
/// panel on the right.
class DesktopShell extends StatefulWidget {
  final int initialIndex;
  final MapEntryCamera? initialMapCamera;
  final Widget? initialScreen;
  final bool Function()? onPublicEntryResizeHandoffReady;

  const DesktopShell({
    super.key,
    this.initialIndex = 0,
    this.initialMapCamera,
    this.initialScreen,
    this.onPublicEntryResizeHandoffReady,
  });

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

/// Lazily keep the Home board and the web map. Other pages, including the
/// AR camera, are released on departure. The map observes TickerMode to
/// suspend its subscriptions and recover the platform view when revealed.
class DesktopHomeSlot extends StatefulWidget {
  const DesktopHomeSlot({
    super.key,
    required this.home,
    required this.current,
    this.showingMap = false,
  }) : assert(!showingMap || current != null);
  final Widget home;
  final Widget? current;
  final bool showingMap;
  @override
  State<DesktopHomeSlot> createState() => _DesktopHomeSlotState();
}

class _DesktopHomeSlotState extends State<DesktopHomeSlot> {
  bool _visited = false;
  Widget? _map;

  Widget _slot(String key, bool visible, Widget child) => Offstage(
        key: ValueKey(key),
        offstage: !visible,
        child: ExcludeFocus(
          excluding: !visible,
          child: TickerMode(enabled: visible, child: child),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final visible = widget.current == null;
    if (visible) _visited = true;
    if (widget.showingMap) _map = widget.current;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_visited) _slot('desktop-home-board', visible, widget.home),
        if (_map case final map?)
          _slot('desktop-main-map', widget.showingMap, map),
        if (!widget.showingMap && widget.current != null) widget.current!,
      ],
    );
  }
}

class _DesktopShellEntry {
  _DesktopShellEntry(this.screen, {required this.openedByAddress});

  Widget screen;

  /// The record the app was entered with. Its browser entry was not made by the
  /// shell, and it keeps its public view while it is open.
  bool openedByAddress;

  /// Scroll offsets of this visit: a page under a pushed one is rebuilt on
  /// Back, and a page opened again starts at the top.
  final storage = PageVisitBucket();
}

class _DesktopShellState extends State<DesktopShell> {
  static const String _walletRoute = '/wallet';
  static const String _web3EntryRoute = '/web3';
  late String _activeRoute;

  /// The place that stood open at the visitor's first press. Another place is
  /// one step for the browser's Back, as on the phone.
  String? _firstRoute;
  String? _notedRoute;

  /// Whether a photograph lies under the rail's top square.
  final KubusRailGround _railGround = KubusRailGround();
  final List<Object> _backSteps = [];

  /// The visit to the routed page: it too is built again on Back.
  PageVisitBucket _routedVisit = PageVisitBucket();
  String? _visitedRoute;

  bool get _hasLeftFirstPlace =>
      _firstRoute != null && _activeRoute != _firstRoute;

  /// A step of a main place that nobody else tells the browser about.
  bool get _hasUnclaimedStep => switch (_routeStep?.owner) {
        null || State<HomeSearch>() || State<DesktopMapScreen>() => false,
        _ => true,
      };

  /// The place without a page of its own in the shell that lies over the main
  /// one: the own profile and the rail's Settings, Saved and their kind.
  KubusPlace? get _placeOver {
    if (_screenStack.length != 1) return null;
    if (_isSavedScreenActive()) return KubusPlace.saved;
    if (_isInvitesScreenActive()) return KubusPlace.invites;
    return switch (_screenStack.single.screen) {
      ProfileScreen() => KubusPlace.profile,
      DesktopSettingsScreen() => KubusPlace.settings,
      HomeUpdatesScreen() => KubusPlace.notifications,
      _ => null,
    };
  }

  void _notePlace() {
    final navigation = PublicEntryNavigation.instance;
    if (_backSteps.isEmpty) {
      final route = ModalRoute.of(context);
      _backSteps.addAll([
        navigation.claimBackStep(route, () => mounted && _hasLeftFirstPlace),
        navigation.claimBackStep(route, () => mounted && _hasUnclaimedStep),
      ]);
    }
    String? nameOf(String? route) => KubusPlace.values
        .where((place) => route != null && place.route == route)
        .firstOrNull
        ?.name;
    final name = nameOf(_activeRoute);
    final over = _placeOver;
    navigation.openShellPlace = _openPlaceNamed;
    navigation.shellPlace = over != null
        ? (
            name: over.name,
            first: nameOf(_firstRoute),
            below: name,
          )
        : name == null
            ? null
            : (name: name, first: nameOf(_firstRoute), below: null);
    if (_notedRoute == _activeRoute) return;
    _notedRoute = _activeRoute;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) navigation.visibilityChanged();
    });
  }

  /// The browser's Back on a main place: what is open in it, then the place
  /// the visitor came from. A page over it answers for itself.
  void _backOnPlace() {
    if (!mounted || _screenStack.isNotEmpty) return;
    final route = ModalRoute.of(context);
    if (route?.willHandlePopInternally ?? false) {
      Navigator.of(context).pop();
      return;
    }
    if (PublicEntryNavigation.instance.backIsTakenOn(route) ||
        CreatorUnsavedGuard.blocks(route)) {
      return;
    }
    final step = _routeStep;
    if (step != null) return step.back();
    final first = _firstRoute;
    if (first == null || !_hasLeftFirstPlace) return;
    // Every scope of this route hears the same Back: the place changes once
    // they have. A page with something to lose is asked first.
    void leave() {
      if (mounted) _goToRoute(first);
    }

    scheduleMicrotask(() {
      if (mounted && !_pageRefusesDeparture(leave)) leave();
    });
  }

  /// The places this visitor can open now: a reload or a Forward never asks
  /// for sign-in and never opens what a press would not.
  KubusPlace? _placeNamed(String? name) {
    final signedIn = context.read<ProfileProvider>().isSignedIn;
    final place = resolveKubusPlaces(signedIn: signedIn)
        .where((place) => place.name == name)
        .firstOrNull;
    if (place == null || (!signedIn && place.needsAccount)) return null;
    if (place == KubusPlace.profile) return signedIn ? place : null;
    final route = place.route;
    if (route == null) return place;
    return AppConfig.allowsDestination(route) &&
            Web3EntryGate.canOpenRoute(route)
        ? place
        : null;
  }

  void _openPlaceNamed(String name) {
    if (!mounted || _screenStack.isNotEmpty) return;
    final place = _placeNamed(name);
    if (place != null) _goToPlace(place);
  }

  void _openReloadedPlace() {
    final reloaded = PublicEntryNavigation.instance.takeReloadedPlace();
    if (reloaded == null || _screenStack.isNotEmpty) return;
    final place = _placeNamed(reloaded.name);
    if (place == null) return;
    final first = _placeNamed(reloaded.first)?.route;
    if (place.route == null) {
      final below = _placeNamed(reloaded.below)?.route ?? first;
      if (below != null) {
        _firstRoute = first ?? below;
        if (below != _activeRoute) _goToRoute(below);
      }
      return _goToPlace(place);
    }
    _firstRoute = first;
    if (place.route != _activeRoute) _goToRoute(place.route!);
  }

  DesktopFunctionsPanel _functionsPanel = DesktopFunctionsPanel.none;
  Widget? _functionsPanelContent;

  late final TutorialOverlayController _tutorialOverlayController;

  /// Stack of screens pushed via DesktopShellScope.pushScreen
  /// When empty, shows the route-based screen from _buildCurrentScreen
  final List<_DesktopShellEntry> _screenStack = [];
  final Map<Object, bool Function()> _backHandlers = {};
  // The step a main place shows, taken back by the rail's Back.
  ({Object owner, VoidCallback back})? _routeStep;
  // What a page asks before the shell takes it away, and whether the person
  // has just agreed to that.
  ({Object owner, Future<bool>? Function() ask})? _departure;
  bool _departureAgreed = false;
  // The one question standing about a departure, and everything that waits for
  // its answer, in the order it came.
  ({List<VoidCallback> actions, bool Function() stands})? _asked;
  // A route-local entry lets platform Back remove one shell page while the
  // desktop route itself remains active.
  final List<LocalHistoryEntry> _history = [];

  /// Asks the page before it is replaced. [then] is what the person pressed;
  /// it runs if they answer "Leave".
  bool _pageRefusesDeparture([VoidCallback? then]) {
    if (_departureAgreed) return false;
    if (then != null && _heldPageAsks(then)) return true;
    final route = ModalRoute.of(context);
    // With no page over the place, only a creator with something to lose may
    // hold the person: the map and community keep Back for their own panels.
    if (_screenStack.isEmpty && !CreatorUnsavedGuard.blocks(route)) {
      return false;
    }
    if (route?.popDisposition != RoutePopDisposition.doNotPop) return false;
    if (then != null) {
      final actions = [then];
      _asked = (actions: actions, stands: () => CreatorUnsavedGuard.isAsking);
      CreatorUnsavedGuard.afterLeave = () => _goOn(actions);
    }
    // With no page of its own over it, leaving is going on to the chosen page;
    // popping would take the whole shell away.
    CreatorUnsavedGuard.afterKeepsRoute = _screenStack.isEmpty;
    route!.onPopInvokedWithResult(false, null);
    CreatorUnsavedGuard.afterLeave = null;
    CreatorUnsavedGuard.afterKeepsRoute = false;
    return true;
  }

  /// Whether the hosted page wants a say first; [then] runs if it lets go.
  bool _heldPageAsks(VoidCallback then) {
    if (_departureAgreed) return false;
    final asked = _asked;
    if (asked != null && asked.stands()) {
      asked.actions.add(then);
      return true;
    }
    final answer = _departure?.ask();
    if (answer == null) return false;
    final actions = [then];
    var open = true;
    _asked = (actions: actions, stands: () => open);
    unawaited(answer.then((leave) {
      open = false;
      if (leave) _goOn(actions);
    }));
    return true;
  }

  void _goOn(List<VoidCallback> actions) {
    if (!mounted) return;
    _departureAgreed = true;
    try {
      for (final action in actions) {
        action();
      }
    } finally {
      _departureAgreed = false;
    }
  }

  void _holdDeparture(Object owner, Future<bool>? Function()? ask) {
    if (ask != null) {
      _departure = (owner: owner, ask: ask);
    } else if (identical(_departure?.owner, owner)) {
      _departure = null;
    }
  }

  /// [route] already shows with nothing over it, and no question stands whose
  /// answer this choice would have to wait for.
  bool _alreadyOn(String? route) =>
      _screenStack.isEmpty &&
      route == _activeRoute &&
      !(_asked?.stands() ?? false);

  /// [route] already shows and holds typed input: choosing it again leaves
  /// nothing, so there is nothing to ask and nothing to do.
  bool _staysOn(String? route) =>
      _alreadyOn(route) && CreatorUnsavedGuard.blocks(ModalRoute.of(context));

  /// A page opened over the present one from anywhere, such as a shared link.
  /// Whatever stands under it with something to lose is asked first, and
  /// "Leave" opens [screen]. False when it did not open now.
  bool _openScreen(Widget screen) {
    void open() {
      if (mounted) _pushScreenToStack(screen);
    }

    final asks = CreatorUnsavedGuard.blocks(ModalRoute.of(context))
        ? _pageRefusesDeparture(open)
        : _heldPageAsks(open);
    if (asks) return false;
    _pushScreenToStack(screen);
    return true;
  }

  /// What one account has opened or typed is not shown to the next one.
  void _onAnotherAccount() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(_clearScreens);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _clearScreens() {
    final navigation = PublicEntryNavigation.instance;
    for (final shellEntry in _screenStack) {
      navigation.retireShellItem(shellEntry);
    }
    while (_history.isNotEmpty) {
      _history.removeLast().remove();
    }
    _screenStack.clear();
    _backHandlers.clear();
  }

  void _setRailStep(Object owner, VoidCallback? step) {
    if (!mounted) return;
    if (step != null) {
      setState(() => _routeStep = (owner: owner, back: step));
    } else if (identical(_routeStep?.owner, owner)) {
      setState(() => _routeStep = null);
    }
    PublicEntryNavigation.instance.visibilityChanged();
  }

  void _setBackHandler(Object identity, bool Function()? handler) {
    if (handler == null) {
      _backHandlers.remove(identity);
    } else {
      _backHandlers[identity] = handler;
    }
  }

  LocalHistoryEntry _newHistoryEntry(_DesktopShellEntry shellEntry) {
    return BackStepEntry.open(
      ModalRoute.of(context)!,
      impliesAppBarDismissal: false,
      onRemove: (entry) {
        if (!mounted ||
            !identical(_history.lastOrNull, entry) ||
            !identical(_screenStack.lastOrNull, shellEntry)) {
          return;
        }
        if (_backHandlers[shellEntry]?.call() == true) {
          _restoreHistoryEntry(entry, shellEntry);
        } else {
          _popScreenFromStack();
        }
      },
    );
  }

  void _restoreHistoryEntry(
    LocalHistoryEntry removedEntry,
    _DesktopShellEntry shellEntry,
  ) {
    if (!mounted ||
        !identical(_history.lastOrNull, removedEntry) ||
        !identical(_screenStack.lastOrNull, shellEntry)) {
      return;
    }
    _history[_history.length - 1] = _newHistoryEntry(shellEntry);
  }

  BuildContext? _shellScopeContext;
  String? _lastDeepLinkSignature;
  DateTime? _lastDeepLinkHandledAt;
  bool _pendingRouteCorrection = false;
  bool _pendingProfileHydration = false;
  bool _sessionProfileHydrationAttempted = false;
  bool _dispatchingInitialCanonicalEntry = false;
  String? _openingPublicEntrySignature;
  bool? _lastCommunityViewActive;
  bool? _lastChatViewActive;
  bool? _lastNotificationsViewActive;
  bool? _lastProfileViewActive;

  /// What [DesktopShell.initialIndex] counts.
  static const List<String> _initialRoutes = [
    '/home',
    '/explore',
    '/community',
    '/artist-studio',
    '/institution',
    '/governance',
    '/marketplace',
    _nodeRoute,
  ];

  /// In-shell route for the kubus Node dashboard.
  static const String _nodeRoute = '/kubus-node';

  @override
  void initState() {
    super.initState();
    AccountIdentity.addAnotherAccountListener(_onAnotherAccount);
    _tutorialOverlayController = TutorialOverlayController();
    final initialRoute =
        _initialRoutes[widget.initialIndex.clamp(0, _initialRoutes.length - 1)];
    _activeRoute = AppConfig.allowsDestination(initialRoute) &&
            Web3EntryGate.canOpenRoute(initialRoute)
        ? initialRoute
        : '/home';

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.initialScreen case final screen?) {
        _pushScreenToStack(screen);
      }
      _openReloadedPlace();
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
    _backSteps.forEach(PublicEntryNavigation.instance.releaseBackStep);
    PublicEntryNavigation.instance.releaseShellPlace(_openPlaceNamed);
    AccountIdentity.removeAnotherAccountListener(_onAnotherAccount);
    final navigation = PublicEntryNavigation.instance;
    for (final shellEntry in _screenStack) {
      navigation.forgetShellItem(shellEntry);
    }
    _clearScreens();
    CreatorUnsavedGuard.reportShellPages(false);
    _railGround.dispose();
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
    PublicEntryNavigation.instance.recordShellRouteNavigation(
      _dispatchingInitialCanonicalEntry
          ? ShellRouteNavigation.canonicalForward
          : ShellRouteNavigation.forward,
    );
    final shellEntry = _DesktopShellEntry(
      screen,
      openedByAddress: _dispatchingInitialCanonicalEntry,
    );
    _history.add(_newHistoryEntry(shellEntry));
    setState(() => _screenStack.add(shellEntry));
    _syncTelemetry();
    _syncRefreshVisibility();
  }

  void _openNotificationsInShell() {
    if (_screenStack.lastOrNull?.screen is HomeUpdatesScreen) return;
    if (_pageRefusesDeparture(() {
      if (mounted) _openNotificationsInShell();
    })) {
      return;
    }
    _pushScreenToStack(const HomeUpdatesScreen());
  }

  void _replaceScreenInStack(Widget screen) {
    if (_screenStack.isEmpty) {
      _pushScreenToStack(screen);
      return;
    }
    if (_activeRoute == '/explore') {
      _deactivateExploreTutorial(reason: 'desktop-shell-replace-screen');
      if (_functionsPanel == DesktopFunctionsPanel.exploreNearby) {
        _closeFunctionsPanel();
      }
    }
    final shellEntry = _screenStack.last;
    PublicEntryNavigation.instance.retireShellItem(shellEntry);
    _backHandlers.remove(shellEntry);
    PublicEntryNavigation.instance.recordShellRouteNavigation(
      ShellRouteNavigation.forward,
    );
    setState(() {
      shellEntry
        ..screen = screen
        ..openedByAddress = _dispatchingInitialCanonicalEntry;
    });
    _syncTelemetry();
    _syncRefreshVisibility();
  }

  /// Pop a screen from the in-shell stack
  void _popScreenFromStack() {
    if (_screenStack.isNotEmpty) {
      final shellEntry = _screenStack.last;
      // Under the last shell page stands the routed page, whose history entry
      // is not a shell page's, and neither is that of the record the app was
      // entered with. Reported as a shell Back, the web router would rebuild
      // the page from its address and lose its section and scroll.
      if (_screenStack.length > 1 &&
          !_screenStack[_screenStack.length - 2].openedByAddress) {
        PublicEntryNavigation.instance.recordShellRouteNavigation(
          ShellRouteNavigation.back,
        );
      } else {
        PublicEntryNavigation.instance.visibilityChanged();
      }
      PublicEntryNavigation.instance.retireShellItem(shellEntry);
      _backHandlers.remove(shellEntry);
      setState(() {
        _history.removeLast().remove();
        _screenStack.removeLast();
      });
      _syncTelemetry();
      _syncRefreshVisibility();
    }
  }

  bool _removeScreenFromStack(Object identity) {
    if (!mounted) return false;
    final index = _screenStack.indexWhere(
      (entry) => identical(entry, identity),
    );
    if (index < 0) return false;
    final entry = _screenStack[index];
    PublicEntryNavigation.instance.retireShellItem(entry);
    _backHandlers.remove(entry);
    _history.removeAt(index).remove();
    setState(() => _screenStack.removeAt(index));
    _syncTelemetry();
    _syncRefreshVisibility();
    return true;
  }

  /// Navigate to a specific route within the shell (clears screen stack)
  bool _navigateToRoute(String route) {
    if (!AppConfig.allowsDestination(route)) return false;
    if (!Web3EntryGate.canOpenRoute(route)) return false;
    if (_staysOn(route)) return true;
    if (!_alreadyOn(route) &&
        _pageRefusesDeparture(() {
          if (mounted) _navigateToRoute(route);
        })) {
      return false;
    }
    final targetRoute = route;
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
      _activeRoute = route;
      _clearScreens();
    });
    _syncTelemetry();
    _syncRefreshVisibility();
    return true;
  }

  void _closeFunctionsPanel() {
    if (_functionsPanel == DesktopFunctionsPanel.none) return;
    setState(() {
      _functionsPanel = DesktopFunctionsPanel.none;
      _functionsPanelContent = null;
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

  /// Opens a place from the island. Pressing the place whose own page is already
  /// showing opens the island instead.
  void _onPlacePressed(KubusPlace place) {
    if (KubusPlace.main.contains(place) && _isShowingRootOf(place)) {
      unawaited(_openPlaces());
      return;
    }
    _goToPlace(place);
  }

  bool _isShowingRootOf(KubusPlace place) => place == KubusPlace.profile
      ? _screenStack.lastOrNull?.screen is ProfileScreen
      : _screenStack.isEmpty && _activeRoute == place.route;

  Future<void> _openPlaces() async {
    final place = await showKubusIslandPanel(
      context,
      _selectedPlaces(),
      desktopShell: true,
    );
    if (place != null && mounted) _goToPlace(place);
  }

  void _goToPlace(KubusPlace place) {
    if (!AppConfig.allowsDestination(place.route ?? place.name)) return;
    if (_staysOn(place.route)) return;
    if (!_alreadyOn(place.route) &&
        _pageRefusesDeparture(() {
          if (mounted) _goToPlace(place);
        })) {
      return;
    }
    final isSignedIn = context.read<ProfileProvider>().isSignedIn;
    if (place.needsAccount && !isSignedIn) {
      unawaited(signInForPlace(context, place));
      return;
    }
    final top = _screenStack.lastOrNull?.screen;
    switch (place) {
      case KubusPlace.profile:
        final index = desktopProfileIndex(
          _screenStack.map((entry) => entry.screen).toList(growable: false),
        );
        if (index < 0 || !isSignedIn) {
          _showProfile();
        } else {
          while (_screenStack.length > index + 1) {
            _popScreenFromStack();
          }
        }
      case KubusPlace.notifications:
        _openNotificationsInShell();
      case KubusPlace.settings:
        if (top is! DesktopSettingsScreen) {
          _pushScreenToStack(
            const DesktopSettingsScreen(embeddedInShell: true),
          );
        }
      case KubusPlace.invites:
        if (!_isInvitesScreenActive()) _showCollabInvites();
      case KubusPlace.saved:
        if (!_isSavedScreenActive()) _showSaved();
      case KubusPlace.wallet:
        _handleWalletTap(isSignedIn);
      case KubusPlace.map ||
            KubusPlace.ar ||
            KubusPlace.community ||
            KubusPlace.home ||
            KubusPlace.studio ||
            KubusPlace.institution ||
            KubusPlace.node ||
            KubusPlace.editions ||
            KubusPlace.governance:
        _goToRoute(place.route!);
    }
  }

  /// Shows a place's own page, without the pages that were open over it.
  void _goToRoute(String route) {
    _firstRoute ??= _activeRoute;
    if (_activeRoute != route || _screenStack.isNotEmpty) {
      PublicEntryNavigation.instance.recordShellRouteNavigation(
        ShellRouteNavigation.forward,
      );
    }

    final leavingExplore = _activeRoute == '/explore' && route != '/explore';
    if (leavingExplore) {
      _deactivateExploreTutorial(reason: 'desktop-shell-nav-change');
      if (_functionsPanel == DesktopFunctionsPanel.exploreNearby) {
        _closeFunctionsPanel();
      }
    }

    setState(() {
      _activeRoute = route;
      _clearScreens();
    });
    _syncTelemetry();
    _syncRefreshVisibility();
  }

  /// The one table from a page over a place to the place it lights, for a page
  /// that does not say it through [DesktopPageHead.desktopPlace]. It holds
  /// however the page was reached, by a press or by its address, and matches
  /// what the page's own island marks on a phone.
  static KubusPlace? _placeOfPage(Widget? page) => switch (page) {
        GroupFeedScreen() => KubusPlace.community,
        // Updates belong to the bell.
        HomeUpdatesScreen() => KubusPlace.notifications,
        // What is one's own, and has no square of its own on the rail.
        SupportCenterScreen() || AdvancedStatsScreen() => KubusPlace.profile,
        AdvancedAnalyticsScreen(:final initialContext) =>
          initialContext == AnalyticsExperienceContext.community
              ? KubusPlace.community
              : KubusPlace.profile,
        WalletHome() ||
        ConnectWallet() ||
        DesktopConnectWalletScreen() ||
        WalletBackupProtectionScreen() ||
        MnemonicRevealScreen() =>
          KubusPlace.wallet,
        _ => null,
      };

  /// Settings takes exclusive selection while it covers the previous place.
  Set<KubusPlace> _selectedPlaces() {
    if (_screenStack.lastOrNull?.screen is DesktopSettingsScreen) {
      return {KubusPlace.settings};
    }
    final top = DesktopShellFrame.hostedPage(_screenStack.lastOrNull?.screen);
    // One's own page and posts belong to Profile, as they do on the phone.
    final person = switch (top) {
      desktop_profile.UserProfileScreen(:final userId) => userId,
      ProfilePostsScreen(:final userId) => userId,
      _ => null,
    };
    if (person != null &&
        context.read<ProfileProvider>().isCurrentAccount(person)) {
      return {KubusPlace.profile};
    }
    final ownPlace =
        (top is DesktopPageHead ? top.desktopPlace : null) ?? _placeOfPage(top);
    if (ownPlace != null) return KubusPlace.lit(ownPlace);
    // Only the place you are on is lit: not the tab it was opened from.
    if (_isSavedScreenActive()) return {KubusPlace.saved};
    if (_isInvitesScreenActive()) return {KubusPlace.invites};
    final onProfile = desktopProfileIndex(
          _screenStack.map((entry) => entry.screen).toList(growable: false),
        ) >=
        0;
    // The wallet is a place of its own beside the rail: Home is not lit too.
    if (!onProfile && _activeRoute == _walletRoute) return {KubusPlace.wallet};
    return {
      if (onProfile)
        KubusPlace.profile
      else ...{
        KubusPlace.ofRoute(_activeRoute),
        for (final place in KubusPlace.values)
          if (place.route == _activeRoute) place,
      },
    };
  }

  void _syncRefreshVisibility({bool force = false}) {
    if (!mounted) return;
    try {
      final refreshProvider = context.read<AppRefreshProvider>();
      final chatProvider = context.read<ChatProvider>();
      final notificationProvider = context.read<NotificationProvider>();
      final presenceProvider = context.read<PresenceProvider>();
      final collabProvider = context.read<CollabProvider>();

      final isCommunity = _activeRoute == '/community' ||
          _screenStack.lastOrNull?.screen is MessagesScreen;
      final isProfileSubscreen =
          _screenStack.isNotEmpty && _screenStack.last.screen is ProfileScreen;
      final notificationsOpen =
          _screenStack.lastOrNull?.screen is HomeUpdatesScreen;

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
    final top = _screenStack.last.screen;
    if (top is InvitesInboxScreen) return true;
    if (top is DesktopSubScreen && top.child is InvitesInboxScreen) {
      return true;
    }
    return false;
  }

  bool _isSavedScreenActive() {
    final top = _screenStack.lastOrNull?.screen;
    return top is SavedItemsScreen ||
        (top is DesktopSubScreen && top.child is SavedItemsScreen);
  }

  Widget _buildCurrentScreen(String route) {
    if (!Web3EntryGate.canOpenRoute(route)) {
      return const DesktopHomeScreen();
    }
    switch (route) {
      case '/ar':
        return ARScreen();
      case '/explore':
        final camera = widget.initialMapCamera;
        return DesktopMapScreen(
          initialCenter: camera?.center,
          initialZoom: camera?.zoom,
          autoFollow: camera == null,
        );
      case '/community':
        return const DesktopCommunityScreen();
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
      case '/ar':
        return 'DesktopAr';
      case '/community':
        return 'DesktopCommunity';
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
      case _web3EntryRoute:
        return 'DesktopWallet';
      default:
        return 'DesktopShell';
    }
  }

  void _syncTelemetry() {
    final hasStack = _screenStack.isNotEmpty;
    final screenRoute = hasStack ? '$_activeRoute#sub' : _activeRoute;
    final screenName = hasStack
        ? _screenStack.last.screen.runtimeType.toString()
        : _telemetryScreenNameForRoute(_activeRoute);
    TelemetryService().setActiveScreen(
      screenName: screenName,
      screenRoute: screenRoute,
    );
  }

  @override
  Widget build(BuildContext context) {
    CreatorUnsavedGuard.reportShellPages(_screenStack.isNotEmpty);
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    final isSignedIn = context.select<ProfileProvider, bool>(
      (p) => p.isSignedIn,
    );
    final authWallet =
        (BackendApiService().getCurrentAuthWalletAddress() ?? '').trim();
    final hasAuthSession = BackendApiService().hasAuthSession;
    if (!hasAuthSession) {
      _sessionProfileHydrationAttempted = false;
    }
    final hydration = resolveDesktopProfileHydration(
      isSignedIn: isSignedIn,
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

    // A switched-off place (a store build without web3, Node) has no page. A
    // route that names one, or nothing at all, shows Home.
    final hasActiveRoute = resolveKubusPlaces(
      signedIn: isSignedIn,
    ).any((place) => place.route == _activeRoute);
    final effectiveRoute = hasActiveRoute ? _activeRoute : '/home';
    if (!hasActiveRoute && !_pendingRouteCorrection) {
      _pendingRouteCorrection = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _pendingRouteCorrection = false;
        if (!mounted) return;
        setState(() {
          if (_firstRoute == _activeRoute) _firstRoute = '/home';
          _activeRoute = '/home';
        });
        _syncTelemetry();
      });
    }
    _notePlace();
    // Home and the map are places too: whoever comes back from them begins a
    // new visit.
    if (_visitedRoute != _activeRoute) {
      _visitedRoute = _activeRoute;
      _routedVisit = PageVisitBucket();
    }
    _railGround.lookAgain();
    final isCompact = DesktopBreakpoints.isCompact(context);
    final isLarge = DesktopBreakpoints.isLarge(context);
    final isExpanded = DesktopBreakpoints.isExpanded(context);
    final media = MediaQuery.of(context);
    final panelDuration = media.disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 220);
    final fadeDuration = media.disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 150);
    final messengerPadding = media.padding.copyWith(
      left: KubusIslandMetrics.uprightInset(media.size.width),
    );
    const functionsPanelWidthLarge = 380.0;
    const functionsPanelWidthExpanded = 320.0;
    const functionsPanelWidthMedium = 300.0;

    return UserPersonaOnboardingGate(
      child: TutorialOverlayScope(
        controller: _tutorialOverlayController,
        child: DesktopShellScope(
          pushScreen: _openScreen,
          holdDeparture: _holdDeparture,
          replaceScreen: _replaceScreenInStack,
          pushScreenReturningIdentity: (screen) =>
              _openScreen(screen) ? _screenStack.lastOrNull : null,
          onBackHandlerChanged: _setBackHandler,
          currentScreenIdentity: _screenStack.lastOrNull,
          removeScreen: _removeScreenFromStack,
          backHandlerCountForTesting: _backHandlers.length,
          isCurrentScreen: (page) =>
              identical(_screenStack.lastOrNull?.screen, page),
          openPlace: _goToPlace,
          popScreen: () {
            if (!_pageRefusesDeparture()) _popScreenFromStack();
          },
          navigateToRoute: _navigateToRoute,
          activateMap: () => _navigateToRoute('/explore'),
          openNotifications: _openNotificationsInShell,
          openFunctionsPanel: _openFunctionsPanel,
          setFunctionsPanelContent: _setFunctionsPanelContent,
          closeFunctionsPanel: _closeFunctionsPanel,
          canPop: _screenStack.isNotEmpty,
          isPublicEntityView: _screenStack.lastOrNull?.openedByAddress ?? false,
          child: ScaffoldMessenger(
            child: Builder(
              builder: (shellContext) {
                _shellScopeContext = shellContext;
                DesktopShellRegistry.instance.register(shellContext);
                final openingPublicEntry = _maybeConsumePendingDeepLink(
                  shellContext,
                );
                final Widget routeScreen;
                if (openingPublicEntry) {
                  // The requested detail owns this entry. Mounting Home for
                  // the startup frame would start requests for a hidden page.
                  routeScreen = const SizedBox.expand();
                } else {
                  routeScreen = _buildCurrentScreen(effectiveRoute);
                }

                Widget hostedScreen(_DesktopShellEntry entry) {
                  final screen = entry.screen;
                  return switch (screen) {
                    SavedItemsScreen(embedded: true) => _savedPage(
                        shellContext,
                        screen,
                      ),
                    InvitesInboxScreen(embedded: true) => DesktopSubScreen(
                        title: AppLocalizations.of(
                          shellContext,
                        )!
                            .profileInvitesTooltip,
                        child: screen,
                      ),
                    _ => screen,
                  };
                }

                final Widget topScreen = _screenStack.isEmpty
                    ? routeScreen
                    : hostedScreen(_screenStack.last);

                final showingHome = topScreen is DesktopHomeScreen;
                return FocusTraversalGroup(
                  policy: OrderedTraversalPolicy(),
                  child: PopScope(
                    canPop: _screenStack.isNotEmpty ||
                        _routeStep == null && !_hasLeftFirstPlace,
                    onPopInvokedWithResult: (didPop, _) {
                      if (!didPop) _backOnPlace();
                    },
                    child: Listener(
                      onPointerDown: (_) => _firstRoute ??= _activeRoute,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: ColoredBox(
                              key: const ValueKey<String>(
                                'desktop-shell-fallback-backdrop',
                              ),
                              color: KubusColorRoles.of(context).ground,
                            ),
                          ),
                          DesktopShellFrame(
                            fullWidth: DesktopShellFrame.fillsWindow(topScreen),
                            messengerPadding: messengerPadding,
                            island: _ordered(
                              1,
                              ListenableBuilder(
                                listenable: _railGround,
                                builder: (_, __) => KubusUprightIslands(
                                  selected: _selectedPlaces(),
                                  onPressed: _onPlacePressed,
                                  onOpen: () => unawaited(_openPlaces()),
                                  // The one Back of every pushed page (R65): the page's
                                  // own step, then its unsaved question, then the page
                                  // is left. On a main place it takes the page's step
                                  // back.
                                  onBack: _screenStack.isEmpty
                                      ? _routeStep?.back
                                      : _railBack,
                                  onPicture: topScreen is DesktopMapScreen ||
                                      _railGround.isPicture,
                                  squareKey: _railGround.square,
                                ),
                              ),
                            ),
                            child: _ordered(
                              2,
                              Scaffold(
                                backgroundColor: Colors.transparent,
                                // Messenger surfaces use the rail safe area. Pages
                                // already handle the inset, including full-bleed maps.
                                body: Builder(
                                  builder: (bodyContext) => MediaQuery(
                                    data: MediaQuery.of(bodyContext).copyWith(
                                      padding: MediaQuery.paddingOf(
                                        bodyContext,
                                      ).copyWith(left: media.padding.left),
                                    ),
                                    child: Row(
                                      children: [
                                        // Main content area (dominant workspace)
                                        Expanded(
                                          child: DesktopHomeSlot(
                                            showingMap: kIsWeb &&
                                                topScreen is DesktopMapScreen,
                                            home: _clearOfIsland(
                                              context,
                                              const DesktopHomeScreen(),
                                              setRailStep: _setRailStep,
                                            ),
                                            current: showingHome
                                                ? null
                                                // The web map is retained by the
                                                // slot itself, so it stands alone.
                                                : kIsWeb &&
                                                        topScreen
                                                            is DesktopMapScreen
                                                    ? _clearOfIsland(
                                                        context,
                                                        topScreen,
                                                        railHasBack: _screenStack
                                                                .isNotEmpty ||
                                                            _routeStep != null,
                                                        setRailStep:
                                                            _screenStack.isEmpty
                                                                ? _setRailStep
                                                                : null,
                                                      )
                                                    : _pageStack(
                                                        shellContext,
                                                        routeScreen,
                                                        hostedScreen,
                                                      ),
                                          ),
                                        ),

                                        // Keep contextual panels available at medium widths.
                                        if (!isCompact)
                                          AnimatedContainer(
                                            duration: panelDuration,
                                            curve: Curves.easeOutCubic,
                                            width: _functionsPanel ==
                                                    DesktopFunctionsPanel.none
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
                                                          DesktopFunctionsPanel
                                                              .none
                                                      ? 0
                                                      : 1,
                                                  duration: fadeDuration,
                                                  child: Builder(
                                                    builder: (context) {
                                                      final panel =
                                                          AnimatedSwitcher(
                                                        duration: panelDuration,
                                                        switchInCurve:
                                                            Curves.easeOutCubic,
                                                        switchOutCurve:
                                                            Curves.easeInCubic,
                                                        child: switch (
                                                            _functionsPanel) {
                                                          DesktopFunctionsPanel
                                                                .exploreNearby =>
                                                            _functionsPanelContent ??
                                                                const SizedBox
                                                                    .shrink(
                                                                  key: ValueKey<
                                                                      String>(
                                                                    'functions_explore_nearby_empty',
                                                                  ),
                                                                ),
                                                          DesktopFunctionsPanel
                                                                .none =>
                                                            const SizedBox
                                                                .shrink(
                                                              key: ValueKey<
                                                                  String>(
                                                                'functions_empty',
                                                              ),
                                                            ),
                                                        },
                                                      );

                                                      if (!kIsWeb ||
                                                          _functionsPanel ==
                                                              DesktopFunctionsPanel
                                                                  .none) {
                                                        return RepaintBoundary(
                                                          child: panel,
                                                        );
                                                      }
                                                      return RepaintBoundary(
                                                        child:
                                                            KubusPointerShield(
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
                                ),
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: TutorialOverlayPresenter(
                              controller: _tutorialOverlayController,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  void _railBack() {
    if (_backHandlers[_screenStack.lastOrNull]?.call() != true &&
        !_pageRefusesDeparture()) {
      _popScreenFromStack();
    }
  }

  /// The keyboard and a screen reader reach the island before the page.
  Widget _ordered(int order, Widget child) => FocusTraversalOrder(
        order: NumericFocusOrder(order.toDouble()),
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          sortKey: OrdinalSortKey(order.toDouble()),
          child: FocusTraversalGroup(child: child),
        ),
      );

  /// These detail entries keep the page beneath them mounted.
  static bool _keepsBeneath(Widget screen) {
    final page = DesktopShellFrame.hostedPage(screen);
    return page is desktop_profile.UserProfileScreen ||
        page is GroupFeedScreen ||
        page is PostDetailScreen;
  }

  /// The routed page and the pages pushed over it, each in its own place so
  /// that the one which stays mounted keeps its state.
  Widget _pageStack(
    BuildContext shellContext,
    Widget routeScreen,
    Widget Function(_DesktopShellEntry entry) hostedScreen,
  ) {
    final top = _screenStack.length;
    // Slot 0 is the routed page, slot n the n-th pushed one.
    var lowest =
        _screenStack.indexWhere((entry) => _keepsBeneath(entry.screen));
    if (lowest < 0) lowest = top;
    Widget slot(Key key, int index, Widget Function() page) {
      final shown = index == top;
      return Offstage(
        key: key,
        offstage: !shown,
        child: ExcludeFocus(
          excluding: !shown,
          child: TickerMode(
            enabled: shown,
            child: index >= lowest
                ? DesktopShellPage(
                    identity: index == 0 ? null : _screenStack[index - 1],
                    canPop: index > 0,
                    pagesAbove: top - index,
                    child: page(),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      );
    }

    final webMapRoute = kIsWeb && routeScreen is DesktopMapScreen;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        slot(
          const ValueKey<String>('desktop-shell-routed-page'),
          0,
          () => routeScreen is DesktopHomeScreen || webMapRoute
              ? const SizedBox.shrink()
              : _clearOfIsland(
                  shellContext,
                  // The feed keeps its place between visits as well.
                  _activeRoute == '/community'
                      ? routeScreen
                      : PageStorage(bucket: _routedVisit, child: routeScreen),
                  railHasBack: _routeStep != null,
                  setRailStep: _setRailStep,
                ),
        ),
        for (var index = 0; index < top; index++)
          slot(
            ObjectKey(_screenStack[index]),
            index + 1,
            () => _clearOfIsland(
              shellContext,
              KeyedSubtree(
                key: ObjectKey(_screenStack[index]),
                child: PageStorage(
                  bucket: _screenStack[index].storage,
                  child: hostedScreen(_screenStack[index]),
                ),
              ),
              railHasBack: true,
            ),
          ),
      ],
    );
  }

  Widget _clearOfIsland(
    BuildContext context,
    Widget screen, {
    bool railHasBack = false,
    void Function(Object, VoidCallback?)? setRailStep,
  }) {
    final inset = KubusIslandMetrics.uprightInset(
      MediaQuery.sizeOf(context).width,
    );
    final aware = DesktopShellFrame.hostedPage(screen) is KubusIslandAware ||
        DesktopShellFrame.titlesItself(screen);
    return KubusIslandScope(
      uprightInset: aware ? inset : 0,
      railHasBack: railHasBack,
      setRailStep: setRailStep,
      railGround: _railGround,
      openPlaces: () => unawaited(_openPlaces()),
      child: Padding(
        padding: EdgeInsets.only(left: aware ? 0 : inset),
        child: screen,
      ),
    );
  }

  bool _maybeConsumePendingDeepLink(BuildContext shellContext) {
    // A browser traversal seeds the new route before pushAndRemoveUntil
    // disposes this shell. Only the current route may claim that shared link.
    final route = ModalRoute.of(shellContext);
    final pending = shellContext.read<DeepLinkProvider?>()?.pending;
    if (pending == null) {
      if (_openingPublicEntrySignature != null) {
        return true;
      }
      final takeover = shellContext.read<PublicEntityTakeoverProvider?>();
      final browserUri = PublicEntryNavigation.instance.browserUri;
      final target = const ShareDeepLinkParser().parse(browserUri);
      return kIsWeb &&
          PublicEntryNavigation.instance.entryRouteIsActive &&
          target != null &&
          matchesLocalizedCanonicalPublicEntryAddress(
            seededTarget: takeover?.target,
            requestedTarget: target,
            browserUri: browserUri,
          );
    }

    final browserUri = PublicEntryNavigation.instance.browserUri;
    final takeover = shellContext.read<PublicEntityTakeoverProvider?>();
    final openingPublicEntry = kIsWeb &&
        takeover != null &&
        matchesLocalizedCanonicalPublicEntryAddress(
          seededTarget: takeover.target,
          requestedTarget: pending,
          browserUri: browserUri,
        );
    final handoffNeedsRouteRemoval = openingPublicEntry &&
        widget.onPublicEntryResizeHandoffReady != null &&
        route?.isCurrent == false;
    if (route?.isCurrent == false && !handoffNeedsRouteRemoval) return false;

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

    if (openingPublicEntry) _openingPublicEntrySignature = signature;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      var dispatchedCanonical = false;
      try {
        if (!shellContext.mounted) return;
        var removedEntryRoute = false;
        if (handoffNeedsRouteRemoval) {
          final removeEntryRoute = widget.onPublicEntryResizeHandoffReady;
          if (removeEntryRoute == null || !removeEntryRoute()) {
            // Something covered the record meanwhile. The next try, once it is
            // on top again, is no repeat of a link already opened.
            _lastDeepLinkSignature = null;
            _lastDeepLinkHandledAt = null;
            return;
          }
          removedEntryRoute = true;
        }
        if (route?.isCurrent == false && !removedEntryRoute) return;
        final links = shellContext.read<DeepLinkProvider?>();
        if (!identical(links?.pending, pending)) return;
        final target = links?.consumePending();
        if (target == null) return;

        final seededTarget =
            shellContext.read<PublicEntityTakeoverProvider?>()?.target;
        // A shared record stays in its public view when its language changed
        // before the window grew.
        dispatchedCanonical = openingPublicEntry ||
            matchesCanonicalPublicEntry(
              seededTarget: seededTarget,
              requestedTarget: target,
            );
        if (dispatchedCanonical && seededTarget != null) {
          _dispatchingInitialCanonicalEntry = true;
        }

        // The pending link is the address the app was entered with.
        await ShareDeepLinkNavigation.open(shellContext, target,
            fromOutside: true);
      } finally {
        if (dispatchedCanonical) _dispatchingInitialCanonicalEntry = false;
        if (_openingPublicEntrySignature == signature) {
          _openingPublicEntrySignature = null;
          if (mounted && _screenStack.isEmpty) setState(() {});
        }
      }
    });
    return openingPublicEntry;
  }

  void _showProfile() {
    if (!context.read<ProfileProvider>().isSignedIn) {
      Navigator.of(
        context,
      ).push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/sign-in'),
          builder: (context) => const SignInScreen(),
        ),
      );
      return;
    }
    // The profile owns its single header row (Back, title and utilities),
    // so the shell pushes it bare rather than inside a titled sub-screen.
    _pushScreenToStack(const ProfileScreen());
  }

  void _showSaved() {
    _pushScreenToStack(const SavedItemsScreen(embedded: true));
  }

  Widget _savedPage(BuildContext context, SavedItemsScreen page) =>
      DesktopSubScreen(
        title: AppLocalizations.of(context)!.profileMenuSavedItemsTitle,
        child: page,
      );

  // Notifications open the shared Home Updates screen through the island.

  void _showCollabInvites() {
    _pushScreenToStack(const InvitesInboxScreen(embedded: true));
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
      _clearScreens();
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
  /// onboarding with wallet capability requested, landing back on `/wallet`
  /// once the visitor is signer-capable. The educational Web3 tutorial screen
  /// is intentionally no longer part of this path — it never owned auth or
  /// wallet acquisition and dropping it here removes the double-flow, not an
  /// unrelated feature.
  Future<void> _activateWeb3Capability() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.authConnectWalletButton,
      returnRoute: _walletRoute,
      sourceScreen: 'desktop_shell',
      requirements: ProtectedActionRequirements.wallet,
    );
  }
}
