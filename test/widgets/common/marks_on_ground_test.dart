import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/common/kubus_ground.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/profile/family_page_measure.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/covered_marks.dart';

void main() {
  final control = InkWell(onTap: () {}, child: const Text('Open'));
  Future<void> show(WidgetTester tester, Widget page) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: page),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Open'), findsOneWidget);
  }

  testWidgets('a plain coloured ground covers the marks', (tester) async {
    await show(tester, ColoredBox(color: Colors.white, child: control));
    expect(coveredMarks(tester), hasLength(1));
  });

  final pages = <String, Widget>{
    'the ground': KubusGround(child: control),
    'a wide page': FamilyPageMeasure(child: control),
    'Home': HomeFlow(
      owner: 'somebody',
      slot: 'quick',
      shortcutsTitle: 'Shortcuts',
      header: HomeHeader(
        name: 'Ana',
        greeting: '',
        photo: const SizedBox.shrink(),
        unread: 0,
        account: () {},
        search: () {},
        notifications: () {},
        settings: () {},
      ),
      sections: [(id: 'follow', label: 'Follow', child: control)],
      shortcuts: const [],
    ),
  };
  for (final MapEntry(key: name, value: page) in pages.entries) {
    testWidgets('$name shows the marks of its controls', (tester) async {
      await show(tester, page);
      expect(coveredMarks(tester), isEmpty);
    });
  }

  testWidgets('the words on a ground keep the style around it', (tester) async {
    const style = TextStyle(fontSize: 31);
    await show(
        tester,
        const DefaultTextStyle(
            style: style, child: KubusGround(child: Text('Open'))));
    expect(DefaultTextStyle.of(tester.element(find.text('Open'))).style, style);
  });
}
