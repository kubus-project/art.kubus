import 'dart:io';

import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_stock_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every icon on a page is drawn with the family's squares.
void main() {
  final sources = <String, String>{
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File && file.path.endsWith('.dart'))
        file.path.replaceAll(r'\', '/'): file.readAsStringSync(),
  };

  test('no page draws a stock Icon', () {
    final stock = RegExp(r'(?<![A-Za-z.])Icon\(');
    expect(
      [
        for (final MapEntry(:key, :value) in sources.entries)
          if (stock.hasMatch(value)) key,
      ],
      isEmpty,
      reason: 'use KubusIcon, or KubusStockIcon where data names the icon',
    );
  });

  test('every icon the app names has a family drawing', () {
    final table = sources['lib/widgets/common/kubus_stock_icon.dart']!;
    final drawn = {
      for (final match
          in RegExp(r'^  Icons\.(\w+):', multiLine: true).allMatches(table))
        match[1]!,
      // The same pictures under a second name.
      'bookmark_outline', 'favorite_outline',
      // Somebody else's mark.
      'apple',
    };
    final named = {
      for (final source in sources.values)
        for (final match in RegExp(r'\bIcons\.([a-z]\w*)').allMatches(source))
          match[1]!,
    };
    expect(named.difference(drawn), isEmpty);
    expect(KubusStockIcon.drawingOf(Icons.bookmark_outline), isNotNull);
    expect(KubusStockIcon.drawingOf(Icons.favorite_outline), isNotNull);
  });

  testWidgets('a stock icon keeps its size, colour and spoken name',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Center(
        child: KubusStockIcon(
          Icons.chevron_right,
          size: 20,
          color: Colors.red,
          semanticLabel: 'Open',
        ),
      ),
    ));
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    expect(find.bySemanticsLabel('Open'), findsOneWidget);
    expect(find.byType(RichText), findsNothing);
    final icon = tester.widget<KubusIcon>(find.byType(KubusIcon));
    expect((icon.size, icon.color, icon.quarterTurns), (20, Colors.red, 3));
  });
}
