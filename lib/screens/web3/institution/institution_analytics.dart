import 'package:flutter/material.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';

import '../../../features/analytics/analytics_presets.dart';
import '../../../features/analytics/unified_analytics_screen.dart';

class InstitutionAnalytics extends StatelessWidget with DesktopPageHead {
  const InstitutionAnalytics({super.key, this.embedded = true});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    return UnifiedAnalyticsScreen(
      presetKind: AnalyticsPresetKind.institution,
      embedded: embedded || DesktopPagePresentation.maybeOf(context) != null,
    );
  }
}
