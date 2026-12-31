import 'dart:io';

import 'package:art_kubus/utils/design_tokens.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// Contract 4.2: nothing a person reads is set under 15 px.
void main() {
  test('no shared text style is under the smallest size', () {
    final theme = KubusTypography.textTheme;
    final styles = <String, TextStyle?>{
      'bodyLarge': theme.bodyLarge,
      'bodyMedium': theme.bodyMedium,
      'bodySmall': theme.bodySmall,
      'labelLarge': theme.labelLarge,
      'labelMedium': theme.labelMedium,
      'labelSmall': theme.labelSmall,
      'titleMedium': theme.titleMedium,
      'titleSmall': theme.titleSmall,
      'screenSubtitle': KubusTextStyles.screenSubtitle,
      'sectionSubtitle': KubusTextStyles.sectionSubtitle,
      'structuralLabel': KubusTextStyles.structuralLabel,
      'machineValue': KubusTextStyles.machineValue,
      'compactBadge': KubusTextStyles.compactBadge,
      'statLabel': KubusTextStyles.statLabel,
      'statChange': KubusTextStyles.statChange,
      'sheetSubtitle': KubusTextStyles.sheetSubtitle,
      'navLabel': KubusTextStyles.navLabel,
      'navMetaLabel': KubusTextStyles.navMetaLabel,
      'profileHandle': KubusTextStyles.profileHandle,
      'detailCaption': KubusTextStyles.detailCaption,
      'detailLabel': KubusTextStyles.detailLabel,
    };
    for (final MapEntry(:key, :value) in styles.entries) {
      expect(value?.fontSize, greaterThanOrEqualTo(KubusTypography.smallest),
          reason: key);
    }
  });

  test('no screen sets a smaller size by hand', () {
    // The map's own credit and the count on its buttons.
    const allowed = {'lib/widgets/map/kubus_map_chrome.dart'};
    final size = RegExp(r'fontSize:\s*(\d+(?:\.\d+)?)\s*[,)]');
    final small = <String>[
      for (final file in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart')))
        if (!allowed.contains(file.path.replaceAll(r'\', '/')) &&
            !file.path.endsWith('api_keys.dart'))
          for (final match in size.allMatches(file.readAsStringSync()))
            if (double.parse(match[1]!) < KubusTypography.smallest)
              '${file.path}: ${match[0]}',
    ];
    expect(small, isEmpty);
  });
}
