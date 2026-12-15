import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Home source uses family glyphs instead of Material icons', () async {
    final paths = <String>{
      ...Directory('lib/widgets/home')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .map((file) => file.path.replaceAll('\\', '/')),
      for (final path in <String>[
        'lib/screens/home_updates_screen.dart',
        'lib/screens/home_metrics.dart',
        'lib/screens/home_screen.dart',
        'lib/screens/desktop/desktop_home_screen.dart',
      ])
        if (File(path).existsSync()) path,
    }.toList()
      ..sort();
    final violations = <String>[];

    for (final path in paths) {
      final source = await File(path).readAsString();
      for (final match
          in RegExp(r'\bIcons\s*\.\s*([A-Za-z_]\w*)').allMatches(source)) {
        violations.add('$path uses Material icon ${match[1]}');
      }
    }
    final promotionRail =
        await File('lib/widgets/home/home_promotion_rail.dart').readAsString();
    if (!promotionRail.contains('KubusGlyph.star')) {
      violations.add('Home promotion mark must use KubusGlyph.star');
    }

    expect(
      violations,
      isEmpty,
      reason: 'Use KubusGlyph from the family icon set:\n'
          '${violations.join('\n')}',
    );
  });
}
