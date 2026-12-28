import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/analytics_filters_provider.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/kubus_pressable.dart';
import '../../../widgets/common/kubus_problem_line.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/inline_loading.dart';
import '../analytics_metric_registry.dart';
import '../analytics_time.dart';
import 'analytics_period_bars.dart';

/// The chosen figure over one period: the five periods, its total, the change
/// and the columns.
class AnalyticsPeriod extends StatelessWidget {
  const AnalyticsPeriod({
    super.key,
    required this.metric,
    required this.window,
    required this.summary,
    required this.hasSeries,
    required this.isRead,
    required this.failed,
    required this.onTimeframeChanged,
    this.onRetry,
  });

  final AnalyticsMetricDefinition metric;
  final AnalyticsTimeWindow window;
  final AnalyticsSeriesSummary summary;

  /// False for a figure that is only counted as it stands now.
  final bool hasSeries;

  /// Whether both periods were read. Until then there is no total to show.
  final bool isRead;
  final bool failed;
  final ValueChanged<String> onTimeframeChanged;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final label = metric.localizedLabel(l10n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            l10n.analyticsChartOverTimeTitle(label),
            style: type.subheading,
          ),
        ),
        const SizedBox(height: KubusSpace.s13),
        if (!hasSeries)
          Text(l10n.analyticsSeriesUnavailableDescription, style: type.body)
        else ...<Widget>[
          _periods(l10n),
          const SizedBox(height: KubusSpace.s21),
          _figures(context, l10n, label),
        ],
      ],
    );
  }

  Widget _periods(AppLocalizations l10n) {
    final names = <String, (String, String)>{
      '24h': (
        l10n.analyticsPeriodShort24h,
        l10n.analyticsTimeframeLabel24h,
      ),
      '7d': (l10n.analyticsPeriodShort7d, l10n.analyticsTimeframeLabel7d),
      '30d': (l10n.analyticsPeriodShort30d, l10n.analyticsTimeframeLabel30d),
      '90d': (l10n.analyticsPeriodShort90d, l10n.analyticsTimeframeLabel90d),
      '1y': (l10n.analyticsPeriodShort1y, l10n.analyticsTimeframeLabel1y),
    };
    return Wrap(
      spacing: KubusSpace.s8,
      runSpacing: KubusSpace.s8,
      children: <Widget>[
        for (final timeframe in AnalyticsFiltersProvider.allowedTimeframes)
          KubusPressable(
            key: ValueKey<String>('analytics-period-$timeframe'),
            label: names[timeframe]!.$2,
            tooltip: names[timeframe]!.$2,
            selected: timeframe == window.timeframe,
            focusGap: 0,
            onPressed: () => onTimeframeChanged(timeframe),
            child: HomeChoiceLabel(
              names[timeframe]!.$1,
              selected: timeframe == window.timeframe,
            ),
          ),
      ],
    );
  }

  Widget _figures(BuildContext context, AppLocalizations l10n, String label) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle style) =>
        scaler.scale(style.fontSize!) * style.height!;
    final chartHeight = KubusGrid.of(context).isDesktop ? 360.0 : 233.0;
    if (failed && !isRead) {
      return Align(
        alignment: AlignmentDirectional.topStart,
        child: KubusProblemLine(
          l10n.commonDidNotLoad,
          retryLabel: l10n.commonRetry,
          onRetry: onRetry,
        ),
      );
    }
    if (!isRead) {
      // As high as what will stand here, so that the page does not jump.
      return SizedBox(
        key: const ValueKey<String>('analytics-chart-room'),
        height: line(type.numeral) +
            line(type.small) * 3 +
            chartHeight +
            KubusSpace.s13 * 2 +
            KubusSpace.s8 * 2,
        child: Align(
          alignment: AlignmentDirectional.topStart,
          child: InlineLoading.square(
            color: colors.ink,
            semanticLabel: l10n.commonLoading,
          ),
        ),
      );
    }
    String format(num value) =>
        metric.formatValue(value, locale: l10n.localeName);
    final change = summary.changePercent;
    final changeText = summary.previousTotal > 0 && change != null
        ? l10n.analyticsChangeOnPeriodBefore(
            analyticsChangeLabel(l10n, change),
          )
        : null;
    final total = Wrap(
      key: const ValueKey<String>('analytics-period-total'),
      spacing: KubusSpace.s13,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: <Widget>[
        Text(format(summary.currentTotal), style: type.numeral),
        if (changeText != null)
          Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s8),
            child: Text(changeText, style: type.small),
          ),
      ],
    );
    if (!summary.hasData) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          total,
          const SizedBox(height: KubusSpace.s13),
          Text(l10n.analyticsNothingInPeriod, style: type.body),
        ],
      );
    }
    final dates = analyticsColumnDates(window);
    String name(int index) => analyticsColumnName(
          dates[index],
          window.bucket,
          l10n.localeName,
        );
    String axis(int index) => window.timeframe == '1y'
        ? DateFormat.yMMM(l10n.localeName).format(dates[index])
        : name(index);
    var highest = 0;
    for (var i = 1; i < summary.values.length; i++) {
      if (summary.values[i] > summary.values[highest]) highest = i;
    }
    final period = switch (window.timeframe) {
      '24h' => l10n.analyticsTimeframeLabel24h,
      '7d' => l10n.analyticsTimeframeLabel7d,
      '90d' => l10n.analyticsTimeframeLabel90d,
      '1y' => l10n.analyticsTimeframeLabel1y,
      _ => l10n.analyticsTimeframeLabel30d,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        total,
        const SizedBox(height: KubusSpace.s13),
        AnalyticsPeriodBars(
          values: summary.values,
          previousValues: summary.previousValues,
          height: chartHeight,
          axisLabels: <String>[
            axis(0),
            axis(dates.length ~/ 2),
            axis(dates.length - 1),
          ],
          readout: (index) => l10n.analyticsChartReadout(
            name(index),
            format(summary.values[index]),
            format(summary.previousValues[index]),
          ),
          summary: l10n.analyticsChartSummary(
            label,
            period,
            format(summary.currentTotal),
            format(summary.values[highest]),
            name(highest),
          ),
        ),
        const SizedBox(height: KubusSpace.s13),
        Wrap(
          spacing: KubusSpace.s21,
          runSpacing: KubusSpace.s8,
          children: <Widget>[
            _key(context, colors.active, l10n.analyticsThisPeriodLabel),
            _key(context, colors.offset, l10n.analyticsPeriodBeforeLabel),
          ],
        ),
      ],
    );
  }

  Widget _key(BuildContext context, Color color, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ColoredBox(
            color: color,
            child: const SizedBox.square(dimension: KubusSpace.s13),
          ),
          const SizedBox(width: KubusSpace.s8),
          Flexible(
            child: Text(label, style: KubusFamilyType.of(context).small),
          ),
        ],
      );
}

/// A change in percent with its sign; a flat period has none.
String analyticsChangeLabel(AppLocalizations l10n, double? value) {
  if (value == null) return l10n.commonNotAvailableShort;
  final share = NumberFormat.decimalPercentPattern(
    locale: l10n.localeName,
    decimalDigits: 1,
  ).format(value.abs() / 100);
  if (value == 0) return share;
  return '${value > 0 ? '+' : '-'}$share';
}
