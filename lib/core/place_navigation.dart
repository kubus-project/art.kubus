import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../config/config.dart';
import '../providers/deferred_onboarding_provider.dart';
import '../providers/main_tab_provider.dart';
import '../providers/profile_provider.dart';
import '../screens/collab/invites_inbox_screen.dart';
import '../screens/desktop/desktop_shell_registry.dart';
import '../screens/desktop/desktop_shell_scope.dart';
import '../screens/activity/saved_items_screen.dart';
import '../screens/node/kubus_node_screen.dart';
import '../services/contextual_auth_gate.dart';
import '../utils/home/home_quick_action_executor.dart';
import '../utils/home/home_quick_action_models.dart';
import '../widgets/creator/flat/unsaved_guard.dart';
import '../widgets/navigation/kubus_inner_steps.dart';
import '../widgets/navigation/kubus_place.dart';
import '../screens/home_updates_screen.dart';
import 'mobile_shell_registry.dart';
import 'shell_entry_screen.dart';

/// One request owns its place for the lifetime of the auth journey, even
/// when stack replacement destroys the originating shell. There is nothing
/// to replay after this future returns (including Skip and Back).
Future<void> signInForPlace(BuildContext context, KubusPlace place) async {
  final session = context.read<ProfileProvider>();
  final deferred = context.read<DeferredOnboardingProvider?>();
  final navigator = Navigator.of(context);
  final desktop = DesktopShellRegistry.instance.context;
  await const ContextualAuthGate().ensureAuthenticated(
    context,
    actionLabel: AppLocalizations.of(context)!.commonSignIn,
    returnRoute: '/main',
    sourceScreen: desktop == null ? 'phone_island' : 'desktop_shell_guest_rail',
  );
  await (deferred?.waitForAccountJourney() ??
      WidgetsBinding.instance.endOfFrame);
  if (!navigator.mounted || !session.isSignedIn) return;
  bool current(BuildContext c) =>
      Navigator.of(c) == navigator && ModalRoute.of(c)?.isCurrent == true;
  final active = DesktopShellRegistry.instance.context;
  if (active != null && active.mounted && current(active)) {
    DesktopShellScope.of(active)?.openPlace?.call(place);
    return;
  }
  final phone = MobileShellRegistry.instance.context;
  if (phone != null && phone.mounted && current(phone)) {
    await openPlaceOnPhone(phone, place);
  } else if (context.mounted && current(context)) {
    await openPlaceOnPhone(context, place);
  }
}

/// Opens a place in whichever shell stands: the desktop's own, or the phone's.
Future<void> openKubusPlace(BuildContext context, KubusPlace place) async {
  final shell = DesktopShellRegistry.instance.context;
  final open = shell == null || !shell.mounted
      ? null
      : DesktopShellScope.of(shell)?.openPlace;
  if (open != null) return open(place);
  await openPlaceOnPhone(context, place);
}

/// Opens a place from inside the desktop app or from a page that stands over
/// it. Such a page is asked first and stays when the answer is no.
Future<void> openPlaceOverShell(BuildContext context, KubusPlace place) async {
  final own = DesktopShellScope.of(context)?.openPlace;
  if (own != null) return own(place);
  final shell = DesktopShellRegistry.instance.context;
  if (shell == null) return openPlaceOnPhone(context, place);
  return _leaveAndOpen(shell, place);
}

Future<void> _leaveAndOpen(BuildContext shell, KubusPlace place) async {
  final left =
      await leavePagesOver(shell, () => unawaited(_leaveAndOpen(shell, place)));
  if (left && shell.mounted) {
    DesktopShellScope.of(shell)?.openPlace?.call(place);
  }
}

/// Opens a place from the phone island, from a tab or from a page over it.
Future<void> openPlaceOnPhone(BuildContext context, KubusPlace place) async {
  if (!AppConfig.allowsDestination(place.route ?? place.name)) return;
  final tab = KubusPlace.main.indexOf(place);
  if (tab >= 0) return openShellTab(context, tab);

  if (place.needsAccount && context.read<ProfileProvider>().isGuest) {
    return signInForPlace(context, place);
  }

  Future<void> action(String key) => HomeQuickActionExecutor.execute(
        context,
        key,
        source: HomeQuickActionSurface.mobileHome,
      );
  void push(Widget screen) => unawaited(
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen)),
      );

  switch (place) {
    case KubusPlace.studio:
      await action('studio');
    case KubusPlace.institution:
      await action('institution_hub');
    case KubusPlace.settings:
      await action('settings');
    case KubusPlace.wallet:
      await action('wallet');
    case KubusPlace.editions:
      await action('marketplace');
    case KubusPlace.governance:
      await action('dao_hub');
    case KubusPlace.node:
      push(const KubusNodeScreen());
    case KubusPlace.saved:
      push(const SavedItemsScreen());
    case KubusPlace.invites:
      push(const InvitesInboxScreen());
    case KubusPlace.notifications:
      openHomeUpdates(context);
    case KubusPlace.map ||
          KubusPlace.ar ||
          KubusPlace.community ||
          KubusPlace.home ||
          KubusPlace.profile:
      break;
  }
}

/// Goes back to the tabs and shows [index]. A page that asks before it is left
/// is asked first, and stays when the answer is no.
Future<void> openShellTab(BuildContext context, int index,
    {VoidCallback? onActivated}) async {
  final tabs = context.read<MainTabProvider>();
  final phone = MobileShellRegistry.instance.context;
  final desktop = DesktopShellRegistry.instance.context;
  // The shell the page stands over: the phone's tabs, or else the desktop
  // shell on the same navigator.
  final overDesktop = phone == null &&
      desktop != null &&
      Navigator.of(desktop) == Navigator.of(context);
  final shell = overDesktop ? desktop : phone;
  final shellRoute = shell == null ? null : ModalRoute.of(shell);
  if (shell == null || shellRoute == null) {
    final navigator = Navigator.of(context);
    // Ask every page, including a standalone first route with a PopScope.
    // Only the first route's normal bubble disposition permits replacement.
    while (navigator.mounted) {
      final answer = await _leaveTop(
          navigator,
          () => unawaited(openShellTab(navigator.context, index,
              onActivated: onActivated)));
      if (answer == _Answer.stays) return;
      if (answer == _Answer.last) break;
    }
    if (!navigator.mounted) return;
    onActivated?.call();
    await navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ShellEntryScreen(
          mobileTabIndex: index,
          desktopInitialIndex: switch (KubusPlace.main[index]) {
            KubusPlace.map => 1,
            KubusPlace.community => 2,
            _ => 0,
          },
        ),
      ),
    );
    return;
  }
  final left = await leavePagesOver(shell,
      () => unawaited(openShellTab(shell, index, onActivated: onActivated)));
  if (!left) return;
  if (overDesktop) {
    if (!shell.mounted) return;
    DesktopShellScope.of(shell)?.openPlace?.call(KubusPlace.main[index]);
  } else {
    tabs.setIndex(index);
  }
  onActivated?.call();
}

/// Leaves every page and dialog that stands over [shell]'s own route, one by
/// one, so that each can refuse. False when one stayed; [again] then runs after
/// the person has confirmed "Leave" there.
Future<bool> leavePagesOver(BuildContext shell, VoidCallback again) async {
  final shellRoute = ModalRoute.of(shell);
  if (shellRoute == null) return false;
  final navigator = Navigator.of(shell);
  while (navigator.mounted && !shellRoute.isCurrent) {
    final answer = await _leaveTop(navigator, () {
      if (shell.mounted) again();
    });
    if (answer != _Answer.left) return false;
  }
  return shell.mounted;
}

/// What came of asking the page on top: it is gone, or gone on to its own
/// beginning; it stays; or it is the last one and has nothing against going.
enum _Answer { left, stays, last }

/// Asks the page on top to go. Its inner steps do not hold it, and one it has
/// left in the route's own history is taken like a page.
Future<_Answer> _leaveTop(NavigatorState navigator, VoidCallback again) async {
  late Route<dynamic> top;
  navigator.popUntil((route) {
    top = route;
    return true;
  });
  CreatorUnsavedGuard.afterLeave = again;
  var step = false;
  final handled = await KubusInnerSteps.leaving(() {
    step = top.willHandlePopInternally &&
        top.popDisposition != RoutePopDisposition.doNotPop;
    return navigator.maybePop();
  });
  CreatorUnsavedGuard.afterLeave = null;
  if (!handled) {
    return top.isCurrent && top.isFirst ? _Answer.last : _Answer.stays;
  }
  return step || !top.isActive ? _Answer.left : _Answer.stays;
}
