import 'package:flutter/material.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';

import '../../../features/analytics/analytics_presets.dart';
import '../../../features/analytics/unified_analytics_screen.dart';

class ArtistAnalytics extends StatelessWidget with DesktopPageHead {
  const ArtistAnalytics({super.key});

  @override
  Widget build(BuildContext context) {
    return const UnifiedAnalyticsScreen(
      presetKind: AnalyticsPresetKind.artist,
      embedded: true,
    );
  }
}
