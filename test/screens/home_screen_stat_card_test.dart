import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/screens/home_metrics.dart';
import 'package:art_kubus/utils/home_activity_cards.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_programme.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import '../support/qa_font_loader.dart';

Widget surface(Widget child, {double scale = 1, String locale = 'en'}) =>
    MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale(locale),
        home: Builder(
            builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    disableAnimations: true,
                    textScaler: TextScaler.linear(scale)),
                child: Scaffold(body: SingleChildScrollView(child: child)))));

class _Stories extends HomeStories {
  _Stories(BackendApiService api)
      : super(signedIn: true, wallet: 'test', backendApiService: api);

  @override
  void retryEvents() {}

  @override
  void retryPeople() {}

  @override
  void retryPosts() {}

  @override
  Future<List<CommunityPost>> get posts => Future.value(<CommunityPost>[]);

  @override
  Future<HomePage<Map<String, dynamic>>> get people => Future.value((
        rows: <Map<String, dynamic>>[
          {'userId': 'gallery', 'displayName': 'Gallery'}
        ],
        hasMore: false,
      ));

  @override
  Future<HomeEventsPage> get events {
    final startsAt = DateTime.utc(2026, 12, 20, 10);
    return Future.value((
      rows: <KubusEvent>[
        for (final name in ['gallery', 'other'])
          KubusEvent(
              id: name,
              title: name,
              startsAt: startsAt,
              timeZone: 'Europe/Ljubljana',
              status: 'published',
              scheduleStatus: 'scheduled',
              host: UserSummaryDto(id: name, displayName: name))
      ],
      hasMore: false,
    ));
  }
}

class _WalletlessStories extends HomeStories {
  _WalletlessStories({super.signedIn = true}) : super(wallet: '');

  @override
  Future<HomeEventsPage> get events => Future.value((
        rows: <KubusEvent>[],
        hasMore: false,
      ));

  @override
  void retryEvents() {}

  @override
  void retryPeople() {}

  @override
  void retryPosts() {}

  @override
  Future<List<CommunityPost>> get posts => Future.value(<CommunityPost>[]);
}

void main() {
  for (final signedIn in [false, true]) {
    testWidgets('Follow gives an actionable empty state signedIn=$signedIn',
        (tester) async {
      var opens = 0;
      await tester.pumpWidget(surface(HomeFollow(
        _WalletlessStories(signedIn: signedIn),
        () => opens++,
        () {},
      )));
      await tester.pumpAndSettle();
      final l10n =
          AppLocalizations.of(tester.element(find.byType(HomeFollow)))!;
      // Signed in and following nobody is the same invitation as a guest's:
      // the sentence and the filled action, and no "Find more" beside it. A
      // guest's action signs in: the community ends the feed (lead, review 1).
      final action = signedIn ? l10n.homeExploreCommunity : l10n.commonSignIn;
      expect(
          find.text(l10n.homeFollowGuest, findRichText: true), findsOneWidget);
      expect(find.text(l10n.homeBoardFind, findRichText: true), findsNothing);
      expect(
          find.byWidgetPredicate((widget) =>
              widget is HomeLink && widget.label == action && widget.ink),
          findsOneWidget,
          reason: 'the invitation uses one filled action');
      if (!signedIn) {
        expect(find.text(l10n.commonViewAll), findsNothing,
            reason: 'the signed-out Follow chapter has no Following list link');
        expect(find.text(l10n.homeExploreCommunity), findsNothing);
        return;
      }
      await tester.ensureVisible(find.text(action));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      expect(opens, 1);
    });
  }
  testWidgets('populated Follow chapter retains Find and opens Community',
      (tester) async {
    final api = BackendApiService();
    api.setHttpClient(MockClient((_) async => http.Response(
          jsonEncode({'success': true, 'data': <Object>[]}),
          200,
          headers: const {'content-type': 'application/json'},
        )));
    addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
    var opens = 0;
    await tester.pumpWidget(
      surface(HomeFollow(_Stories(api), () => opens++, () {})),
    );
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.byType(HomeFollow)))!;
    expect(find.text('Gallery'), findsOneWidget);
    expect(find.text(l10n.homeBoardFind), findsOneWidget);
    await tester.tap(find.text(l10n.homeBoardFind));
    expect(opens, 1);
  });
  testWidgets('walletless follow notice wraps at 320px and 2x in Home views',
      (tester) async {
    tester.view.physicalSize = const Size(640, 1400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    const notice = 'People you follow may be missing here until they post.';
    final stories = _WalletlessStories();

    await tester
        .pumpWidget(surface(HomeFollow(stories, () {}, () {}), scale: 2));
    await tester.pumpAndSettle();
    final followNotice = find.text(notice, findRichText: true);
    expect(followNotice, findsOneWidget);
    expect(tester.getSize(followNotice).width, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(surface(HomeFeed(stories, () {}, () {}), scale: 2));
    await tester.pumpAndSettle();
    expect(find.text(notice, findRichText: true), findsNothing,
        reason: 'the general feed no longer represents private follows');
    expect(tester.takeException(), isNull);
  });
  testWidgets('the public programme opens a dated event', (tester) async {
    final api = BackendApiService();
    api.setHttpClient(MockClient((_) async => http.Response(
          jsonEncode({'success': true, 'data': <Object>[]}),
          200,
          headers: const {'content-type': 'application/json'},
        )));
    addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
    String? id;
    await tester.pumpWidget(surface(HomeProgrammeChapter(
        _Stories(api), const [], () {}, (event) => id = event.id,
        now: DateTime.utc(2026, 12, 19, 10))));
    await tester.pumpAndSettle();
    expect(find.text('other'), findsOneWidget);
    final datedEvent = find.bySemanticsLabel(RegExp(r'^gallery, .*2026'));
    expect(datedEvent, findsOneWidget,
        reason: 'the dated row exposes its year in the event action label');
    await tester.tap(datedEvent);
    expect(id, 'gallery');
  });
  testWidgets(
      '320 at 2x keeps the full name above the tools and date above the work',
      (tester) async {
    tester.view.physicalSize = const Size(320, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const name = 'Ana Kovač, ustvarjalka stenskih poslikav';
    var taps = 0;
    void hit() => taps++;
    await tester.pumpWidget(surface(
        Column(children: [
          HomeHeader(
              name: name,
              greeting: 'Hello',
              photo: const SizedBox(),
              unread: 2,
              account: hit,
              search: hit,
              notifications: hit,
              settings: hit),
          HomeProgramme([
            KubusEvent(
                id: 'e',
                title: 'Night walk along the river',
                startsAt: DateTime.utc(2026, 6, 10, 12),
                timeZone: 'Europe/Ljubljana',
                status: 'published')
          ], (_) => hit(),
              now: DateTime.utc(2026, 6, 9),
              save: (_) => HomeSquare(KubusGlyph.save, 'Save', hit))
        ]),
        scale: 2));
    await tester.pumpAndSettle();
    final tools = find.byType(HomeSquare);
    expect(tester.getBottomLeft(find.text(name, findRichText: true)).dy,
        lessThanOrEqualTo(tester.getTopLeft(tools.first).dy));
    expect(
        tester.getTopLeft(find.text('Wed 10 Jun')).dy,
        lessThan(
            tester.getTopLeft(find.text('Night walk along the river')).dy));
    for (final control in [
      find.text(name, findRichText: true),
      ...List.generate(4, tools.at),
      find.text('Night walk along the river')
    ]) {
      await tester.tap(control);
      await tester.pumpAndSettle();
    }
    expect(taps, 6);
    expect(tester.takeException(), isNull);
  });
  test('omitted public counters are not measured zeros', () {
    expect(homeHasPublicCounter(HomeActivityMetric.views, {'likesReceived': 0}),
        isFalse);
    expect(homeHasPublicCounter(HomeActivityMetric.likes, {'likesReceived': 0}),
        isTrue);
    expect(
        homeHasPublicCounter(
            HomeActivityMetric.visitors, {'visitorsReceived': 0}),
        isTrue);
    expect(homeHasPublicCounter(HomeActivityMetric.artworks, null), isFalse);
  });
  test('Slovene uses one, two, few and other for works and updates', () async {
    final l = await AppLocalizations.delegate.load(const Locale('sl'));
    expect([
      for (final n in [1, 2, 3, 5]) l.homeBoardWorks(n)
    ], [
      '1 delo',
      '2 deli',
      '3 dela',
      '5 del'
    ]);
    expect([
      for (final n in [1, 2, 3, 5]) l.homeBoardUnread(n)
    ], [
      '1 neprebrana novost',
      '2 neprebrani novosti',
      '3 neprebrane novosti',
      '5 neprebranih novosti'
    ]);
  });
  testWidgets(
      'network and full wallet copy target remain reachable at 320 and 2x',
      (tester) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var copies = 0;
    await tester.pumpWidget(
        surface(HomeWallet('7abc…89xy', 'DEVNET', () => copies++), scale: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('DEVNET'));
    expect(copies, 1);
    expect(
      find.descendant(
        of: find.byType(HomeWallet),
        matching: find.byWidgetPredicate(
          (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.copy,
        ),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
  test(
      'local event groups include overlaps and retain unresolved zones on wall dates',
      () {
    final now = DateTime.utc(2026, 6, 9, 22);
    KubusEvent event(String start, String end,
            {String? zone = 'Europe/Ljubljana'}) =>
        KubusEvent.fromJson({
          'id': 'show',
          'status': 'published',
          'title': 'River',
          'timeZone': zone,
          'startsAt': start,
          'endsAt': end
        });
    expect(homeEventGroups(event('2026-06-08T19:00', '2026-06-10T00:00'), now),
        {HomeGroup.past});
    expect(homeEventGroups(event('2026-06-08T19:00', '2026-06-11T00:00'), now),
        HomeGroup.values.where((v) => v != HomeGroup.past).toSet());
    final unknown = event('2026-06-10T00:30+14:00', '2026-06-10T02:00+14:00',
        zone: 'Mars/Nope');
    expect(homeScheduled(unknown), isTrue);
    expect(homeScheduleDate(unknown, unknown.startSchedule!),
        DateTime.utc(2026, 6, 10, 0, 30));
    expect(
      homeEventGroups(unknown, DateTime(2026, 6, 9, 12)),
      {HomeGroup.week},
    );
    expect(homeEventGroups(event('2026-06-10', '2026-06-10'), now),
        {HomeGroup.week, HomeGroup.now});
  });
  test('resolved-zone On now requires the actual event interval', () {
    KubusEvent timed(String start, String end) => KubusEvent.fromJson({
          'id': 'timed',
          'status': 'published',
          'title': 'Timed event',
          'timeZone': 'Europe/Ljubljana',
          'startsAt': start,
          'endsAt': end,
        });

    final event = timed('2026-06-10T12:00+02:00', '2026-06-10T16:00+02:00');
    expect(
      homeEventGroups(event, DateTime.utc(2026, 6, 10, 9)),
      isNot(contains(HomeGroup.now)),
      reason: '11:00 in the event zone is before the 12:00 start',
    );
    expect(
      homeEventGroups(event, DateTime.utc(2026, 6, 10, 10)),
      contains(HomeGroup.now),
      reason: '12:00 in the event zone is within the event interval',
    );
    expect(
      homeEventGroups(event, DateTime.utc(2026, 6, 10, 15)),
      isNot(contains(HomeGroup.now)),
      reason: '17:00 in the event zone is after the 16:00 end',
    );
  });
  test('shared event timing treats date-only days and missing ends correctly',
      () {
    KubusEvent event(String id, String startsAt, {String? endsAt}) =>
        KubusEvent.fromJson({
          'id': id,
          'status': 'published',
          'title': id,
          'startsAt': startsAt,
          if (endsAt != null) 'endsAt': endsAt,
        });

    final allDay = event('all-day', '2026-06-10');
    expect(
      homeEventIncludesInstant(allDay, DateTime(2026, 6, 10, 23, 59)),
      isTrue,
    );
    expect(
      homeEventGroups(allDay, DateTime(2026, 6, 10, 23, 59)),
      contains(HomeGroup.now),
    );
    expect(homeEventIncludesInstant(allDay, DateTime(2026, 6, 11)), isFalse);

    final inclusiveEnd = KubusEvent.fromJson({
      'id': 'inclusive-end',
      'status': 'published',
      'title': 'Inclusive end',
      'timeZone': 'Europe/Ljubljana',
      'startsAt': '2026-06-09',
      'endsAt': '2026-06-10',
    });
    expect(
      homeEventIncludesInstant(inclusiveEnd, DateTime.utc(2026, 6, 10, 20)),
      isTrue,
    );

    final assumedDuration = event('assumed-duration', '2026-06-10T10:00:00Z');
    expect(
      homeEventIncludesInstant(assumedDuration, DateTime.utc(2026, 6, 10, 12)),
      isTrue,
    );
    expect(
      homeEventIncludesInstant(
          assumedDuration, DateTime.utc(2026, 6, 10, 13, 1)),
      isFalse,
    );
  });
  test('an event without an end is over three hours after its start (R70)', () {
    KubusEvent open(String start, {String zone = 'Europe/Ljubljana'}) =>
        KubusEvent.fromJson({
          'id': 'open-end',
          'status': 'published',
          'title': 'Open end',
          'timeZone': zone,
          'startsAt': start,
        });
    Set<HomeGroup> at(KubusEvent event, int day, int hour, [int minute = 0]) =>
        homeEventGroups(event, DateTime.utc(2026, 6, day, hour, minute));

    // 12:00 in Ljubljana is 10:00 UTC.
    final noon = open('2026-06-10T12:00+02:00');
    expect(at(noon, 10, 9, 59), {HomeGroup.week});
    expect(at(noon, 10, 10), {HomeGroup.week, HomeGroup.now});
    expect(at(noon, 10, 12, 59), {HomeGroup.week, HomeGroup.now});
    // As on the server: over, so in Past, and still one of this week's.
    expect(at(noon, 10, 13), {HomeGroup.week, HomeGroup.past});
    expect(at(noon, 11, 8), {HomeGroup.past});

    // 23:00 local still runs after midnight.
    final late = open('2026-06-10T23:00+02:00');
    expect(at(late, 10, 22, 30), {HomeGroup.week, HomeGroup.now});
    expect(at(late, 11, 0), {HomeGroup.past});

    // A zone this build does not know: the instant is still known.
    final elsewhere = open('2026-06-10T10:00Z', zone: 'Mars/Nope');
    expect(at(elsewhere, 10, 9, 59), {HomeGroup.week});
    expect(at(elsewhere, 10, 10), {HomeGroup.week, HomeGroup.now});
    expect(at(elsewhere, 10, 12, 59), {HomeGroup.week, HomeGroup.now});
    expect(at(elsewhere, 10, 13), {HomeGroup.week, HomeGroup.past});

    // A start without a clock time keeps its whole day.
    expect(at(open('2026-06-10'), 10, 20), {HomeGroup.week, HomeGroup.now});
  });
  test('an event that names no zone runs by the clock it states', () {
    KubusEvent event({String? endsAt, String? zone}) => KubusEvent.fromJson({
          'id': 'floating',
          'status': 'published',
          'title': 'Floating',
          'startsAt': '2026-06-10T10:00:00',
          if (endsAt != null) 'endsAt': endsAt,
          if (zone != null) 'timeZone': zone,
        });
    bool on(KubusEvent event, int hour, int minute) =>
        homeEventIncludesInstant(event, DateTime(2026, 6, 10, hour, minute));

    for (final zone in [null, 'Mars/Nope']) {
      final ended = event(endsAt: '2026-06-10T12:00:00', zone: zone);
      expect(on(ended, 9, 59), isFalse);
      expect(on(ended, 10, 0), isTrue);
      expect(on(ended, 11, 59), isTrue);
      expect(on(ended, 12, 0), isFalse);

      final open = event(zone: zone);
      expect(on(open, 9, 59), isFalse);
      expect(on(open, 10, 0), isTrue);
      expect(on(open, 12, 59), isTrue);
      expect(on(open, 13, 0), isFalse);
    }
  });
  test('unresolved-zone event stays on its stated date across viewer days', () {
    KubusEvent eventOn(String date) => KubusEvent.fromJson({
          'id': 'unresolved',
          'status': 'published',
          'title': 'Unresolved event',
          'timeZone': 'Mars/Nope',
          'startsAt': '${date}T10:00',
          'endsAt': '${date}T12:00',
        });
    // The viewer is already on June 10, but the event's source wall date is June 9.
    expect(
      homeEventGroups(eventOn('2026-06-09'), DateTime(2026, 6, 10, 1)),
      isEmpty,
    );
    expect(
      homeEventGroups(eventOn('2026-06-08'), DateTime(2026, 6, 10, 1)),
      {HomeGroup.past},
    );
    expect(
      homeEventGroups(eventOn('2026-06-15'), DateTime(2026, 6, 10, 1)),
      isEmpty,
    );
  });
  test('unresolved-zone yesterday follows the viewer week at its edges', () {
    KubusEvent eventOn(String date) => KubusEvent.fromJson({
          'id': 'unresolved',
          'status': 'published',
          'title': 'Unresolved event',
          'timeZone': 'Mars/Nope',
          'startsAt': '${date}T10:00',
          'endsAt': '${date}T12:00',
        });

    // On Monday March 2, the prior Sunday is outside this week; Saturday
    // remains past under the date-only unresolved-zone rule.
    expect(
      homeEventGroups(eventOn('2026-03-01'), DateTime(2026, 3, 2, 1)),
      isEmpty,
    );
    expect(
      homeEventGroups(eventOn('2026-02-28'), DateTime(2026, 3, 2, 1)),
      {HomeGroup.past},
    );

    // On Sunday, Saturday is still in the Monday-to-Sunday week, while Friday
    // is two calendar days back and therefore past.
    expect(
      homeEventGroups(eventOn('2026-06-13'), DateTime(2026, 6, 14, 1)),
      isEmpty,
    );
    expect(
      homeEventGroups(eventOn('2026-06-12'), DateTime(2026, 6, 14, 1)),
      {HomeGroup.past},
    );
  });
  test('unresolved-zone date grouping crosses month and year boundaries', () {
    KubusEvent eventOn(String date) => KubusEvent.fromJson({
          'id': 'unresolved',
          'status': 'published',
          'title': 'Unresolved event',
          'timeZone': 'Mars/Nope',
          'startsAt': '${date}T10:00',
          'endsAt': '${date}T12:00',
        });

    expect(
      homeEventGroups(eventOn('2026-02-28'), DateTime(2026, 3, 1, 1)),
      isEmpty,
    );
    expect(
      homeEventGroups(eventOn('2026-02-27'), DateTime(2026, 3, 1, 1)),
      {HomeGroup.past},
    );
    expect(
      homeEventGroups(eventOn('2026-12-31'), DateTime(2027, 1, 1, 1)),
      isEmpty,
    );
    expect(
      homeEventGroups(eventOn('2026-12-30'), DateTime(2027, 1, 1, 1)),
      {HomeGroup.past},
    );
  });
  test('unresolved date ranges match valid-zone grouping except yesterday', () {
    KubusEvent scheduled(String id, String start, String end, String? zone) =>
        KubusEvent.fromJson({
          'id': id,
          'status': 'published',
          'title': 'Range $id',
          'timeZone': zone,
          'startsAt': start,
          'endsAt': end,
        });

    final now = DateTime.utc(2026, 6, 10, 10); // 12:00 in Europe/Ljubljana.
    final cases = <({
      String name,
      String start,
      String end,
      Set<HomeGroup> unresolved,
      Set<HomeGroup> resolved,
      bool shouldAgree,
    })>[
      (
        name: 'ended two days ago',
        start: '2026-06-08T10:00',
        end: '2026-06-08T12:00',
        unresolved: {HomeGroup.past},
        resolved: {HomeGroup.past},
        shouldAgree: true,
      ),
      (
        name: 'ended yesterday',
        start: '2026-06-09T10:00',
        end: '2026-06-09T12:00',
        unresolved: {},
        resolved: {HomeGroup.past},
        shouldAgree: false,
      ),
      (
        name: 'single-day event today',
        start: '2026-06-10T08:00',
        end: '2026-06-10T09:00',
        unresolved: {HomeGroup.week},
        resolved: {HomeGroup.week},
        shouldAgree: true,
      ),
      (
        name: 'started yesterday and ended today',
        start: '2026-06-09T22:00',
        end: '2026-06-10T01:00',
        unresolved: {HomeGroup.week, HomeGroup.opening, HomeGroup.closing},
        resolved: {HomeGroup.week, HomeGroup.opening, HomeGroup.closing},
        shouldAgree: true,
      ),
      (
        name: 'started two days back and ends today',
        start: '2026-06-08T22:00',
        end: '2026-06-10T01:00',
        unresolved: {HomeGroup.week, HomeGroup.opening, HomeGroup.closing},
        resolved: {HomeGroup.week, HomeGroup.opening, HomeGroup.closing},
        shouldAgree: true,
      ),
      (
        name: 'started before this week and ends today',
        start: '2026-06-07T22:00',
        end: '2026-06-10T01:00',
        unresolved: {HomeGroup.week, HomeGroup.closing},
        resolved: {HomeGroup.week, HomeGroup.closing},
        shouldAgree: true,
      ),
      (
        name: 'continues beyond this week',
        start: '2026-06-10T22:00',
        end: '2026-06-15T18:00',
        unresolved: {HomeGroup.week, HomeGroup.opening},
        resolved: {HomeGroup.week, HomeGroup.opening},
        shouldAgree: true,
      ),
      (
        name: 'starts after this week',
        start: '2026-06-15T10:00',
        end: '2026-06-15T12:00',
        unresolved: {},
        resolved: {},
        shouldAgree: true,
      ),
    ];

    for (final row in cases) {
      final unresolved = homeEventGroups(
        scheduled(row.name, row.start, row.end, 'Mars/Nope'),
        now,
      );
      final resolved = homeEventGroups(
        scheduled(row.name, row.start, row.end, 'Europe/Ljubljana'),
        now,
      );
      expect(unresolved, row.unresolved, reason: '${row.name}: unresolved');
      expect(resolved, row.resolved, reason: '${row.name}: resolved');
      expect(
        unresolved,
        row.shouldAgree
            ? unorderedEquals(resolved)
            : isNot(unorderedEquals(resolved)),
        reason: '${row.name}: only yesterday-end caution may differ',
      );
    }
  });
  test('all this week copy names the counted event in both locales', () {
    final english = AppLocalizationsEn();
    final slovene = AppLocalizationsSl();
    expect(english.homeBoardAllWeek(1), '1 event this week');
    expect(english.homeBoardAllWeek(7), 'All 7 events this week');
    expect(
      [
        for (final count in [101, 102, 7, 103]) slovene.homeBoardAllWeek(count)
      ],
      [
        '101 dogodek ta teden',
        '102 dogodka ta teden',
        'Vseh 7 dogodkov ta teden',
        'Vsi 103 dogodki ta teden',
      ],
    );
  });
  test(
      'programme sorts active and past events and excludes cancellations, drafts and blank titles',
      () {
    KubusEvent item(String id, int start, int end,
            {String status = 'published', String schedule = 'scheduled'}) =>
        KubusEvent(
            id: id,
            title: id.trim(),
            timeZone: 'Europe/Ljubljana',
            startsAt: DateTime.utc(2026, 6, start, 9),
            endsAt: DateTime.utc(2026, 6, end, 14),
            status: status,
            scheduleStatus: schedule);
    final rows = [
      item('old', 1, 3),
      item('previous', 4, 8),
      item('long', 5, 13),
      item('later', 12, 13),
      item('z', 10, 11),
      item('a', 10, 11),
      item('hidden', 10, 11, status: 'draft'),
      item('cancelled', 10, 11, schedule: 'cancelled'),
      item(' ', 10, 11)
    ];
    List<String> sorted(HomeGroup g) =>
        homeEventsFor(rows, g, DateTime.utc(2026, 6, 10, 9))
            .map((e) => e.id)
            .toList();
    expect(sorted(HomeGroup.week), ['a', 'z', 'later', 'long']);
    expect(sorted(HomeGroup.opening), ['a', 'z', 'later']);
    expect(sorted(HomeGroup.closing), ['a', 'z', 'later', 'long']);
    expect(sorted(HomeGroup.now), ['a', 'z', 'long']);
    expect(sorted(HomeGroup.past), ['previous', 'old']);
  });
  testWidgets(
      'Home header keeps 8 px top and bottom padding at phone and wide widths',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final width in [390.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 1200);
      await tester.pumpWidget(surface(HomeHeader(
        name: 'Ana',
        greeting: 'Pozdravljeni',
        photo: const SizedBox(),
        unread: 0,
        account: () {},
        search: () {},
        notifications: () {},
        settings: () {},
      )));
      await tester.pumpAndSettle();

      final outerPadding = find
          .descendant(
            of: find.byType(HomeHeader),
            matching: find.byType(Padding),
          )
          .first;
      final padding = tester
          .widget<Padding>(outerPadding)
          .padding
          .resolve(TextDirection.ltr);
      expect(padding.top, 8, reason: 'top padding at width $width');
      expect(padding.bottom, 8, reason: 'bottom padding at width $width');
      expect(
        find.byWidgetPredicate(
          (widget) => widget is HomeSquare && widget.label == 'Settings',
        ),
        findsOneWidget,
        reason: 'settings remain reachable at width $width',
      );
    }
  });
  for (final width in [320.0, 390.0, 820.0, 1440.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('Home reflows at $width / $scale and all actions respond',
          (tester) async {
        // Whole or parted, a word is judged in its real letters.
        await tester.runAsync(QaFontLoader.ensureLoaded);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 2000);
        addTearDown(tester.view.reset);
        var hits = 0;
        void press() => hits++;
        await tester.pumpWidget(surface(
            Column(children: [
              HomeHeader(
                  name:
                      'Ana Kovač, ustvarjalka velikih stenskih poslikav in javne umetnosti',
                  greeting: 'Pozdravljeni',
                  photo: const SizedBox(),
                  unread: 2,
                  account: press,
                  search: press,
                  notifications: press,
                  settings: press),
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 21),
                  child: Column(children: [
                    HomeNumbers([
                      for (final v in ['412', '38', '14', '6'])
                        HomeNumber(v, 'odkritja', press: press)
                    ]),
                    HomeGallery('Razstave', [
                      for (var i = 0; i < 5; i++)
                        HomeEntry('Razstava $i', press, photo: const SizedBox())
                    ]),
                    HomeTabs(
                        stats: const Text('stats'), feed: const Text('feed'))
                  ]))
            ]),
            scale: scale,
            locale: 'sl'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('412'));
        expect(hits, 1);
        expect(find.text('Razstava 4'), findsNothing);
        await tester.ensureVisible(find.text('Vse'));
        await tester.tap(find.text('Vse'));
        await tester.pumpAndSettle();
        expect(find.text('Razstava 4'), findsOneWidget);
        final tabs = find.byType(HomeChoices);
        await tester.ensureVisible(tabs);
        await tester.pumpAndSettle();
        await tester
            .tap(find.descendant(of: tabs, matching: find.byType(Text)).last);
        await tester.pumpAndSettle();
        expect(find.text('feed'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
  testWidgets('drag persists section order independently of actions',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
            body: HomeFlow(
                header: const SizedBox(),
                sections: [
                  for (final n in ['one', 'two'])
                    (id: n, label: n, child: Text(n))
                ],
                shortcuts: [
                  for (final n in ['map', 'community'])
                    (id: n, label: n, child: Text(n))
                ],
                owner: 'example',
                slot: 'quick',
                shortcutsTitle: 'recent'))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arrange home'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.widgetWithText(HomeHeading, 'recent')).dy -
          tester.getBottomLeft(find.byKey(const ValueKey('two')).last).dy,
      closeTo(34, 1),
    );
    final drag = find
        .byWidgetPredicate((w) => w is KubusIcon && w.glyph == KubusGlyph.drag);
    await tester.timedDrag(
        drag.first, const Offset(0, 100), const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('two')).dy,
        lessThan(tester.getTopLeft(find.text('one')).dy));
    await tester.timedDrag(
        drag.at(2), const Offset(0, 100), const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(
        (await SharedPreferences.getInstance())
            .getStringList('home.example.sections'),
        ['two', 'one']);
    expect(
        (await SharedPreferences.getInstance())
            .getStringList('home.example.actions'),
        ['community', 'map']);
  });

  testWidgets('arrange home keeps the shortcut list name without repeating it',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: HomeFlow(
          header: const SizedBox(),
          sections: const [
            (id: 'start', label: 'Start here', child: Text('section'))
          ],
          shortcuts: const [(id: 'map', label: 'Map', child: Text('map'))],
          owner: 'example',
          slot: 'quick',
          shortcutsTitle: 'Start here',
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arrange home'));
    await tester.pumpAndSettle();

    expect(find.text('Start here'), findsOneWidget);
    final listName = find.ancestor(
      of: find.text('Map'),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.container &&
            widget.properties.label == 'Start here',
      ),
    );
    expect(listName, findsOneWidget);
  });
}
