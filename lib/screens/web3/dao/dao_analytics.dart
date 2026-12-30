import 'package:flutter/material.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';

import '../../../features/analytics/analytics_presets.dart';
import '../../../features/analytics/unified_analytics_screen.dart';
import '../../../widgets/navigation/kubus_island.dart';

class DAOAnalytics extends StatelessWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const DAOAnalytics({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    return UnifiedAnalyticsScreen(
      presetKind: AnalyticsPresetKind.dao,
      embedded: embedded || DesktopPagePresentation.maybeOf(context) != null,
    );
  }
}
