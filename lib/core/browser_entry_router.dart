import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/config.dart';
import '../features/map/session/kubus_map_session_memory.dart';
import '../services/share/share_deep_link_parser.dart';
import '../services/share/share_types.dart';
import 'shell_routes.dart';

/// The place of the shell in an entry's state, by names only.
Map<String, Object?>? _statePlace(Object? state) {
  if (state is! Map || state['place'] is! String) return null;
  return <String, Object?>{
    for (final key in const ['place', 'firstPlace', 'belowPlace'])
      if (state[key] is String) key: state[key],
  };
}

/// Flutter's web engine stores each Router entry as `{serialCount, state}` in
/// the browser history, and a reload hands that wrapper back as the entry's
/// `history.state`. The entry's own state is the inner map. Popstate reports
/// arrive already unwrapped, so this is idempotent.
Object? unwrapEngineHistoryState(Object? state) {
  if (state is Map && state.containsKey('serialCount')) return state['state'];
  return state;
}

/// The URL describes the visible page; [shellRoute] describes the app surface
/// that owns it. The other fields are a serializable summary of a public entity
/// or map selection, so browser history can restore the same app state.
@immutable
class BrowserEntryRoute {
  const BrowserEntryRoute({
    required this.visibleUri,
    required this.shellRoute,
    this.entityType,
    this.entityId,
    this.markerId,
    this.latitude,
    this.longitude,
    this.zoom,
    this.historyIndex,
    this.historyBack,
    this.desktopShell = false,
    this.step = 0,
    this.placeState,
  });

  factory BrowserEntryRoute.fromUri(
    Uri uri, {
    Object? historyState,
    String? fallbackShellRoute,
  }) {
    final destination = AppDestination.resolve(uri);
    if (!AppConfig.allowsDestination(destination)) {
      return BrowserEntryRoute(
          visibleUri: Uri(path: '/'), shellRoute: ShellRoutes.main);
    }
    final normalized = uri.path.isEmpty ? uri.replace(path: '/') : uri;
    final target = destination.entity;
    final intent = destination.uri.path == '/map'
        ? const ShareDeepLinkCodec().parseIntent(destination.uri)
        : null;
    final entryState = unwrapEngineHistoryState(historyState);
    final serializedShell = _stateString(entryState, 'shellRoute');
    final shellRoute = _shellRouteFor(
      normalized,
      target: target,
      intent: intent,
      serializedShell: serializedShell,
      fallbackShellRoute: fallbackShellRoute,
    );

    return BrowserEntryRoute(
      visibleUri: normalized,
      shellRoute: shellRoute,
      entityType: target?.type.analyticsTargetType ??
          (intent?.type == AppRouteIntentType.map ? 'map' : null),
      entityId: target?.id,
      markerId: target?.type == ShareEntityType.marker ? target!.id : null,
      latitude: intent?.lat,
      longitude: intent?.lng,
      zoom: intent?.zoom,
      historyIndex: _stateInt(entryState, 'historyIndex'),
      historyBack: _stateUri(entryState, 'historyBack'),
      step: _stateInt(entryState, 'step') ?? 0,
      placeState: _statePlace(entryState),
      // Selecting a marker and returning to it from a detail both show the
      // same main map. Only a detail can have a separate shell presentation.
      desktopShell: target?.type != ShareEntityType.marker &&
          intent?.type != AppRouteIntentType.map &&
          entryState is Map &&
          entryState['desktopShell'] == true,
    );
  }

  final Uri visibleUri;
  final String shellRoute;
  final String? entityType;
  final String? entityId;
  final String? markerId;
  final double? latitude;
  final double? longitude;
  final double? zoom;

  /// Position of this entry among the entries this page created, as recorded
  /// by [BrowserHistoryMirror]. Not part of the route's identity.
  final int? historyIndex;

  /// The address of the entry directly below this one, when this page recorded
  /// it. A reload keeps the browser's entries and this state, so it tells the
  /// reloaded page which entry an in-app Back should step to. Not identity.
  final Uri? historyBack;

  /// Whether this entry was presented as a regular desktop shell sub-screen.
  final bool desktopShell;

  /// How many things without an address of their own (a sheet, a menu, a
  /// settings page) stood open above the page when this entry was made.
  final int step;

  /// The place of the shell this entry was written on, as
  /// `PublicEntryNavigation.shellPlaceState` wrote it. Not identity: the
  /// places share one address, and [step] tells them apart.
  final Map<String, Object?>? placeState;

  String? get place => placeState?['place'] as String?;

  Map<String, Object?> toHistoryState() => <String, Object?>{
        'version': 1,
        'visibleUri': visibleUri.toString(),
        'shellRoute': shellRoute,
        if (step > 0) 'step': step,
        if (desktopShell) 'desktopShell': true,
        if (entityType != null) 'entityType': entityType,
        if (entityId != null) 'entityId': entityId,
        if (markerId != null) 'markerId': markerId,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        if (zoom != null) 'zoom': zoom,
      };

  RouteInformation toRouteInformation() => RouteInformation(
        uri: visibleUri,
        state: toHistoryState(),
      );

  BrowserEntryRoute withVisibleUri(Uri uri,
          {bool desktopShell = false, int step = 0}) =>
      BrowserEntryRoute.fromUri(
        uri,
        historyState: {'desktopShell': desktopShell, 'step': step},
        fallbackShellRoute: shellRoute,
      );

  BrowserEntryRoute withStep(int step) => BrowserEntryRoute(
        visibleUri: visibleUri,
        shellRoute: shellRoute,
        entityType: entityType,
        entityId: entityId,
        markerId: markerId,
        latitude: latitude,
        longitude: longitude,
        zoom: zoom,
        desktopShell: desktopShell,
        step: step,
      );

  static String _shellRouteFor(
    Uri uri, {
    required ShareDeepLinkTarget? target,
    required AppRouteIntent? intent,
    required String? serializedShell,
    required String? fallbackShellRoute,
  }) {
    if (target != null) return ShellRoutes.internalShellEntryForTarget(target);
    if (intent?.type == AppRouteIntentType.map) return ShellRoutes.map;
    if (ShellRoutes.initializerWrapped.contains(uri.path)) return uri.path;
    if (_isSupportedShellRoute(serializedShell)) return serializedShell!;
    if (_isSupportedShellRoute(fallbackShellRoute)) {
      return fallbackShellRoute!;
    }
    return ShellRoutes.resolvePreferredShellRoute(uri.path);
  }

  static bool _isSupportedShellRoute(String? route) =>
      route == ShellRoutes.main ||
      route == ShellRoutes.map ||
      route == ShellRoutes.community ||
      route == ShellRoutes.analytics;

  static int? _stateInt(Object? state, String key) {
    if (state is! Map) return null;
    final value = state[key];
    return value is int ? value : null;
  }

  static Uri? _stateUri(Object? state, String key) {
    final value = _stateString(state, key);
    return value == null ? null : Uri.tryParse(value);
  }

  static String? _stateString(Object? state, String key) {
    if (state is! Map) return null;
    final value = state[key];
    if (value is! String) return null;
    return value;
  }

  @override
  bool operator ==(Object other) =>
      other is BrowserEntryRoute &&
      visibleUri.toString() == other.visibleUri.toString() &&
      shellRoute == other.shellRoute &&
      entityType == other.entityType &&
      entityId == other.entityId &&
      markerId == other.markerId &&
      latitude == other.latitude &&
      longitude == other.longitude &&
      zoom == other.zoom &&
      desktopShell == other.desktopShell &&
      step == other.step;

  @override
  int get hashCode => Object.hash(
        visibleUri.toString(),
        shellRoute,
        entityType,
        entityId,
        markerId,
        latitude,
        longitude,
        zoom,
        desktopShell,
        step,
      );
}

class BrowserEntryRouteInformationParser
    extends RouteInformationParser<BrowserEntryRoute> {
  const BrowserEntryRouteInformationParser();

  @override
  Future<BrowserEntryRoute> parseRouteInformation(
    RouteInformation routeInformation,
  ) =>
      SynchronousFuture<BrowserEntryRoute>(
        BrowserEntryRoute.fromUri(
          routeInformation.uri,
          historyState: routeInformation.state,
        ),
      );

  @override
  RouteInformation restoreRouteInformation(BrowserEntryRoute configuration) =>
      configuration.toRouteInformation();
}

/// Initializes multi-entry browser history before building the root Navigator
/// and seeds the provider's engine comparison with the complete launch URI.
/// The replace reporting type is essential for startup query/fragment values:
/// they belong to the current external entry and must not create a duplicate.
class StartupBrowserRouteInformationProvider
    extends PlatformRouteInformationProvider {
  StartupBrowserRouteInformationProvider(
    BrowserEntryRoute initialRoute, {
    BrowserHistoryMirror? history,
    this.pageState,
  })  : history = history ?? BrowserHistoryMirror(),
        super(initialRouteInformation: initialRoute.toRouteInformation()) {
    // A reload keeps the browser's entries: start the mirror where the page
    // was, with the entry below it when this page recorded one.
    this.history.restore(
          initialRoute.visibleUri,
          below: initialRoute.historyBack,
          step: initialRoute.step,
          index: initialRoute.historyIndex,
        );
    routerReportsNewRouteInformation(
      initialRoute.toRouteInformation(),
      type: RouteInformationReportingType.neglect,
    );
  }

  /// The entries this page has created, kept in step with every engine report.
  final BrowserHistoryMirror history;

  /// What a reload needs beside the address, written into every entry.
  final Map<String, Object?> Function()? pageState;

  @override
  void routerReportsNewRouteInformation(
    RouteInformation routeInformation, {
    RouteInformationReportingType type = RouteInformationReportingType.none,
  }) {
    // Mirror exactly what the framework does with this report (see
    // PlatformRouteInformationProvider): none replaces only an identical
    // location, so this stays correct when several changes coalesce in a frame.
    final replace = switch (type) {
      RouteInformationReportingType.neglect => true,
      RouteInformationReportingType.navigate => false,
      RouteInformationReportingType.none => BrowserHistoryMirror.sameLocation(
          history.current, routeInformation.uri),
    };
    final state = routeInformation.state;
    final step = state is Map ? state['step'] : null;
    history.recordReport(routeInformation.uri,
        replace: replace, step: step is int ? step : 0);
    final below = history.below;
    super.routerReportsNewRouteInformation(
      RouteInformation(
        uri: routeInformation.uri,
        state: state is Map
            ? <Object?, Object?>{
                ...state,
                ...?pageState?.call(),
                'historyIndex': history.cursor,
                if (below != null) 'historyBack': below.toString(),
              }
            : state,
      ),
      type: type,
    );
  }
}

/// The entries this page has added to the browser history, in order, with the
/// one currently shown. The browser does not let a page inspect its history, so
/// this mirrors every report the Router makes. It lets an in-app Back step the
/// browser back to the entry below when that entry is the page being returned
/// to, instead of pushing a duplicate of it (history: Home, artwork, Home).
class BrowserHistoryMirror {
  final List<Uri> _uris = <Uri>[];

  /// The [BrowserEntryRoute.step] of each entry, in the same order.
  final List<int> _steps = <int>[];
  int _cursor = 0;

  /// Index of the current entry; also stored in each entry's history state.
  int get cursor => _cursor;

  Uri? get current => _uris.isEmpty ? null : _uris[_cursor];

  /// The entry directly below the current one, or null.
  Uri? get below => _cursor > 0 ? _uris[_cursor - 1] : null;

  /// Whether the entry below is the one a reload restored from the page's own
  /// history state, and no in-app push has moved past the current entry since.
  bool _restoredBelowUnused = false;

  /// Starts the mirror at the entry a (re)loaded page shows, seeding the entry
  /// below it when the page recorded one. Without that seed the first in-app
  /// Back would push a second copy of the page below. [index] is the entry's
  /// recorded position: the entries under it still carry theirs, so what this
  /// page no longer knows of them is kept as [_unknown].
  void restore(Uri current, {Uri? below, int step = 0, int? index}) {
    final under = below == null
        ? 0
        : index != null && index > 1 && index < 1000
            ? index - 1
            : 0;
    _uris
      ..clear()
      ..addAll(List<Uri>.filled(under, _unknown, growable: true))
      ..addAll(below == null ? <Uri>[current] : <Uri>[below, current]);
    _steps
      ..clear()
      ..addAll(List<int>.filled(under, 0, growable: true))
      ..addAll(below == null ? <int>[step] : <int>[max(0, step - 1), step]);
    _cursor = _uris.length - 1;
    _restoredBelowUnused = below != null;
  }

  static final Uri _unknown = Uri();

  /// Whether an in-app change the browser cannot step to may replace the
  /// current entry: true once, for a reloaded entry whose restored entry below
  /// is still unused. Taking it consumes it.
  bool takeRestoredBelow() {
    final unused = _restoredBelowUnused && below != null;
    _restoredBelowUnused = false;
    return unused;
  }

  /// Whether [a] and [b] are the same browser location (path, query, fragment).
  static bool sameLocation(Uri? a, Uri? b) {
    if (a == null || b == null) return false;
    if (a.path != b.path || a.fragment != b.fragment) return false;
    final left = a.queryParametersAll;
    final right = b.queryParametersAll;
    if (left.length != right.length) return false;
    for (final entry in left.entries) {
      final other = right[entry.key];
      if (other == null || other.length != entry.value.length) return false;
      final sortedLeft = List<String>.of(entry.value)..sort();
      final sortedRight = List<String>.of(other)..sort();
      for (var i = 0; i < sortedLeft.length; i++) {
        if (sortedLeft[i] != sortedRight[i]) return false;
      }
    }
    return true;
  }

  void recordReport(Uri uri, {required bool replace, int step = 0}) {
    if (_uris.isEmpty) {
      _uris.add(uri);
      _steps.add(step);
      _cursor = 0;
    } else if (replace) {
      _uris[_cursor] = uri;
      _steps[_cursor] = step;
    } else {
      _uris.removeRange(_cursor + 1, _uris.length);
      _steps.removeRange(_cursor + 1, _steps.length);
      _uris.add(uri);
      _steps.add(step);
      _cursor = _uris.length - 1;
      // The entry below is now the one this push left, not the restored entry.
      _restoredBelowUnused = false;
    }
  }

  /// How many entries down the page [uri] with [step] open steps stands, when
  /// only steps of the entries above it lie between. Null when it is not there.
  int? distanceBackTo(Uri uri, int step) {
    for (var i = _cursor - 1; i >= 0; i--) {
      if (sameLocation(_uris[i], uri) && _steps[i] == step) return _cursor - i;
      // Past the first entry of the page it stands on, only the next page.
      if (_steps[i] == 0 && _cursor - i > 1) return null;
    }
    return null;
  }

  /// The step of the entry below, when it is one of the page [uri] too.
  int? stepBelowOn(Uri uri) => canStepBackTo(uri) ? _steps[_cursor - 1] : null;

  /// How many of this page's own entries [index] lies below the current one;
  /// 0 when that is not known.
  int stepsDownTo(int? index, Uri uri) => index != null &&
          index >= 0 &&
          index < _cursor &&
          (identical(_uris[index], _unknown) || sameLocation(_uris[index], uri))
      ? _cursor - index
      : 0;

  /// Whether the entry directly below the current one shows [uri].
  bool canStepBackTo(Uri uri) =>
      _cursor > 0 && sameLocation(_uris[_cursor - 1], uri);

  /// The browser moved (Back, Forward, a link) to [uri], whose recorded
  /// position was [index]. When that position does not match what this page
  /// recorded, the mirror restarts at [uri], seeded with [below] (the entry the
  /// page recorded under it), so an in-app Back still steps instead of adding a
  /// duplicate of the entry below.
  void browserNavigated(Uri uri, int? index, {Uri? below, int step = 0}) {
    if (index != null &&
        index >= 0 &&
        index < _uris.length &&
        (identical(_uris[index], _unknown) ||
            sameLocation(_uris[index], uri))) {
      if (identical(_uris[index], _unknown)) _steps[index] = step;
      _uris[index] = uri;
      _cursor = index;
      if (index > 0 && below != null && identical(_uris[index - 1], _unknown)) {
        _uris[index - 1] = below;
        _steps[index - 1] = max(0, step - 1);
      }
      return;
    }
    if (sameLocation(current, uri)) return;
    restore(uri, below: below, step: step);
  }
}

typedef BrowserRouteRestore = void Function(
  BrowserEntryRoute configuration,
  NavigatorState navigator,
);

/// What stands open in the app without an address of its own, so the browser's
/// Back can close it the way the app's own Back does.
abstract interface class BrowserSteps {
  /// Steps open above the page the address names.
  int get openSteps;

  /// Steps of the last address that stay open under the page now on top.
  int get keptSteps;

  /// Everything Back could close, to see whether a Back closed anything.
  int get openCount;

  /// Whether the page on screen is [uri] with at most [steps] steps open.
  bool shows(Uri uri, int steps);

  /// Whether the page on top closes something of its own with this Back.
  bool get takesBack;

  /// Whether the page on top showed [uri] itself, being one of its addresses.
  bool showsAddress(Uri uri);

  /// Opens a place of the shell again, for a Forward to it.
  void openPlace(String name);

  /// Looks at the pages again, after the browser moved.
  void refresh();
}

/// Asks before a traversal replaces the pages on screen. Null when nothing
/// would be lost; otherwise whether the visitor leaves.
typedef BrowserLeaveQuestion = Future<bool>? Function();

/// Bridges the existing imperative root Navigator to the framework Router.
/// The nested Navigator remains the app's navigation owner, while this Router
/// exclusively owns browser route reporting and popstate restoration.
class BrowserEntryRouterDelegate extends RouterDelegate<BrowserEntryRoute>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<BrowserEntryRoute> {
  BrowserEntryRouterDelegate({
    required BrowserEntryRoute initialConfiguration,
    required this.onGenerateInitialRoutes,
    required this.onGenerateRoute,
    required this.observers,
    required this.restoreRoute,
    this.confirmLeave,
    this.history,
    this.stepBrowserBack,
    this.steps,
    this.mayAddSteps,
    this.restoreCooldown = const Duration(milliseconds: 800),
    GlobalKey<NavigatorState>? navigatorKey,
  })  : navigatorKey = navigatorKey ?? GlobalKey<NavigatorState>(),
        _configuration = initialConfiguration,
        _shownRoute = initialConfiguration;

  @override
  final GlobalKey<NavigatorState> navigatorKey;
  final InitialRouteListFactory onGenerateInitialRoutes;
  final RouteFactory onGenerateRoute;
  final List<NavigatorObserver> observers;
  final BrowserRouteRestore restoreRoute;
  final BrowserLeaveQuestion? confirmLeave;

  /// Mirror of the browser entries this page created; with [stepBrowserBack]
  /// it lets an in-app Back move the browser back instead of adding an entry.
  final BrowserHistoryMirror? history;
  final void Function(int count)? stepBrowserBack;

  /// What is open without an address; null keeps such things out of history.
  final BrowserSteps? steps;

  /// Whether the visitor has touched the page. A browser skips entries a page
  /// added on its own, and a visitor who only looked must leave with one Back.
  final bool Function()? mayAddSteps;

  /// A page restored from the address needs its startup (providers, shell,
  /// entity) to run undisturbed: a second restore that lands while it is still
  /// starting can leave the shell showing instead of the entity the address
  /// names. History traversals arriving inside this window are coalesced and
  /// only the latest is restored once it has elapsed.
  final Duration restoreCooldown;

  Timer? _restoreCooldownTimer;
  BrowserEntryRoute? _deferredRestore;

  /// [confirmLeave] waits for its answer. The latest traversal stands in
  /// [_deferredRestore] meanwhile.
  bool _askingToLeave = false;
  bool _disposed = false;

  /// The address the browser shows: the latest traversal or visible report.
  BrowserEntryRoute _configuration;

  /// The page the Navigator shows. It trails [_configuration] while a restore
  /// is deferred, and it is what a traversal is compared against.
  BrowserEntryRoute _shownRoute;
  bool _restoringRoute = false;
  Uri? _expectedBackUri;
  Timer? _expectedBackTimer;

  /// Reports made while the browser is still on its way back; they run when it
  /// has arrived, because an entry added before that would be the one left.
  final List<VoidCallback> _afterExpectedBack = <VoidCallback>[];

  /// A browser Back is closing something in the app.
  bool _closing = false;

  /// Entries the browser still went back over, and where it stands, while
  /// [_closing]: a second quick Back closes the next thing.
  int _toClose = 0;
  BrowserEntryRoute? _closeTarget;

  /// The visitor went Forward to a step that is no longer open.
  bool _stepIsPast = false;

  /// [_stepIsPast] comes from a reload: what stood open is not open any more.
  bool _reloadedStep = false;

  /// The last visible address reported while a restore was deferred. It is
  /// replayed if the traversal that deferred the restore lands back on the page
  /// on screen, so an in-app change made meanwhile is not lost from the address.
  Uri? _droppedVisibleUri;
  bool _droppedDesktopShell = false;

  @override
  BrowserEntryRoute get currentConfiguration => _configuration;

  bool get isRestoringRoute => _restoringRoute;

  /// Called by the visibility observer when the existing Navigator or shell
  /// selects a different address. Router then decides whether to push or
  /// replace the browser entry from the route configuration.
  ///
  /// [replace] rewrites the current browser entry instead of adding one, for
  /// corrections the visitor did not navigate to.
  void reportVisibleUri(Uri uri,
      {bool replace = false, bool desktopShell = false}) {
    if (_restoringRoute || _closing) return;
    if (_waitsForBrowserBack(() =>
        reportVisibleUri(uri, replace: replace, desktopShell: desktopShell))) {
      return;
    }
    if (_deferredRestore != null) {
      // While a traversal waits out the cooldown, the address already names the
      // page the browser moved to. A report from the page still starting up
      // would overwrite that entry and the deferred restore would re-push it.
      _droppedVisibleUri = uri;
      _droppedDesktopShell = desktopShell;
      return;
    }
    final open = steps?.openSteps ?? 0;
    // The step the browser stands on has closed (a menu whose row opened this
    // page): the new address takes its place instead of lying above it.
    final standsOnClosedStep = _configuration.step > 0 &&
        (steps?.keptSteps ?? _configuration.step) < _configuration.step;
    if (standsOnClosedStep) replace = true;
    var next = _configuration.withVisibleUri(uri,
        desktopShell: desktopShell, step: open);
    if (replace &&
        _configuration.desktopShell &&
        next.entityType != null &&
        next.entityType == _configuration.entityType &&
        next.entityId == _configuration.entityId) {
      next = _configuration.withVisibleUri(uri, desktopShell: true, step: open);
    }
    _shownRoute = next;
    if (next == _configuration) return;
    _configuration = next;
    final context = navigatorKey.currentContext;
    if (replace && context != null && context.mounted) {
      Router.neglect(context, notifyListeners);
    } else {
      notifyListeners();
    }
  }

  /// Called when an in-app Back (a Navigator pop) made [uri] visible. When the
  /// browser entry below is that page, step the browser back to it so the
  /// history stays [.., Home] rather than gaining a second Home; otherwise it is
  /// an ordinary visible-address change.
  void reportVisibleBack(Uri uri, {bool desktopShell = false}) {
    // Same window as reportVisibleUri: the browser already names the page a
    // deferred restore will show, so this visible change must not reach it.
    if (_restoringRoute || _closing) return;
    if (_waitsForBrowserBack(
        () => reportVisibleBack(uri, desktopShell: desktopShell))) {
      return;
    }
    if (_deferredRestore != null) {
      _droppedVisibleUri = uri;
      _droppedDesktopShell = desktopShell;
      return;
    }
    final open = steps?.openSteps ?? 0;
    final next = _configuration.withVisibleUri(uri,
        desktopShell: desktopShell, step: open);
    if (next == _configuration) return;
    // A report repeated while the browser was on its way: it stands there now.
    // The entry of a page without an address does not name the shell, so the
    // two are never equal; a second step would leave that page behind.
    if (open == _configuration.step &&
        BrowserHistoryMirror.sameLocation(uri, _configuration.visibleUri)) {
      return;
    }
    final mirror = history;
    final step = stepBrowserBack;
    final distance = mirror == null
        ? null
        : mirror.distanceBackTo(uri, open) ??
            (mirror.canStepBackTo(uri) ? 1 : null);
    if (step == null || distance == null) {
      // The browser cannot step to [uri]. A reloaded entry keeps the app
      // history it was opened from as the entry below (its historyBack). When
      // the in-app Back returns to that entry's own shell, it replaces the
      // entry it leaves so it adds nothing. Any other visible change (a related
      // page opened forward, a marker, a cold external entry) is pushed, so the
      // entry it leaves stays in the browser history and Back still returns.
      final replace = mirror != null &&
          mirror.takeRestoredBelow() &&
          uri.path == _configuration.shellRoute;
      reportVisibleUri(uri, replace: replace, desktopShell: desktopShell);
      return;
    }
    _shownRoute = next;
    _configuration = next;
    _expectBrowserBack(uri, () => step(distance));
  }

  /// Called after every change of what is open: [count] things without an
  /// address stand above the page. Each new one adds a browser entry at the
  /// same address; closing it in the app takes the browser back over it.
  /// [address] is given when the browser stands on another page's address
  /// although this page is still open under a question.
  void reportSteps(String? address, int count) {
    if (_restoringRoute || _closing || _askingToLeave) return;
    if (_deferredRestore != null) return;
    if (_waitsForBrowserBack(() => steps?.refresh())) return;
    final page = address == null ? null : Uri.tryParse(address);
    if (page != null) return reportVisibleUri(page);
    final standing = _configuration.step;
    if (count == standing) {
      _stepIsPast = false;
      // One place of the shell after another: same step, other content.
      final context = navigatorKey.currentContext;
      if (context != null && context.mounted) {
        Router.neglect(context, notifyListeners);
      }
      return;
    }
    if (count > standing) {
      if (!(mayAddSteps?.call() ?? true)) return;
      final context = navigatorKey.currentContext;
      if (context == null || !context.mounted) return;
      _stepIsPast = false;
      _shownRoute = _configuration = _configuration.withStep(count);
      Router.navigate(context, notifyListeners);
      return;
    }
    // A Forward to something closed keeps its entry. After a reload the page
    // is ready at the first touch; Back must not stop at what is gone.
    if (_stepIsPast &&
        count == 0 &&
        !(_reloadedStep && (mayAddSteps?.call() ?? true))) {
      return;
    }
    _stepIsPast = _reloadedStep = false;
    final uri = _configuration.visibleUri;
    final step = stepBrowserBack;
    if (step == null) return;
    var distance = history?.distanceBackTo(uri, count);
    var landing = count;
    final below = history?.stepBelowOn(uri);
    if (distance == null && below != null && below > count) {
      // After a reload only the entry below is known: one at a time.
      distance = 1;
      landing = below;
    }
    _shownRoute = _configuration = _configuration.withStep(landing);
    if (distance == null) {
      // An entry this page did not make (a reload, a copied tab) counts steps
      // that are not open: it starts again from what is.
      final context = navigatorKey.currentContext;
      if (context != null && context.mounted) {
        Router.neglect(context, notifyListeners);
      }
      return;
    }
    final entries = distance;
    _expectBrowserBack(uri, () => step(entries));
  }

  void _expectBrowserBack(Uri uri, VoidCallback go) {
    _expectedBackUri = uri;
    _expectedBackTimer?.cancel();
    if (steps != null) {
      // A browser that never answers must not hold the address for good.
      _expectedBackTimer = Timer(const Duration(seconds: 1), _browserIsBack);
    }
    go();
  }

  bool _waitsForBrowserBack(VoidCallback report) {
    if (_expectedBackUri == null || steps == null) {
      _expectedBackUri = null;
      return false;
    }
    _afterExpectedBack.add(report);
    return true;
  }

  void _browserIsBack() {
    _expectedBackTimer?.cancel();
    _expectedBackTimer = null;
    _expectedBackUri = null;
    if (_afterExpectedBack.isEmpty) {
      steps?.refresh();
      return;
    }
    final waiting = List<VoidCallback>.of(_afterExpectedBack);
    _afterExpectedBack.clear();
    // The router is still taking in the address it arrived at.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed) return;
      for (final report in waiting) {
        report();
      }
      steps?.refresh();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// The browser went back [entries] of this page's own entries: the app closes
  /// what is on top, as its own Back does, so the page below keeps its place.
  Future<void> _closeFor(BrowserEntryRoute target, NavigatorState navigator,
      BrowserSteps steps, int entries) async {
    _closing = true;
    _toClose = entries;
    _closeTarget = target;
    var closedOne = false;
    try {
      // One Back closes one thing; what still stands open gets its own entry
      // again from the report below.
      for (; _toClose > 0; _toClose--) {
        final target = _closeTarget!;
        if (steps.shows(target.visibleUri, target.step)) break;
        // What lay over the page is gone: a further Back between two of the
        // page's own addresses (a thread and its list) is the page's to make.
        if (closedOne &&
            !BrowserHistoryMirror.sameLocation(
                target.visibleUri, _shownRoute.visibleUri) &&
            steps.showsAddress(target.visibleUri)) {
          WidgetsBinding.instance.ensureVisualUpdate();
          await WidgetsBinding.instance.endOfFrame;
          if (_disposed || !navigator.mounted) return;
          continue;
        }
        final open = steps.openCount;
        if (!await navigator.maybePop()) break;
        if (_disposed || !navigator.mounted) return;
        WidgetsBinding.instance.ensureVisualUpdate();
        await WidgetsBinding.instance.endOfFrame;
        if (_disposed || !navigator.mounted) return;
        // Nothing closed: the page asks first, or took the Back for itself.
        if (steps.openCount >= open) break;
        closedOne = true;
      }
    } finally {
      _closing = false;
      _toClose = 0;
      _closeTarget = null;
      _shownRoute = _configuration;
      if (!_disposed) steps.refresh();
    }
  }

  @override
  Widget build(BuildContext context) => Navigator(
        key: navigatorKey,
        initialRoute: _configuration.visibleUri.toString(),
        onGenerateInitialRoutes: (_, initialRoute) =>
            onGenerateInitialRoutes(_configuration.visibleUri.toString()),
        onGenerateRoute: onGenerateRoute,
        observers: observers,
        reportsRouteUpdateToEngine: false,
      );

  @override
  Future<void> setInitialRoutePath(BrowserEntryRoute configuration) {
    final done = super.setInitialRoutePath(configuration);
    _reloadedStep = configuration.step > 0;
    return done;
  }

  @override
  Future<void> setNewRoutePath(BrowserEntryRoute configuration) async {
    _reloadedStep = false;
    final entriesDown = history?.stepsDownTo(
            configuration.historyIndex, configuration.visibleUri) ??
        0;
    history?.browserNavigated(
      configuration.visibleUri,
      configuration.historyIndex,
      below: configuration.historyBack,
      step: configuration.step,
    );
    // The browser Back this delegate asked for: the Navigator already shows
    // that page, so only the serialized configuration needs to follow.
    final expectedBack = _expectedBackUri;
    _browserIsBack();
    final arrivedByInAppBack = expectedBack != null &&
        BrowserHistoryMirror.sameLocation(
            expectedBack, configuration.visibleUri);
    // Compared with the page on screen, never with the address of a restore
    // still waiting out the cooldown: a fragment-only change to a deferred
    // page must not replay that page's older fragment.
    final sameScreen = _sameScreen(configuration, _shownRoute);
    _configuration = configuration;
    final navigator = navigatorKey.currentState;
    final open = steps;
    _stepIsPast = entriesDown == 0 && configuration.step > 0;
    if (_closing) {
      if (entriesDown > 0) {
        _toClose += entriesDown;
        _closeTarget = configuration;
      }
      notifyListeners();
      return;
    }
    // Two addresses of the page on screen (a thread and its list): the page
    // goes from one to the other itself.
    if (open != null &&
        entriesDown > 0 &&
        !arrivedByInAppBack &&
        !_askingToLeave &&
        _deferredRestore == null &&
        !BrowserHistoryMirror.sameLocation(
            configuration.visibleUri, _shownRoute.visibleUri) &&
        open.showsAddress(configuration.visibleUri)) {
      _shownRoute = configuration;
      notifyListeners();
      return;
    }
    if (open != null &&
        navigator != null &&
        entriesDown > 0 &&
        !arrivedByInAppBack &&
        !_askingToLeave &&
        _deferredRestore == null &&
        // A page just restored may still be starting; what was opened on it
        // since closes all the same.
        (_restoreCooldownTimer == null || (sameScreen && open.openSteps > 0)) &&
        (navigator.canPop() || open.openSteps > 0 || open.takesBack)) {
      notifyListeners();
      return _closeFor(configuration, navigator, open, entriesDown);
    }
    // An entry with steps names only the page beneath them. What the app went
    // back to stands open above that page, so nothing is built again.
    final backOnStep = arrivedByInAppBack && configuration.step > 0;
    if (backOnStep) _shownRoute = configuration;
    if (sameScreen ||
        backOnStep ||
        (arrivedByInAppBack &&
            configuration.desktopShell == _shownRoute.desktopShell)) {
      // Browser hash-only navigation, or the browser returned to the page on
      // screen. The Navigator already shows it, so a restore still waiting out
      // the cooldown is stale. A visible change reported while that restore was
      // pending still applies: replay it instead of leaving the address stale.
      final pending = _deferredRestore != null;
      _deferredRestore = null;
      final dropped = _droppedVisibleUri;
      final droppedDesktopShell = _droppedDesktopShell;
      _droppedVisibleUri = null;
      _droppedDesktopShell = false;
      if (pending && dropped != null) {
        reportVisibleUri(dropped, desktopShell: droppedDesktopShell);
      } else if (configuration.place case final place?
          when _stepIsPast && !(navigator?.canPop() ?? true)) {
        // Forward to a place of the shell opens that place again.
        open?.openPlace(place);
      }
    } else if (navigator != null) {
      _restoreOrAsk(configuration, navigator);
    }
    notifyListeners();
  }

  /// Whether [a] and [b] show the same page. The fragment is not part of it:
  /// browser hash-only navigation changes the address, not the selected screen.
  static bool _sameScreen(BrowserEntryRoute a, BrowserEntryRoute b) =>
      a.visibleUri.replace(fragment: '') ==
          b.visibleUri.replace(fragment: '') &&
      a.shellRoute == b.shellRoute &&
      a.entityType == b.entityType &&
      a.entityId == b.entityId &&
      a.markerId == b.markerId &&
      a.latitude == b.latitude &&
      a.longitude == b.longitude &&
      a.zoom == b.zoom &&
      a.desktopShell == b.desktopShell;

  void _restoreOrAsk(
      BrowserEntryRoute configuration, NavigatorState navigator) {
    if (_restoreCooldownTimer == null && !_askingToLeave) {
      final question = confirmLeave?.call();
      if (question == null) return _runRestore(configuration, navigator);
      _askingToLeave = true;
      unawaited(question.then(_leaveAnswered, onError: (Object _) {
        _leaveAnswered(false);
      }));
    }
    _deferredRestore = configuration;
    _droppedVisibleUri = null;
  }

  void _leaveAnswered(bool leave) {
    _askingToLeave = false;
    if (_disposed) return;
    final waiting = _deferredRestore;
    _deferredRestore = null;
    _droppedVisibleUri = null;
    // Null: the browser came back to the page on screen in the meantime.
    if (waiting == null) return;
    final navigator = navigatorKey.currentState;
    if (leave && navigator != null) return _runRestore(waiting, navigator);
    // The page stays, so its address comes back as the newest entry.
    reportVisibleUri(_shownRoute.visibleUri,
        desktopShell: _shownRoute.desktopShell);
  }

  void _runRestore(BrowserEntryRoute configuration, NavigatorState navigator) {
    _restoringRoute = true;
    try {
      // Both shells open the map. A history entry without a pin must win
      // over layout-swap memory, otherwise the rebuilt map reselects the
      // marker and immediately pushes the URL the visitor just left.
      final path = AppDestination.resolve(configuration.visibleUri).uri.path;
      if (configuration.markerId == null &&
          (path == ShellRoutes.main || path == ShellRoutes.map)) {
        navigator.context
            .read<KubusMapSessionMemory?>()
            ?.rememberSelection(null);
      }
      restoreRoute(configuration, navigator);
    } finally {
      _restoringRoute = false;
    }
    _shownRoute = configuration;
    if (restoreCooldown == Duration.zero) return;
    _restoreCooldownTimer = Timer(restoreCooldown, () {
      _restoreCooldownTimer = null;
      final deferred = _deferredRestore;
      _deferredRestore = null;
      _droppedVisibleUri = null;
      final current = navigatorKey.currentState;
      if (deferred != null && current != null) _restoreOrAsk(deferred, current);
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _expectedBackTimer?.cancel();
    _afterExpectedBack.clear();
    _restoreCooldownTimer?.cancel();
    _restoreCooldownTimer = null;
    _deferredRestore = null;
    super.dispose();
  }
}
