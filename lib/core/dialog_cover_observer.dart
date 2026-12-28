import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Tells whether a dialog or bottom sheet is open over the page on show. A full
/// page pushed over a dialog is not covered; a menu over a dialog still is.
class DialogCoverObserver extends NavigatorObserver {
  final ValueNotifier<bool> covered = ValueNotifier<bool>(false);

  /// True while a page for getting in (introduction, sign-in) is on top.
  final ValueNotifier<bool> entryPage = ValueNotifier<bool>(false);
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
  final List<Route<dynamic>> _routes = [];

  Route<dynamic>? get topRoute => _routes.isEmpty ? null : _routes.last;

  /// Resume offers belong over a settled full page. Dialogs, sheets, sign-in
  /// and onboarding routes must finish first.
  bool get topIsResumeOfferPage {
    return topRoute is PageRoute<dynamic> && !_onEntryPage;
  }

  static const _entryNames = [
    'sign-in',
    'signin',
    'login',
    'register',
    'onboarding',
    'introduction',
  ];

  bool get _onEntryPage {
    for (final route in _routes.reversed) {
      if (route is! PageRoute<dynamic>) continue;
      final name = (route.settings.name ?? '').toLowerCase();
      return _entryNames.any(name.contains);
    }
    return false;
  }

  bool get _covered {
    for (final route in _routes.reversed) {
      if (route is RawDialogRoute || route is ModalBottomSheetRoute) {
        return true;
      }
      if (route is PageRoute) return false;
    }
    return false;
  }

  void _tell() {
    final binding = SchedulerBinding.instance;
    // A navigator may report while it builds, when nothing may be marked dirty.
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) {
        _publish();
      });
    } else {
      _publish();
    }
  }

  void _publish() {
    covered.value = _covered;
    entryPage.value = _onEntryPage;
    revision.value++;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // The first route of a navigator: nothing older is left.
    if (previousRoute == null) _routes.clear();
    _routes.add(route);
    _tell();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _tell();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _tell();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final at = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (at >= 0) _routes.removeAt(at);
    if (newRoute != null) {
      _routes.insert(at >= 0 ? at : _routes.length, newRoute);
    }
    _tell();
  }
}
