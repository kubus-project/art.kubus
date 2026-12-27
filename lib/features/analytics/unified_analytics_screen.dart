import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/stats/stats_models.dart';
import '../../providers/analytics_filters_provider.dart';
import '../../providers/config_provider.dart';
import '../../providers/account_verification_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/stats_provider.dart';
import '../../utils/wallet_utils.dart';
import '../../screens/settings_screen.dart';
import '../../screens/desktop/desktop_settings_screen.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../../core/shell_routes.dart';
import '../../services/backend_api_service.dart';
import '../../utils/design_tokens.dart';
import 'analytics_blocked_copy.dart';
import 'analytics_capability_resolver.dart';
import 'analytics_entity_registry.dart';
import 'analytics_metric_registry.dart';
import 'analytics_presets.dart';
import 'analytics_time.dart';
import 'analytics_view_models.dart';
import 'widgets/analytics_compare_panel.dart';
import 'widgets/analytics_filter_bar.dart';
import 'widgets/analytics_filter_summary_bar.dart';
import 'widgets/analytics_header.dart';
import 'widgets/analytics_insights_panel.dart';
import 'widgets/analytics_overview_grid.dart';
import 'widgets/analytics_shell_scaffold.dart';
import 'widgets/analytics_state_widgets.dart';
import 'widgets/analytics_trend_panel.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/common/kubus_empty_state.dart';
import '../../widgets/common/kubus_problem_line.dart';
import 'analytics_export.dart';

@visibleForTesting
void handleAnalyticsBack(BuildContext context, {required bool hasAuthSession}) {
  final shellScope = DesktopShellScope.of(context);
  if (shellScope?.canPop ?? false) {
    shellScope!.popScreen();
    return;
  }

  final navigator = Navigator.of(context);
  if (navigator.canPop()) {
    navigator.pop();
    return;
  }

  navigator.pushReplacementNamed(
    hasAuthSession ? ShellRoutes.main : ShellRoutes.map,
  );
}

class AnalyticsStandaloneBackScope extends StatelessWidget {
  const AnalyticsStandaloneBackScope({
    super.key,
    required this.embedded,
    required this.onBack,
    required this.child,
  });

  final bool embedded;
  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // DesktopShell already owns platform Back for its screen stack. A second
    // PopScope here could consume one key press twice.
    if (embedded || DesktopShellScope.of(context) != null) return child;
    return PopScope<Object?>(
      canPop: Navigator.of(context).canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack();
      },
      child: child,
    );
  }
}

class AnalyticsStandaloneStatePage extends StatelessWidget {
  const AnalyticsStandaloneStatePage({
    super.key,
    required this.onBack,
    required this.child,
  });

  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            if (!KubusIslandScope.railHasBackOf(context))
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  key: const ValueKey<String>('analytics_standalone_back'),
                  onPressed: onBack,
                  tooltip: l10n.commonBack,
                  constraints: const BoxConstraints.tightFor(
                    width: KubusSizes.iconActionSize,
                    height: KubusSizes.iconActionSize,
                  ),
                  icon: const Icon(Icons.arrow_back),
                ),
              ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class UnifiedAnalyticsScreen extends StatefulWidget {
  const UnifiedAnalyticsScreen({
    super.key,
    required this.presetKind,
    this.entityId,
    this.initialMetricId,
    this.availablePresetKinds,
    this.profileFigures = false,
    this.embedded = false,
  });

  final AnalyticsPresetKind presetKind;
  final String? entityId;
  final String? initialMetricId;
  final List<AnalyticsPresetKind>? availablePresetKinds;
  final bool profileFigures;
  final bool embedded;

  @override
  State<UnifiedAnalyticsScreen> createState() => _UnifiedAnalyticsScreenState();
}

class _UnifiedAnalyticsScreenState extends State<UnifiedAnalyticsScreen> {
  late AnalyticsPresetKind _activePresetKind;
  String? _seededInitialMetricKey;

  @override
  void initState() {
    super.initState();
    _activePresetKind = widget.presetKind;
  }

  @override
  void didUpdateWidget(covariant UnifiedAnalyticsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.presetKind != widget.presetKind) {
      _activePresetKind = widget.presetKind;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
  }

  void _handleBack() {
    handleAnalyticsBack(
      context,
      hasAuthSession: BackendApiService().hasAuthSession,
    );
  }

  Widget _withStandaloneSystemBack(Widget child) {
    return AnalyticsStandaloneBackScope(
      embedded: widget.embedded,
      onBack: _handleBack,
      child: child,
    );
  }

  Widget _standaloneStatePage(Widget state) {
    return _withStandaloneSystemBack(
      AnalyticsStandaloneStatePage(onBack: _handleBack, child: state),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final preset = AnalyticsPresets.byKind(_activePresetKind);
    final availablePresets = _availablePresets();
    final statsProvider = context.watch<StatsProvider>();
    final configProvider = context.watch<ConfigProvider>();
    final filtersProvider = context.watch<AnalyticsFiltersProvider>();
    final profileProvider = context.watch<ProfileProvider>();
    final verification = context.watch<AccountVerificationProvider>();

    final viewerWallet = _resolveViewerWallet(profileProvider);
    final subjectId = _resolveSubjectId(preset, viewerWallet);
    final currentProfile = profileProvider.currentUser;
    final isOwner = WalletUtils.equals(viewerWallet, subjectId);
    final capabilities = AnalyticsCapabilityResolver.resolve(
      preset: preset,
      viewer: AnalyticsViewerContext(
        viewerWallet: viewerWallet,
        subjectId: subjectId,
        persona: profileProvider.userPersona,
        artistStatus: verification.artistStatus,
        institutionAccess: verification.institutionAccess,
        profileIsArtist: isOwner && (currentProfile?.isArtist ?? false),
        profileIsInstitution:
            isOwner && (currentProfile?.isInstitution ?? false),
        isAdmin: false,
        analyticsBuildAvailable: statsProvider.analyticsBuildAvailable,
        analyticsPreferenceEnabled: configProvider.enableAnalytics,
      ),
    );

    if (!capabilities.canView) {
      final reason =
          capabilities.blockedReason ?? AnalyticsBlockedReason.privateOnly;
      void openSettings() {
        final shellScope = DesktopShellScope.of(context);
        if (shellScope != null) {
          shellScope.pushScreen(
            const DesktopSettingsScreen(embeddedInShell: true),
          );
          return;
        }
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SettingsScreen()),
        );
      }

      final permissionState = AnalyticsPermissionState(
        title: AnalyticsBlockedCopy.title(l10n, reason),
        description: AnalyticsBlockedCopy.description(l10n, reason),
        actionLabel:
            reason == AnalyticsBlockedReason.analyticsDisabledByPreference
                ? l10n.analyticsBlockedOpenSettings
                : null,
        onAction: reason == AnalyticsBlockedReason.analyticsDisabledByPreference
            ? openSettings
            : null,
      );
      if (widget.profileFigures &&
          reason == AnalyticsBlockedReason.analyticsDisabledByPreference) {
        final figures = KubusEmptyState(
          message: l10n.analyticsProfileDisabledMessage,
          actionLabel: l10n.analyticsBlockedOpenSettings,
          onAction: openSettings,
        );
        if (widget.embedded) return figures;
        return _standaloneStatePage(figures);
      }
      if (widget.embedded) return permissionState;
      return _standaloneStatePage(permissionState);
    }

    final metrics = capabilities.allowedMetrics;
    if (metrics.isEmpty) {
      final empty = AnalyticsPermissionState(
        title: l10n.analyticsNoMetricsTitle,
        description: l10n.analyticsNoMetricsDescription,
      );
      if (widget.embedded) return empty;
      return _standaloneStatePage(empty);
    }

    final selectedMetric = _selectedMetric(
      preset: preset,
      metrics: metrics,
      filtersProvider: filtersProvider,
    );
    final timeframe = AnalyticsTimeWindow.normalizeTimeframe(
      filtersProvider.timeframeFor(preset.contextKey),
    );
    final window = AnalyticsTimeWindow.resolve(timeframe: timeframe);
    final groupBy = _groupByFor(preset, selectedMetric);
    final scope = capabilities.scope;
    final scopeValue = scope.apiValue;
    final entityType = preset.entityType.apiValue;

    final overviewMetrics = capabilities.allowedOverviewMetrics;
    final overviewMetricIds = overviewMetrics.map((m) => m.id).toList();
    final snapshotMetricIds = <String>[
      ...overviewMetricIds,
      if (!overviewMetricIds.contains(selectedMetric.id)) selectedMetric.id,
    ];

    if (subjectId.isNotEmpty) {
      unawaited(
        statsProvider.ensureSnapshot(
          entityType: entityType,
          entityId: subjectId,
          metrics: snapshotMetricIds,
          scope: scopeValue,
        ),
      );
    }

    final snapshot = subjectId.isEmpty
        ? null
        : statsProvider.getSnapshot(
            entityType: entityType,
            entityId: subjectId,
            metrics: snapshotMetricIds,
            scope: scopeValue,
          );
    final snapshotLoading = subjectId.isNotEmpty &&
        statsProvider.isSnapshotLoading(
          entityType: entityType,
          entityId: subjectId,
          metrics: snapshotMetricIds,
          scope: scopeValue,
        ) &&
        snapshot == null;
    final snapshotFailed = subjectId.isNotEmpty &&
        snapshot == null &&
        !snapshotLoading &&
        statsProvider.snapshotError(
              entityType: entityType,
              entityId: subjectId,
              metrics: snapshotMetricIds,
              scope: scopeValue,
            ) !=
            null;

    final canLoadSeries = AnalyticsMetricRegistry.supportsSeriesFor(
          metric: selectedMetric,
          entityType: preset.entityType,
          scope: scope,
        ) &&
        subjectId.isNotEmpty;
    if (canLoadSeries) {
      unawaited(
        statsProvider.ensureSeries(
          entityType: entityType,
          entityId: subjectId,
          metric: selectedMetric.id,
          bucket: window.bucket,
          timeframe: window.timeframe,
          from: window.currentFrom.toIso8601String(),
          to: window.currentTo.toIso8601String(),
          groupBy: groupBy?.apiValue,
          scope: scopeValue,
        ),
      );
      unawaited(
        statsProvider.ensureSeries(
          entityType: entityType,
          entityId: subjectId,
          metric: selectedMetric.id,
          bucket: window.bucket,
          timeframe: window.timeframe,
          from: window.previousFrom.toIso8601String(),
          to: window.previousTo.toIso8601String(),
          groupBy: groupBy?.apiValue,
          scope: scopeValue,
        ),
      );
    }

    final series = canLoadSeries
        ? statsProvider.getSeries(
            entityType: entityType,
            entityId: subjectId,
            metric: selectedMetric.id,
            bucket: window.bucket,
            timeframe: window.timeframe,
            from: window.currentFrom.toIso8601String(),
            to: window.currentTo.toIso8601String(),
            groupBy: groupBy?.apiValue,
            scope: scopeValue,
          )
        : null;
    final previousSeries = canLoadSeries
        ? statsProvider.getSeries(
            entityType: entityType,
            entityId: subjectId,
            metric: selectedMetric.id,
            bucket: window.bucket,
            timeframe: window.timeframe,
            from: window.previousFrom.toIso8601String(),
            to: window.previousTo.toIso8601String(),
            groupBy: groupBy?.apiValue,
            scope: scopeValue,
          )
        : null;
    final seriesLoading = canLoadSeries &&
        (statsProvider.isSeriesLoading(
              entityType: entityType,
              entityId: subjectId,
              metric: selectedMetric.id,
              bucket: window.bucket,
              timeframe: window.timeframe,
              from: window.currentFrom.toIso8601String(),
              to: window.currentTo.toIso8601String(),
              groupBy: groupBy?.apiValue,
              scope: scopeValue,
            ) ||
            statsProvider.isSeriesLoading(
              entityType: entityType,
              entityId: subjectId,
              metric: selectedMetric.id,
              bucket: window.bucket,
              timeframe: window.timeframe,
              from: window.previousFrom.toIso8601String(),
              to: window.previousTo.toIso8601String(),
              groupBy: groupBy?.apiValue,
              scope: scopeValue,
            ));
    final seriesError = canLoadSeries
        ? statsProvider.seriesError(
              entityType: entityType,
              entityId: subjectId,
              metric: selectedMetric.id,
              bucket: window.bucket,
              timeframe: window.timeframe,
              from: window.currentFrom.toIso8601String(),
              to: window.currentTo.toIso8601String(),
              groupBy: groupBy?.apiValue,
              scope: scopeValue,
            ) ??
            statsProvider.seriesError(
              entityType: entityType,
              entityId: subjectId,
              metric: selectedMetric.id,
              bucket: window.bucket,
              timeframe: window.timeframe,
              from: window.previousFrom.toIso8601String(),
              to: window.previousTo.toIso8601String(),
              groupBy: groupBy?.apiValue,
              scope: scopeValue,
            )
        : null;

    final summary = AnalyticsSeriesTools.summarize(
      current: series,
      previous: previousSeries,
      window: window,
    );

    final overviewCards = _overviewCards(
      l10n: l10n,
      snapshot: snapshot,
      overviewMetrics: overviewMetrics,
      selectedMetric: selectedMetric,
      total: series == null ? null : summary.currentTotal,
      summary: summary,
    );
    // A period nobody read has no peak, no average and nothing to compare.
    final seriesRead = series != null && previousSeries != null;
    final insights = seriesRead
        ? _insights(selectedMetric, summary, timeframe, l10n)
        : const <AnalyticsInsightData>[];
    final comparisons = seriesRead
        ? _comparisons(selectedMetric, summary, l10n)
        : const <AnalyticsComparisonData>[];
    void readSeriesAgain() {
      for (final (from, to) in [
        (window.currentFrom, window.currentTo),
        (window.previousFrom, window.previousTo),
      ]) {
        unawaited(
          statsProvider.ensureSeries(
            entityType: entityType,
            entityId: subjectId,
            metric: selectedMetric.id,
            bucket: window.bucket,
            timeframe: window.timeframe,
            from: from.toIso8601String(),
            to: to.toIso8601String(),
            groupBy: groupBy?.apiValue,
            scope: scopeValue,
            forceRefresh: true,
          ),
        );
      }
    }

    return _withStandaloneSystemBack(
      AnalyticsShellScaffold(
        embedded: widget.embedded,
        header: AnalyticsHeader(
          title: preset.localizedTitle(l10n),
          subtitle: preset.localizedSubtitle(l10n),
          scopeLabel: preset.localizedScopeLabel(l10n),
          icon: preset.icon,
          scopeBadge: capabilities.scope.localizedLabel(l10n),
          availablePresets: availablePresets,
          activePreset: preset,
          onPresetSelected: (kind) {
            setState(() => _activePresetKind = kind);
          },
          canExport: capabilities.canExport,
          onBack: widget.embedded ? null : _handleBack,
          onExport: () => unawaited(
            _exportAnalytics(
              preset: preset,
              metric: selectedMetric,
              summary: summary,
              window: window,
            ),
          ),
          onShare: () => unawaited(
            _shareAnalytics(
              preset: preset,
              metric: selectedMetric,
              summary: summary,
              timeframe: timeframe,
            ),
          ),
        ),
        filterBar: AnalyticsFilterBar(
          metrics: metrics,
          selectedMetricId: selectedMetric.id,
          timeframe: timeframe,
          onMetricChanged: (metricId) {
            filtersProvider.setMetricFor(
              preset.contextKey,
              metricId,
              allowedMetrics: metrics.map((metric) => metric.id),
            );
          },
          onTimeframeChanged: (next) {
            filtersProvider.setTimeframeFor(preset.contextKey, next);
          },
        ),
        filterSummary: AnalyticsFilterSummaryBar(
          metrics: metrics,
          selectedMetricId: selectedMetric.id,
          timeframe: timeframe,
          onMetricChanged: (metricId) {
            filtersProvider.setMetricFor(
              preset.contextKey,
              metricId,
              allowedMetrics: metrics.map((metric) => metric.id),
            );
          },
          onTimeframeChanged: (next) {
            filtersProvider.setTimeframeFor(preset.contextKey, next);
          },
        ),
        overview: snapshotFailed
            ? KubusProblemLine(
                l10n.commonDidNotLoad,
                retryLabel: l10n.commonRetry,
                onRetry: () => unawaited(
                  statsProvider.ensureSnapshot(
                    entityType: entityType,
                    entityId: subjectId,
                    metrics: snapshotMetricIds,
                    scope: scopeValue,
                    forceRefresh: true,
                  ),
                ),
              )
            : AnalyticsOverviewGrid(
                cards: overviewCards,
                isLoading: snapshotLoading,
                selectedMetricId: selectedMetric.id,
                onMetricSelected: (metricId) {
                  filtersProvider.setMetricFor(
                    preset.contextKey,
                    metricId,
                    allowedMetrics: metrics.map((metric) => metric.id),
                  );
                },
              ),
        trend: canLoadSeries
            ? AnalyticsTrendPanel(
                metric: selectedMetric,
                summary: summary,
                labels: window.labels(),
                timeframe: timeframe,
                isLoading: seriesLoading,
                error: seriesError,
                isRead: seriesRead,
                onRetry: readSeriesAgain,
              )
            : AnalyticsInlineEmptyState(
                title: l10n.analyticsSeriesUnavailableTitle,
                description: l10n.analyticsSeriesUnavailableDescription,
                kind: AnalyticsInlineStateKind.unsupported,
              ),
        insights: AnalyticsInsightsPanel(insights: insights),
        comparison: AnalyticsComparePanel(
          comparisons: comparisons,
          groupTotals: seriesRead ? summary.groupTotals : const <String, int>{},
        ),
      ),
    );
  }

  List<AnalyticsPreset> _availablePresets() {
    final kinds =
        widget.availablePresetKinds ?? <AnalyticsPresetKind>[widget.presetKind];
    return kinds.map(AnalyticsPresets.byKind).toList(growable: false);
  }

  AnalyticsMetricDefinition _selectedMetric({
    required AnalyticsPreset preset,
    required List<AnalyticsMetricDefinition> metrics,
    required AnalyticsFiltersProvider filtersProvider,
  }) {
    final initialMetricId = widget.initialMetricId?.trim();
    final fallback = initialMetricId?.isNotEmpty == true
        ? initialMetricId!
        : preset.defaultMetric.id;
    final initialMetric = initialMetricId?.isNotEmpty == true
        ? _metricById(metrics, initialMetricId!)
        : null;
    if (initialMetric != null) {
      final seedKey = '${preset.contextKey}:${initialMetric.id}';
      if (_seededInitialMetricKey != seedKey) {
        _seededInitialMetricKey = seedKey;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          filtersProvider.setMetricFor(
            preset.contextKey,
            initialMetric.id,
            allowedMetrics: metrics.map((metric) => metric.id),
          );
        });
        return initialMetric;
      }
    }

    final stored = filtersProvider.metricFor(
      preset.contextKey,
      fallback: fallback,
    );
    for (final metric in metrics) {
      if (metric.id == stored) return metric;
    }
    for (final metric in metrics) {
      if (metric.id == fallback) return metric;
    }
    return metrics.first;
  }

  AnalyticsMetricDefinition? _metricById(
    List<AnalyticsMetricDefinition> metrics,
    String metricId,
  ) {
    for (final metric in metrics) {
      if (metric.id == metricId) return metric;
    }
    return null;
  }

  AnalyticsGroupBy? _groupByFor(
    AnalyticsPreset preset,
    AnalyticsMetricDefinition metric,
  ) {
    final preferred = preset.defaultGroupBy ?? metric.defaultGroupBy;
    if (preferred != null && metric.supportedGroupBys.contains(preferred)) {
      return preferred;
    }
    return null;
  }

  String _resolveViewerWallet(
    ProfileProvider profileProvider,
  ) {
    // "Me" is the signed-in account; a stored wallet with no session is not.
    return WalletUtils.canonical(profileProvider.currentUser?.walletAddress);
  }

  String _resolveSubjectId(AnalyticsPreset preset, String viewerWallet) {
    if (preset.entityType == AnalyticsEntityType.platform) return 'global';
    if (preset.entityType == AnalyticsEntityType.dao) return 'governance';
    final explicit = widget.entityId?.trim() ?? '';
    if (explicit.isNotEmpty) return explicit;
    return viewerWallet.trim();
  }

  List<AnalyticsOverviewCardData> _overviewCards({
    required AppLocalizations l10n,
    required StatsSnapshot? snapshot,
    required List<AnalyticsMetricDefinition> overviewMetrics,
    required AnalyticsMetricDefinition selectedMetric,
    required num? total,
    required AnalyticsSeriesSummary summary,
  }) {
    // A figure nobody counted is not a zero.
    String figure(AnalyticsMetricDefinition metric, num? value) => value == null
        ? '\u2013'
        : metric.formatValue(value, locale: l10n.localeName);
    final cards = <AnalyticsOverviewCardData>[];
    for (final metric in overviewMetrics.take(4)) {
      cards.add(
        AnalyticsOverviewCardData(
          metricId: metric.id,
          title: metric.localizedLabel(l10n),
          value: figure(metric, snapshot?.countFor(metric.id)),
          icon: metric.icon,
          subtitle: metric.localizedDescription(l10n),
        ),
      );
    }
    final selectedAlreadyShown =
        overviewMetrics.take(4).any((metric) => metric.id == selectedMetric.id);
    if (!selectedAlreadyShown) {
      cards.add(
        AnalyticsOverviewCardData(
          metricId: selectedMetric.id,
          title: selectedMetric.localizedLabel(l10n),
          value: figure(
              selectedMetric, snapshot?.countFor(selectedMetric.id) ?? total),
          icon: selectedMetric.icon,
          subtitle: selectedMetric.localizedDescription(l10n),
          changeLabel: summary.hasData
              ? _formatChange(l10n, summary.changePercent)
              : null,
          // A flat period is neither a gain nor a loss (see _formatChange).
          isPositive:
              summary.changePercent == null || summary.changePercent == 0
                  ? null
                  : summary.changePercent! >= 0,
        ),
      );
    }
    return cards;
  }

  List<AnalyticsInsightData> _insights(
    AnalyticsMetricDefinition metric,
    AnalyticsSeriesSummary summary,
    String timeframe,
    AppLocalizations l10n,
  ) {
    if (!summary.hasData) return const <AnalyticsInsightData>[];
    final activeBuckets = summary.values.where((value) => value > 0).length;
    final totalBuckets = summary.values.length;
    final trend = summary.changePercent;
    final metricLabel = metric.localizedLabel(l10n);
    final insights = <AnalyticsInsightData>[
      AnalyticsInsightData(
        title: l10n.analyticsInsightActivePatternTitle(timeframe.toUpperCase()),
        description: l10n.analyticsInsightActivePatternDescription(
          activeBuckets,
          totalBuckets,
          metricLabel.toLowerCase(),
        ),
        icon: Icons.calendar_today_outlined,
      ),
      AnalyticsInsightData(
        title: l10n.analyticsInsightPeakTitle,
        description: l10n.analyticsInsightPeakDescription(
          metric.formatValue(summary.peak, locale: l10n.localeName),
        ),
        icon: Icons.trending_up_outlined,
      ),
    ];
    if (trend != null) {
      insights.add(
        AnalyticsInsightData(
          title: trend >= 0
              ? l10n.analyticsInsightMomentumUpTitle
              : l10n.analyticsInsightMomentumDownTitle,
          description: l10n.analyticsInsightMomentumDescription(
            metricLabel,
            _formatChange(l10n, trend),
          ),
          icon: trend >= 0
              ? Icons.arrow_upward_outlined
              : Icons.arrow_downward_outlined,
        ),
      );
    }
    return insights;
  }

  List<AnalyticsComparisonData> _comparisons(
    AnalyticsMetricDefinition metric,
    AnalyticsSeriesSummary summary,
    AppLocalizations l10n,
  ) {
    if (summary.values.isEmpty && summary.previousValues.isEmpty) {
      return const <AnalyticsComparisonData>[];
    }
    return <AnalyticsComparisonData>[
      AnalyticsComparisonData(
        label: l10n.analyticsComparisonTotal,
        currentValue:
            metric.formatValue(summary.currentTotal, locale: l10n.localeName),
        previousValue:
            metric.formatValue(summary.previousTotal, locale: l10n.localeName),
        isPositive: summary.currentTotal >= summary.previousTotal,
      ),
      AnalyticsComparisonData(
        label: l10n.analyticsComparisonAverageBucketLabel,
        currentValue:
            metric.formatValue(summary.average, locale: l10n.localeName),
        previousValue: metric.formatValue(summary.previousAverage,
            locale: l10n.localeName),
        isPositive: summary.average >= summary.previousAverage,
      ),
      AnalyticsComparisonData(
        label: l10n.analyticsKeyMetricConsistency,
        currentValue: '${(summary.consistency * 100).toStringAsFixed(0)}%',
        previousValue: l10n.analyticsComparisonActivityCoverage,
        isPositive: summary.consistency >= 0.5,
      ),
    ];
  }

  String _formatChange(AppLocalizations l10n, double? value) {
    if (value == null) return l10n.commonNotAvailableShort;
    if (value == 0) return '0.0%';
    return '${value >= 0 ? '+' : '-'}${value.abs().toStringAsFixed(1)}%';
  }

  Future<void> _shareAnalytics({
    required AnalyticsPreset preset,
    required AnalyticsMetricDefinition metric,
    required AnalyticsSeriesSummary summary,
    required String timeframe,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final metricLabel = metric.localizedLabel(l10n);
    final presetTitle = preset.localizedTitle(l10n);
    await AnalyticsExport.shareSummary(
      context,
      title: presetTitle,
      metricLabel: metricLabel,
      timeframe: timeframe,
      totalValue:
          metric.formatValue(summary.currentTotal, locale: l10n.localeName),
      changeValue: _formatChange(l10n, summary.changePercent),
    );
  }

  Future<void> _exportAnalytics({
    required AnalyticsPreset preset,
    required AnalyticsMetricDefinition metric,
    required AnalyticsSeriesSummary summary,
    required AnalyticsTimeWindow window,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final metricLabel = metric.localizedLabel(l10n);
    await AnalyticsExport.exportCsv(
      context,
      title: preset.localizedTitle(l10n),
      metricLabel: metricLabel,
      labels: window.labels(),
      values: summary.values,
      previousValues: summary.previousValues,
      hasData: summary.hasData,
    );
  }
}
