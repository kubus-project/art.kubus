import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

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
class UrlCoherenceObserver extends NavigatorObserver {
  UrlCoherenceObserver({
    bool? enabled,
    void Function(String url)? report,
    void Function(String url)? reportBack,
    void Function(String url)? reportShellForward,
    void Function(String url)? reportShellBack,
    void Function(String url)? reportReplace,
    PublicEntryNavigation? entityUrls,
    String? Function()? currentBrowserUrl,
  })  : _enabled = enabled ?? kIsWeb,
        _report = report ?? _reportToEngine,
        _reportBack = reportBack,
        _reportShellForward = reportShellForward,
        _reportShellBack = reportShellBack,
        _reportReplace = reportReplace,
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
    if (_syncAfterCover && !_topPageIsCovered) _schedule();
  }

  void dispose() {
    if (_enabled) _entityUrls.removeListener(_schedule);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _entityUrls.routeStack.changed();
    _stack.add(route);
    if (route is! PageRoute<dynamic>) return;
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
      if (!_syncUnlessCovered()) return;
      _pushedSinceSync = false;
      _replacedSinceSync = false;
      SchedulerBinding.instance
          .addPostFrameCallback((_) => _syncUnlessCovered());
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

  void _sync() {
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
