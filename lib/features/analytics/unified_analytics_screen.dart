import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/analytics_filters_provider.dart';
import '../../providers/config_provider.dart';
import '../../providers/account_verification_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/stats_provider.dart';
import '../../utils/wallet_utils.dart';
import '../web3/web3_entry_gate.dart';
import '../../screens/settings_screen.dart';
import '../../screens/desktop/desktop_settings_screen.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../../screens/desktop/web3/desktop_connect_wallet_screen.dart';
import '../../core/shell_routes.dart';
import '../../services/backend_api_service.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_empty_state.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/states/kubus_product_states.dart';
import 'analytics_blocked_copy.dart';
import 'analytics_capability_resolver.dart';
import 'analytics_entity_registry.dart';
import 'analytics_export.dart';
import 'analytics_metric_registry.dart';
import 'analytics_presets.dart';
import 'analytics_time.dart';
import 'analytics_view_models.dart';
import 'widgets/analytics_figure.dart';
import 'widgets/analytics_findings.dart';
import 'widgets/analytics_period.dart';
import 'widgets/analytics_period_bars.dart';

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

  /// The head of the page, or nothing of it where a host has drawn one: the
  /// Studio's own page, or a shell that names the page itself.
  Widget _frame({
    required KubusPlace place,
    required List<Widget> slivers,
    List<Widget> side = const <Widget>[],
    Widget? actions,
    Future<void> Function()? onRefresh,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final hosted = widget.embedded &&
        (context.findAncestorWidgetOfExactType<KubusPage>() != null ||
            DesktopPagePresentation.maybeOf(context)?.owner ==
                DesktopHeadOwner.shell);
    if (!hosted) {
      return _withStandaloneSystemBack(
        KubusPage(
          title: l10n.analyticsFiguresTitle,
          place: place,
          embedded: widget.embedded,
          shellMenu: widget.embedded,
          onBack: widget.embedded ? null : _handleBack,
          actions: actions,
          onRefresh: onRefresh,
          side: side,
          sideReads: true,
          slivers: slivers,
        ),
      );
    }
    Widget body = CustomScrollView(
      slivers: <Widget>[
        if (actions != null)
          SliverToBoxAdapter(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: actions,
            ),
          ),
        for (final part in side) SliverToBoxAdapter(child: part),
        // On a phone the period brings this space itself.
        if (side.isNotEmpty && KubusGrid.of(context).isDesktop)
          const SliverToBoxAdapter(child: SizedBox(height: KubusSpace.s55)),
        ...slivers,
        const SliverToBoxAdapter(child: SizedBox(height: KubusSpace.s55)),
      ],
    );
    if (onRefresh != null) {
      body = RefreshIndicator(onRefresh: onRefresh, child: body);
    }
    return body;
  }

  KubusPlace _placeFor(AnalyticsPresetKind kind) => switch (kind) {
        AnalyticsPresetKind.profile ||
        AnalyticsPresetKind.platform =>
          KubusPlace.profile,
        AnalyticsPresetKind.artist => KubusPlace.studio,
        AnalyticsPresetKind.institution => KubusPlace.institution,
        AnalyticsPresetKind.community => KubusPlace.community,
        AnalyticsPresetKind.dao => KubusPlace.governance,
      };

  Widget _emptyPage(String message, String actionLabel, VoidCallback action) {
    return _frame(
      place: _placeFor(_activePresetKind),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: KubusEmptyState(
            message: message,
            actionLabel: actionLabel,
            onAction: action,
          ),
        ),
      ],
    );
  }

  void _openSettings() {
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

  void _openMap() {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.navigateToRoute(ShellRoutes.map);
      return;
    }
    Navigator.of(context).pushReplacementNamed(ShellRoutes.map);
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
      final blocked =
          capabilities.blockedReason ?? AnalyticsBlockedReason.privateOnly;
      // Whose figures these are is not known yet.
      if (profileProvider.isAccountArriving &&
          blocked != AnalyticsBlockedReason.analyticsDisabledByPreference) {
        return _frame(
          place: _placeFor(_activePresetKind),
          slivers: const <Widget>[
            SliverToBoxAdapter(
              child: KubusSectionLoading(rows: 4, rowHeight: 89),
            ),
          ],
        );
      }
      if (profileProvider.isAccountUnread &&
          blocked != AnalyticsBlockedReason.analyticsDisabledByPreference) {
        return _emptyPage(l10n.commonDidNotLoad, l10n.commonRetry,
            profileProvider.readAccountAgain);
      }
      // The store version has no wallet to connect and never names one.
      final reason = blocked == AnalyticsBlockedReason.walletRequired &&
              !Web3EntryGate.canOpenRoute('/connect-wallet')
          ? AnalyticsBlockedReason.analyticsUnavailable
          : blocked;
      return switch (reason) {
        AnalyticsBlockedReason.analyticsDisabledByPreference => _emptyPage(
            widget.profileFigures
                ? l10n.analyticsProfileDisabledMessage
                : AnalyticsBlockedCopy.description(l10n, reason),
            l10n.analyticsBlockedOpenSettings,
            _openSettings,
          ),
        AnalyticsBlockedReason.walletRequired => _emptyPage(
            AnalyticsBlockedCopy.description(l10n, reason),
            l10n.authConnectWalletButton,
            () => openConnectWallet(context),
          ),
        _ => _emptyPage(
            AnalyticsBlockedCopy.description(l10n, reason),
            l10n.analyticsBlockedOpenMap,
            _openMap,
          ),
      };
    }

    final metrics = capabilities.allowedMetrics;
    if (metrics.isEmpty) {
      return _emptyPage(
        l10n.analyticsNoMetricsDescription,
        l10n.analyticsBlockedOpenMap,
        _openMap,
      );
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

    // A figure nobody counted is not a zero.
    AnalyticsFigureData figure(AnalyticsMetricDefinition metric, num? value) =>
        AnalyticsFigureData(
          metricId: metric.id,
          title: metric.localizedLabel(l10n),
          value: value == null
              ? '\u2013'
              : metric.formatValue(value, locale: l10n.localeName),
          description: metric.localizedDescription(l10n),
        );
    final shown = overviewMetrics.take(4).toList(growable: false);
    final selectedShown = shown.any((m) => m.id == selectedMetric.id);
    final chosen = figure(
      selectedMetric,
      snapshot?.countFor(selectedMetric.id) ??
          (selectedShown || series == null ? null : summary.currentTotal),
    );
    final others = <AnalyticsFigureData>[
      for (final metric in shown)
        if (metric.id != selectedMetric.id)
          figure(metric, snapshot?.countFor(metric.id)),
    ];

    // A period nobody read has no peak, no average and nothing to compare.
    final seriesRead = series != null && previousSeries != null;
    final seriesFailed = !seriesRead && seriesError != null;
    final bothFailed = snapshotFailed && seriesFailed;

    void chooseMetric(String metricId) => filtersProvider.setMetricFor(
          preset.contextKey,
          metricId,
          allowedMetrics: metrics.map((metric) => metric.id),
        );

    Future<void> readSnapshotAgain() async {
      if (subjectId.isEmpty) return;
      await statsProvider.ensureSnapshot(
        entityType: entityType,
        entityId: subjectId,
        metrics: snapshotMetricIds,
        scope: scopeValue,
        forceRefresh: true,
      );
    }

    Future<void> readSeriesAgain() async {
      if (!canLoadSeries) return;
      await Future.wait<void>(<Future<void>>[
        for (final (from, to) in [
          (window.currentFrom, window.currentTo),
          (window.previousFrom, window.previousTo),
        ])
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
      ]);
    }

    Future<void> readAgain() async {
      await Future.wait<void>(
        <Future<void>>[readSnapshotAgain(), readSeriesAgain()],
      );
    }

    Widget problem(Future<void> Function() again) => KubusProblemLine(
          l10n.commonDidNotLoad,
          retryLabel: l10n.commonRetry,
          onRetry: () => unawaited(again()),
        );

    final side = <Widget>[
      Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (availablePresets.length > 1) ...<Widget>[
              HomeChoices(
                <String>[
                  for (final item in availablePresets)
                    item.localizedScopeLabel(l10n),
                ],
                availablePresets.indexWhere((p) => p.kind == preset.kind),
                (index) => setState(
                  () => _activePresetKind = availablePresets[index].kind,
                ),
                choiceKeyPrefix: 'analytics-preset',
              ),
              const SizedBox(height: KubusSpace.s21),
            ],
            if (bothFailed)
              problem(readAgain)
            else if (snapshotFailed)
              problem(readSnapshotAgain)
            else
              AnalyticsFigure(
                chosen: chosen,
                others: others,
                isLoading: snapshotLoading,
                onChosen: chooseMetric,
                onAll: metrics.length > others.length + 1
                    ? () => showAnalyticsFiguresSheet(
                          context: context,
                          figures: <AnalyticsFigureData>[
                            for (final metric in metrics) figure(metric, null),
                          ],
                          chosenId: selectedMetric.id,
                          onChosen: chooseMetric,
                        )
                    : null,
              ),
          ],
        ),
      ),
    ];

    final actions = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            HomeSquare(
              key: const ValueKey<String>('analytics-share'),
              KubusGlyph.share,
              l10n.commonShare,
              () => unawaited(
                _shareAnalytics(
                  preset: preset,
                  metric: selectedMetric,
                  summary: summary,
                  timeframe: timeframe,
                ),
              ),
            ),
            if (capabilities.canExport)
              HomeSquare(
                key: const ValueKey<String>('analytics-export'),
                KubusGlyph.download,
                l10n.analyticsExportAction,
                () => unawaited(
                  _exportAnalytics(
                    preset: preset,
                    metric: selectedMetric,
                    summary: summary,
                    window: window,
                  ),
                ),
              ),
          ],
        ),
        // Ends with the page's column, as the marks of the squares do.
        Padding(
          padding: const EdgeInsetsDirectional.only(end: KubusSpace.s13),
          child: Builder(
            builder: (context) => Text(
              capabilities.scope.localizedLabel(l10n),
              style: KubusFamilyType.of(context).small,
            ),
          ),
        ),
      ],
    );

    return _frame(
      place: _placeFor(preset.kind),
      actions: actions,
      onRefresh: readAgain,
      side: side,
      slivers: <Widget>[
        if (!bothFailed)
          SliverToBoxAdapter(
            child: Builder(
              builder: (context) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (!KubusGrid.of(context).isDesktop)
                    const SizedBox(height: KubusSpace.s55),
                  AnalyticsPeriod(
                    metric: selectedMetric,
                    window: window,
                    summary: summary,
                    hasSeries: canLoadSeries,
                    isRead: seriesRead,
                    failed: seriesFailed,
                    onRetry: () => unawaited(readSeriesAgain()),
                    onTimeframeChanged: (next) => filtersProvider
                        .setTimeframeFor(preset.contextKey, next),
                  ),
                  if (seriesRead && summary.hasData) ...<Widget>[
                    const SizedBox(height: KubusSpace.s55),
                    AnalyticsFindings(
                      insights:
                          _insights(selectedMetric, summary, window, l10n),
                      comparisons:
                          _comparisons(selectedMetric, summary, window, l10n),
                      groupTotals: summary.groupTotals,
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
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

  List<AnalyticsInsightData> _insights(
    AnalyticsMetricDefinition metric,
    AnalyticsSeriesSummary summary,
    AnalyticsTimeWindow window,
    AppLocalizations l10n,
  ) {
    final active = summary.values.where((value) => value > 0).length;
    final total = summary.values.length;
    final label = metric.localizedLabel(l10n);
    final dates = analyticsColumnDates(window);
    final peaks = [
      for (var i = 0; i < summary.values.length; i++)
        if (summary.values[i] == summary.peak)
          analyticsColumnName(dates[i], window.bucket, l10n.localeName),
    ];
    // The latest ones, when many share the highest number.
    final peakDate = peaks.length > 3
        ? '… ${peaks.sublist(peaks.length - 3).join(', ')}'
        : peaks.join(', ');
    final peak = metric.formatValue(summary.peak, locale: l10n.localeName);
    return <AnalyticsInsightData>[
      AnalyticsInsightData(
        title: switch (window.bucket) {
          'hour' => l10n.analyticsFindingHoursTitle(label, active, total),
          'week' => l10n.analyticsFindingWeeksTitle(label, active, total),
          _ => l10n.analyticsFindingDaysTitle(label, active, total),
        },
        description: l10n.analyticsFindingRestBody(total - active),
      ),
      AnalyticsInsightData(
        title: switch (window.bucket) {
          'hour' => l10n.analyticsFindingPeakHour(peak),
          'week' => l10n.analyticsFindingPeakWeek(peak),
          _ => l10n.analyticsFindingPeakDay(peak),
        },
        description: l10n.analyticsFindingPeakBody(peakDate),
      ),
    ];
  }

  List<AnalyticsComparisonData> _comparisons(
    AnalyticsMetricDefinition metric,
    AnalyticsSeriesSummary summary,
    AnalyticsTimeWindow window,
    AppLocalizations l10n,
  ) {
    String format(num value) =>
        metric.formatValue(value, locale: l10n.localeName);
    int active(List<double> values) =>
        values.where((value) => value > 0).length;
    return <AnalyticsComparisonData>[
      AnalyticsComparisonData(
        label: l10n.analyticsComparisonTotal,
        currentValue: format(summary.currentTotal),
        previousValue: format(summary.previousTotal),
      ),
      AnalyticsComparisonData(
        label: switch (window.bucket) {
          'hour' => l10n.analyticsComparisonAveragePerHour,
          'week' => l10n.analyticsComparisonAveragePerWeek,
          _ => l10n.analyticsComparisonAveragePerDay,
        },
        currentValue: format(summary.average),
        previousValue: format(summary.previousAverage),
      ),
      AnalyticsComparisonData(
        label: switch (window.bucket) {
          'hour' => l10n.analyticsActiveHoursLabel,
          'week' => l10n.analyticsActiveWeeksLabel,
          _ => l10n.analyticsActiveDaysLabel,
        },
        currentValue: '${active(summary.values)}',
        previousValue: '${active(summary.previousValues)}',
      ),
    ];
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
      changeValue: analyticsChangeLabel(l10n, summary.changePercent),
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
