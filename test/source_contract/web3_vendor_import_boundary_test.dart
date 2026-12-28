import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'app Dart source reaches Web3 vendor packages only through the runtime facade',
      () {
    final forbiddenUri = RegExp(
      r'''['"]package:(solana|bip39|bs58|reown_appkit|qr_flutter|coinbase_wallet_sdk)/''',
    );
    final violations = <String>[];

    for (final root in <String>['lib', 'test']) {
      final directory = Directory(root);
      if (!directory.existsSync()) continue;
      for (final entity in directory.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        for (final match in forbiddenUri.allMatches(content)) {
          final line = content.substring(0, match.start).split('\n').length;
          violations.add('${entity.path}:$line ${match.group(0)}');
        }
      }
    }

    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
