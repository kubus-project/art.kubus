import 'package:flutter/material.dart';

import '../../features/analytics/analytics_presets.dart';
import '../../features/analytics/unified_analytics_screen.dart';
import '../../services/stats_api_service.dart';

class AdvancedStatsScreen extends StatelessWidget {
  const AdvancedStatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return UnifiedAnalyticsScreen(
      presetKind: AnalyticsPresetKind.profile,
      initialMetricId: StatsApiService.metricFromUiStatType('Engagement'),
    );
  }
}
