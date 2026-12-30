import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/home/desktop_home_opening.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';

/// The opening on the common laptop widths: nothing meets, nothing stands
/// under the upright menu, and words keep their size.
Widget _page(double width, {required String title}) {
  final now = DateTime.now();
  final soon = now.add(const Duration(hours: 2));
  return KubusIslandScope(
    uprightInset: KubusIslandMetrics.uprightInset(width),
    openPlaces: () {},
    child: SingleChildScrollView(
      child: DesktopHomeOpening(
        greeting: 'Dober večer',
        name: 'Izmišljena galerija Trubarjeva',
        role: 'Atelje',
        onAccount: () {},
        onSearch: () {},
        actions: <KubusCubeItem>[
          KubusCubeItem.place(
              id: 'studio',
              label: 'Atelje',
              glyph: KubusGlyph.studio,
              onPressed: () {}),
          KubusCubeItem.place(
              id: 'node',
              label: 'Node',
              glyph: KubusGlyph.node,
              onPressed: () {}),
        ],
        lead: HomeDesktopLead(
          id: 'work',
          title: title,
          kindLabel: 'Skulptura',
          place: 'Trubarjeva cesta, Ljubljana',
          maker: 'Ana Umetnica',
          year: '2023',
          onOpen: () {},
        ),
        week: HomeDesktopWeek(
          events: Future<HomeEventsPage>.value((
            rows: <KubusEvent>[
              for (final (index, title) in const <String>[
                'Walk the tide line',
                'Drawing by the river',
                'Open studio',
              ].indexed)
                KubusEvent(
                  id: 'week-event-$index',
                  title: title,
                  startsAt: soon.weekday < now.weekday
                      ? now.subtract(const Duration(hours: 1))
                      : soon,
                  status: 'published',
                ),
            ],
            hasMore: false
          )),
          rails: const <HomeRail>[],
          onRetryEvents: () {},
          onOpenEvent: (_) {},
          onOpenRail: (_) async {},
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  Rect at(WidgetTester tester, String key) =>
      tester.getRect(find.byKey(Key(key)));

  for (final width in <double>[1024, 1100, 1200, 1280, 1366, 1440]) {
    for (final title in <String>[
      'Light over water',
      'A very long name of a work that needs two whole lines',
    ]) {
      testWidgets('$width: the column beside the picture reads "$title"',
          (tester) async {
        final previous = FlutterError.onError;
        final errors = await pumpProductSurface(tester,
            child: _page(width, title: title), size: Size(width, 800));
        FlutterError.onError = previous;
        expect(errors, isEmpty, reason: errors.join(' | '));

        final photo = at(tester, 'desktop-home-lead-photo');
        final search = at(tester, 'desktop-home-search-field');
        final greeting = at(tester, 'desktop-home-greeting');
        final kind = at(tester, 'desktop-home-lead-kind');
        final button = at(tester, 'desktop-home-take-a-look');
        final node = tester.getRect(find.text('Node'));
        expect(photo.topLeft, Offset.zero);
        for (final part in [search, greeting, kind, button]) {
          expect(part.left, greaterThan(photo.right));
          expect(part.right, lessThanOrEqualTo(width - 20));
        }
        expect(greeting.top, greaterThan(search.bottom + 20));
        expect(tester.getRect(find.text('Atelje').first).top,
            greaterThan(greeting.bottom - .5));
        // The label under the lower cube once ran into the kind line.
        expect(kind.top, greaterThanOrEqualTo(node.bottom + 20));
        // The picture ends with the column, however long the column is.
        expect(photo.bottom, closeTo(button.bottom, 6));

        final fact = tester
            .widget<Text>(find.byKey(const Key('desktop-home-greeting-fact')));
        expect(fact.style!.fontSize, greaterThanOrEqualTo(15));

        final week = tester.getRect(find.byType(KubusSquareTitle));
        expect(week.left,
            greaterThanOrEqualTo(KubusIslandMetrics.uprightInset(width)));
        final wall = at(tester, 'desktop-home-week-wall');
        expect(wall.left, greaterThan(week.right));
        expect(wall.right, lessThanOrEqualTo(width - 20));
        // Three steps of one size, whatever the window (R78).
        final tops = <double>[
          for (final name in const <String>[
            'Walk the tide line',
            'Drawing by the river',
            'Open studio',
          ])
            tester
                .getRect(find.ancestor(
                    of: find.text(name),
                    matching: find.byWidgetPredicate((widget) =>
                        '${widget.runtimeType}' == '_HomeWeekTile')))
                .top,
        ]..sort();
        expect(tops[1] - tops[0], closeTo(34, .6));
        expect(tops[2] - tops[1], closeTo(34, .6));
      });
    }
  }

  testWidgets('large text: one column, clear of the upright menu',
      (tester) async {
    const width = 1280.0;
    final previous = FlutterError.onError;
    final errors = await pumpProductSurface(tester,
        child: _page(width, title: 'Light over water'),
        size: const Size(width, 800),
        textScale: 2);
    FlutterError.onError = previous;
    expect(errors, isEmpty, reason: errors.join(' | '));
    for (final key in [
      'desktop-home-search-field',
      'desktop-home-greeting',
      'desktop-home-lead-kind',
      'desktop-home-take-a-look',
      'desktop-home-week-title',
      'desktop-home-week-wall',
    ]) {
      final rect = at(tester, key);
      expect(rect.left, KubusIslandMetrics.uprightInset(width), reason: key);
      expect(rect.right, lessThanOrEqualTo(width - 40), reason: key);
    }
    expect(at(tester, 'desktop-home-lead-photo').height, 599);
  });

  testWidgets('search words fit at the narrow desktop text size',
      (tester) async {
    const width = 1024.0;
    final errors = await pumpProductSurface(tester,
        child: _page(width, title: 'Light over water'),
        size: const Size(width, 800),
        locale: const Locale('en'),
        textScale: 1.3);
    expect(errors, isEmpty, reason: errors.join(' | '));

    final l10n = AppLocalizations.of(
        tester.element(find.byKey(const Key('desktop-home-search-field'))))!;
    final field = at(tester, 'desktop-home-search-field');
    final label = find.text(l10n.homeBoardSearch);
    final words = tester.getRect(label);
    final paragraph = tester.renderObject<RenderParagraph>(label);
    expect(words.left, greaterThanOrEqualTo(field.left));
    expect(words.right, lessThanOrEqualTo(field.right));
    expect(paragraph.didExceedMaxLines, isFalse);
  });

  test('the grid grows no further than the widest page', () {
    final grid = KubusGrid.forWidth(2560);
    expect(grid.readingX, KubusGrid.forWidth(1440).readingX);
    expect(KubusGrid.outside(2560), 560);
    expect(KubusGrid.outside(1280), 0);
    // The window itself, the centred columns, and a page right of the menu.

    double shift(double window, double room) =>
        KubusIslandMetrics.pageShift(window: window, room: room);
    final island = KubusIslandMetrics.uprightInset(1440);
    // The whole window, and the centred page in it.
    expect(shift(2560, 2560), 560);
    expect(shift(2560, 1440), 0);
    expect(shift(1500, 1440), 0);
    // Here the two sides together are as wide as the island's room.
    expect(shift(1440 + KubusIslandMetrics.uprightInset(1565), 1440), 0);
    expect(shift(1565, 1440), 0);
    // Beside the island: in the window, and in the centred page.
    expect(shift(1440, 1440 - island), -island);
    expect(shift(1500, 1500 - island), 30 - island);
    expect(shift(2560, 2560 - island), 560 - island);
    expect(shift(2560, 1440 - island), -island);

    expect(
      KubusIslandMetrics.pageShift(
        window: 1565,
        room: 1440,
        inShell: true,
      ),
      -62.5,
    );
  });
}
