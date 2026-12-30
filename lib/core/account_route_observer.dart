import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../services/account_identity.dart';
import 'dialog_cover_observer.dart' show SignInStepRoute;

/// Removes root-navigator pages when a different account takes over.
class AccountRouteObserver extends NavigatorObserver {
  static const Set<String> _authenticationRoutes = <String>{
    '/sign-in',
    '/register',
    '/onboarding',
    '/forgot-password',
    '/reset-password',
    '/verify-email',
    '/verify-email/success',
    '/verify-email/continue',
  };

  final Map<Route<dynamic>, String> _routeAccounts = <Route<dynamic>, String>{};
  bool _disposed = false;

  AccountRouteObserver() {
    AccountIdentity.addAnotherAccountListener(_removeRoutesForAnotherAccount);
    AccountIdentity.addSessionStartListener(_adoptGuestRoutes);
  }

  void _tag(Route<dynamic> route) {
    _routeAccounts[route] = AccountIdentity.accountKey;
  }

  void _adoptGuestRoutes() {
    final account = AccountIdentity.accountKey;
    if (_disposed || account.isEmpty) return;
    for (final route in _routeAccounts.keys.toList(growable: false)) {
      if (_routeAccounts[route]!.isEmpty) _routeAccounts[route] = account;
    }
  }

  void _removeRoutesForAnotherAccount() {
    final account = AccountIdentity.accountKey;
    _afterCurrentFrame(() => _removeRoutesOwnedByOtherAccounts(account));
  }

  void _removeRoutesOwnedByOtherAccounts(String account) {
    final attachedNavigator = navigator;
    if (_disposed || attachedNavigator == null) return;

    final routes = _routeAccounts.entries.toList(growable: false);
    for (final entry in routes) {
      final route = entry.key;
      if (entry.value == account ||
          route.isFirst ||
          _isAuthenticationRoute(route) ||
          !route.isActive) {
        continue;
      }
      attachedNavigator.removeRoute(route);
    }
  }

  bool _isAuthenticationRoute(Route<dynamic> route) {
    if (route is SignInStepRoute<dynamic>) return true;
    final path = Uri.tryParse(route.settings.name ?? '')?.path;
    return path != null && _authenticationRoutes.contains(path);
  }

  void _afterCurrentFrame(VoidCallback callback) {
    if (_disposed) return;
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.idle) {
      callback();
      return;
    }
    binding.addPostFrameCallback((_) {
      if (!_disposed) callback();
    });
    binding.ensureVisualUpdate();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _tag(route);
    super.didPush(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) _routeAccounts.remove(oldRoute);
    if (newRoute != null) _tag(newRoute);
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routeAccounts.remove(route);
    super.didPop(route, previousRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routeAccounts.remove(route);
    super.didRemove(route, previousRoute);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    AccountIdentity.removeAnotherAccountListener(
      _removeRoutesForAnotherAccount,
    );
    AccountIdentity.removeSessionStartListener(_adoptGuestRoutes);
    _routeAccounts.clear();
  }
}
