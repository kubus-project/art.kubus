import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_programme.dart';
import 'package:art_kubus/widgets/home/home_updates.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/qa_font_loader.dart';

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
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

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

  testWidgets('Home All expands the same list and map has its own label',
      (tester) async {
    final events = [
      for (var index = 0; index < 7; index++)
        KubusEvent.fromJson({
          'id': 'event-$index',
          'title': 'Show $index',
          'status': 'published',
          'scheduleStatus': 'scheduled',
          'timeZone': 'Europe/Ljubljana',
          'startsAt': '2026-12-13T14:00',
        }),
    ];
    var mapOpens = 0;
    await tester.pumpWidget(_surface(HomeProgramme(
      events,
      (_) {},
      now: DateTime(2026, 12, 13, 12),
      more: () => mapOpens++,
      hasMore: true,
    )));
    await tester.pumpAndSettle();

    expect(find.text('All 7 events this week'), findsOneWidget);
    expect(find.text('On the map'), findsOneWidget);
    await tester.ensureVisible(find.text('All 7 events this week'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All 7 events this week'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('programme:event-6')),
        findsOneWidget);
    expect(find.text('On the map'), findsOneWidget);

    await tester.ensureVisible(find.text('On the map'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('On the map'));
    expect(mapOpens, 1);
  });

  testWidgets('Home event square centres on its first line at 1x and 2x',
      (tester) async {
    const size = Size(390, 700);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final scale in <double>[1, 2]) {
      await tester.pumpWidget(_surface(MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(scale),
        ),
        child: HomeRow.programme(
          HomeEntry('Artist talk', () {}, id: 'event-square'),
          programme: (
            caption: 'DEC',
            day: '18',
            year: '2026',
            line: 'December 18, 2026',
            detail: 'At 18:00',
          ),
        ),
      )));
      await tester.pump();

      final row = find.byKey(const ValueKey<String>('entry:event-square'));
      final detail = find.descendant(of: row, matching: find.text('At 18:00'));
      final detailRow =
          find.ancestor(of: detail, matching: find.byType(Row)).first;
      final square = find.descendant(
        of: detailRow,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox &&
              widget.child is SizedBox &&
              (widget.child as SizedBox).width == 13,
        ),
      );
      expect(square, findsOneWidget);
      final squareRect = tester.getRect(square);
      final lineRect = tester.getRect(detail);
      expect((squareRect.center.dy - lineRect.center.dy).abs(),
          lessThanOrEqualTo(1),
          reason: 'text scale $scale');
    }
  });

  testWidgets('Home never says there are no events while it shows them below',
      (tester) async {
    KubusEvent show(String id, String at) => KubusEvent.fromJson({
          'id': id,
          'title': id,
          'status': 'published',
          'scheduleStatus': 'scheduled',
          'timeZone': 'Europe/Ljubljana',
          'startsAt': at,
        });
    Future<void> pump(List<KubusEvent> events) async {
      await tester.pumpWidget(_surface(HomeProgramme(events, (_) {},
          now: DateTime(2026, 12, 13, 12), elsewhere: const {'followed'})));
      await tester.pumpAndSettle();
    }

    final followed = show('followed', '2026-12-13T14:00');
    // Beside another one it stands only in its own panel.
    await pump([followed, show('other', '2026-12-13T16:00')]);
    expect(find.text('other'), findsOneWidget);
    expect(find.text('followed'), findsNothing);
    // Alone it stands here too.
    await pump([followed]);
    expect(find.text('followed'), findsOneWidget);
    expect(find.text('No events for this choice.'), findsNothing);
  });

  testWidgets('Home does not call an already visible short list All',
      (tester) async {
    final event = KubusEvent.fromJson({
      'id': 'event-1',
      'title': 'Show',
      'status': 'published',
      'scheduleStatus': 'scheduled',
      'timeZone': 'Europe/Ljubljana',
      'startsAt': '2026-12-13T14:00',
    });
    await tester.pumpWidget(_surface(HomeProgramme(
      [event],
      (_) {},
      now: DateTime(2026, 12, 13, 12),
      more: () {},
      hasMore: true,
    )));
    await tester.pumpAndSettle();

    expect(find.text('Show'), findsOneWidget);
    expect(find.text('On the map'), findsOneWidget);
    expect(find.text('All'), findsNothing);
  });
}
