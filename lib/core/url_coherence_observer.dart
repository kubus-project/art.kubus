import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'browser_entry_router.dart';
import 'public_entry_navigation.dart';

/// Keeps the browser URL describing the page that is actually visible.
///
/// Flutter's Navigator tells the engine about a route only while the top route
/// carries a name, and only when that name differs from the last one it
/// reported. Most detail screens are pushed unnamed, so after a protected
/// action opened `/onboarding` (or `/sign-in`) and the visitor pressed Back,
/// the entity became visible again while the address bar kept saying
/// `/onboarding`: copying the link or refreshing then opened discovery instead
/// of the entity. The same de-duplication also stops the engine from being told
/// about a second visit to a route with the same name.
///
/// After every stack change this observer works out the URL that should be
/// showing, which is the name of the topmost named page route (an unnamed
/// detail screen inherits the page beneath it), and reports it when it differs
/// from what the address bar was last told. It never changes navigation, only
/// what the URL says.
///
/// Entity screens are mostly unnamed (and on desktop they live in the shell's
/// own stack, not the Navigator), so they [PublicEntryNavigation.claim] their
/// URL while they are the top screen; the topmost visible claim wins over the
/// named page beneath it.
class UrlCoherenceObserver extends NavigatorObserver implements BrowserSteps {
  UrlCoherenceObserver({
    bool? enabled,
    void Function(String url)? report,
    void Function(String url)? reportBack,
    void Function(String url)? reportShellForward,
    void Function(String url)? reportShellBack,
    void Function(String url)? reportReplace,
    void Function(String? url, int steps)? reportSteps,
    PublicEntryNavigation? entityUrls,
    String? Function()? currentBrowserUrl,
  })  : _enabled = enabled ?? kIsWeb,
        _report = report ?? _reportToEngine,
        _reportBack = reportBack,
        _reportShellForward = reportShellForward,
        _reportShellBack = reportShellBack,
        _reportReplace = reportReplace,
        _reportSteps = reportSteps,
        _entityUrls = entityUrls ?? PublicEntryNavigation.instance,
        _currentBrowserUrl =
            currentBrowserUrl ?? (kIsWeb ? _browserUrl : _noBrowserUrl) {
    if (_enabled) _entityUrls.addListener(_schedule);
  }

  final bool _enabled;
  final void Function(String url) _report;

  /// Reports an address that became visible without a page push, which is the
  /// visitor going Back in the app. Falls back to [_report] when not given.
  final void Function(String url)? _reportBack;
  final void Function(String url)? _reportShellForward;
  final void Function(String url)? _reportShellBack;

  /// Reports a correction nobody navigated to (an unresolvable entry dropped):
  /// it must replace the current history entry. Falls back to [_report].
  final void Function(String url)? _reportReplace;

  /// Reports how many things without an address of their own stand open above
  /// the page the address names; Back closes them one by one. The url is given
  /// only when the browser stands on another address than that page.
  final void Function(String? url, int steps)? _reportSteps;
  final PublicEntryNavigation _entityUrls;
  final String? Function() _currentBrowserUrl;

  /// Every open route in order: pages, and the dialogs, sheets and popups that
  /// lie on them.
  final List<Route<dynamic>> _stack = <Route<dynamic>>[];
  bool _syncAfterCover = false;
  String? _shownUrl;
  bool _scheduled = false;
  bool _pushedSinceSync = false;
  bool _replacedSinceSync = false;
  ShellRouteNavigation? _pendingShellNavigation;

  /// The address and its route as last settled with no cover on the page.
  String? _addressUrl;
  Route<dynamic>? _addressRoute;

  /// The route whose page names the address now.
  Route<dynamic>? get _desiredRoute {
    final claimed = _entityUrls.visibleAddressRoute;
    if (claimed != null) return claimed;
    if (_entityUrls.pendingEntryUrl != null) return _stack.lastOrNull;
    for (var i = _stack.length - 1; i >= 0; i--) {
      final route = _stack[i];
      if (route is PageRoute<dynamic> &&
          (route.settings.name?.trim().isNotEmpty ?? false)) {
        return route;
      }
    }
    return null;
  }

  /// What Back closes before it leaves the page [address] names: the pages,
  /// sheets, dialogs and menus above it, and what is open inside each of them.
  /// A record shown inside a page ([claimed]) is itself that page's top step.
  int _stepsAbove(Route<dynamic>? address, {required bool claimed}) {
    final from = address == null ? -1 : _stack.indexOf(address);
    if (from < 0) return 0;
    var steps = claimed ? 0 : _entityUrls.openBackStepsOn(address!);
    for (var i = from + 1; i < _stack.length; i++) {
      steps += 1 + _entityUrls.openBackStepsOn(_stack[i]);
    }
    return steps;
  }

  @override
  int get openSteps {
    if (_topPageIsCovered) {
      return _stepsAbove(_addressRoute, claimed: _addressClaimed);
    }
    if (_entityUrls.pendingEntryUrl != null) return 0;
    return _stepsAbove(_desiredRoute,
        claimed: _entityUrls.visibleAddressRoute != null);
  }

  bool _addressClaimed = false;

  /// The steps of the last address that stay open under the page [next] names.
  int _stepsKeptUnder(Route<dynamic>? next) {
    final from = _addressRoute == null ? -1 : _stack.indexOf(_addressRoute!);
    final to = next == null ? -1 : _stack.indexOf(next);
    if (from < 0 || to < from) return 0;
    if (to == from) return _entityUrls.openBackStepsOn(_stack[to]);
    var steps = _addressClaimed ? 0 : _entityUrls.openBackStepsOn(_stack[from]);
    for (var i = from + 1; i < to; i++) {
      steps += 1 + _entityUrls.openBackStepsOn(_stack[i]);
    }
    return steps;
  }

  @override
  int get keptSteps => _stepsKeptUnder(_desiredRoute);

  @override
  int get openCount =>
      _stack.length +
      _stack.fold(0, (sum, route) => sum + _entityUrls.openBackStepsOn(route));

  @override
  bool shows(Uri uri, int steps) {
    if (_topPageIsCovered) {
      return _addressUrl == uri.toString() && openSteps <= steps;
    }
    return desiredUrl == uri.toString() && openSteps <= steps;
  }

  @override
  bool get takesBack =>
      _stack.isNotEmpty && _entityUrls.backIsTakenOn(_stack.last);

  @override
  bool showsAddress(Uri uri) => _entityUrls.restorePageAddress(uri);

  @override
  void openPlace(String name) => _entityUrls.openShellPlace?.call(name);

  @override
  void refresh() => _schedule();

  /// The URL the observer believes the address bar currently shows.
  @visibleForTesting
  String? get shownUrl => _shownUrl;

  /// The URL the visible page should be showing, from the current stack.
  @visibleForTesting
  String? get desiredUrl {
    final entityUrl = _entityUrls.visibleEntityUrl;
    if (entityUrl != null) return entityUrl;
    final pendingEntryUrl = _entityUrls.pendingEntryUrl;
    if (pendingEntryUrl != null) return pendingEntryUrl;
    final pageUrl = _entityUrls.visiblePageAddress;
    if (pageUrl != null) return pageUrl;
    for (var i = _stack.length - 1; i >= 0; i--) {
      final route = _stack[i];
      if (route is! PageRoute<dynamic>) continue;
      final name = route.settings.name?.trim();
      if (name != null && name.isNotEmpty) {
        return _entityUrls.underlyingShellRouteFor(name) ?? name;
      }
    }
    return null;
  }

  /// Whether a dialog, sheet or popup lies on the top page. The page under it
  /// is still the page the visitor is on, although its route is not current, so
  /// the address waits until the cover closes.
  bool get _topPageIsCovered =>
      _stack.isNotEmpty && _stack.last is! PageRoute<dynamic>;

  /// Dialogs, sheets and popups are not pages: they cannot change the address
  /// and must not force a frame on a hot path, unless a change waited for them.
  void _coverChanged() {
    if ((_syncAfterCover && !_topPageIsCovered) || _reportSteps != null) {
      _schedule();
    }
  }

  void dispose() {
    if (_enabled) _entityUrls.removeListener(_schedule);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _entityUrls.routeStack.changed();
    _stack.add(route);
    if (route is! PageRoute<dynamic>) return _coverChanged();
    _pushedSinceSync = true;
    if (_enabled) _entityUrls.pageOpened(route.settings.name);
    _schedule();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _entityUrls.routeStack.changed();
    _stack.remove(route);
    route is PageRoute<dynamic> ? _schedule() : _coverChanged();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _entityUrls.routeStack.changed();
    _stack.remove(route);
    route is PageRoute<dynamic> ? _schedule() : _coverChanged();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _entityUrls.routeStack.changed();
    final index = oldRoute == null ? -1 : _stack.indexOf(oldRoute);
    if (newRoute == null) {
      if (index >= 0) _stack.removeAt(index);
    } else if (index >= 0) {
      _stack[index] = newRoute;
    } else {
      _stack.add(newRoute);
    }
    if (newRoute is! PageRoute<dynamic> && oldRoute is! PageRoute<dynamic>) {
      _coverChanged();
      return;
    }
    _replacedSinceSync = true;
    if (_enabled && newRoute is PageRoute<dynamic>) {
      _entityUrls.pageOpened(newRoute.settings.name);
    }
    _schedule();
  }

  void _schedule() {
    if (!_enabled || _scheduled) return;
    _scheduled = true;
    // Run after the frame so the Navigator's own report has already happened
    // and this is always the last write for the stack it describes. Flutter's
    // initial-route replacement can report from a later callback in that same
    // frame, though, so verify the live browser URL once more on the next
    // frame. This matters for public entries: the shell is the underlying app
    // route, while the original entity URL must stay visible until the entry
    // claim is deliberately superseded.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!_syncUnlessCovered()) return _syncSteps();
      _pushedSinceSync = false;
      _replacedSinceSync = false;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _syncUnlessCovered();
        _syncSteps();
      });
      SchedulerBinding.instance.ensureVisualUpdate();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// Syncs now, or once the dialog, sheet or popup on the top page has closed.
  bool _syncUnlessCovered() {
    _syncAfterCover = _topPageIsCovered;
    if (_syncAfterCover) return false;
    _sync();
    return true;
  }

  void _syncSteps() {
    final report = _reportSteps;
    if (report == null) return;
    final current = _currentBrowserUrl();
    final away = _topPageIsCovered &&
        _addressUrl != null &&
        current != null &&
        current != _addressUrl;
    report(away ? _addressUrl : null, openSteps);
  }

  void _sync() {
    final route = _desiredRoute;
    _syncAddress();
    _addressUrl = desiredUrl;
    _addressRoute = route;
    _addressClaimed = _entityUrls.visibleAddressRoute != null;
  }

  void _syncAddress() {
    final latestShellNavigation = _entityUrls.takeShellRouteNavigation();
    if (latestShellNavigation != null) {
      _pendingShellNavigation = latestShellNavigation;
    }
    final desired = desiredUrl;
    if (desired == null) {
      _pendingShellNavigation = null;
      return;
    }
    // The browser is on the URL that opened the app. Off the web (and in
    // tests) assume the first named page is that URL.
    final current = _currentBrowserUrl();
    _shownUrl ??= current ?? desired;
    // Navigator can update browser history after the first post-frame report.
    // Compare with the live location as well as our last write so that an
    // unchanged pending entry claim repairs that later shell-route overwrite.
    if (desired == _shownUrl && (current == null || current == desired)) {
      _pendingShellNavigation = null;
      return;
    }
    if (current == desired) {
      _shownUrl = desired;
      _pendingShellNavigation = null;
      return;
    }
    _shownUrl = desired;
    if (_entityUrls.takeReplaceNextAddress() ||
        (_replacedSinceSync && !_pushedSinceSync)) {
      // A page replacing another (the startup shell redirect, for example)
      // replaces its history entry: Back must not return to the page it
      // replaced, which would only redirect again.
      (_reportReplace ?? _report)(desired);
      _pendingShellNavigation = null;
      return;
    }
    final shellNavigation = _pendingShellNavigation;
    if (shellNavigation == ShellRouteNavigation.forward) {
      (_reportShellForward ?? _report)(desired);
      return;
    }
    if (shellNavigation == ShellRouteNavigation.canonicalForward) {
      _report(desired);
      return;
    }
    if (shellNavigation == ShellRouteNavigation.back) {
      (_reportShellBack ?? _reportBack ?? _report)(desired);
      return;
    }
    // A change that no page push caused is the visitor going back (a pop, or an
    // entity sub-screen closing): let the router step the browser back instead
    // of adding an entry for a page that is already in the history.
    (_pushedSinceSync ? _report : _reportBack ?? _report)(desired);
  }

  static String? _noBrowserUrl() => null;

  static String? _browserUrl() {
    final base = Uri.base;
    return Uri(
      path: base.path,
      query: base.hasQuery ? base.query : null,
      fragment: base.hasFragment ? base.fragment : null,
    ).toString();
  }

  static void _reportToEngine(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    SystemNavigator.routeInformationUpdated(uri: uri, replace: true);
  }
}
