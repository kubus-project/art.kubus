import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../models/recent_activity.dart';
import '../providers/app_mode_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/recent_activity_provider.dart';
import '../services/backend_api_service.dart';
import '../services/public_fallback_service.dart';
import '../utils/activity_navigation.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/home_day_clock.dart';
import '../utils/notification_activity_filter.dart';
import '../widgets/home/home_activity.dart';
import '../widgets/home/home_parts.dart';
import '../widgets/home/home_updates.dart';
import '../widgets/common/kubus_empty_state.dart';
import '../widgets/navigation/kubus_island.dart';
import '../widgets/navigation/kubus_island_mount.dart';
import '../widgets/navigation/kubus_family_header.dart';
import '../widgets/navigation/kubus_opened_page.dart';
import '../widgets/navigation/kubus_page.dart';
import '../widgets/navigation/kubus_place.dart';
import '../widgets/profile/family_page_measure.dart';
import 'desktop/desktop_shell_scope.dart';
import '../widgets/kubus_snackbar.dart';
import '../utils/map_navigation.dart';

void openHomeUpdates(BuildContext context) {
  final shell = DesktopShellScope.of(context);
  if (shell != null) {
    shell.pushScreen(const HomeUpdatesScreen());
    return;
  }
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const HomeUpdatesScreen()));
}

class HomeUpdatesScreen extends StatefulWidget implements KubusIslandAware {
  const HomeUpdatesScreen({super.key});
  @override
  State<HomeUpdatesScreen> createState() => _HomeUpdatesScreenState();
}

class _HomeUpdatesScreenState extends State<HomeUpdatesScreen> {
  bool marking = false;
  bool failed = false;
  bool showPreferences = false;
  late final HomeDayClock _dayClock;

  @override
  void initState() {
    super.initState();
    _dayClock = HomeDayClock()..addListener(_onDayChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          context.read<ProfileProvider>().isSignedIn &&
          !(context.read<AppModeProvider?>()?.isIpfsFallbackMode ?? false)) {
        unawaited(_refresh());
      }
    });
  }

  void _onDayChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _dayClock.removeListener(_onDayChanged);
    _dayClock.dispose();
    super.dispose();
  }

  Future<void> _refresh() =>
      context.read<RecentActivityProvider>().refresh(force: true);

  /// Offline is left only after several good answers: asks for them first.
  Future<void> _retryOffline() async {
    await PublicFallbackService().checkRecovery();
    if (mounted) await _refresh();
  }

  void _openSignIn() => Navigator.of(context).pushNamed('/sign-in');

  Future<void> _mark() async {
    if (marking) return;
    final profile = context.read<ProfileProvider>();
    final owner = profile.currentUser?.accountId;
    final activity = context.read<RecentActivityProvider>();
    final notifications = context.read<NotificationProvider>();
    setState(() {
      marking = true;
      failed = false;
    });
    try {
      if (profile.isSignedIn) {
        await BackendApiService().markAllNotificationsAsRead();
      }
      if (mounted &&
          profile.isSignedIn &&
          profile.currentUser?.accountId == owner) {
        await activity.markAllNotificationsReadLocally();
        await notifications.refresh(force: true);
      }
    } catch (_) {
      if (mounted &&
          profile.isSignedIn &&
          profile.currentUser?.accountId == owner) {
        setState(() => failed = true);
      }
    } finally {
      if (mounted) {
        setState(() => marking = false);
      }
    }
  }

  Future<void> _open(RecentActivity activity) async {
    var opened = false;
    try {
      opened = await ActivityNavigation.open(context, activity);
    } catch (_) {
      opened = false;
    }
    if (mounted && !opened) {
      ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
          content: Text(AppLocalizations.of(context)!.homeBoardActionFailed)));
    }
  }

  @override
  Widget build(BuildContext context) => KubusOpenedPage(
        place: KubusPlace.notifications,
        builder: _build,
      );

  Widget _build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final shell = DesktopShellScope.of(context);
    final provider = context.watch<RecentActivityProvider>();
    final offline =
        context.watch<AppModeProvider?>()?.isIpfsFallbackMode ?? false;
    final rows = provider.activities.where(isNotificationActivity).toList();
    final unread = rows.any((a) => !a.isRead);
    final now = DateTime.now();
    final profile = context.watch<ProfileProvider>();
    final signedIn = profile.isSignedIn;
    final width = MediaQuery.sizeOf(context).width;
    final phone = width < KubusIslandMetrics.uprightFrom;
    void back() {
      if (shell != null) {
        shell.popScreen();
      } else {
        Navigator.maybePop(context);
      }
    }

    final layout = UpdatesLayout(
        back: back,
        preferences: signedIn && !offline ? const _Preferences() : null,
        showPreferences: showPreferences,
        openPreferences: () {
          if (KubusGrid.of(context).isDesktop) {
            setState(() => showPreferences = !showPreferences);
            return;
          }
          final page = KubusPage(
              title: l.homeBoardNotify,
              place: KubusPlace.community,
              onBack: shell?.popScreen,
              slivers: const [
                SliverToBoxAdapter(child: _Preferences(heading: false))
              ]);
          if (shell != null) {
            shell.pushScreen(page);
          } else {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
          }
        },
        mark: offline || !unread || marking ? null : _mark,
        refresh: offline || !signedIn ? null : _refresh,
        body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: KubusSpace.s34,
            children: [
              if (failed && !offline && unread)
                HomeMessage(l.updatesNotMarkedRead,
                    retry: marking ? null : _mark),
              if (profile.isAccountArriving)
                HomeMessage(l.commonLoading)
              else if (profile.isAccountUnread)
                HomeMessage(l.commonDidNotLoad, retry: profile.readAccountAgain)
              else if (!signedIn)
                KubusEmptyState(
                    message: l.communityUpdatesSignIn,
                    actionLabel: l.commonSignIn,
                    onAction: _openSignIn)
              else if (offline)
                HomeMessage(l.commonOffline, retry: _retryOffline)
              else if (provider.error != null)
                HomeMessage(l.commonDidNotLoad, retry: _refresh)
              else if (rows.isEmpty &&
                  (provider.isLoading || !provider.initialized))
                HomeMessage(l.commonLoading)
              else if (rows.isEmpty)
                KubusEmptyState(
                    message: l.homeNoNotificationsTitle,
                    actionLabel: l.commonOpenMap,
                    onAction: () => MapNavigation.open(context))
              else if (!unread)
                HomeMessage(l.homeBoardAllRead),
              if (signedIn && rows.isNotEmpty)
                UpdateList(
                    [for (final a in rows) updateEntry(a, () => _open(a))],
                    now,
                    (stamp) => homeTime(l, stamp, now)),
            ]));
    return Scaffold(
        backgroundColor: KubusFamilyColors.of(context).ground,
        extendBody: true,
        body: phone
            ? KubusFamilyPull(child: layout)
            : FamilyPageMeasure(
                child: Stack(children: [
                Positioned.fill(
                    child: Padding(
                        padding: EdgeInsets.only(
                            left: width < KubusGrid.desktopFrom
                                ? KubusIslandScope.maybeOf(context)
                                        ?.uprightInset ??
                                    homeNoSpacing
                                : homeNoSpacing),
                        child: layout)),
                if (shell == null &&
                    KubusGrid.of(context).isDesktop &&
                    !KubusIslandScope.railHasBackOf(context))
                  Positioned(
                      left: KubusGrid.of(context).gutter,
                      top: KubusGrid.of(context).gutter,
                      child: KubusBackSquare(onPressed: back))
              ])),
        bottomNavigationBar: phone
            ? const KubusPhoneIsland(current: KubusPlace.community)
            : null);
  }
}

UpdateEntry updateEntry(RecentActivity a, VoidCallback open) =>
    UpdateEntry(a.title, a.timestamp, activityGlyph(a), a.isRead, open,
        id: a.id,
        description: a.description.trim().isNotEmpty
            ? a.description
            : a.metadata['message']?.toString() ?? '');

class _Preferences extends StatelessWidget {
  const _Preferences({this.heading = true});
  final bool heading;
  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>();
    final l = AppLocalizations.of(context)!;
    if (profile.isAccountArriving) return HomeMessage(l.commonLoading);
    if (profile.isAccountUnread) {
      return HomeMessage(l.commonDidNotLoad, retry: profile.readAccountAgain);
    }
    if (!profile.isSignedIn) return HomeMessage(l.commonSignIn);
    return UpdatePreferences(profile.preferences.notificationPreferences,
        profile.updateNotificationPreferences,
        heading: heading,
        busy: profile.isSavingPreferences,
        retry: profile.hasPendingPreferenceSync
            ? profile.retryPreferenceSync
            : null,
        error: profile.preferencesSaveError != null);
  }
}
