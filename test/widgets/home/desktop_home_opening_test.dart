import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/home/desktop_home_opening.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:latlong2/latlong.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/product_surface_harness.dart';

HomeDesktopLead _lead(String id, {String? imageUrl, VoidCallback? onOpen}) =>
    HomeDesktopLead(
      id: id,
      title: 'Blue eye',
      kindLabel: 'Sculpture',
      place: 'Ljubljana',
      maker: 'Ana Umetnica',
      year: '2023',
      imageUrl: imageUrl,
      onOpen: onOpen ?? () {},
    );

HomeDesktopWeek _week(
  List<KubusEvent> events, {
  List<HomeRail> rails = const <HomeRail>[],
}) {
  return HomeDesktopWeek(
    events: Future<HomeEventsPage>.value((rows: events, hasMore: false)),
    rails: rails,
    onRetryEvents: () {},
    onOpenEvent: (_) {},
    onOpenRail: (_) async {},
  );
}

DesktopHomeOpening _opening({
  HomeDesktopLead? lead,
  bool guest = false,
  int unread = 0,
  bool leadLoading = false,
  bool leadFailed = false,
  VoidCallback? retryLead,
  List<KubusCubeItem> actions = const <KubusCubeItem>[],
  HomeDesktopWeek? week,
  String greeting = 'Good evening',
  String? name = 'Maya',
  VoidCallback? onSearch,
}) =>
    DesktopHomeOpening(
      lead: lead,
      greeting: greeting,
      name: name,
      unread: unread,
      actions: actions,
      guest: guest,
      leadLoading: leadLoading,
      leadFailed: leadFailed,
      retryLead: retryLead,
      onSearch: onSearch ?? () {},
      week: week,
    );

/// A start the home shows under "This week" at any hour: soon, or, in the last
/// hours of a Sunday, an hour ago and still on.
DateTime _thisWeek(DateTime now) {
  final soon = now.add(const Duration(hours: 2));
  return soon.weekday < now.weekday
      ? now.subtract(const Duration(hours: 1))
      : soon;
}

void main() {
  test('the opening work states its own year and kind, not the upload', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    HomeDesktopLead lead(Map<String, dynamic>? metadata) =>
        HomeDesktopLead.ofWork(
          l10n,
          Artwork(
            id: 'a',
            title: 'Robba Fountain',
            artist: 'Francesco Robba',
            description: '',
            position: const LatLng(46.05, 14.5),
            rewards: 0,
            createdAt: DateTime(2026),
            category: 'public_art',
            metadata: metadata,
          ),
          id: 'a',
          title: 'Robba Fountain',
          onOpen: () {},
        );
    expect(lead(null).kindLabel, 'Artwork');
    expect(lead(null).year, isNull);
    expect(lead(const {'year': 1751}).year, '1751');
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  test('lead selection keeps ranking and prefers the first photographed work',
      () {
    final lead = selectHomeDesktopLead(<HomeDesktopLead>[
      _lead('rank-one'),
      _lead('rank-two', imageUrl: 'https://example.test/two.jpg'),
      _lead('rank-three', imageUrl: 'https://example.test/three.jpg'),
    ]);

    expect(lead?.id, 'rank-two');
    expect(selectHomeDesktopLead(<HomeDesktopLead>[_lead('drawing')])?.id,
        'drawing');
    expect(selectHomeDesktopLead(const <HomeDesktopLead>[]), isNull);
  });

  testWidgets('desktop opening follows the approved 1440 landmarks',
      (tester) async {
    final now = DateTime.now();
    final event = KubusEvent(
      id: 'week-event',
      title: 'Walk the tide line',
      startsAt: _thisWeek(now),
      status: 'published',
      city: 'Ljubljana',
    );
    final previousOnError = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: _opening(
        lead: _lead('lead-without-photo'),
        actions: <KubusCubeItem>[
          KubusCubeItem.place(
              id: 'studio',
              label: 'Studio',
              glyph: KubusGlyph.studio,
              onPressed: () {}),
          KubusCubeItem.place(
              id: 'node',
              label: 'Node',
              glyph: KubusGlyph.node,
              onPressed: () {}),
        ],
        week: _week(
          <KubusEvent>[event],
          rails: <HomeRail>[
            HomeRail(
              entityType: PromotionEntityType.exhibition,
              rail: 'week',
              label: 'Exhibitions',
              items: const <HomeRailItem>[
                HomeRailItem(
                  id: 'week-exhibition',
                  entityType: PromotionEntityType.exhibition,
                  title: 'Waterline',
                  subtitle: 'Ends Sunday',
                  stats: <String, dynamic>{},
                  promotion: PromotionMetadata.none,
                  raw: <String, dynamic>{},
                ),
              ],
            ),
            HomeRail(
              entityType: PromotionEntityType.institution,
              rail: 'week',
              label: 'Places',
              items: const <HomeRailItem>[
                HomeRailItem(
                  id: 'week-place',
                  entityType: PromotionEntityType.institution,
                  title: 'City Gallery',
                  subtitle: 'Open 10:00–18:00',
                  stats: <String, dynamic>{},
                  promotion: PromotionMetadata.none,
                  raw: <String, dynamic>{},
                ),
              ],
            ),
          ],
        ),
      ),
      size: const Size(1440, 1800),
    );

    FlutterError.onError = previousOnError;

    expect(errors, isEmpty, reason: errors.join(' | '));
    expect(tester.getTopLeft(find.byKey(const Key('family_square'))),
        const Offset(40, 40));
    expect(
        tester.getTopLeft(find.byKey(const Key('desktop-home-search-field'))),
        const Offset(920, 34));
    expect(tester.getSize(find.byKey(const Key('desktop-home-search-field'))),
        const Size(472, 55));
    expect(tester.getTopLeft(find.byKey(const Key('desktop-home-lead-photo'))),
        Offset.zero);
    expect(tester.getSize(find.byKey(const Key('desktop-home-lead-photo'))),
        const Size(899, 599));
    expect(tester.getTopLeft(find.byKey(const ValueKey('cube:studio'))),
        const Offset(920, 212));
    expect(tester.getSize(find.byKey(const ValueKey('cube:studio'))).width, 83);
    // 8 px squares; the drawn width needs the real title font (see frames).
    expect(
        tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle)).square,
        8);
    expect(
        tester
            .getBottomLeft(
                find.byKey(const Key('desktop-home-lead-maker-year')))
            .dy,
        closeTo(528, 3));
    expect(find.text('Ana Umetnica, 2023'), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const ValueKey('cube:node'))).dy,
        closeTo(267.4, 1));
    expect(tester.getTopLeft(find.byType(KubusSquareTitle)),
        const Offset(144, 640));
    expect(
        tester.getTopLeft(find.byKey(const ValueKey('wall:event:week-event'))),
        const Offset(419, 654));
    expect(
        tester.getTopLeft(
            find.byKey(const ValueKey('wall:exhibition:week-exhibition'))),
        const Offset(753, 688));
    expect(
        tester.getTopLeft(
            find.byKey(const ValueKey('wall:institution:week-place'))),
        const Offset(1087, 722));
    expect(
        tester
            .getRect(find.byKey(const Key('desktop-home-take-a-look')))
            .bottom,
        closeTo(604, 1));
    expect(
        find.byKey(const Key('artwork-wall-drawing:lead-without-photo:light')),
        findsOneWidget);
  });

  testWidgets('wide windows center the 1440 desktop Home canvas',
      (tester) async {
    final errors = await pumpProductSurface(
      tester,
      child: _opening(lead: _lead('wide-window')),
      size: const Size(1600, 1200),
    );

    expect(errors, isEmpty, reason: errors.join(' | '));
    expect(
      tester.getTopLeft(find.byKey(const Key('desktop-home-lead-photo'))),
      const Offset(80, 0),
    );
    expect(
      tester.getTopLeft(find.byKey(const Key('desktop-home-search-field'))),
      const Offset(1000, 34),
    );
  });

  testWidgets(
      'visitor gets an unnamed greeting, no cubes and no second sign in',
      (tester) async {
    final errors = await pumpProductSurface(
      tester,
      child: _opening(guest: true, name: null),
      size: const Size(1440, 1200),
    );

    expect(errors, isEmpty, reason: errors.join(' | '));
    expect(find.text('Good evening'), findsOneWidget);
    expect(find.textContaining('Maya'), findsNothing);
    // The page's one Sign in stands in Follow (home_identity_test).
    expect(find.text(AppLocalizationsEn().commonSignIn), findsNothing);
    expect(find.byType(KubusCube), findsNothing);
  });

  testWidgets('search and Take a look call their page actions', (tester) async {
    var searched = false;
    var opened = false;
    final errors = await pumpProductSurface(
      tester,
      child: _opening(
        lead: _lead('openable-work', onOpen: () => opened = true),
        onSearch: () => searched = true,
      ),
      size: const Size(1440, 900),
    );

    expect(errors, isEmpty, reason: errors.join(' | '));
    await tester.tap(find.byKey(const Key('desktop-home-search-field')));
    expect(searched, isTrue);
    await tester.tap(find.byKey(const Key('desktop-home-take-a-look')));
    expect(opened, isTrue);
  });

  testWidgets('a successful empty week leaves the Week heading out',
      (tester) async {
    final errors = await pumpProductSurface(
      tester,
      child: _opening(week: _week(const <KubusEvent>[])),
      size: const Size(1440, 1200),
    );

    expect(errors, isEmpty, reason: errors.join(' | '));
    expect(
      find.byKey(const Key('desktop-home-week-title')),
      findsNothing,
    );
    expect(find.byType(ArtworkWall), findsNothing);
  });

  testWidgets('dark mode uses the dark work drawing and keeps the CTA',
      (tester) async {
    final errors = await pumpProductSurface(
      tester,
      child: _opening(lead: _lead('dark-fallback')),
      brightness: Brightness.dark,
      size: const Size(1440, 900),
    );

    expect(errors, isEmpty, reason: errors.join(' | '));
    expect(find.byKey(const Key('artwork-wall-drawing:dark-fallback:dark')),
        findsOneWidget);
    expect(find.byKey(const Key('desktop-home-take-a-look')), findsOneWidget);
  });

  testWidgets('greeting keeps the English and Slovene unread plurals',
      (tester) async {
    final englishErrors = await pumpProductSurface(
      tester,
      child: _opening(unread: 2),
      locale: const Locale('en'),
      size: const Size(1440, 900),
    );

    expect(englishErrors, isEmpty, reason: englishErrors.join(' | '));
    expect(find.text(AppLocalizationsEn().homeBoardUnread(2)), findsOneWidget);

    final slovenianErrors = await pumpProductSurface(
      tester,
      child: _opening(unread: 2),
      locale: const Locale('sl'),
      size: const Size(1440, 900),
    );

    expect(slovenianErrors, isEmpty, reason: slovenianErrors.join(' | '));
    expect(find.text(AppLocalizationsSl().homeBoardUnread(2)), findsOneWidget);
  });

  testWidgets('a failed lead read keeps its work and gives Retry as a link',
      (tester) async {
    final errors = await pumpProductSurface(
      tester,
      child: _opening(
        lead: _lead('cached-lead'),
        leadFailed: true,
        retryLead: () {},
      ),
      size: const Size(1440, 1200),
    );

    expect(errors, isEmpty, reason: errors.join(' | '));
    expect(find.text('Blue eye'), findsOneWidget);
    expect(find.text(AppLocalizationsEn().commonDidNotLoad), findsOneWidget);
    final retry = tester.widget<HomeLink>(find.ancestor(
      of: find.text(AppLocalizationsEn().commonRetry),
      matching: find.byType(HomeLink),
    ));
    expect(retry.ink, isFalse);
    expect(find.byKey(const Key('desktop-home-take-a-look')), findsOneWidget);
  });

  for (final size in const <Size>[Size(1440, 1200), Size(834, 1200)]) {
    testWidgets(
        'no work to open with: the week follows at once, the wait keeps its '
        'room (${size.width.toInt()})', (tester) async {
      Future<double> weekTop({required bool loading}) async {
        final errors = await pumpProductSurface(
          tester,
          child: SingleChildScrollView(
            child: _opening(
              leadLoading: loading,
              actions: <KubusCubeItem>[
                KubusCubeItem.place(
                    label: 'Studio',
                    glyph: KubusGlyph.studio,
                    onPressed: () {}),
              ],
              week: _week(<KubusEvent>[
                KubusEvent(
                  id: 'week-event',
                  title: 'Walk the tide line',
                  startsAt: _thisWeek(DateTime.now()),
                  status: 'published',
                ),
              ]),
            ),
          ),
          size: size,
        );
        expect(errors, isEmpty, reason: errors.join(' | '));
        return tester
            .getTopLeft(find.byKey(const Key('desktop-home-week-title')))
            .dy;
      }

      final waiting = await weekTop(loading: true);
      final search =
          tester.getRect(find.byKey(const Key('desktop-home-search-field')));
      final without = await weekTop(loading: false);
      final searchAfter =
          tester.getRect(find.byKey(const Key('desktop-home-search-field')));
      expect(find.byKey(const Key('desktop-home-lead-photo')), findsNothing);
      expect(without, lessThan(waiting - 144));
      // Beside the picture's place the field stands where it stood.
      if (size.width >= 1024) expect(searchAfter, search);
      final cube = tester.getRect(find.byType(KubusCube));
      expect(without, greaterThan(cube.bottom));
    });
  }

  testWidgets('what the page below already says is not said twice',
      (tester) async {
    final errors = await pumpProductSurface(
      tester,
      child: DesktopHomeOpening(
        greeting: 'Good evening',
        actions: const <KubusCubeItem>[],
        onSearch: () {},
        lead: _lead('cached-lead'),
        leadFailed: true,
        retryLead: () {},
        saidByPage: true,
        week: HomeDesktopWeek(
          events: Future<HomeEventsPage>.error(Exception('offline'))..ignore(),
          rails: const <HomeRail>[],
          railsFailed: true,
          onRetryEvents: () {},
          onRetryRails: () {},
          onOpenEvent: (_) {},
          onOpenRail: (_) async {},
        ),
      ),
      size: const Size(1440, 1200),
    );

    expect(errors, isEmpty, reason: errors.join(' | '));
    expect(find.text('Blue eye'), findsOneWidget);
    expect(find.text(AppLocalizationsEn().commonDidNotLoad), findsNothing);
    expect(find.text(AppLocalizationsEn().commonRetry), findsNothing);
    expect(find.byKey(const Key('desktop-home-week-title')), findsNothing);
  });

  testWidgets('1024 wide at 200 percent text stays within the page',
      (tester) async {
    final now = DateTime.now();
    final previousOnError = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      // Home scrolls the opening; only the width is bounded.
      child: SingleChildScrollView(
        child: _opening(
          lead: _lead('large-text-lead'),
          actions: <KubusCubeItem>[
            KubusCubeItem.place(
                label: 'Studio', glyph: KubusGlyph.studio, onPressed: () {}),
            KubusCubeItem.place(
                label: 'Node', glyph: KubusGlyph.node, onPressed: () {}),
          ],
          week: _week(<KubusEvent>[
            KubusEvent(
              id: 'scaled-week-event',
              title: 'A very long event title that can wrap at double scale',
              startsAt: _thisWeek(now),
              status: 'published',
            )
          ]),
        ),
      ),
      size: const Size(1024, 2400),
      textScale: 2,
    );

    FlutterError.onError = previousOnError;

    expect(errors, isEmpty, reason: errors.join(' | '));
    expect(tester.takeException(), isNull);
  });
}
