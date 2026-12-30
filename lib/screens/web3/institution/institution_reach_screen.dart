import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../features/analytics/analytics_blocked_copy.dart';
import '../../../features/analytics/analytics_capability_resolver.dart';
import '../../../features/analytics/analytics_entity_registry.dart';
import '../../../features/analytics/analytics_export.dart';
import '../../../features/analytics/analytics_metric_registry.dart';
import '../../../features/analytics/analytics_presets.dart';
import '../../../features/analytics/analytics_time.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/stats/stats_models.dart';
import '../../../providers/account_verification_provider.dart';
import '../../../providers/analytics_filters_provider.dart';
import '../../../providers/config_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/stats_provider.dart';
import '../../../screens/desktop/desktop_settings_screen.dart';
import '../../../screens/desktop/desktop_shell_scope.dart';
import '../../../screens/settings_screen.dart';
import '../../../utils/home_activity_cards.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/charts/square_bars.dart';
import '../../../widgets/common/kubus_account_watch.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../utils/kubus_date_format.dart';

const List<String> _reachSnapshotMetrics = <String>[
  'viewsReceived',
  'eventsHosted',
  'exhibitions',
  'exhibitionArtworks',
  'engagement',
];

const String _reachProgramViewsId = 'reachProgramViews';
const String _reachAllViewsId = 'reachAllViews';

String _programViewsFrom() =>
    homeActivityProgramViewsFromUtc().toIso8601String();

String _programViewsTo(DateTime now) =>
    homeActivityProgramViewsToUtc(now).toIso8601String();

String _formatReachCount(num value, String locale) =>
    AnalyticsMetricRegistry.formatCompact(value, locale: locale);

class InstitutionReachScreen extends StatelessWidget
    implements KubusIslandAware {
  const InstitutionReachScreen({super.key, this.embedded = true});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profile = context.watch<ProfileProvider>();
    final verification = context.watch<AccountVerificationProvider>();

    Widget notice(
      String title,
      String? description, {
      String? actionLabel,
      VoidCallback? onAction,
    }) {
      final type = KubusFamilyType.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(title, style: type.heading),
          if (description != null) ...<Widget>[
            const SizedBox(height: KubusSpace.s13),
            Text(description, style: type.body),
          ],
          if (actionLabel != null && onAction != null) ...<Widget>[
            const SizedBox(height: KubusSpace.s21),
            HomeLink(actionLabel, onAction, start: true),
          ],
        ],
      );
    }

    Widget page(Widget child) => KubusPage(
          title: l10n.hubCubeReach,
          place: KubusPlace.institution,
          embedded: embedded,
          shellMenu: embedded,
          underHighEnd:
              Text(l10n.reachWhose, style: KubusFamilyType.of(context).small),
          slivers: <Widget>[
            SliverToBoxAdapter(child: child),
          ],
        );

    if (!profile.isSignedIn) {
      return page(
        notice(
          l10n.commonSignIn,
          l10n.authSignInToContinue,
          actionLabel: l10n.commonSignIn,
          onAction: () => Navigator.of(context).pushNamed('/sign-in'),
        ),
      );
    }

    final accountId = profile.currentUser?.accountId ?? '';
    if (accountId.isEmpty) {
      return page(notice(l10n.reachNeedsAccount, null));
    }

    if (verification.load == AccountVerificationLoad.loading) {
      return page(
        Align(
          alignment: Alignment.centerLeft,
          child: InlineLoading(
            tileSize: 10,
            color: KubusFamilyColors.of(context).secondary,
          ),
        ),
      );
    }
    if (verification.load == AccountVerificationLoad.unavailable) {
      return page(
        _ReachReadFailure(onRetry: () => unawaited(verification.refresh())),
      );
    }

    final statsProvider = context.watch<StatsProvider>();
    final configProvider = context.watch<ConfigProvider>();
    final capabilities = AnalyticsCapabilityResolver.resolve(
      preset: AnalyticsPresets.institution,
      viewer: AnalyticsViewerContext(
        viewerWallet: '',
        viewerAccountId: accountId,
        subjectId: accountId,
        persona: profile.userPersona,
        artistStatus: verification.artistStatus,
        institutionAccess: verification.institutionAccess,
        profileIsArtist: false,
        profileIsInstitution: false,
        isAdmin: false,
        analyticsBuildAvailable: statsProvider.analyticsBuildAvailable,
        analyticsPreferenceEnabled: configProvider.enableAnalytics,
      ),
    );
    if (!capabilities.canView) {
      final reason =
          capabilities.blockedReason ?? AnalyticsBlockedReason.privateOnly;
      final openSettings =
          reason == AnalyticsBlockedReason.analyticsDisabledByPreference;
      return page(
        notice(
          AnalyticsBlockedCopy.title(l10n, reason),
          AnalyticsBlockedCopy.description(l10n, reason),
          actionLabel: openSettings ? l10n.analyticsBlockedOpenSettings : null,
          onAction: openSettings
              ? () {
                  final shell = DesktopShellScope.of(context);
                  if (shell != null) {
                    shell.pushScreen(
                      const DesktopSettingsScreen(embeddedInShell: true),
                    );
                  } else {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    );
                  }
                }
              : null,
        ),
      );
    }

    return _InstitutionReachDataPage(
      embedded: embedded,
      accountId: accountId,
      snapshotMetrics: _reachSnapshotMetrics,
    );
  }
}

class _InstitutionReachDataPage extends StatelessWidget {
  const _InstitutionReachDataPage({
    required this.embedded,
    required this.accountId,
    required this.snapshotMetrics,
  });

  final bool embedded;
  final String accountId;
  final List<String> snapshotMetrics;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final filters = context.watch<AnalyticsFiltersProvider>();
    final stats = context.watch<StatsProvider>();
    final timeframe = AnalyticsTimeWindow.normalizeTimeframe(
      filters.timeframeFor(AnalyticsFiltersProvider.institutionContextKey),
    );
    final window = AnalyticsTimeWindow.resolve(timeframe: timeframe);
    final snapshot = stats.getSnapshot(
      entityType: 'user',
      entityId: accountId,
      metrics: snapshotMetrics,
      scope: AnalyticsScope.private.apiValue,
    );
    final snapshotLoading = snapshot == null &&
        (stats.snapshotError(
                  entityType: 'user',
                  entityId: accountId,
                  metrics: snapshotMetrics,
                  scope: AnalyticsScope.private.apiValue,
                ) ==
                null ||
            stats.isSnapshotLoading(
              entityType: 'user',
              entityId: accountId,
              metrics: snapshotMetrics,
              scope: AnalyticsScope.private.apiValue,
            ));
    final snapshotError = stats.snapshotError(
      entityType: 'user',
      entityId: accountId,
      metrics: snapshotMetrics,
      scope: AnalyticsScope.private.apiValue,
    );
    unawaited(
      stats.ensureSnapshot(
        entityType: 'user',
        entityId: accountId,
        metrics: snapshotMetrics,
        scope: AnalyticsScope.private.apiValue,
      ),
    );

    final allTimeProgramSeries = stats.getSeries(
      entityType: 'user',
      entityId: accountId,
      metric: 'viewsReceived',
      bucket: 'month',
      timeframe: 'all',
      from: _programViewsFrom(),
      to: _programViewsTo(DateTime.now().toUtc()),
      groupBy: AnalyticsGroupBy.targetType.apiValue,
      scope: AnalyticsScope.private.apiValue,
    );
    final allTimeProgramLoading = allTimeProgramSeries == null &&
        (stats.seriesError(
                  entityType: 'user',
                  entityId: accountId,
                  metric: 'viewsReceived',
                  bucket: 'month',
                  timeframe: 'all',
                  from: _programViewsFrom(),
                  to: _programViewsTo(DateTime.now().toUtc()),
                  groupBy: AnalyticsGroupBy.targetType.apiValue,
                  scope: AnalyticsScope.private.apiValue,
                ) ==
                null ||
            stats.isSeriesLoading(
              entityType: 'user',
              entityId: accountId,
              metric: 'viewsReceived',
              bucket: 'month',
              timeframe: 'all',
              from: _programViewsFrom(),
              to: _programViewsTo(DateTime.now().toUtc()),
              groupBy: AnalyticsGroupBy.targetType.apiValue,
              scope: AnalyticsScope.private.apiValue,
            ));
    final allTimeProgramError = stats.seriesError(
      entityType: 'user',
      entityId: accountId,
      metric: 'viewsReceived',
      bucket: 'month',
      timeframe: 'all',
      from: _programViewsFrom(),
      to: _programViewsTo(DateTime.now().toUtc()),
      groupBy: AnalyticsGroupBy.targetType.apiValue,
      scope: AnalyticsScope.private.apiValue,
    );
    unawaited(
      stats.ensureSeries(
        entityType: 'user',
        entityId: accountId,
        metric: 'viewsReceived',
        bucket: 'month',
        timeframe: 'all',
        from: _programViewsFrom(),
        to: _programViewsTo(DateTime.now().toUtc()),
        groupBy: AnalyticsGroupBy.targetType.apiValue,
        scope: AnalyticsScope.private.apiValue,
      ),
    );

    final storedSelectedId = filters.metricFor(
      AnalyticsFiltersProvider.institutionContextKey,
      fallback: _reachProgramViewsId,
    );
    final viewsKnown = snapshot?.isCounted('viewsReceived') ?? false;
    final availableIds = <String>[
      if (viewsKnown) ...<String>[_reachProgramViewsId, _reachAllViewsId],
      if (snapshot == null) ...<String>[
        _reachProgramViewsId,
        _reachAllViewsId,
      ],
      for (final metric in <String>[
        'eventsHosted',
        'exhibitions',
        'engagement',
      ])
        if ((snapshot == null || snapshot.isCounted(metric)) &&
            (AnalyticsMetricRegistry.byId(metric)?.seriesSupported ?? false))
          metric,
    ];
    final selectedId = availableIds.contains(storedSelectedId)
        ? storedSelectedId
        : availableIds.isNotEmpty
            ? availableIds.first
            : _reachProgramViewsId;
    final selectedMetric = _reachMetricFor(selectedId);
    final selectedStatsMetric = selectedMetric.statsMetric;
    final groupedViews = selectedStatsMetric == 'viewsReceived';
    final groupBy = groupedViews ? AnalyticsGroupBy.targetType.apiValue : null;
    final currentSeries = _getSeries(
      stats: stats,
      accountId: accountId,
      metric: selectedStatsMetric,
      timeframe: timeframe,
      from: window.currentFrom,
      to: window.currentTo,
      groupBy: groupBy,
    );
    final previousSeries = _getSeries(
      stats: stats,
      accountId: accountId,
      metric: selectedStatsMetric,
      timeframe: timeframe,
      from: window.previousFrom,
      to: window.previousTo,
      groupBy: groupBy,
    );
    final currentError = _seriesError(
          stats: stats,
          accountId: accountId,
          metric: selectedStatsMetric,
          timeframe: timeframe,
          from: window.currentFrom,
          to: window.currentTo,
          groupBy: groupBy,
        ) ??
        _seriesError(
          stats: stats,
          accountId: accountId,
          metric: selectedStatsMetric,
          timeframe: timeframe,
          from: window.previousFrom,
          to: window.previousTo,
          groupBy: groupBy,
        );
    final currentLoading = currentSeries == null && currentError == null;
    final previousLoading = previousSeries == null &&
        _seriesError(
              stats: stats,
              accountId: accountId,
              metric: selectedStatsMetric,
              timeframe: timeframe,
              from: window.previousFrom,
              to: window.previousTo,
              groupBy: groupBy,
            ) ==
            null;
    unawaited(
      stats.ensureSeries(
        entityType: 'user',
        entityId: accountId,
        metric: selectedStatsMetric,
        bucket: window.bucket,
        timeframe: window.timeframe,
        from: window.currentFrom.toIso8601String(),
        to: window.currentTo.toIso8601String(),
        groupBy: groupBy,
        scope: AnalyticsScope.private.apiValue,
      ),
    );
    unawaited(
      stats.ensureSeries(
        entityType: 'user',
        entityId: accountId,
        metric: selectedStatsMetric,
        bucket: window.bucket,
        timeframe: window.timeframe,
        from: window.previousFrom.toIso8601String(),
        to: window.previousTo.toIso8601String(),
        groupBy: groupBy,
        scope: AnalyticsScope.private.apiValue,
      ),
    );

    final filteredCurrent = _filterSeries(currentSeries, selectedMetric);
    final filteredPrevious = _filterSeries(previousSeries, selectedMetric);
    final summary = AnalyticsSeriesTools.summarize(
      current: filteredCurrent,
      previous: filteredPrevious,
      window: window,
    );
    final periodLabels = _periodLabels(window, l10n.localeName);
    final barGroups = SquareBars.group(summary.values, timeframe);
    final hasSeries = filteredCurrent != null && filteredPrevious != null;
    final allTimeProgramRelevant =
        snapshot == null || snapshot.isCounted('viewsReceived');
    final hasError = snapshotError != null ||
        (allTimeProgramRelevant && allTimeProgramError != null) ||
        currentError != null;
    final isLoading = snapshotLoading ||
        (allTimeProgramRelevant && allTimeProgramLoading) ||
        currentLoading ||
        previousLoading;

    final counts = <_ReachCount>[];
    final programCount = allTimeProgramSeries == null
        ? null
        : _programViewsTotal(allTimeProgramSeries);
    if (viewsKnown && (programCount != null || allTimeProgramLoading)) {
      counts.add(
        _ReachCount(
          id: _reachProgramViewsId,
          value: programCount,
          label: l10n.reachViewsProgramme,
          statsMetric: 'viewsReceived',
          viewFilter: const <String>{'event', 'exhibition'},
        ),
      );
    }
    if (viewsKnown) {
      counts.add(
        _ReachCount(
          id: _reachAllViewsId,
          value: snapshot?.countFor('viewsReceived'),
          label: l10n.reachViewsAll,
          statsMetric: 'viewsReceived',
          viewFilter: _reachWorkKinds,
        ),
      );
    }
    _addCountIfKnown(
      counts,
      snapshot,
      id: 'eventsHosted',
      metric: 'eventsHosted',
      label: l10n.reachEventsLabel,
    );
    _addCountIfKnown(
      counts,
      snapshot,
      id: 'exhibitions',
      metric: 'exhibitions',
      label: l10n.reachExhibitionsLabel,
    );
    final secondaryCounts = <_ReachCount>[];
    _addCountIfKnown(
      secondaryCounts,
      snapshot,
      id: 'engagement',
      metric: 'engagement',
      label: l10n.analyticsMetricEngagementLabel,
    );
    _addCountIfKnown(
      secondaryCounts,
      snapshot,
      id: 'exhibitionArtworks',
      metric: 'exhibitionArtworks',
      label: l10n.reachExhibitionWorks,
    );
    for (final item in counts) {
      if (item.viewFilter != null) {
        item.seriesSupported = true;
        continue;
      }
      final definition = AnalyticsMetricRegistry.byId(item.statsMetric!);
      item.seriesSupported = definition?.seriesSupported ?? false;
    }
    for (final item in secondaryCounts) {
      final definition = AnalyticsMetricRegistry.byId(item.statsMetric!);
      item.seriesSupported = definition?.seriesSupported ?? false;
    }

    final selectable = <_ReachCount>[
      ...counts.where((count) => count.seriesSupported),
      ...secondaryCounts.where((count) => count.seriesSupported),
    ];
    final effectiveMetric = selectable.any((metric) => metric.id == selectedId)
        ? selectedMetric
        : selectable.isNotEmpty
            ? _reachMetricFor(selectable.first.id)
            : selectedMetric;
    final effectiveSeries = selectable.isNotEmpty;
    final shownLabel = [
      for (final count in selectable)
        if (count.id == effectiveMetric.id) count.label,
    ].firstOrNull;
    final totalKnown = counts.isNotEmpty || secondaryCounts.isNotEmpty;
    final allZero = viewsKnown &&
        totalKnown &&
        hasSeries &&
        !isLoading &&
        counts.every((count) => count.value == 0) &&
        secondaryCounts.every((count) => count.value == 0);

    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final shareAvailable = !hasError && hasSeries && _hasNumbers(summary);
    final page = KubusPage(
      title: l10n.hubCubeReach,
      place: KubusPlace.institution,
      embedded: embedded,
      shellMenu: embedded,
      actions: shareAvailable
          ? IconButton(
              tooltip: l10n.reachShareNumbers,
              onPressed: () => _openShareSheet(
                context,
                summary: summary,
                window: window,
                periodLabels: periodLabels,
                metric: effectiveMetric,
              ),
              icon: KubusIcon(KubusGlyph.share, color: colors.active),
            )
          : null,
      underHighEnd: hasError ? null : Text(l10n.reachWhose, style: type.small),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final failure = _ReachReadFailure(
                onRetry: () => _retry(
                  stats,
                  accountId,
                  selectedStatsMetric,
                  timeframe,
                  window,
                  groupBy,
                  snapshotMetrics,
                ),
              );
              if (hasError) return failure;
              final wide = constraints.maxWidth >= 800;
              final showDetails = !hasError && hasSeries && !allZero;
              final chart = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l10n.reachOverTime, style: type.heading),
                            if (shownLabel != null)
                              Text(shownLabel, style: type.small),
                          ],
                        ),
                      ),
                      HomeLink(
                        _periodLabel(l10n, timeframe),
                        () => _openPeriodSheet(context, filters, timeframe),
                        ink: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: KubusSpace.s21),
                  if (hasError)
                    failure
                  else if (allZero)
                    Text(l10n.reachNothing, style: type.body)
                  else if (snapshot != null && !totalKnown)
                    Text(l10n.reachNeedsAccount, style: type.body)
                  else if (isLoading && !hasSeries)
                    InlineLoading(tileSize: 10, color: colors.secondary)
                  else if (!effectiveSeries)
                    Text(
                      totalKnown ? l10n.reachNoSeries : l10n.reachNeedsAccount,
                      style: type.body,
                    )
                  else if (hasSeries)
                    SquareBars(
                      timeframe: timeframe,
                      values: summary.values,
                      labels: periodLabels,
                      formatValue: (value) =>
                          _formatReachCount(value.round(), l10n.localeName),
                      columnSemantics: <String>[
                        for (final group in barGroups)
                          l10n.reachColumnSemantics(
                            _columnPeriod(l10n, periodLabels, group),
                            group.value.round(),
                          ),
                      ],
                    ),
                ],
              );
              final details = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _ReachFacts(
                    summary: summary,
                    groups: barGroups,
                    hasData: hasSeries,
                    isLoading: currentLoading || previousLoading,
                    activeLabel: l10n.reachActive,
                  ),
                  const SizedBox(height: KubusSpace.s34),
                  _ReachBreakdown(
                    groupTotals:
                        AnalyticsSeriesTools.groupTotals(currentSeries),
                    selectedMetric: effectiveMetric,
                    isLoading: currentLoading,
                  ),
                ],
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(l10n.reachInAll, style: type.heading),
                  const SizedBox(height: KubusSpace.s21),
                  _ReachTotals(
                    counts: counts,
                    secondaryCounts: secondaryCounts,
                    selectedId: effectiveMetric.id,
                    isLoading: !hasError &&
                        (snapshotLoading ||
                            (allTimeProgramRelevant && allTimeProgramLoading)),
                    onSelect: (id) => filters.setMetricFor(
                      AnalyticsFiltersProvider.institutionContextKey,
                      id,
                      allowedMetrics: selectable.map((item) => item.id),
                    ),
                  ),
                  const SizedBox(height: KubusSpace.s55),
                  if (wide && showDetails)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(flex: 5, child: chart),
                        const SizedBox(width: KubusSpace.s55),
                        Expanded(flex: 3, child: details),
                      ],
                    )
                  else ...<Widget>[
                    chart,
                    if (showDetails) ...<Widget>[
                      const SizedBox(height: KubusSpace.s34),
                      details,
                    ],
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
    return page;
  }
}

StatsSeries? _getSeries({
  required StatsProvider stats,
  required String accountId,
  required String metric,
  required String timeframe,
  required DateTime from,
  required DateTime to,
  required String? groupBy,
}) =>
    stats.getSeries(
      entityType: 'user',
      entityId: accountId,
      metric: metric,
      bucket: AnalyticsTimeWindow.bucketForTimeframe(timeframe),
      timeframe: timeframe,
      from: from.toIso8601String(),
      to: to.toIso8601String(),
      groupBy: groupBy,
      scope: AnalyticsScope.private.apiValue,
    );

Object? _seriesError({
  required StatsProvider stats,
  required String accountId,
  required String metric,
  required String timeframe,
  required DateTime from,
  required DateTime to,
  required String? groupBy,
}) =>
    stats.seriesError(
      entityType: 'user',
      entityId: accountId,
      metric: metric,
      bucket: AnalyticsTimeWindow.bucketForTimeframe(timeframe),
      timeframe: timeframe,
      from: from.toIso8601String(),
      to: to.toIso8601String(),
      groupBy: groupBy,
      scope: AnalyticsScope.private.apiValue,
    );

/// What the server's total of all views counts: works and posts. The series
/// also holds events and exhibitions, which have their own number.
const Set<String> _reachWorkKinds = <String>{'artwork', 'post'};

_ReachMetric _reachMetricFor(String id) {
  if (id == _reachProgramViewsId) {
    return const _ReachMetric(
      id: _reachProgramViewsId,
      statsMetric: 'viewsReceived',
      viewFilter: <String>{'event', 'exhibition'},
    );
  }
  if (id == _reachAllViewsId) {
    return const _ReachMetric(
      id: _reachAllViewsId,
      statsMetric: 'viewsReceived',
      viewFilter: _reachWorkKinds,
    );
  }
  return _ReachMetric(id: id, statsMetric: id);
}

StatsSeries? _filterSeries(StatsSeries? series, _ReachMetric metric) {
  final filter = metric.viewFilter;
  if (series == null || filter == null) return series;
  return StatsSeries(
    entityType: series.entityType,
    entityId: series.entityId,
    scope: series.scope,
    metric: series.metric,
    bucket: series.bucket,
    from: series.from,
    to: series.to,
    groupBy: series.groupBy,
    series: series.series
        .where((point) => filter.contains((point.g ?? '').toLowerCase()))
        .toList(growable: false),
    generatedAt: series.generatedAt,
  );
}

int _programViewsTotal(StatsSeries series) => series.series
    .where((point) => const <String>{'event', 'exhibition'}
        .contains((point.g ?? '').toLowerCase()))
    .fold<int>(0, (total, point) => total + point.v);

void _addCountIfKnown(
  List<_ReachCount> counts,
  StatsSnapshot? snapshot, {
  required String id,
  required String metric,
  required String label,
}) {
  final value = snapshot?.countFor(metric);
  if (value == null) return;
  counts.add(
    _ReachCount(
      id: id,
      value: value,
      label: label,
      statsMetric: metric,
    ),
  );
}

Future<void> _retry(
  StatsProvider stats,
  String accountId,
  String metric,
  String timeframe,
  AnalyticsTimeWindow window,
  String? groupBy,
  List<String> snapshotMetrics,
) async {
  await Future.wait<void>(<Future<void>>[
    stats
        .ensureSnapshot(
          entityType: 'user',
          entityId: accountId,
          metrics: snapshotMetrics,
          scope: AnalyticsScope.private.apiValue,
          forceRefresh: true,
        )
        .then((_) {}),
    stats
        .ensureSeries(
          entityType: 'user',
          entityId: accountId,
          metric: 'viewsReceived',
          bucket: 'month',
          timeframe: 'all',
          from: _programViewsFrom(),
          to: _programViewsTo(DateTime.now().toUtc()),
          groupBy: AnalyticsGroupBy.targetType.apiValue,
          scope: AnalyticsScope.private.apiValue,
          forceRefresh: true,
        )
        .then((_) {}),
    for (final range in <(DateTime, DateTime)>[
      (window.currentFrom, window.currentTo),
      (window.previousFrom, window.previousTo),
    ])
      stats
          .ensureSeries(
            entityType: 'user',
            entityId: accountId,
            metric: metric,
            bucket: window.bucket,
            timeframe: timeframe,
            from: range.$1.toIso8601String(),
            to: range.$2.toIso8601String(),
            groupBy: groupBy,
            scope: AnalyticsScope.private.apiValue,
            forceRefresh: true,
          )
          .then((_) {}),
  ]);
}

Future<void> _openShareSheet(
  BuildContext context, {
  required AnalyticsSeriesSummary summary,
  required AnalyticsTimeWindow window,
  required List<String> periodLabels,
  required _ReachMetric metric,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final canExport = _hasNumbers(summary);
  final subject = metric.localizedLabel(l10n);
  await showAccountModalBottomSheet<void>(
    context: context,
    backgroundColor: KubusFamilyColors.of(context).ground,
    // The numbers in it belong to the account that opened it.
    builder: (sheetContext) => Padding(
      padding: const EdgeInsets.all(KubusSpace.s21),
      child: Wrap(
        runSpacing: KubusSpace.s13,
        children: <Widget>[
          if (canExport)
            HomeLink(
              l10n.reachShareNumbers,
              () {
                Navigator.of(sheetContext).pop();
                unawaited(
                  AnalyticsExport.shareSummary(
                    context,
                    title: l10n.hubCubeReach,
                    metricLabel: subject,
                    timeframe: window.timeframe,
                    periodLabel: _periodLabel(l10n, window.timeframe),
                    totalValue: summary.currentTotal.toStringAsFixed(0),
                    changeValue: _formatChange(
                      l10n,
                      summary.changePercent,
                    ),
                  ),
                );
              },
              start: true,
            ),
          if (canExport)
            HomeLink(
              l10n.reachExportCsv,
              () {
                Navigator.of(sheetContext).pop();
                unawaited(
                  AnalyticsExport.exportCsv(
                    context,
                    title: l10n.hubCubeReach,
                    metricLabel: subject,
                    labels: periodLabels,
                    values: summary.values,
                    previousValues: summary.previousValues,
                    hasData: canExport,
                  ),
                );
              },
              start: true,
            ),
        ],
      ),
    ),
  );
}

/// A quiet period after a busy one is a number too: it can be shared.
bool _hasNumbers(AnalyticsSeriesSummary summary) =>
    summary.hasData || summary.previousValues.any((value) => value > 0);

Future<void> _openPeriodSheet(
  BuildContext context,
  AnalyticsFiltersProvider filters,
  String current,
) async {
  final l10n = AppLocalizations.of(context)!;
  await showAccountModalBottomSheet<void>(
    context: context,
    backgroundColor: KubusFamilyColors.of(context).ground,
    builder: (sheetContext) => Padding(
      padding: const EdgeInsets.all(KubusSpace.s21),
      child: Wrap(
        spacing: KubusSpace.s13,
        runSpacing: KubusSpace.s13,
        children: <Widget>[
          for (final timeframe in AnalyticsFiltersProvider.allowedTimeframes)
            HomeLink(
              _periodLabel(l10n, timeframe),
              () {
                filters.setTimeframeFor(
                  AnalyticsFiltersProvider.institutionContextKey,
                  timeframe,
                );
                Navigator.of(sheetContext).pop();
              },
              ink: timeframe == current,
            ),
        ],
      ),
    ),
  );
}

String _periodLabel(AppLocalizations l10n, String timeframe) =>
    switch (timeframe) {
      '24h' => l10n.reachPeriod24h,
      '7d' => l10n.reachPeriod7d,
      '90d' => l10n.reachPeriod90d,
      '1y' => l10n.reachPeriod1y,
      _ => l10n.reachPeriod30d,
    };

String _formatChange(AppLocalizations l10n, double? value) {
  if (value == null) return l10n.reachNotAvailable;
  final percent = NumberFormat.decimalPercentPattern(
    locale: l10n.localeName,
    decimalDigits: 1,
  ).format(value / 100);
  return value > 0 ? '+$percent' : percent;
}

/// The start of every counted step, in the reader's own way of writing it.
List<String> _periodLabels(AnalyticsTimeWindow window, String locale) {
  final format = switch (window.timeframe) {
    '24h' => DateFormat.Hm(locale),
    '7d' => DateFormat.E(locale),
    _ => KubusDateFormat.dM(locale),
  };
  final start = window.currentTo.subtract(window.step * window.expectedPoints);
  return List<String>.generate(
    window.expectedPoints,
    (index) => format.format(start.add(window.step * index).toLocal()),
    growable: false,
  );
}

String _columnPeriod(
  AppLocalizations l10n,
  List<String> labels,
  SquareBarGroup group,
) {
  final start = labels[group.startIndex.clamp(0, labels.length - 1)];
  if (group.startIndex == group.endIndex) return start;
  return l10n.reachDateRange(
    start,
    labels[group.endIndex.clamp(0, labels.length - 1)],
  );
}

class _ReachMetric {
  const _ReachMetric({
    required this.id,
    required this.statsMetric,
    this.viewFilter,
  });

  final String id;
  final String statsMetric;
  final Set<String>? viewFilter;

  String localizedLabel(AppLocalizations l10n) {
    if (id == _reachProgramViewsId) return l10n.reachViewsProgramme;
    if (id == _reachAllViewsId) return l10n.reachViewsAll;
    return AnalyticsMetricRegistry.byId(statsMetric)?.localizedLabel(l10n) ??
        statsMetric;
  }
}

class _ReachCount {
  _ReachCount({
    required this.id,
    required this.value,
    required this.label,
    required this.statsMetric,
    this.viewFilter,
  });

  final String id;
  final int? value;
  final String label;
  final String? statsMetric;
  final Set<String>? viewFilter;
  bool seriesSupported = false;
}

class _ReachTotals extends StatelessWidget {
  const _ReachTotals({
    required this.counts,
    required this.secondaryCounts,
    required this.selectedId,
    required this.isLoading,
    required this.onSelect,
  });

  final List<_ReachCount> counts;
  final List<_ReachCount> secondaryCounts;
  final String selectedId;
  final bool isLoading;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final media = MediaQuery.of(context);
    final oneColumn =
        media.size.width < 360 || media.textScaler.scale(16) >= 30;
    final wide = media.size.width >= 1024;
    final all = <_ReachCount>[...counts, ...secondaryCounts];
    if (all.isEmpty && isLoading) {
      return const InlineLoading(tileSize: 10);
    }
    final count = wide
        ? 4
        : oneColumn
            ? 1
            : 2;
    const gap = KubusSpace.s13;
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - gap * (count - 1)) / count;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: gap,
              runSpacing: KubusSpace.s21,
              children: <Widget>[
                for (final item in counts)
                  SizedBox(
                    width: itemWidth,
                    child: _ReachTotalCell(
                      item: item,
                      selected: selectedId == item.id,
                      onPressed:
                          item.seriesSupported ? () => onSelect(item.id) : null,
                    ),
                  ),
              ],
            ),
            if (secondaryCounts.isNotEmpty) ...<Widget>[
              const SizedBox(height: KubusSpace.s21),
              Wrap(
                spacing: KubusSpace.s21,
                runSpacing: KubusSpace.s13,
                children: <Widget>[
                  for (final item in secondaryCounts)
                    _ReachSmallTotal(
                      item: item,
                      selected: selectedId == item.id,
                      onPressed:
                          item.seriesSupported ? () => onSelect(item.id) : null,
                    ),
                ],
              ),
            ],
            if (isLoading && all.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: KubusSpace.s13),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InlineLoading(tileSize: 8, color: colors.secondary),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ReachTotalCell extends StatelessWidget {
  const _ReachTotalCell({
    required this.item,
    required this.selected,
    required this.onPressed,
  });

  final _ReachCount item;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final l10n = AppLocalizations.of(context)!;
    final value = item.value;
    final spoken = <String>[
      if (value != null) _formatReachCount(value, l10n.localeName),
      item.label,
    ].join(', ');
    return Semantics(
      button: onPressed != null,
      selected: selected,
      label: spoken,
      child: InkWell(
        onTap: onPressed,
        child: ExcludeSemantics(
            child: Padding(
          padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (value != null)
                Text(
                  _formatReachCount(value, l10n.localeName),
                  style: type.numeral,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              else
                SizedBox(
                  height: 38,
                  child: InlineLoading(tileSize: 8, color: colors.secondary),
                ),
              const SizedBox(height: KubusSpace.s8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (selected)
                    Padding(
                      padding: const EdgeInsets.only(right: KubusSpace.s8),
                      child: ColoredBox(
                        color: colors.ink,
                        child: const SizedBox.square(dimension: KubusSpace.s13),
                      ),
                    ),
                  Expanded(child: Text(item.label, style: type.small)),
                ],
              ),
            ],
          ),
        )),
      ),
    );
  }
}

class _ReachSmallTotal extends StatelessWidget {
  const _ReachSmallTotal({
    required this.item,
    required this.selected,
    required this.onPressed,
  });

  final _ReachCount item;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final locale = AppLocalizations.of(context)!.localeName;
    final value = item.value;
    final spoken = <String>[
      if (value != null) _formatReachCount(value, locale),
      item.label,
    ].join(', ');
    return Semantics(
      button: onPressed != null,
      selected: selected,
      label: spoken,
      child: InkWell(
        onTap: onPressed,
        child: ExcludeSemantics(
            child: Padding(
          padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
          child: value == null
              ? InlineLoading(
                  tileSize: 8,
                  color: KubusFamilyColors.of(context).secondary,
                )
              : Text(
                  '${_formatReachCount(value, locale)}  ${item.label}',
                  style: type.smallStrong,
                ),
        )),
      ),
    );
  }
}

class _ReachReadFailure extends StatelessWidget {
  const _ReachReadFailure({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: KubusSpace.s13,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Text(
            AppLocalizations.of(context)!.hubLoadFailed,
            style: KubusFamilyType.of(context).body,
          ),
          HomeLink(AppLocalizations.of(context)!.commonRetry, onRetry),
        ],
      );
}

class _ReachFacts extends StatelessWidget {
  const _ReachFacts({
    required this.summary,
    required this.groups,
    required this.hasData,
    required this.isLoading,
    required this.activeLabel,
  });

  final AnalyticsSeriesSummary summary;
  final List<SquareBarGroup> groups;
  final bool hasData;
  final bool isLoading;
  final String activeLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    if (!hasData && isLoading) {
      return InlineLoading(
        tileSize: 10,
        color: KubusFamilyColors.of(context).secondary,
      );
    }
    if (!hasData) return const SizedBox.shrink();
    final active = groups.where((group) => group.value > 0).length;
    final busiest = groups.isEmpty
        ? 0
        : groups.map((group) => group.value).reduce((a, b) => a > b ? a : b);
    final rows = <(String, String)>[
      (
        l10n.reachThisPeriod,
        _formatReachCount(summary.currentTotal.round(), l10n.localeName),
      ),
      (
        l10n.reachBefore,
        _formatReachCount(summary.previousTotal.round(), l10n.localeName),
      ),
      (l10n.reachChange, _formatChange(l10n, summary.changePercent)),
      (
        l10n.reachAverage,
        (NumberFormat.decimalPattern(l10n.localeName)
              ..maximumFractionDigits = 1)
            .format(
          groups.isEmpty ? 0 : summary.currentTotal / groups.length,
        ),
      ),
      (l10n.reachBusiest, _formatReachCount(busiest, l10n.localeName)),
      (activeLabel, l10n.reachActiveCount(active, groups.length)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: Text(row.$1, style: type.small)),
                const SizedBox(width: KubusSpace.s13),
                Text(row.$2, style: type.smallStrong),
              ],
            ),
          ),
        if (isLoading)
          Padding(
            padding: const EdgeInsets.only(top: KubusSpace.s13),
            child: InlineLoading(
              tileSize: 8,
              color: KubusFamilyColors.of(context).secondary,
            ),
          ),
      ],
    );
  }
}

class _ReachBreakdown extends StatelessWidget {
  const _ReachBreakdown({
    required this.groupTotals,
    required this.selectedMetric,
    required this.isLoading,
  });

  final Map<String, int> groupTotals;
  final _ReachMetric selectedMetric;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    if (selectedMetric.statsMetric != 'viewsReceived') {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final groups = groupTotals;
    if (groups.isEmpty && isLoading) {
      return InlineLoading(
        tileSize: 8,
        color: KubusFamilyColors.of(context).secondary,
      );
    }
    if (groups.isEmpty) return const SizedBox.shrink();
    final labels = <(String, String)>[
      for (final key in const <String>[
        'event',
        'exhibition',
        'artwork',
        'post',
      ])
        if (selectedMetric.viewFilter?.contains(key) ?? true)
          (
            switch (key) {
              'event' => l10n.reachEventsLabel,
              'exhibition' => l10n.reachExhibitionsLabel,
              'artwork' => l10n.reachWorksLabel,
              _ => l10n.reachPostsLabel,
            },
            _formatReachCount(groups[key] ?? 0, l10n.localeName),
          ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(l10n.reachWhere, style: type.heading),
        const SizedBox(height: KubusSpace.s13),
        for (final row in labels)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(row.$1, style: type.small)),
                Text(row.$2, style: type.smallStrong),
              ],
            ),
          ),
      ],
    );
  }
}
