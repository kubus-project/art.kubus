import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the figures folder draws no Material icon and no glass', () {
    final forbidden = RegExp(r'\bIcons\.|LiquidGlass|FrostedContainer|'
        r'BackdropFilter|BackdropGlass|KubusGlass|glass_components');
    final found = <String>[
      for (final file in Directory('lib/features/analytics')
          .listSync(recursive: true)
          .whereType<File>())
        // The metric registry is data other pages read; its icons are theirs.
        if (!file.path.endsWith('analytics_metric_registry.dart') &&
            forbidden.hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(found, isEmpty);
  });
}
