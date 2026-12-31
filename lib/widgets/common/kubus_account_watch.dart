import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/message.dart';
import '../../providers/profile_provider.dart';
import '../../services/backend_api_service.dart';
import '../../utils/kubus_family_tokens.dart';
import '../glass_components.dart';

typedef _Account = ({String? id, String? wallet});

/// Who is signed in: the profile, or, while it still loads, the session.
_Account? _accountOf(ProfileProvider? profile) {
  if (profile == null) return null;
  final user = profile.currentUser;
  if (user != null) return (id: user.accountId, wallet: user.walletAddress);
  if (!profile.isAccountProfileHydrationPending) return null;
  final session = BackendApiService();
  return (id: session.authAccountKey, wallet: session.authWalletAddress);
}

/// A session with no name yet: it is the account its profile then names.
bool _unnamed(_Account account) =>
    (account.id ?? '').isEmpty && (account.wallet ?? '').isEmpty;

bool _sameAccount(_Account? before, _Account? now) {
  if (before == null || now == null) return before == null && now == null;
  return _unnamed(before) ||
      _unnamed(now) ||
      isSameAccountActor(
        userId: before.id,
        wallet: before.wallet,
        otherUserId: now.id,
        otherWallet: now.wallet,
      );
}

/// Tells [onChanged] when the signed-in account is no longer the one it was:
/// sign-in, sign-out or another account. Does nothing where no
/// [ProfileProvider] is above.
class KubusAccountWatch extends StatefulWidget {
  const KubusAccountWatch(
      {super.key, required this.onChanged, required this.child});

  /// [hadAccount] says whether somebody was signed in before the change. Null
  /// turns the watch off.
  final void Function(BuildContext context, bool hadAccount)? onChanged;
  final Widget child;

  @override
  State<KubusAccountWatch> createState() => _KubusAccountWatchState();
}

class _KubusAccountWatchState extends State<KubusAccountWatch> {
  ProfileProvider? _profile;
  _Account? _account;

  @override
  void initState() {
    super.initState();
    if (widget.onChanged == null) return;
    _profile = context.read<ProfileProvider?>();
    _account = _accountOf(_profile);
    _profile?.addListener(_check);
  }

  @override
  void dispose() {
    _profile?.removeListener(_check);
    super.dispose();
  }

  void _check() {
    final before = _account;
    final now = _accountOf(_profile);
    _account = now;
    if (_sameAccount(before, now)) return;
    // The provider may announce while the tree is being built.
    scheduleMicrotask(() {
      if (mounted) widget.onChanged?.call(context, before != null);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Whether the dialog or sheet of [context] is still open: not closed, and not
/// on its way out.
bool kubusRouteIsOpen(BuildContext context) =>
    context.mounted && (ModalRoute.of(context)?.isActive ?? false);

/// Closes exactly the dialog or sheet of [context], and only while it is still
/// open. A late close never takes whatever happens to be on top.
void closeKubusRoute(BuildContext context, [Object? result]) {
  if (!kubusRouteIsOpen(context)) return;
  final route = ModalRoute.of(context)!;
  final navigator = route.navigator!;
  if (route.isCurrent) {
    navigator.pop(result);
  } else {
    navigator.removeRoute(route, result);
  }
}

/// Says later whether the account signed in now is still the one. What was
/// written for it is never put into the page of the next account.
bool Function() kubusSameAccount(BuildContext context) {
  final profile = context.read<ProfileProvider?>();
  final before = _accountOf(profile);
  return () => _sameAccount(before, _accountOf(profile));
}

/// [kubusSameAccount] for a flow of several prompts, which may start while the
/// profile still loads or before anybody is known: the first account named
/// after that is the one the flow belongs to. Once that one has left it stays
/// false.
bool Function() kubusAccountHeld(BuildContext context) {
  final profile = context.read<ProfileProvider?>();
  _Account? named() {
    final now = _accountOf(profile);
    return now == null || _unnamed(now) ? null : now;
  }

  var held = named();
  var left = false;
  return () {
    if (left) return false;
    if (held != null && !_sameAccount(held, _accountOf(profile))) {
      left = true;
      return false;
    }
    held = named() ?? held;
    return true;
  };
}

/// Closes the dialog or sheet around [child] when the account it was opened for
/// leaves (ruling R55.4), with no result, as if cancelled. One opened by a
/// guest stays through signing in.
class KubusAccountBound extends StatelessWidget {
  const KubusAccountBound(
      {super.key, required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  static void _close(BuildContext context, bool hadAccount) {
    if (!hadAccount) return;
    final route = ModalRoute.of(context);
    // Only what floats over a page; never the page itself.
    if (route is PopupRoute && route.isActive) {
      route.navigator?.removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) => KubusAccountWatch(
        onChanged: enabled ? _close : null,
        child: child,
      );
}

// For a dialog or sheet that shows private things or acts for an account: what
// they open closes with the account.

Future<T?> showAccountDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
}) =>
    showKubusDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor,
      closesWithAccount: true,
      builder: builder,
    );

/// A sheet hangs from the foot of a phone; a wider window shows the same content
/// as the family panel in its middle, like [showKubusSheet]. [asPanel] is false
/// only for a sheet that is itself as wide as the window.
Future<T?> showAccountModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  Color? barrierColor,
  double? elevation,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,
  bool isScrollControlled = false,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = false,
  RouteSettings? routeSettings,
  AnimationStyle? sheetAnimationStyle,
  bool asPanel = true,
}) {
  if (asPanel && MediaQuery.sizeOf(context).width >= KubusGrid.tabletFrom) {
    return showKubusDialog<T>(
      context: context,
      barrierDismissible: isDismissible,
      tapBesideCloses: isDismissible,
      barrierColor: barrierColor,
      useRootNavigator: useRootNavigator,
      routeSettings: routeSettings,
      closesWithAccount: true,
      builder: (_) => KubusSheetPanel(child: Builder(builder: builder)),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: backgroundColor,
    barrierColor: barrierColor ?? kubusBarrierColor(context),
    elevation: elevation,
    shape: shape,
    clipBehavior: clipBehavior,
    constraints: constraints,
    isScrollControlled: isScrollControlled,
    useRootNavigator: useRootNavigator,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    showDragHandle: showDragHandle,
    useSafeArea: useSafeArea,
    routeSettings: routeSettings,
    sheetAnimationStyle: sheetAnimationStyle,
    builder: (context) =>
        KubusAccountBound(enabled: true, child: Builder(builder: builder)),
  );
}

Future<T?> showAccountGeneralDialog<T>({
  required BuildContext context,
  required RoutePageBuilder pageBuilder,
  bool barrierDismissible = false,
  String? barrierLabel,
  required Color barrierColor,
  Duration transitionDuration = const Duration(milliseconds: 200),
  RouteTransitionsBuilder? transitionBuilder,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
}) =>
    showGeneralDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierLabel: barrierLabel,
      barrierColor: barrierColor,
      transitionDuration: transitionDuration,
      transitionBuilder: transitionBuilder,
      useRootNavigator: useRootNavigator,
      routeSettings: routeSettings,
      anchorPoint: anchorPoint,
      pageBuilder: (context, animation, secondaryAnimation) =>
          KubusAccountBound(
        enabled: true,
        child: Builder(
            builder: (inner) =>
                pageBuilder(inner, animation, secondaryAnimation)),
      ),
    );
