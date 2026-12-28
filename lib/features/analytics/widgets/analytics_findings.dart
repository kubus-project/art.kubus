import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../analytics_metric_registry.dart';
import '../analytics_view_models.dart';

/// What stands out, the comparison with the period before and the breakdown:
/// one under the other, or side by side where there is room.
class AnalyticsFindings extends StatelessWidget {
  const AnalyticsFindings({
    super.key,
    required this.insights,
    required this.comparisons,
    required this.groupTotals,
  });

  final List<AnalyticsInsightData> insights;
  final List<AnalyticsComparisonData> comparisons;
  final Map<String, int> groupTotals;

  /// From this width the two stand side by side.
  static const double columnsFrom = 640;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(bottom: KubusSpace.s13),
          child: Semantics(
            header: true,
            child: Text(text, style: type.subheading),
          ),
        );
    final standsOut = Column(
      key: const ValueKey<String>('analytics-stands-out'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        heading(l10n.analyticsSectionInsights),
        for (final insight in insights)
          Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s21),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(insight.title, style: type.rowTitle),
                const SizedBox(height: KubusSpace.s8),
                Text(insight.description, style: type.body),
              ],
            ),
          ),
      ],
    );
    final compared = Column(
      key: const ValueKey<String>('analytics-compared'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        heading(l10n.analyticsComparisonSectionTitle),
        for (final item in comparisons)
          _row(
            context,
            item.label,
            item.currentValue,
            below: l10n.analyticsPreviousValueLabel(item.previousValue),
          ),
        if (groupTotals.isNotEmpty) ...<Widget>[
          const SizedBox(height: KubusSpace.s34),
          heading(l10n.analyticsBreakdownSectionTitle),
          for (final entry in groupTotals.entries.take(5))
            _row(
              context,
              _groupName(entry.key, l10n),
              AnalyticsMetricRegistry.formatCompact(
                entry.value,
                locale: l10n.localeName,
              ),
            ),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= columnsFrom
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: standsOut),
                const SizedBox(width: KubusSpace.s34),
                Expanded(child: compared),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                standsOut,
                const SizedBox(height: KubusSpace.s34),
                compared,
              ],
            ),
    );
  }

  Widget _row(
    BuildContext context,
    String name,
    String value, {
    String? below,
  }) {
    final type = KubusFamilyType.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: KubusSpace.s55),
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: KubusColorRoles.of(context).rule),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(name, style: type.body),
                if (below != null) Text(below, style: type.small),
              ],
            ),
          ),
          const SizedBox(width: KubusSpace.s13),
          Text(value, style: type.rowTitle),
        ],
      ),
    );
  }

  String _groupName(String group, AppLocalizations l10n) {
    final raw = group.trim();
    if (raw.isEmpty) return l10n.commonUnknown;
    final spaced = raw.replaceAll('_', ' ').replaceAll('-', ' ');
    return spaced[0].toUpperCase() + spaced.substring(1);
  }
}
