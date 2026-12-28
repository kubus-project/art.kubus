import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:art_kubus/screens/settings/settings_check.dart';
export 'package:art_kubus/screens/settings/settings_check.dart';

Finder settingsCheck(String title) =>
    find.byWidgetPredicate((w) => w is SettingsCheck && w.title == title);
Future<void> openSetting(WidgetTester tester, String key) async {
  final item = find.byKey(ValueKey(key)).first;
  await tester.ensureVisible(item);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(item);
  await tester.pump(const Duration(milliseconds: 300));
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
