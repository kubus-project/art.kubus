import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Tells whether a dialog or bottom sheet is open over the page on show. A full
/// page pushed over a dialog is not covered; a menu over a dialog still is.
class DialogCoverObserver extends NavigatorObserver {
  final ValueNotifier<bool> covered = ValueNotifier<bool>(false);
  final List<Route<dynamic>> _routes = [];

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
      binding.addPostFrameCallback((_) => covered.value = _covered);
    } else {
      covered.value = _covered;
    }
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
