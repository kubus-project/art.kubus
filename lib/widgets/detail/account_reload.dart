import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../providers/profile_provider.dart';
import '../../services/account_identity.dart';

/// For a detail page whose providers are emptied by an account change: the page
/// is told to load again, and the reader is put back where they were.
///
/// The change is either an announcement by [AccountIdentity] (which empties the
/// providers) or another account id on the profile. A profile refresh of the
/// same account is neither.
mixin AccountReload<T extends StatefulWidget> on State<T> {
  ProfileProvider? _profile;
  String? _accountId;
  bool _scheduled = false;
  ScrollPosition? _position;
  double? _heldOffset;
  final Set<Route<dynamic>> _accountRoutes = <Route<dynamic>>{};
  int _accountChanges = 0;

  /// How many account changes this page has seen. Read it before a wait that
  /// ends in a dialog, and hand it to [closeWithAccount].
  int get accountChanges => _accountChanges;

  /// Read the record again for the account that is signed in now.
  void reloadForAccount();

  /// A dialog or sheet of this page that shows what one account may see or do.
  /// It is closed when the account changes, or at once if the account already
  /// changed after [since].
  void closeWithAccount(Route<dynamic>? route, {int? since}) {
    if (route == null) return;
    _accountRoutes.add(route);
    // Its builder is still running.
    if (since != null && since != _accountChanges) {
      scheduleMicrotask(_closeAccountRoutes);
    }
  }

  void _closeAccountRoutes() {
    final routes = _accountRoutes.toList();
    _accountRoutes.clear();
    for (final route in routes) {
      if (!route.isActive) continue;
      if (route.isCurrent) {
        route.navigator?.pop();
      } else {
        route.navigator?.removeRoute(route);
      }
    }
  }

  /// Forgets the place held over an account change: the reload it belonged to
  /// failed, or the reader has asked for the page again since.
  void dropPlace() => _heldOffset = null;

  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(_schedule);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_profile != null) return;
    _profile = context.read<ProfileProvider>()..addListener(_profileChanged);
    _accountId = _profile!.currentUser?.accountId;
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_schedule);
    _profile?.removeListener(_profileChanged);
    super.dispose();
  }

  void _profileChanged() {
    final accountId = _profile!.currentUser?.accountId;
    if (accountId == _accountId) return;
    _accountId = accountId;
    _schedule();
  }

  // After the running notification, so that every provider has been emptied and
  // one change reported twice loads once.
  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      if (!mounted) return;
      _accountChanges++;
      _closeAccountRoutes();
      final position = _livePosition;
      // Still the place of the full page: the empty one is not built yet.
      if (position != null && position.pixels > 0) {
        _heldOffset ??= position.pixels;
      }
      reloadForAccount();
    });
  }

  ScrollPosition? get _livePosition {
    final position = _position;
    return position != null &&
            position.context.notificationContext?.mounted == true &&
            position.hasPixels
        ? position
        : null;
  }

  /// Wraps the page whose place [restorePlace] returns to.
  Widget keepPlace(Widget page) =>
      // The metrics report a page that was built anew and not yet scrolled.
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) => _watch(
            notification.depth, notification.metrics, notification.context),
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) => _watch(
              notification.depth, notification.metrics, notification.context),
          child: page,
        ),
      );

  bool _watch(int depth, ScrollMetrics metrics, BuildContext? scrolled) {
    if (depth == 0 && metrics.axis == Axis.vertical && scrolled != null) {
      _position = Scrollable.maybeOf(scrolled)?.position;
    }
    return false;
  }

  /// Returns to the held place once the record is back. Until [last], a page
  /// that is still too short waits for the rest of it.
  void restorePlace({bool last = false}) {
    if (_heldOffset == null) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        final held = _heldOffset;
        final position = _livePosition;
        if (!mounted || held == null) return;
        if (position == null) {
          if (last) _heldOffset = null;
          return;
        }
        if (!last && position.maxScrollExtent < held) return;
        position.jumpTo(math.min(held, position.maxScrollExtent));
        _heldOffset = null;
      })
      ..ensureVisualUpdate();
  }
}
