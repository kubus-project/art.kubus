import 'dart:async';

import 'package:flutter/material.dart';
import '../core/shell_routes.dart';
import '../models/recent_activity.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../l10n/app_localizations.dart';
import '../providers/artwork_provider.dart';
import '../providers/exhibitions_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/stats_provider.dart';
import '../providers/recent_activity_provider.dart';
import '../services/stats_api_service.dart';
import '../utils/home_activity_cards.dart';
import '../utils/kubus_color_roles.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/activity_navigation.dart';
import '../widgets/home/home_parts.dart';
import '../widgets/home/home_activity.dart' show activityGlyph;
import 'web3/institution/institution_analytics.dart';
import 'activity/advanced_analytics_screen.dart';
import '../widgets/common/kubus_account_watch.dart';
import '../widgets/common/kubus_whole_words.dart';
import '../utils/kubus_date_format.dart';
import '../widgets/glass_components.dart' show KubusAlertDialog;

bool homeHasPublicCounter(
    HomeActivityMetric metric, Map<String, int>? counters) {
  final key = switch (metric) {
    HomeActivityMetric.views => 'viewsReceived',
    HomeActivityMetric.likes => 'likesReceived',
    HomeActivityMetric.visitors => 'visitorsReceived',
    _ => metric.name,
  };
  return counters?.containsKey(key) ?? false;
}

/// The higher of the two counts the server keeps; the count of this device's
/// own list only where the server has none.
int resolveArtworksDiscoveredCount({
  required int statsCounterValue,
  required int profileCounterValue,
  required int Function() localFallback,
}) {
  final bestRemote = profileCounterValue > statsCounterValue
      ? profileCounterValue
      : statsCounterValue;
  if (bestRemote > 0) return bestRemote;
  return localFallback();
}

enum HomeMetricReadSource {
  publicSnapshot,
  privateSnapshot,
  programViews,
  exhibitions,
}

/// Repeats only the reads that failed; the others keep what they answered.
void retryFailedHomeMetricReads({
  required Set<HomeMetricReadSource> failed,
  required VoidCallback refreshPublicSnapshot,
  required VoidCallback refreshPrivateSnapshot,
  required VoidCallback refreshProgramViews,
  required VoidCallback refreshExhibitions,
}) {
  if (failed.contains(HomeMetricReadSource.publicSnapshot)) {
    refreshPublicSnapshot();
  }
  if (failed.contains(HomeMetricReadSource.privateSnapshot)) {
    refreshPrivateSnapshot();
  }
  if (failed.contains(HomeMetricReadSource.programViews)) {
    refreshProgramViews();
  }
  if (failed.contains(HomeMetricReadSource.exhibitions)) {
    refreshExhibitions();
  }
}

List<RecentActivity> homeStatsMilestones(Iterable<RecentActivity> activities) =>
    activities
        .where((activity) =>
            activity.category == ActivityCategory.achievement ||
            activity.category == ActivityCategory.reward)
        .toList(growable: false);

class HomeMetrics extends StatelessWidget {
  const HomeMetrics(
      {super.key, required this.retry, this.desktopAction, this.quiet = false});
  final VoidCallback retry;

  /// Home has already said that nothing loaded.
  final bool quiet;
  final ValueChanged<HomeActivityCardAction>? desktopAction;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profileProvider = context.watch<ProfileProvider>();
    final statsProvider = context.watch<StatsProvider>();
    final activityProvider = context.watch<RecentActivityProvider>();
    final exhibitionsProvider = context.watch<ExhibitionsProvider>();
    final artworkProvider = context.watch<ArtworkProvider>();
    final wallet = (profileProvider.currentUser?.walletAddress ?? '').trim();
    // No count is claimed for a guest. The page's one Sign in button stands in
    // the Follow chapter.
    if (!profileProvider.isSignedIn) {
      return HomeMessage(l10n.homeGuestNotCounted);
    }
    // Counts are kept by wallet: nothing is read for an account without one.
    if (wallet.isEmpty) return HomeMessage(l10n.homeNumbersNotCounted);
    final publicSnapshot = statsProvider.getSnapshot(
      entityType: 'user',
      entityId: wallet,
      metrics: homeActivityPublicSnapshotMetrics,
      scope: 'public',
    );
    final publicLoading = statsProvider.isSnapshotLoading(
          entityType: 'user',
          entityId: wallet,
          metrics: homeActivityPublicSnapshotMetrics,
          scope: 'public',
        ) &&
        publicSnapshot == null;

    final privateSnapshot = statsProvider.getSnapshot(
      entityType: 'user',
      entityId: wallet,
      metrics: homeActivityPrivateSnapshotMetrics,
      scope: 'private',
    );
    final privateSnapshotLoading = statsProvider.isSnapshotLoading(
          entityType: 'user',
          entityId: wallet,
          metrics: homeActivityPrivateSnapshotMetrics,
          scope: 'private',
        ) &&
        privateSnapshot == null;

    final discoveredCount = resolveArtworksDiscoveredCount(
      statsCounterValue: privateSnapshot?.counters['artworksDiscovered'] ?? 0,
      profileCounterValue:
          profileProvider.currentUser?.stats?.artworksDiscovered ?? 0,
      localFallback: () =>
          artworkProvider.artworks.where((a) => a.isDiscovered).length,
    );
    final localArSessions = activityProvider.activities
        .where((activity) => activity.category == ActivityCategory.ar)
        .length;
    final arSessionsFromStats = privateSnapshot?.counters['arSessions'] ?? 0;
    final arSessionsCount =
        arSessionsFromStats > 0 ? arSessionsFromStats : localArSessions;
    final arSessionsLoading =
        (privateSnapshotLoading && arSessionsFromStats == 0) ||
            (arSessionsFromStats == 0 &&
                localArSessions == 0 &&
                activityProvider.isLoading &&
                activityProvider.activities.isEmpty);

    final nowUtc = DateTime.now().toUtc();
    final programViewsSeries = statsProvider.getSeries(
      entityType: 'user',
      entityId: wallet,
      metric: 'viewsReceived',
      bucket: 'month',
      timeframe: 'all',
      from: homeActivityProgramViewsFromUtc().toIso8601String(),
      to: homeActivityProgramViewsToUtc(nowUtc).toIso8601String(),
      groupBy: 'targetType',
      scope: 'private',
    );
    final programViewsLoading = statsProvider.analyticsEnabled &&
        programViewsSeries == null &&
        statsProvider.isSeriesLoading(
          entityType: 'user',
          entityId: wallet,
          metric: 'viewsReceived',
          bucket: 'month',
          timeframe: 'all',
          from: homeActivityProgramViewsFromUtc().toIso8601String(),
          to: homeActivityProgramViewsToUtc(nowUtc).toIso8601String(),
          groupBy: 'targetType',
          scope: 'private',
        );

    final cards = buildHomeActivityCards(
      l10n: l10n,
      roles: KubusColorRoles.of(context),
      persona: profileProvider.userPersona,
      isArtist: profileProvider.currentUser?.isArtist ?? false,
      isInstitution: profileProvider.currentUser?.isInstitution ?? false,
      source: HomeActivitySourceData(
        publicCounters: publicSnapshot?.counters ?? const <String, int>{},
        publicLoading: publicLoading,
        discoveredCount: discoveredCount,
        discoveredLoading: privateSnapshotLoading && discoveredCount == 0,
        arSessions: arSessionsCount,
        arSessionsLoading: arSessionsLoading,
        exhibitionsCount: exhibitionsProvider.myExhibitions.length,
        exhibitionsLoading: exhibitionsProvider.isMyExhibitionsLoading &&
            exhibitionsProvider.myExhibitions.isEmpty,
        programViews: sumHomeProgramViews(programViewsSeries),
        programViewsLoading: programViewsLoading,
      ),
    );
    final wide = KubusGrid.of(context).isDesktop;
    final numbers = <HomeNumber>[];
    var allKnown = true;
    for (final card in cards) {
      final label = switch (card.metric) {
        HomeActivityMetric.views =>
          wide ? l10n.homeBoardWorkViews : l10n.homeBoardViews,
        HomeActivityMetric.likes => l10n.homeBoardLikes,
        HomeActivityMetric.discovered =>
          wide ? l10n.homeBoardDiscovered : l10n.homeBoardFound,
        HomeActivityMetric.arSessions =>
          wide ? l10n.homeBoardArFound : l10n.homeBoardInAr,
        // The drawn labels under the numbers begin with a small letter.
        _ => card.label.replaceFirstMapped(
            RegExp('^.'), (first) => first[0]!.toLowerCase()),
      };
      final known = switch (card.metric) {
        HomeActivityMetric.discovered => discoveredCount > 0 ||
            privateSnapshot?.counters.containsKey('artworksDiscovered') ==
                true ||
            profileProvider.currentUser?.stats?.artworksDiscovered != null,
        HomeActivityMetric.arSessions => arSessionsCount > 0 ||
            privateSnapshot?.counters.containsKey('arSessions') == true,
        HomeActivityMetric.exhibitions =>
          exhibitionsProvider.myExhibitions.isNotEmpty ||
              (!exhibitionsProvider.isMyExhibitionsLoading &&
                  exhibitionsProvider.myExhibitionsError == null),
        HomeActivityMetric.programViews => programViewsSeries != null,
        _ => homeHasPublicCounter(card.metric, publicSnapshot?.counters),
      };
      allKnown = allKnown && known;
      final value = card.isLoading
          ? l10n.commonLoading
          : !known
              ? l10n.commonNotAvailableShort
              : NumberFormat.compact(locale: l10n.localeName)
                  .format(card.value);
      final action = card.action;
      numbers.add(HomeNumber(value, label,
          press: action == null ? null : () => _open(context, action)));
    }
    final failed = statsProvider.snapshotError(
                entityType: 'user',
                entityId: wallet,
                metrics: homeActivityPublicSnapshotMetrics,
                scope: 'public') !=
            null ||
        statsProvider.snapshotError(
                entityType: 'user',
                entityId: wallet,
                metrics: homeActivityPrivateSnapshotMetrics,
                scope: 'private') !=
            null ||
        cards.any((card) =>
            !card.isLoading &&
            switch (card.metric) {
              HomeActivityMetric.exhibitions =>
                exhibitionsProvider.myExhibitionsError != null,
              HomeActivityMetric.programViews => statsProvider.seriesError(
                    entityType: 'user',
                    entityId: wallet,
                    metric: 'viewsReceived',
                    bucket: 'month',
                    timeframe: 'all',
                    from: homeActivityProgramViewsFromUtc().toIso8601String(),
                    to: homeActivityProgramViewsToUtc(nowUtc).toIso8601String(),
                    groupBy: 'targetType',
                    scope: 'private',
                  ) !=
                  null,
              _ => false,
            });
    final first = cards
        .map((e) => e.action)
        .whereType<HomeActivityCardAction>()
        .firstOrNull;
    // Said only after every read answered and every number is known.
    if (publicSnapshot != null &&
        privateSnapshot != null &&
        !failed &&
        allKnown &&
        cards.every((card) => !card.isLoading && card.value == 0)) {
      return HomeMessage(l10n.homeNothingCounted);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (wide)
        Align(alignment: Alignment.centerRight, child: ifLink(context, first))
      else
        HomeHeading(l10n.homeBoardNumbers,
            action: l10n.analyticsTabTrends,
            press: first == null ? null : () => _open(context, first)),
      const SizedBox(height: KubusSpace.s8),
      HomeReadResults(
        content: HomeNumbers(numbers),
        failed: failed && !quiet,
        retry: retry,
      ),
    ]);
  }

  Widget ifLink(BuildContext context, HomeActivityCardAction? action) =>
      action == null
          ? const SizedBox.shrink()
          : HomeLink(AppLocalizations.of(context)!.analyticsTabTrends,
              () => _open(context, action));
  void _open(BuildContext context, HomeActivityCardAction action) {
    if (desktopAction != null) {
      desktopAction!(action);
      return;
    }
    if (action.type == HomeActivityCardActionType.institutionAnalytics) {
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => const InstitutionAnalytics(embedded: false)));
      return;
    }
    final statType = action.statType;
    if (statType == null) return;
    final profile = context.read<ProfileProvider>();
    final ownerAccountId = profile.currentUser?.accountId;
    final wallet = profile.currentUser?.walletAddress.trim() ?? '';
    bool isCurrentOwner() =>
        profile.isSignedIn &&
        profile.currentUser?.accountId == ownerAccountId &&
        profile.currentUser?.walletAddress.trim() == wallet;
    final statsProvider = context.read<StatsProvider>();
    final l10n = AppLocalizations.of(context)!;
    final displayTitle = labelForHomeActivityStatType(statType, l10n);
    final metric = StatsApiService.metricFromUiStatType(
      statType,
    );
    const bucket = 'day';
    const timeframe = '7d';
    final now = DateTime.now().toUtc();
    final today = DateTime.utc(now.year, now.month, now.day);
    final currentTo = today.add(const Duration(days: 1));
    final currentFrom = currentTo.subtract(
      const Duration(days: 7),
    );

    void fetch() {
      if (!isCurrentOwner()) return;
      unawaited(statsProvider.ensureSeries(
        entityType: 'user',
        entityId: wallet,
        metric: metric,
        bucket: bucket,
        timeframe: timeframe,
        from: currentFrom.toIso8601String(),
        to: currentTo.toIso8601String(),
        scope: 'private',
      ));
    }

    if (statsProvider.analyticsEnabled) fetch();
    showAccountDialog<void>(
        context: context,
        builder: (dialogContext) {
          final type = KubusFamilyType.of(context);
          return KubusAlertDialog(
              backgroundColor: KubusFamilyColors.of(context).ground,
              title: KubusWholeWords(
                  child: Text(l10n.homeStatsTrendTitle(displayTitle),
                      style: type.subheading)),
              content: SingleChildScrollView(
                  child: ListenableBuilder(
                      listenable: Listenable.merge(<Listenable>[
                        statsProvider,
                        profile,
                        context.read<RecentActivityProvider>(),
                      ]),
                      builder: (_, __) {
                        if (!isCurrentOwner()) {
                          return HomeMessage(l10n.commonNotAvailable);
                        }
                        if (!statsProvider.analyticsEnabled) {
                          return HomeMessage(l10n.commonNotAvailable);
                        }
                        final series = statsProvider.getSeries(
                          entityType: 'user',
                          entityId: wallet,
                          metric: metric,
                          bucket: bucket,
                          timeframe: timeframe,
                          from: currentFrom.toIso8601String(),
                          to: currentTo.toIso8601String(),
                          scope: 'private',
                        );
                        final isLoading = statsProvider.isSeriesLoading(
                          entityType: 'user',
                          entityId: wallet,
                          metric: metric,
                          bucket: bucket,
                          timeframe: timeframe,
                          from: currentFrom.toIso8601String(),
                          to: currentTo.toIso8601String(),
                          scope: 'private',
                        );
                        final error = statsProvider.seriesError(
                          entityType: 'user',
                          entityId: wallet,
                          metric: metric,
                          bucket: bucket,
                          timeframe: timeframe,
                          from: currentFrom.toIso8601String(),
                          to: currentTo.toIso8601String(),
                          scope: 'private',
                        );
                        final days = <DateTime, int>{};
                        if (series != null) {
                          for (final point in series.series) {
                            final date = DateUtils.dateOnly(point.t.toUtc());
                            days[date] = (days[date] ?? 0) + point.v;
                          }
                        }
                        final maxValue = days.isEmpty
                            ? 0
                            : days.values.reduce((a, b) => a > b ? a : b);
                        final milestones = homeStatsMilestones(
                            context.read<RecentActivityProvider>().activities);
                        final recentActivity =
                            context.read<RecentActivityProvider>();
                        return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (series == null || series.series.isEmpty)
                                HomeMessage(
                                    isLoading
                                        ? l10n.commonLoading
                                        : error != null
                                            ? l10n.commonDidNotLoad
                                            : l10n.commonNotAvailable,
                                    retry: error == null ? null : fetch)
                              else
                                for (final date in days.keys.toList()
                                  ..sort()) ...[
                                  Text(
                                      [
                                        KubusDateFormat.dMMM(l10n.localeName)
                                            .format(date),
                                        days[date].toString()
                                      ].join(' · '),
                                      style: type.body),
                                  FractionallySizedBox(
                                      widthFactor: maxValue > 0
                                          ? (days[date]! / maxValue).clamp(0, 1)
                                          : 0,
                                      child: ColoredBox(
                                          color: KubusFamilyColors.of(context)
                                              .active,
                                          child: const SizedBox(
                                              height: KubusSpace.s8))),
                                  const SizedBox(height: KubusSpace.s8),
                                ],
                              const SizedBox(height: KubusSpace.s34),
                              Semantics(
                                  header: true,
                                  child: Text(l10n.homeRecentMilestonesTitle,
                                      style: type.subheading)),
                              const SizedBox(height: KubusSpace.s13),
                              if (recentActivity.error != null)
                                HomeMessage(l10n.commonDidNotLoad,
                                    retry: () =>
                                        recentActivity.refresh(force: true))
                              else if (!recentActivity.initialized ||
                                  recentActivity.isLoading &&
                                      milestones.isEmpty)
                                HomeMessage(l10n.commonLoading)
                              else if (milestones.isEmpty)
                                HomeMessage(l10n.homeStatsNoMilestonesYet)
                              else
                                for (final milestone in milestones.take(5))
                                  Padding(
                                    key: ValueKey<String>(
                                        'milestone:${milestone.id}'),
                                    padding: const EdgeInsets.only(
                                        bottom: KubusSpace.s13),
                                    child: HomeRow(HomeEntry(
                                      milestone.title,
                                      () => ActivityNavigation.open(
                                          context, milestone),
                                      id: milestone.id,
                                      detail: milestone.description,
                                      glyph: activityGlyph(milestone),
                                    )),
                                  )
                            ]);
                      })),
              actions: [
                HomeLink(l10n.commonClose, () => Navigator.pop(dialogContext)),
                HomeLink(l10n.homeViewAdvancedButton, () {
                  if (!isCurrentOwner()) return;
                  Navigator.pop(dialogContext);
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          settings:
                              const RouteSettings(name: ShellRoutes.analytics),
                          builder: (_) =>
                              AdvancedAnalyticsScreen(statType: statType)));
                }, ink: true)
              ]);
        });
  }
}
