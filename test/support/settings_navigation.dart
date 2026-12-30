import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:art_kubus/screens/settings/settings_check.dart';
export 'package:art_kubus/screens/settings/settings_check.dart';

Finder settingsCheck(String title) =>
    find.byWidgetPredicate((w) => w is SettingsCheck && w.title == title);

Finder _settingsScroll() => find
    .ancestor(
      of: find.byKey(const Key('settings_body')),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> openSetting(WidgetTester tester, String key) async {
  final item = find.byKey(ValueKey(key));
  if (item.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      item,
      240,
      scrollable: _settingsScroll(),
    );
  }
  await tester.ensureVisible(item);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.tap(item);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> openWalletSettings(WidgetTester tester) async {
  if (find
      .byKey(const Key('settings_tile_wallet_connection'))
      .evaluate()
      .isNotEmpty) {
    return;
  }
  if (find.byKey(const Key('settings_category_data')).evaluate().isNotEmpty) {
    await openSetting(tester, 'settings_category_data');
    if (find.byKey(const Key('settings_row_wallet')).evaluate().isNotEmpty) {
      await openSetting(tester, 'settings_row_wallet');
    }
  } else {
    await openSetting(tester, 'settings_row_data');
  }
}
