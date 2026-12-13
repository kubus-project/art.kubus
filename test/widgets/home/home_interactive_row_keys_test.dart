import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_programme.dart';
import 'package:art_kubus/widgets/home/home_updates.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _surface(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(children: [child]),
        ),
      ),
    );

void main() {
  testWidgets('interactive Home rows keep entity IDs as their keys',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final event = KubusEvent.fromJson({
      'id': 'event-42',
      'title': 'A show',
      'status': 'published',
      'scheduleStatus': 'scheduled',
      'timeZone': 'Europe/Ljubljana',
      'startsAt': '2026-12-13T14:00',
    });
    final now = DateTime(2026, 12, 13, 12);

    await tester.pumpWidget(_surface(Column(children: [
      HomeRow(HomeEntry('A work', () {}, id: 'art-1')),
      HomeGallery('Gallery', [HomeEntry('A work', () {}, id: 'art-1')]),
      HomeProgramme([event], (_) {}, now: now),
      UpdateList(
        [
          UpdateEntry('An update', now, KubusGlyph.bell, false, () {},
              id: 'update-1')
        ],
        now,
        (_) => 'Today',
      ),
      KubusCube(
        item: const KubusCubeItem.person(
          id: 'person-1',
          label: 'A person',
          onPressed: null,
        ),
        width: 90,
      ),
    ])));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('entry:art-1')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('gallery:art-1')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('programme:event-42')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey<String>('update:update-1')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('cube:person-1')), findsOneWidget);
  });
}
