import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Release builds must not expose developer controls through Settings.
///
/// Widget tests always run in debug mode, so `kDebugMode` cannot be flipped
/// here. Instead this guard checks that Settings delegates its developer rows
/// to one widget with an unconditional compile-time release guard.
void main() {
  test('Settings has no role simulation and isolates developer rows', () {
    final libSources = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => !file.path.replaceAll('\\', '/').contains('/l10n/'))
        .map((file) => file.readAsStringSync())
        .join('\n');
    expect(libSources, isNot(contains('setRoleFlags')));
    expect(libSources, isNot(contains('settingsRoleSimulation')));

    final settings =
        File('lib/screens/settings_screen_parts/settings_screen_p1.dart')
            .readAsStringSync();
    expect(settings, contains('const SettingsDeveloperSection()'));
    expect(settings, isNot(contains('PlatformDebugWidget')));
    expect(settings, isNot(contains('MapPerformanceDebug')));

    final developerWidget =
        File('lib/widgets/debug/settings_developer_section.dart')
            .readAsStringSync();
    expect(
      developerWidget,
      contains('if (!kDebugMode) return const SizedBox.shrink();'),
    );
    expect(developerWidget, contains('PlatformDebugWidget'));
    expect(developerWidget, contains('MapPerformanceDebug'));
  });
}
