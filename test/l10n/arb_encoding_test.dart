import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // UTF-8 read as Windows-1252 and saved again: "račun" becomes "raÄ" + a
  // control character. Neither the generator nor a missing-key check sees it.
  final garbled = RegExp('[\u00c3\u00c4\u00c5\u00e2]'
      '[\u0080-\u00bf\u0152\u0153\u0160\u0161\u0178\u017d\u017e'
      '\u0192\u02c6\u02dc\u2013-\u2122]');

  for (final locale in ['en', 'sl']) {
    test('no $locale text was saved in the wrong encoding', () {
      final texts = jsonDecode(
        File('lib/l10n/app_$locale.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      final wrong = [
        for (final entry in texts.entries)
          if (entry.value is String && garbled.hasMatch(entry.value as String))
            entry.key,
      ];
      expect(wrong, isEmpty);
    });
  }
}
