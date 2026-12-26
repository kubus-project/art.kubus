import 'dart:io';

import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('CreatorLink uses the family blue link style', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              CreatorLink(label: 'Open place', onPressed: () {}),
              const CreatorLink(label: 'Unavailable', onPressed: null),
            ],
          ),
        ),
      ),
    );

    final link = tester.widget<Text>(find.text('Open place'));
    expect(link.style?.color, KubusFamilyColors.light.active);
    expect(link.style?.decoration, TextDecoration.underline);
    final unavailable = tester.widget<Text>(find.text('Unavailable'));
    expect(unavailable.style?.color, KubusFamilyColors.light.secondary);
    expect(unavailable.style?.decoration, TextDecoration.none);
  });

  test('Back in a creator stays ink', () {
    var found = 0;
    for (final path in [
      'lib/screens/art/artwork_edit_screen.dart',
      'lib/screens/web3/artist/artwork_creator_screen.dart',
      'lib/screens/web3/institution/event_creator.dart',
    ]) {
      final source = File(path).readAsStringSync();
      for (final link
          in RegExp(r'CreatorLink\(([^;]*?)onPressed').allMatches(source)) {
        if (!link.group(1)!.contains('l10n.commonBack')) continue;
        found++;
        expect(link.group(1), contains('isInkAction: true'), reason: path);
      }
    }
    expect(found, 3);
  });
}
