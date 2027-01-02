import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/screens/web3/institution/event_manager.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';

const _account = 'account-events-s2';

UserProfile _profile() => UserProfile(
      id: 'profile-events-s2',
      userId: _account,
      walletAddress: '',
      username: 'events_s2',
      displayName: 'Events S2',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

Map<String, Object?> _event(
  String id,
  String title, {
  String status = 'published',
  String? startsAt,
  String? endsAt,
  String hostId = _account,
  String? myRole,
  String? description,
  String? locationName,
}) =>
    {
      'id': id,
      'title': title,
      'status': status,
      if (startsAt != null) 'startsAt': startsAt,
      if (endsAt != null) 'endsAt': endsAt,
      if (description != null) 'description': description,
      if (locationName != null) 'locationName': locationName,
      'host': {'id': hostId, 'username': 'host_$hostId'},
      if (myRole != null) 'myRole': myRole,
    };

http.Response _page(List<Map<String, Object?>> events) => http.Response(
      jsonEncode({
        'success': true,
        'data': {'events': events, 'count': events.length, 'mine': true},
      }),
      200,
      headers: const {'content-type': 'application/json'},
    );

Future<(EventsProvider, List<http.Request>)> _mount(
  WidgetTester tester, {
  required Size size,
  required http.Response Function(http.Request request) respond,
  UserProfile? profile,
  double textScale = 1,
  Locale locale = const Locale('en'),
  Widget child = const EventManager(),
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final reads = <http.Request>[];
  BackendApiService().setHttpClient(MockClient((request) async {
    if (request.method == 'GET' && request.url.path == '/api/events') {
      reads.add(request);
      return respond(request);
    }
    return http.Response('Not Found', 404);
  }));
  final provider = EventsProvider();
  addTearDown(provider.dispose);
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    locale: locale,
    textScale: textScale,
    signedInProfile: profile,
    extraProviders: [
      ChangeNotifierProvider<EventsProvider>.value(value: provider),
    ],
    child: child,
  );
  FlutterError.onError = prior;
  expect(errors, isEmpty);
  await tester.pumpAndSettle();
  return (provider, reads);
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  // Reads need a session store that answers inside a widget test.
  setUp(() {
    BackendApiService().resetCredentialStoreForTesting(
      store: AuthCredentialStore(web: true),
    );
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('reads the managed list and leaves other accounts out',
      (tester) async {
    final (_, reads) = await _mount(
      tester,
      size: const Size(390, 1400),
      profile: _profile(),
      respond: (request) => request.url.queryParameters['mine'] == 'true'
          ? _page([
              _event('mine', 'Cukrarna opening',
                  startsAt: '2027-01-10T18:00:00Z'),
              _event('shared', 'Shared programme',
                  hostId: 'another-institution',
                  myRole: 'editor',
                  startsAt: '2027-01-11T18:00:00Z'),
            ])
          : _page([
              _event('public', 'Someone else event',
                  hostId: 'stranger', startsAt: '2027-01-12T18:00:00Z'),
            ]),
    );

    expect(reads, isNotEmpty);
    expect(
        reads.every((request) => request.url.queryParameters['mine'] == 'true'),
        isTrue);
    expect(find.text('Cukrarna opening'), findsOneWidget);
    expect(find.text('Shared programme'), findsOneWidget);
    expect(find.text('Someone else event'), findsNothing);
  });

  testWidgets('shows drafts and no invented registrations total',
      (tester) async {
    final today = DateTime.now().toLocal();
    final dateOnly = DateTime(today.year, today.month, today.day)
        .toIso8601String()
        .substring(0, 10);
    await _mount(
      tester,
      size: const Size(390, 1400),
      profile: _profile(),
      respond: (_) => _page([
        _event('draft', 'Draft sound walk',
            status: 'draft', startsAt: '2099-01-01T10:00:00Z'),
        _event('all-day', 'Open studio', startsAt: dateOnly),
        _event('undated', 'Unscheduled note'),
      ]),
    );
    await tester.tap(find.text('All').first);
    await tester.pump();

    expect(find.text('Draft sound walk'), findsOneWidget);
    expect(find.text('Draft'), findsOneWidget);
    expect(find.text('No date'), findsOneWidget);
    expect(find.text('Registrations'), findsNothing);
    expect(find.text('Active now'), findsNothing);
    expect(find.text('On now'), findsNWidgets(3));
    expect(
      tester
          .widget<Text>(
            find.byKey(const Key('event-manager-count-events')),
          )
          .data,
      '3',
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const Key('event-manager-count-on-now')),
          )
          .data,
      '1',
    );
  });

  testWidgets('successful empty list has one sentence and a New event action',
      (tester) async {
    await _mount(
      tester,
      size: const Size(390, 1000),
      profile: _profile(),
      respond: (_) => _page(const []),
    );

    expect(find.text('You have no events yet.'), findsOneWidget);
    expect(find.text('Nothing here.'), findsNothing);
    expect(find.text('New event'), findsOneWidget);
    expect(find.byKey(const Key('event-manager-new-event-dashed')),
        findsOneWidget);
  });

  testWidgets('desktop empty state keeps the dashed New event under its text',
      (tester) async {
    await _mount(
      tester,
      size: const Size(1440, 1000),
      profile: _profile(),
      respond: (_) => _page(const []),
    );

    final empty = find.text('You have no events yet.');
    final button = find.byKey(const Key('event-manager-new-event-dashed'));
    expect(empty, findsOneWidget);
    expect(button, findsOneWidget);
    expect(find.text('New event'), findsOneWidget);
    expect(
      tester.getTopLeft(button).dy,
      greaterThan(tester.getBottomRight(empty).dy),
    );
  });

  testWidgets('the dashed New event stroke stays inside its measured box',
      (tester) async {
    const captureKey = Key('event-manager-dashed-capture');
    await _mount(
      tester,
      size: const Size(1440, 1000),
      profile: _profile(),
      respond: (_) => _page(const []),
      child: const RepaintBoundary(
        key: captureKey,
        child: EventManager(),
      ),
    );

    final capture = find.byKey(captureKey);
    final frame = find.byKey(const Key('event-manager-new-event-dashed'));
    final captureRect = tester.getRect(capture);
    final frameRect = tester.getRect(frame);
    expect(frameRect.height, closeTo(48, 0.1));
    late final ui.Image image;
    late final ByteData bytes;
    // Drawing into a picture needs real time.
    await tester.runAsync(() async {
      image = await tester
          .renderObject<RenderRepaintBoundary>(capture)
          .toImage(pixelRatio: 1);
      bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    });
    addTearDown(image.dispose);

    List<int> pixel(int x, int y) {
      final offset = (y * image.width + x) * 4;
      return [
        bytes.getUint8(offset),
        bytes.getUint8(offset + 1),
        bytes.getUint8(offset + 2),
        bytes.getUint8(offset + 3),
      ];
    }

    final left = (frameRect.left - captureRect.left).round();
    final top = (frameRect.top - captureRect.top).round();
    expect(pixel(left - 1, top + 4), pixel(left - 3, top + 4));
    expect(pixel(left, top + 4), isNot(pixel(left - 3, top + 4)));
  });

  testWidgets('starting soon uses managed rows and draft share is absent',
      (tester) async {
    final soon =
        DateTime.now().add(const Duration(hours: 20)).toUtc().toIso8601String();
    await _mount(
      tester,
      size: const Size(390, 1400),
      profile: _profile(),
      respond: (request) => request.url.queryParameters['mine'] == 'true'
          ? _page([
              _event('soon', 'My studio talk', startsAt: soon),
              _event('draft', 'My draft', status: 'draft', startsAt: soon),
            ])
          : _page([
              _event('stranger', 'Public stranger talk',
                  hostId: 'stranger', startsAt: soon),
            ]),
    );

    expect(find.text('Starting soon'), findsOneWidget);
    expect(find.text('My studio talk'), findsWidgets);
    expect(find.text('Public stranger talk'), findsNothing);

    await tester.tap(find.byKey(const Key('event-manager-more-draft')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('View details'), findsOneWidget);
    expect(find.text('Share'), findsNothing);
  });

  testWidgets('failed read gives Retry without an empty invitation',
      (tester) async {
    var failed = true;
    final (_, reads) = await _mount(
      tester,
      size: const Size(390, 1400),
      profile: _profile(),
      respond: (_) => failed
          ? http.Response('Unavailable', 503)
          : _page([
              _event(
                'loaded-after-retry',
                'Loaded after retry',
                startsAt: '2099-01-02T18:00:00Z',
              ),
            ]),
    );

    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('New event'), findsNothing);
    expect(
        find.byKey(const Key('event-manager-new-event-dashed')), findsNothing);

    failed = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(reads, hasLength(2));
    expect(find.text('Loaded after retry'), findsOneWidget);
  });

  testWidgets('a failed refresh keeps previously read managed rows',
      (tester) async {
    var reads = 0;
    await _mount(
      tester,
      size: const Size(1440, 1000),
      profile: _profile(),
      respond: (_) {
        reads += 1;
        return reads == 1
            ? _page([
                _event(
                  'kept-after-failure',
                  'Kept event after failure',
                  startsAt: '2099-01-03T18:00:00Z',
                ),
              ])
            : http.Response('Unavailable', 503);
      },
    );

    expect(find.text('Kept event after failure'), findsOneWidget);
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();

    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Kept event after failure'), findsOneWidget);
    expect(find.text('New event'), findsNothing);
  });

  testWidgets('the page stays visible, dimmed, behind the row menu',
      (tester) async {
    await _mount(
      tester,
      size: const Size(1440, 900),
      profile: _profile(),
      respond: (_) => _page([
        _event('menu-row', 'Menu event', startsAt: '2099-06-10T18:00:00Z'),
      ]),
    );
    await tester
        .tap(find.byKey(const Key('event-manager-more-menu-row')).first);
    await tester.pumpAndSettle();
    final barrier = tester.widget<ModalBarrier>(find.byType(ModalBarrier).last);
    // The page is dimmed as behind every other window.
    expect(
        barrier.color,
        kubusBarrierColor(tester
            .element(find.byKey(const Key('event-manager-more-menu-row')))));
  });

  testWidgets('320 px at 2x text scale has no overflow', (tester) async {
    final prior = FlutterError.onError;
    await _mount(
      tester,
      size: const Size(320, 2200),
      textScale: 2,
      profile: _profile(),
      respond: (_) => _page([
        _event(
          'long',
          'A very long institution event title that wraps more than once',
          startsAt: '2099-04-04T18:30:00Z',
          locationName: 'A venue name that also needs room to wrap',
          description: 'Searchable detail for this invented event.',
        ),
        _event('long-undated', 'An invented unscheduled planning note'),
      ]),
    );
    await tester.tap(find.text('All').first);
    await tester.pump();
    FlutterError.onError = prior;
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('date column names its month at ${scale}x text',
        (tester) async {
      const eventId = 'day-25';
      await _mount(
        tester,
        size: const Size(390, 1200),
        textScale: scale,
        profile: _profile(),
        respond: (_) => _page([
          _event(
            eventId,
            'May opening',
            startsAt: '2099-05-25T18:00:00Z',
          ),
        ]),
      );

      final number = find.byKey(const Key('event-manager-date-number-day-25'));
      final weekday = find.byKey(const Key('event-manager-date-day-day-25'));
      final month = find.byKey(const Key('event-manager-date-month-day-25'));
      final column = find.byKey(const Key('event-manager-date-column-day-25'));
      final text = tester.widget<Text>(number);
      final weekdayText = tester.widget<Text>(weekday);
      final monthText = tester.widget<Text>(month);
      expect(text.data, '25');
      expect(text.maxLines, 1);
      expect(text.softWrap, isFalse);
      expect(text.overflow, TextOverflow.visible);
      expect(weekdayText.maxLines, 1);
      expect(weekdayText.softWrap, isFalse);
      expect(weekdayText.overflow, TextOverflow.visible);
      expect(monthText.data, 'May');
      expect(monthText.maxLines, 1);
      expect(monthText.softWrap, isFalse);
      expect(monthText.overflow, TextOverflow.visible);
      expect(tester.getSize(column).width, 77);
      expect(
        tester.getTopLeft(find.text('May opening')).dx -
            tester.getBottomRight(column).dx,
        KubusSpace.s13,
      );
    });
  }

  testWidgets('a Slovene day at 2x text stays clear of the title',
      (tester) async {
    await _mount(
      tester,
      size: const Size(390, 1200),
      textScale: 2,
      locale: const Locale('sl'),
      profile: _profile(),
      respond: (_) => _page([
        _event('day-28', 'Odprtje', startsAt: '2099-05-28T18:00:00Z'),
      ]),
    );
    final number = find.byKey(const Key('event-manager-date-number-day-28'));
    expect(tester.widget<Text>(number).data, '28.');
    expect(tester.getRect(number).right,
        lessThanOrEqualTo(tester.getRect(find.text('Odprtje')).left - 13));
  });

  for (final localeName in const ['en', 'sl']) {
    for (final size in const [Size(390, 1200), Size(1440, 1200)]) {
      testWidgets(
          'all four filters share one row at ${size.width.toInt()} px in $localeName',
          (tester) async {
        await _mount(
          tester,
          size: size,
          locale: Locale(localeName),
          profile: _profile(),
          respond: (_) => _page([
            _event('filter-row', 'Filter row event',
                startsAt: '2099-06-10T18:00:00Z'),
          ]),
        );

        final filters = List.generate(
          4,
          (index) => find.byKey(Key('event-manager-filter-$index')),
        );
        final tops = filters.map((filter) => tester.getTopLeft(filter).dy);
        expect(tops.toSet(), hasLength(1));
        for (final filter in filters) {
          expect(tester.getSize(filter).height, greaterThanOrEqualTo(48));
          final word = tester.getRect(
              find.descendant(of: filter, matching: find.byType(RichText)));
          expect(word.left - tester.getRect(filter).left,
              greaterThanOrEqualTo(KubusSpace.s8));
        }
      });
    }
  }

  testWidgets('320 px at 2x wraps the filters without cutting a word',
      (tester) async {
    await _mount(
      tester,
      size: const Size(320, 2200),
      textScale: 2,
      profile: _profile(),
      respond: (_) => _page([
        _event('small-filter-row', 'Small filter event',
            startsAt: '2099-06-10T18:00:00Z'),
      ]),
    );

    for (var index = 0; index < 4; index++) {
      final filter = find.byKey(Key('event-manager-filter-$index'));
      final box = tester.getRect(filter);
      final word = tester.getRect(
          find.descendant(of: filter, matching: find.byType(RichText)));
      expect(box.left, greaterThanOrEqualTo(21));
      expect(box.right, lessThanOrEqualTo(320 - 21));
      expect(word.left - box.left, greaterThanOrEqualTo(KubusSpace.s8));
      expect(box.right - word.right, greaterThanOrEqualTo(KubusSpace.s8));
      expect(word.height, lessThan(60), reason: 'one line');
    }
  });

  testWidgets('hub column shrink-wraps inside its width-limited scroll view',
      (tester) async {
    final grid = KubusGrid.forWidth(1440);
    final columnWidth =
        (1440 - grid.readingX - grid.gutter - KubusSpace.s34) / 2;
    await _mount(
      tester,
      size: const Size(1440, 1100),
      profile: _profile(),
      respond: (_) => _page([
        _event('column-event', 'Column event',
            startsAt: '2099-06-10T18:00:00Z'),
      ]),
      child: SizedBox(
        width: columnWidth,
        height: 1100,
        child: SingleChildScrollView(
          child: SizedBox(
            width: columnWidth,
            child: const EventManager(column: true),
          ),
        ),
      ),
    );

    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.text('Column event'), findsOneWidget);
  });

  for (final language in const [
    (locale: 'en', opening: '\u201cStudio talk\u201d starts in '),
    (
      locale: 'sl',
      opening: '\u201eStudio talk\u201c se za\u010dne \u010dez ',
    ),
  ]) {
    for (final (name, startIn, unit) in [
      ('minutes', const Duration(minutes: 25), '\u00a0min'),
      ('hours', const Duration(minutes: 90), '\u00a0h'),
    ]) {
      testWidgets('starting soon uses $name in ${language.locale}',
          (tester) async {
        final start = DateTime.now().add(startIn).toUtc().toIso8601String();
        await _mount(
          tester,
          size: const Size(390, 1200),
          locale: Locale(language.locale),
          profile: _profile(),
          respond: (_) => _page([
            _event('soon-${language.locale}-$name', 'Studio talk',
                startsAt: start),
          ]),
        );

        final alert = tester.widget<Text>(find.byKey(
            Key('event-manager-starting-soon-soon-${language.locale}-$name')));
        expect(alert.data, startsWith(language.opening));
        expect(alert.data, endsWith(unit));
        expect(alert.data, isNot(contains('0h')));
        expect(alert.maxLines, isNull);
        final heading = find.text(
          language.locale == 'en' ? 'Starting soon' : 'Kmalu se za\u010dne',
        );
        expect(
          tester
                  .getTopLeft(find.byKey(Key(
                      'event-manager-starting-soon-soon-${language.locale}-$name')))
                  .dy -
              tester.getBottomRight(heading).dy,
          closeTo(KubusSpace.s13, 1),
        );
      });
    }
  }

  testWidgets('phone island stays 34 px below the last dashed action',
      (tester) async {
    await _mount(
      tester,
      size: const Size(390, 844),
      profile: _profile(),
      respond: (_) => _page([
        for (var index = 0; index < 12; index++)
          _event(
            'long-list-$index',
            'Long list event $index',
            startsAt: '2099-06-10T18:00:00Z',
          ),
      ]),
    );

    final scroll = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();

    final buttonBottom = tester
        .getBottomRight(
          find.byKey(const Key('event-manager-new-event-dashed')),
        )
        .dy;
    final islandTop = tester.getTopLeft(find.byType(KubusIsland)).dy;
    expect(islandTop - buttonBottom, closeTo(KubusSpace.s34, 1));
  });

  testWidgets('wide filters share the list and Starting soon edges; dots align',
      (tester) async {
    final start = DateTime.now().add(const Duration(hours: 20)).toUtc();
    await _mount(
      tester,
      size: const Size(1440, 1200),
      profile: _profile(),
      respond: (_) => _page([
        _event('wide-edge', 'Wide edge event',
            startsAt: start.toIso8601String()),
      ]),
    );

    final listColumn = tester.getRect(
      find.byKey(const Key('event-manager-wide-list-column')),
    );
    final layout = tester.getRect(
      find.byKey(const Key('event-manager-wide-layout')),
    );
    final filters = tester.getRect(
      find.byKey(const Key('event-manager-filters')),
    );
    final list = tester.getRect(
      find.byKey(const Key('event-manager-event-list')),
    );
    final startingSoon = tester.getRect(
      find.byKey(const Key('event-manager-starting-soon')),
    );
    expect(filters.left, listColumn.left);
    expect(filters.right, listColumn.right);
    expect(list.left, filters.left);
    expect(list.right, filters.right);
    expect(startingSoon.left - list.right, closeTo(KubusSpace.s34, 1));
    expect(startingSoon.right, layout.right);

    final row =
        tester.getRect(find.byKey(const Key('event-manager-row-wide-edge')));
    final dots = tester.getRect(
      find.byKey(const Key('event-manager-more-icon-wide-edge')),
    );
    expect(dots.right, closeTo(row.right, 1));
  });
}
