import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../services/share/share_types.dart';

/// Direction of navigation that happens in the desktop shell instead of the
/// root Navigator, so the URL observer cannot infer it from NavigatorObserver.
enum ShellRouteNavigation { forward, canonicalForward, back }

/// Keeps browser history coherent for app-native public entry
/// (docs/APP_NATIVE_PUBLIC_ENTRY.md).
///
/// Flutter web keeps the whole app in one browser history entry: a Back that
/// arrives while the app can still pop something pops it in-app, and only a
/// Back at the app's root leaves the page. A canonical public entry
/// (`/en/artworks/{id}` opened from another site) shows its entity above the
/// app shell, on mobile as a pushed route and on desktop as a shell
/// sub-screen, and the map shows a marker as a selection. So the first Back
/// used to pop the entity in-app and reveal Home (or close the marker) while
/// the address bar still showed the entity, and a second Back was needed to
/// leave.
///
/// Two rules fix that:
///
/// * The entity a visitor arrived on is the bottom of their Back stack. While
///   it is still the top screen, a browser Back leaves the app the way it would
///   leave any web page ([didPopRoute] runs before the app's Navigator because
///   [install] registers it before `runApp`). In-app back buttons call the
///   Navigator directly and are unaffected.
/// * The address bar describes the visible entity. Entity screens [claim] their
///   URL while they are the top screen; [UrlCoherenceObserver] reports the
///   topmost visible claim, replacing the current entry (never adding one).
class PublicEntryNavigation extends ChangeNotifier with WidgetsBindingObserver {
  PublicEntryNavigation._();

  static final PublicEntryNavigation instance = PublicEntryNavigation._();

  @visibleForTesting
  Uri? browserUriForTesting;

  Uri get browserUri => browserUriForTesting ?? Uri.base;

  /// Whether a browser path is the canonical entry path, allowing one final
  /// slash on the browser URL while keeping the canonical path slashless.
  static bool matchesEntryPath({
    required String? canonicalPath,
    required String? browserPath,
  }) =>
      canonicalPath != null &&
      canonicalPath.isNotEmpty &&
      !canonicalPath.endsWith('/') &&
      browserPath != null &&
      (browserPath == canonicalPath || browserPath == '$canonicalPath/');

  static bool _installed = false;

  /// Registers the Back handler. Call once before `runApp` so it is offered the
  /// browser Back before the app's Navigator. A no-op off the web.
  static void install() {
    if (!kIsWeb || _installed) return;
    _installed = true;
    WidgetsBinding.instance.addObserver(instance);
  }

  final List<_EntityClaim> _claims = <_EntityClaim>[];
  _Entry? _entry;
  _Entry? _shellReturn;
  String? _startupBrowserRoute;
  bool _entryWasClaimed = false;
  bool _exitAttempted = false;
  bool _entryShellSeen = false;
  bool _replaceNextAddress = false;
  ShellRouteNavigation? _shellRouteNavigation;

  final List<_PageAddress> _pages = <_PageAddress>[];
  final List<_BackStep> _backSteps = <_BackStep>[];

  /// The place the shell shows, by name. The places share one address, so the
  /// browser entry remembers it for a reload. `first` is the place Back
  /// returns to in the end; null before the visitor's first touch. `below` is
  /// the place under one that lies over another (the own profile on desktop).
  ShellPlaceNames? shellPlace;
  ShellPlaceNames? _reloadedPlace;

  /// [shellPlace] as it is written into the browser entry.
  Map<String, Object?> get shellPlaceState => <String, Object?>{
        if (shellPlace case final place?) ...<String, Object?>{
          'place': place.name,
          if (place.first != null) 'firstPlace': place.first,
          if (place.below != null) 'belowPlace': place.below,
        },
      };

  /// Keeps the place a reloaded browser entry was written with.
  void rememberReloadedPlace(Object? entryState) {
    _reloadedPlace = null;
    if (entryState is! Map) return;
    final name = entryState['place'],
        first = entryState['firstPlace'],
        below = entryState['belowPlace'];
    if (name is! String) return;
    _reloadedPlace = (
      name: name,
      first: first is String ? first : null,
      below: below is String ? below : null,
    );
  }

  /// Opens a place of the shell on screen by its name, for the browser's
  /// Forward. The shell that is laid out sets it.
  void Function(String name)? openShellPlace;

  /// The place a reloaded entry stood on, once.
  ShellPlaceNames? takeReloadedPlace() {
    final place = _reloadedPlace;
    _reloadedPlace = null;
    return place;
  }

  /// Something a page opens inside itself that Back closes first (a panel over
  /// the map, a settings page over its list) and that has no address of its
  /// own. The browser gets one step for it, so its Back closes it too.
  /// Tell a change with [visibilityChanged]. [takesBack] is for a page that
  /// answers Back itself through a `PopScope`: every scope of a route hears a
  /// Back, so the others ask [backIsTakenOn] and stay quiet.
  Object claimBackStep(
    Route<dynamic>? claimedOn,
    bool Function() isOpen, {
    bool Function()? takesBack,
  }) {
    // A page taken away without closing its steps leaves none behind.
    _backSteps.removeWhere((step) => switch (step.route) {
          final route? when !identical(route, claimedOn) =>
            step.wasActive && !route.isActive,
          _ => false,
        });
    final step = _BackStep(claimedOn, isOpen, takesBack);
    _backSteps.add(step);
    return step;
  }

  /// A shell that goes away takes its place and its way of opening one along,
  /// unless another shell has already put its own there.
  void releaseShellPlace(void Function(String name) opener) {
    if (openShellPlace != opener) return;
    openShellPlace = null;
    shellPlace = null;
  }

  void releaseBackStep(Object? token) {
    if (_backSteps.remove(token)) notifyListeners();
  }

  /// How many such steps stand open on [route].
  int openBackStepsOn(Route<dynamic> route) => _backSteps
      .where((step) => identical(step.route, route) && step.isOpen())
      .length;

  bool backIsTakenOn(Route<dynamic>? route) => _backSteps.any((step) =>
      identical(step.route, route) && (step.takesBack?.call() ?? false));

  /// The route whose screen names the address now: a record or a page that
  /// claimed it. Null while the address is only a route's name.
  Route<dynamic>? get visibleAddressRoute =>
      _topVisibleClaim?.route ??
      (_topPage?.address() == null ? null : _topPage?.route);

  /// How many pages without an address of their own the shell shows over the
  /// screen that names the address. Null while that is only a route's name.
  int? get pagesOverAddress =>
      _topVisibleClaim?.pagesAbove ?? (visibleAddressRoute == null ? null : 0);

  /// A page's own address while it is the page on screen, where it shows more
  /// than its route names (an open thread in Messages). [restore] is asked
  /// first when the browser goes to an address, so the page stays as it is.
  Object claimPageAddress(
    BuildContext context, {
    required String? Function() address,
    required bool Function(Uri uri) restore,
  }) {
    final page =
        _PageAddress(ModalRoute.of(context), context, address, restore);
    _pages.add(page);
    return page;
  }

  void releasePageAddress(Object? token) {
    if (_pages.remove(token)) notifyListeners();
  }

  _PageAddress? get _topPage {
    for (var i = _pages.length - 1; i >= 0; i--) {
      if (_pages[i].isVisible) return _pages[i];
    }
    return null;
  }

  String? get visiblePageAddress => _topPage?.address();

  /// Whether the page on screen showed [uri] itself.
  bool restorePageAddress(Uri uri) => _topPage?.restore(uri) ?? false;

  /// How the app leaves the page; replaced in tests.
  @visibleForTesting
  Future<void> Function() exitApp = SystemNavigator.pop;

  /// The clock that dates claims and the startup snapshot's expiry; replaced in tests.
  @visibleForTesting
  DateTime Function() clock = DateTime.now;

  /// The current time as [clock] reports it.
  DateTime get now => clock();

  /// Frozen launch URL shared with the web Router's initial route provider.
  /// It is read without consuming it; initial-route generation consumes it once.
  String? get startupBrowserRoute => _startupBrowserRoute;

  /// Captures the browser URL before Flutter's route-information normalization
  /// can drop a fragment from its initial Navigator route. Consume this once
  /// during initial-route generation; later in-app entries must own their own
  /// query and fragment values.
  void captureStartupBrowserRoute(Uri uri) {
    _startupBrowserRoute ??= Uri(
      path: uri.path,
      query: uri.hasQuery ? uri.query : null,
      fragment: uri.hasFragment ? uri.fragment : null,
    ).toString();
  }

  /// Returns the frozen launch URL only for the same initial path, and always
  /// clears it so it can never leak onto a later entity navigation.
  String? takeStartupBrowserRouteFor(String path) {
    final route = _startupBrowserRoute;
    _startupBrowserRoute = null;
    if (route == null || Uri.tryParse(route)?.path != path) return null;
    return route;
  }

  /// Whether the public entry still names [entityId]. It stops doing so when its
  /// screen has left for good (the entry is retired) or another entity opened.
  bool entryOwns(String entityId) => _entry?.entityId == entityId.trim();

  /// Records the entity a canonical public URL opened, with the exact browser
  /// route (query and fragment kept) that address it.
  void setEntry({
    required ShareEntityType type,
    required String entityId,
    required String browserRoute,
    required String shellRoute,
  }) {
    final id = entityId.trim();
    if (id.isEmpty ||
        browserRoute.trim().isEmpty ||
        shellRoute.trim().isEmpty) {
      return;
    }
    final current = _entry;
    if (current != null &&
        current.matches(type, id) &&
        current.browserRoute == browserRoute &&
        current.shellRoute == shellRoute) {
      // The same entry seeded again: the browser history restored its page
      // while the screen that showed it is still being torn down. The entry
      // waits for the restored screen's claim, so that teardown must not
      // retire it.
      _entryWasClaimed = false;
      _exitAttempted = false;
      return;
    }
    if (current != null && !current.matches(type, id)) {
      // A new provider seed owns the entry now. Dispose its prior entity's URL
      // claims immediately; the old widgets may take another frame to leave.
      _claims.removeWhere(
        (claim) => current.matches(claim.type, claim.entityId),
      );
    }
    _entry = _Entry(type, id, browserRoute, shellRoute);
    _entryShellSeen = false;
    _shellReturn = null;
    _entryWasClaimed = false;
    _exitAttempted = false;
    notifyListeners();
  }

  /// Claims the address bar for [type]/[entityId] while [context]'s route is
  /// current and [isShowing] (if given) holds. Returns a token for [release].
  ///
  /// [pagesAbove] counts the pages the desktop shell shows over the entity: a
  /// page with an address of its own then names the bar, any other leaves it to
  /// the entity and is one step above it.
  ///
  /// [localizedPath] builds the entity's canonical path in the app language.
  /// The entry entity keeps its original query and fragment when the locale
  /// changes.
  Object claim(
    BuildContext context, {
    required ShareEntityType type,
    required String entityId,
    required String Function(String languageCode) localizedPath,
    Object? shellItemIdentity,
    bool Function()? isShowing,
    int Function()? pagesAbove,
  }) {
    final languageCode = Localizations.maybeLocaleOf(context)?.languageCode;
    final entry = _entry;
    final claim = _EntityClaim(
      type: type,
      entityId: entityId.trim(),
      route: ModalRoute.of(context),
      element: context,
      defaultUrl: localizedPath(languageCode == 'sl' ? 'sl' : 'en'),
      isShowing: isShowing,
      shellItemIdentity: shellItemIdentity,
      countPagesAbove: pagesAbove,
    );
    var shellItemJustSet = false;
    if (entry != null && entry.matches(type, claim.entityId)) {
      if (entry.shellItemIdentity == null && shellItemIdentity != null) {
        entry.shellItemIdentity = shellItemIdentity;
        shellItemJustSet = true;
      }
      final hasOtherMountedClaim = _claims.any(
        (other) =>
            other.element.mounted && entry.matches(other.type, other.entityId),
      );
      if (!hasOtherMountedClaim || shellItemJustSet) {
        entry.route = claim.route ?? entry.route;
      }
    }
    // The visitor is now looking at a different entity while the entry they
    // arrived on was never shown (it failed to resolve, or needs a sign-in):
    // that entry can no longer pin its address.
    _abandonUnclaimedEntryUnless(
        (entry) => entry.matches(type, claim.entityId));
    _claims.add(claim);
    notifyListeners();
    return claim;
  }

  /// Releases a [claim] when its screen leaves the tree. Null is ignored.
  void release(Object? token, {bool retireEntryIfUnused = false}) {
    if (token is! _EntityClaim) return;
    if (!_claims.remove(token)) return;
    if (retireEntryIfUnused &&
        token.shellItemIdentity == null &&
        _entry?.matches(token.type, token.entityId) == true) {
      final retiringEntry = _entry;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        final entry = _entry;
        if (entry == null || !identical(entry, retiringEntry)) return;
        if (_claims.any((claim) =>
            claim.element.mounted &&
            entry.matches(claim.type, claim.entityId))) {
          return;
        }
        if (!_entryWasClaimed) return;
        _shellReturn = entry;
        _entry = null;
        _entryWasClaimed = false;
        notifyListeners();
      });
      SchedulerBinding.instance.ensureVisualUpdate();
    }
    notifyListeners();
  }

  /// Retires a public entry when its owning shell item leaves the stack.
  void retireShellItem(Object identity) {
    final entry = _entry;
    if (entry == null || !identical(entry.shellItemIdentity, identity)) return;
    _retireEntry(entry);
  }

  /// A responsive shell going away leaves the entry available to its new shell.
  void forgetShellItem(Object identity) {
    final entry = _entry;
    if (entry != null && identical(entry.shellItemIdentity, identity)) {
      entry.shellItemIdentity = null;
    }
  }

  void _retireEntry(_Entry entry) {
    if (!identical(_entry, entry)) return;
    _shellReturn = entry;
    _entry = null;
    _entryWasClaimed = false;
    _exitAttempted = false;
    notifyListeners();
  }

  /// Re-evaluates claims after a visibility input outside the route stack
  /// (for example a map selection) changed.
  void visibilityChanged() => notifyListeners();

  /// Tells that a page, dialog or sheet came or went. Kept apart from this
  /// notifier's own listeners: the address follows those, and a sheet over a
  /// shared record must never move the address.
  final RouteStackSignal routeStack = RouteStackSignal();

  /// Records a desktop-shell navigation direction for the URL observer.
  void recordShellRouteNavigation(ShellRouteNavigation navigation) {
    _shellRouteNavigation = navigation;
    notifyListeners();
  }

  /// Consumes the latest shell transition once.
  ShellRouteNavigation? takeShellRouteNavigation() {
    final navigation = _shellRouteNavigation;
    _shellRouteNavigation = null;
    return navigation;
  }

  _EntityClaim? get _topVisibleClaim {
    _EntityClaim? nearest;
    for (final claim in _claims.reversed) {
      if (!claim.isVisible) continue;
      if (claim.pagesAbove == 0) return claim;
      if (nearest == null || claim.pagesAbove < nearest.pagesAbove) {
        nearest = claim;
      }
    }
    return _topPage?.address() == null ? nearest : null;
  }

  /// The URL of the entity screen the visitor is looking at, or of the one
  /// beneath a page without an address. Null when no entity names the address.
  String? get visibleEntityUrl {
    final claim = _topVisibleClaim;
    if (claim == null) return null;
    final entry = _entry;
    if (entry != null && entry.matches(claim.type, claim.entityId)) {
      final firstClaim = !_entryWasClaimed;
      _entryWasClaimed = true;
      entry.heldAddress = null;
      final original = Uri.tryParse(entry.browserRoute);
      final localized = Uri.tryParse(claim.defaultUrl);
      if (original == null ||
          localized == null ||
          PublicEntryNavigation.matchesEntryPath(
            canonicalPath: localized.path,
            browserPath: original.path,
          )) {
        return entry.browserRoute;
      }
      // Canonicalizing a share URL keeps the incoming
      // browser entry instead of inserting a second history step.
      if (firstClaim) _replaceNextAddress = true;
      return localized
          .replace(
            query: original.hasQuery ? original.query : null,
            fragment: original.hasFragment ? original.fragment : null,
          )
          .toString();
    }
    final shellReturn = _shellReturn;
    if (_exitAttempted &&
        shellReturn != null &&
        shellReturn.matches(claim.type, claim.entityId)) {
      return shellReturn.browserRoute;
    }
    return claim.defaultUrl;
  }

  /// The path of the public entry while it is what the visitor is on: its
  /// screen is the top one, or it has not painted yet. Null once another page
  /// or record is on top, or the record is shown at its address in the other
  /// language. Reading it changes nothing.
  String? get shownEntryPath {
    final entry = _entry;
    if (entry == null) return null;
    final path = Uri.tryParse(entry.browserRoute)?.path;
    final claim = _topVisibleClaim;
    if (claim == null || claim.pagesAbove > 0) {
      final hasOpened = _entryWasClaimed ||
          _claims.any((claim) => entry.matches(claim.type, claim.entityId));
      return hasOpened ? null : path;
    }
    return entry.matches(claim.type, claim.entityId) &&
            PublicEntryNavigation.matchesEntryPath(
              canonicalPath: Uri.tryParse(claim.defaultUrl)?.path,
              browserPath: path,
            )
        ? path
        : null;
  }

  /// Keeps the original address while its exact entry has not painted yet.
  /// This prevents the shell's internal route from replacing a canonical URL
  /// while data is still loading and the readiness wrapper is not mounted.
  String? get pendingEntryUrl => _entry != null && !_entryWasClaimed
      ? _entry!.heldAddress ?? _entry!.browserRoute
      : null;

  /// The entry's page is leaving this layout and opens again in the other one:
  /// until it has, the address stays what it is.
  void holdEntry() {
    _entry?.heldAddress = visibleEntityUrl;
    _entryWasClaimed = false;
  }

  /// The held entry does not open again after all.
  void letEntryGo() {
    if (_entry == null || _entryWasClaimed) return;
    _entryWasClaimed = true;
    notifyListeners();
  }

  /// Returns the shell route beneath a completed public entry when the shell's
  /// Navigator route still carries the entry's canonical name.
  String? underlyingShellRouteFor(String? currentRoute) {
    final entry = _entry;
    final shellReturn = _shellReturn;
    if (_topVisibleClaim != null) return null;
    if (entry != null && !_entryWasClaimed) return null;
    final routeOwner = entry ?? shellReturn;
    if (routeOwner == null) {
      return null;
    }
    final routePath = Uri.tryParse(currentRoute ?? '')?.path;
    final entryPath = Uri.tryParse(routeOwner.browserRoute)?.path;
    if (routePath == null || routePath != entryPath) return null;
    return routeOwner.shellRoute;
  }

  /// Whether the entity the visitor arrived on is still the top screen.
  bool get entryIsTop {
    final entry = _entry;
    final claim = _topVisibleClaim;
    return entry != null &&
        !_exitAttempted &&
        claim != null &&
        claim.pagesAbove == 0 &&
        entry.matches(claim.type, claim.entityId);
  }

  /// Whether the named route for the exact public entry is the current route,
  /// including the short interval before its entity screen has claimed it.
  bool get entryRouteIsTop {
    final entry = _entry;
    final route = entry?.route;
    return entry != null &&
        !_exitAttempted &&
        route != null &&
        route.isCurrent &&
        route.settings.name == entry.browserRoute;
  }

  /// Whether the original public entry route still exists anywhere in the
  /// Navigator, including while another page, sheet or dialog covers it.
  bool get entryRouteIsActive {
    final entry = _entry;
    final route = entry?.route;
    return entry != null &&
        route != null &&
        route.isActive &&
        route.settings.name == entry.browserRoute;
  }

  /// Whether a deferred resize handoff may resume after a cover leaves.
  bool shouldResumeDesktopHandoff({
    required bool waitingForTop,
    required bool isDesktopLayout,
    required bool addressStillNamesEntry,
  }) =>
      waitingForTop &&
      isDesktopLayout &&
      addressStillNamesEntry &&
      entryRouteIsTop;

  /// Associates the named Navigator route before its entity screen builds.
  void trackEntryRoute(Route<dynamic> route) {
    final entry = _entry;
    if (entry != null && route.settings.name == entry.browserRoute) {
      entry.route = route;
    }
  }

  /// Removes the exact named route that currently presents the public entry,
  /// keeping the entry pending so the desktop shell can claim its address
  /// while it opens the same record inside the shell.
  bool removeTopEntryRoute({
    required ShareEntityType type,
    required String entityId,
    required String entryPath,
    required bool addressStillNamesEntry,
  }) {
    final entry = _entry;
    final claim = _topVisibleClaim;
    if (entry != null &&
        claim != null &&
        !entry.matches(claim.type, claim.entityId)) {
      return false;
    }
    final route = claim?.route ?? entry?.route;
    if (entry == null ||
        route is! PageRoute<dynamic> ||
        !route.isCurrent ||
        route.settings.name != entry.browserRoute ||
        route.navigator == null ||
        !entry.matches(type, entityId.trim()) ||
        (claim != null && !entry.matches(claim.type, claim.entityId)) ||
        !PublicEntryNavigation.matchesEntryPath(
          canonicalPath: entryPath,
          browserPath: Uri.tryParse(entry.browserRoute)?.path,
        ) ||
        !addressStillNamesEntry) {
      return false;
    }

    // Keep the entry alive while this route releases its claim. The desktop
    // screen will claim it after the shell dispatch below.
    holdEntry();
    route.navigator!.removeRoute(route);
    return true;
  }

  /// Account gates a public entry can hand off to before its shell appears
  /// (AppInitializer's sign-in redirect for an account-only entity).
  static const Set<String> _accountGatePaths = <String>{
    '/sign-in',
    '/register'
  };

  /// Called when a named page route is pushed. A pending entry that was never
  /// shown (its entity failed to load, or a sign-in page took its place) must
  /// not keep pinning its address once the visitor reaches a page that is
  /// neither the entry itself nor the shell beneath it. Pages pushed before the
  /// entry's shell has appeared are startup plumbing and never count, except
  /// the account gate: a sign-in page that replaces the startup route is what
  /// the visitor sees, so the address must follow it. The return target travels
  /// in that page's arguments.
  void pageOpened(String? routeName) {
    final entry = _entry;
    final path = Uri.tryParse(routeName?.trim() ?? '')?.path;
    if (entry == null || path == null || path.isEmpty || path == '/') return;
    if (path == Uri.tryParse(entry.shellRoute)?.path) {
      _entryShellSeen = true;
      return;
    }
    if (!_entryShellSeen && !_accountGatePaths.contains(path)) return;
    _abandonUnclaimedEntryUnless((entry) {
      return path == Uri.tryParse(entry.browserRoute)?.path;
    });
  }

  void _abandonUnclaimedEntryUnless(bool Function(_Entry entry) keep) {
    final entry = _entry;
    if (entry == null || _entryWasClaimed || keep(entry)) return;
    if (_claims.any((c) => entry.matches(c.type, c.entityId))) return;
    _shellReturn = entry;
    _entry = null;
    _exitAttempted = false;
    notifyListeners();
  }

  /// True once after an entry that never showed was dropped because its entity
  /// could not be resolved (nothing the visitor did). The address correction
  /// that follows must replace the history entry, never add one: Back would
  /// otherwise return to the invalid address and trap the visitor.
  bool takeReplaceNextAddress() {
    final value = _replaceNextAddress;
    _replaceNextAddress = false;
    return value;
  }

  /// The entry's entity could not be resolved (for example an unknown marker):
  /// drop it so it stops pinning its address.
  void entryUnresolved(ShareEntityType type, String entityId) {
    final entry = _entry;
    if (entry == null || !entry.matches(type, entityId.trim())) return;
    if (_entryWasClaimed) return;
    _replaceNextAddress = true;
    abandonEntry(type, entityId);
  }

  /// Drops the startup entry when a map selection replaces that marker in the
  /// map's single selection slot. Ordinary detail routes keep their entry claim
  /// mounted underneath, so they do not call this method.
  void abandonEntry(ShareEntityType type, String entityId) {
    final entry = _entry;
    if (entry == null || !entry.matches(type, entityId.trim())) return;
    _shellReturn = entry;
    _entry = null;
    _entryWasClaimed = false;
    _exitAttempted = false;
    notifyListeners();
  }

  @override
  Future<bool> didPopRoute() async {
    if (!entryIsTop) return false;
    // One exit: if leaving is refused, later Backs behave normally in-app.
    _exitAttempted = true;
    _shellReturn = _entry;
    await exitApp();
    return true;
  }

  @visibleForTesting
  void resetForTest() {
    clock = DateTime.now;
    _claims.clear();
    _pages.clear();
    _backSteps.clear();
    shellPlace = null;
    openShellPlace = null;
    _reloadedPlace = null;
    _entry = null;
    _shellReturn = null;
    _startupBrowserRoute = null;
    _entryWasClaimed = false;
    _exitAttempted = false;
    _entryShellSeen = false;
    _replaceNextAddress = false;
    _shellRouteNavigation = null;
    browserUriForTesting = null;
    exitApp = SystemNavigator.pop;
  }
}

/// See [PublicEntryNavigation.routeStack].
class RouteStackSignal extends ChangeNotifier {
  void changed() => notifyListeners();
}

class _Entry {
  _Entry(this.type, this.entityId, this.browserRoute, this.shellRoute);

  final ShareEntityType type;
  final String entityId;
  final String browserRoute;
  final String shellRoute;
  Object? shellItemIdentity;
  Route<dynamic>? route;

  /// The address shown when the page left one layout for the other, which may
  /// be the one in the other language. Until the page is back it stays.
  String? heldAddress;

  bool matches(ShareEntityType candidateType, String candidateId) =>
      candidateType == type && candidateId == entityId;
}

/// The names of the place on screen, the first one and the one beneath.
typedef ShellPlaceNames = ({String name, String? first, String? below});

class _BackStep {
  _BackStep(this.route, this.isOpen, [this.takesBack])
      : wasActive = route?.isActive ?? false;

  final Route<dynamic>? route;
  final bool Function() isOpen;
  final bool Function()? takesBack;

  /// The route stood in a Navigator when the step was claimed.
  final bool wasActive;
}

/// A [LocalHistoryEntry] the browser's Back knows about as well.
class BackStepEntry extends LocalHistoryEntry {
  BackStepEntry._({super.onRemove, super.impliesAppBarDismissal});

  /// Opens the step on [route]. [onRemove] runs once, however it closes.
  factory BackStepEntry.open(
    ModalRoute<dynamic> route, {
    required void Function(BackStepEntry entry) onRemove,
    bool impliesAppBarDismissal = true,
  }) {
    final navigation = PublicEntryNavigation.instance;
    Object? token;
    late final BackStepEntry entry;
    entry = BackStepEntry._(
      impliesAppBarDismissal: impliesAppBarDismissal,
      onRemove: () {
        navigation.releaseBackStep(token);
        onRemove(entry);
      },
    );
    token = navigation.claimBackStep(route, () => route.isActive);
    route.addLocalHistoryEntry(entry);
    navigation.visibilityChanged();
    return entry;
  }
}

class _PageAddress {
  _PageAddress(this.route, this.element, this.address, this.restore);

  final ModalRoute<dynamic>? route;
  final BuildContext element;
  final String? Function() address;
  final bool Function(Uri uri) restore;

  bool get isVisible => element.mounted && (route?.isCurrent ?? true);
}

class _EntityClaim {
  _EntityClaim({
    required this.type,
    required this.entityId,
    required this.route,
    required this.element,
    required this.defaultUrl,
    required this.isShowing,
    required this.shellItemIdentity,
    required this.countPagesAbove,
  });

  final ShareEntityType type;
  final String entityId;
  final ModalRoute<dynamic>? route;
  final BuildContext element;
  final String defaultUrl;
  final bool Function()? isShowing;
  final Object? shellItemIdentity;
  final int Function()? countPagesAbove;

  /// The shell's pages over this one; only a mounted claim is asked.
  int get pagesAbove => countPagesAbove?.call() ?? 0;

  /// Mounted, on the current route (a covered mobile route is not current),
  /// and still showing this entity. A desktop sub-screen may lie under others.
  bool get isVisible =>
      element.mounted &&
      (route?.isCurrent ?? true) &&
      (isShowing?.call() ?? true);
}
