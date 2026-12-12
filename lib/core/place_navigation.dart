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
import '../widgets/navigation/kubus_place.dart';
import '../widgets/notifications/kubus_notifications_sheet.dart';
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
  await deferred?.resumedJourney;
  if (!session.isSignedIn) return;
  // A push-and-remove completes the old route's future before the new
  // shell has necessarily registered its scope.
  await WidgetsBinding.instance.endOfFrame;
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

/// Opens a place from the phone island, from a tab or from a page over it.
Future<void> openPlaceOnPhone(BuildContext context, KubusPlace place) async {
  if (!AppConfig.allowsDestination(place.route ?? place.name)) return;
  final tab = KubusPlace.main.indexOf(place);
  if (tab >= 0) return _openTab(context, tab);

  if (place.needsAccount && !context.read<ProfileProvider>().isSignedIn) {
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
      await showKubusNotifications(context);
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
Future<void> _openTab(BuildContext context, int index) async {
  final tabs = context.read<MainTabProvider>();
  final shell = MobileShellRegistry.instance.context;
  final shellRoute = shell == null ? null : ModalRoute.of(shell);
  if (shell == null || shellRoute == null) {
    final navigator = Navigator.of(context);
    // Ask every page, including a standalone first route with a PopScope.
    // Only the first route's normal bubble disposition permits replacement.
    while (navigator.mounted) {
      Route<dynamic>? top;
      navigator.popUntil((route) {
        top = route;
        return true;
      });
      if (!await navigator.maybePop()) {
        if (top?.isCurrent != true || top?.isFirst != true) return;
        break;
      }
      if (top?.isActive ?? true) return;
    }
    if (!navigator.mounted) return;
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
  final navigator = Navigator.of(shell);
  while (!shellRoute.isCurrent) {
    Route<dynamic>? top;
    navigator.popUntil((route) {
      top = route;
      return true;
    });
    if (!await navigator.maybePop()) break;
    if (top?.isActive ?? true) return;
  }
  tabs.setIndex(index);
}
