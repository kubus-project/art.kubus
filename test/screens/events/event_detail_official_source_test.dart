import 'dart:async';
import 'dart:convert';
import 'dart:ui' show SemanticsAction;

import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_programme.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/programme_schedule.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/collaboration_panel.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/unavailable_entity_scaffold.dart';
import 'package:art_kubus/widgets/common/kubus_ink_numeral.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../support/product_surface_harness.dart';
import '../../support/profile_image_http_fixture.dart';

const _title = 'Museum evening';
const _sourceUrl = 'https://museum.example/programme/evening';
const _credit = 'Data © OpenStreetMap contributors (ODbL)';
const _venue = {
  'id': 'venue-1',
  'name': 'Test Museum',
  'publicUrl': 'https://museum.example/',
  'city': null,
  'country': null,
};
const _event = {
  'id': 'event-1',
  'title': _title,
  'status': 'published',
  'scheduleStatus': 'scheduled',
  'startsAt': '2099-12-17T23:30:00.000Z',
  'endsAt': null,
  'lat': 46.0499424,
  'lng': 14.5198192,
  'timeZone': 'Europe/Ljubljana',
  'venue': _venue,
  'sourceAttribution': {'label': 'museum.example', 'sourceUrl': _sourceUrl},
  'locationProvenance': {
    'kind': 'verified_venue',
    'institutionId': 'venue-1',
    'dataSources': [
      {
        'id': 'osm',
        'attributionLine': _credit,
        'license': 'ODbL-1.0',
        'licenseUrl': 'https://opendatacommons.org/licenses/odbl/1-0/',
        'copyrightUrl': 'https://www.openstreetmap.org/copyright',
        'exportUrl': '/api/open-data/institutions-odbl.geojson',
        'fields': ['coordinates'],
      },
    ],
  },
};

class _RecordingLauncher extends UrlLauncherPlatform {
  final launches = <(String, PreferredLaunchMode)>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launches.add((url, options.mode));
    return true;
  }
}

class _RecordingCalendarShare extends SharePlatform {
  final calls = <ShareParams>[];

  @override
  Future<ShareResult> share(ShareParams params) async {
    calls.add(params);
    return const ShareResult('calendar', ShareResultStatus.success);
  }
}

const _programme = Scaffold(
  body: InstitutionProgramme(institutionId: 'venue-1'),
);
final _detail = find.byType(EventDetailScreen);
final _programmeRow =
    find.byKey(const ValueKey<String>('institution-programme-event-event-1'));

http.Response _jsonResponse(Map<String, Object?> body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json'});

List<Uri> _installProgrammeFixture(
  Map<String, Object?> event, {
  // The venue's list leaves out a record that is over (R70).
  Map<String, Object?>? listed,
  Future<http.Response>? detailResponse,
  List<Future<http.Response>>? eventDetailResponses,
  Future<http.Response>? otherDetailResponse,
  bool failEventPoap = false,
  bool failLinkedExhibitions = false,
  bool failCollaboratorMembers = false,
  int failOwnedExhibitionReads = 0,
  List<Future<http.Response>>? collaboratorResponses,
  List<Map<String, Object?>> linkedExhibitions = const [],
  List<Map<String, Object?>> ownExhibitions = const [],
  List<Map<String, dynamic>>? linkedExhibitionWrites,
}) {
  FlutterSecureStorage.setMockInitialValues(<String, String>{});
  final requests = <Uri>[];
  BackendApiService().setHttpClient(MockClient((request) async {
    requests.add(request.url);
    if (request.url.path == '/api/events/event-1' &&
        eventDetailResponses?.isNotEmpty == true) {
      return eventDetailResponses!.removeAt(0);
    }
    if (request.url.path == '/api/events/event-1' && detailResponse != null) {
      return detailResponse;
    }
    if (request.url.path == '/api/events/other' &&
        otherDetailResponse != null) {
      return otherDetailResponse;
    }
    if (failEventPoap && request.url.path == '/api/events/event-1/poap') {
      return _jsonResponse({'success': false, 'error': 'Unavailable'}, 503);
    }
    if (failLinkedExhibitions &&
        request.url.path == '/api/events/event-1/exhibitions') {
      return _jsonResponse({'success': false, 'error': 'Unavailable'}, 503);
    }
    if (failCollaboratorMembers &&
        request.url.path == '/api/collab/events/event-1/members') {
      return _jsonResponse({'success': false, 'error': 'Unavailable'}, 503);
    }
    if (failOwnedExhibitionReads > 0 &&
        request.url.path == '/api/exhibitions' &&
        request.url.queryParameters['mine'] == 'true') {
      failOwnedExhibitionReads--;
      return _jsonResponse({'success': false, 'error': 'Unavailable'}, 503);
    }
    if (request.method == 'POST' &&
        request.url.path == '/api/events/event-1/exhibitions') {
      linkedExhibitionWrites?.add(
        jsonDecode(request.body) as Map<String, dynamic>,
      );
    }
    if (request.url.path == '/api/collab/events/event-1/members' &&
        collaboratorResponses?.isNotEmpty == true) {
      return collaboratorResponses!.removeAt(0);
    }
    if (request.url.path == '/api/exhibitions' &&
        request.url.queryParameters['mine'] == 'true' &&
        request.headers['authorization']?.startsWith('Bearer ') != true) {
      return _jsonResponse({'success': false, 'error': 'Unauthorized'}, 401);
    }
    return _jsonResponse(switch (request.url.path) {
      '/api/institutions/venue-1/events' => {
          'success': true,
          'institution': _venue,
          'events': [listed ?? event],
          'pagination': {'hasMore': false},
        },
      '/api/events/event-1' => {
          'success': true,
          'data': {'event': event},
        },
      '/api/events/event-1/exhibitions' => {
          'success': true,
          'data': {'exhibitions': linkedExhibitions},
        },
      '/api/exhibitions' when request.url.queryParameters['mine'] == 'true' => {
          'success': true,
          'data': {
            'exhibitions': ownExhibitions
                .skip(int.tryParse(
                      request.url.queryParameters['offset'] ?? '0',
                    ) ??
                    0)
                .take(int.tryParse(
                      request.url.queryParameters['limit'] ?? '20',
                    ) ??
                    20)
                .toList(),
          },
        },
      '/api/events/event-1/poap' => {
          'success': true,
          'data': {'eventId': 'event-1', 'poap': null},
        },
      '/api/collab/events/event-1/members' => {
          'success': true,
          'data': {'members': []},
        },
      _ => {'success': true, 'data': <String, Object?>{}},
    });
  }));
  return requests;
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() ready,
  String reason,
) async {
  for (var frame = 0; frame < 40 && !ready(); frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(ready(), isTrue, reason: reason);
}

Future<void> _mountProgrammeOnPhone(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  List<NavigatorObserver> navigatorObservers = const [],
  UserProfile? signedInProfile,
}) async {
  final priorErrorHandler = FlutterError.onError;
  try {
    expect(
      await pumpProductSurface(
        tester,
        size: size,
        locale: locale,
        child: _programme,
        navigatorObservers: navigatorObservers,
        signedInProfile: signedInProfile,
      ),
      isEmpty,
    );
  } finally {
    FlutterError.onError = priorErrorHandler;
  }
}

Future<void> _openProgrammeDetail(
  WidgetTester tester, {
  bool requireHydration = true,
}) async {
  await _pumpUntil(tester, () => _programmeRow.evaluate().length == 1,
      'The institution programme did not render the event');
  await tester.tap(_programmeRow);
  await _pumpUntil(tester, () {
    final context = _detail.evaluate().singleOrNull;
    if (context == null) return false;
    final route = ModalRoute.of(context);
    return route?.isCurrent == true &&
        route?.animation?.isCompleted == true &&
        (!requireHydration ||
            context.read<EventsProvider>().isEventDetailHydrated('event-1'));
  }, 'The programme did not open a settled event detail route');
  await tester.pump();
}

Future<void> _showLinkButton(WidgetTester tester) async {
  await tester.scrollUntilVisible(
      find.text(AppLocalizations.of(tester.element(_detail))!
          .eventDetailLinkExhibition),
      240,
      scrollable:
          find.descendant(of: _detail, matching: find.byType(Scrollable)).first,
      maxScrolls: 12);
}

void main() {
  late SharePlatform originalSharePlatform;
  final calendarShare = _RecordingCalendarShare();
  setUpAll(() {
    originalSharePlatform = SharePlatform.instance;
    SharePlatform.instance = calendarShare;
  });
  tearDownAll(() => SharePlatform.instance = originalSharePlatform);
  setUp(() {
    calendarShare.calls.clear();
    ProgrammeScheduleProjection.deviceOffsetAtForTesting = (_) => Duration.zero;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService()
        .resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
  });
  tearDown(() {
    ProgrammeScheduleProjection.deviceOffsetAtForTesting = null;
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  test('ordinary event decoder preserves supplied metadata through copying',
      () {
    final event = KubusEvent.fromJson(_event);
    final copied = KubusEvent.fromJson(event.copyWith(title: 'New').toJson());
    expect(copied.sourceAttribution?.sourceUrl, Uri.parse(_sourceUrl));
    expect(copied.timeZone, 'Europe/Ljubljana');
    expect(copied.scheduleStatus, 'scheduled');
    expect(copied.status, 'published');
    expect(copied.lat, 46.0499424);
    expect(copied.lng, 14.5198192);
    expect(copied.venue?.publicUrl, Uri.parse('https://museum.example/'));
    expect(copied.hasVerifiedVenue, isTrue);
    expect(
        copied.locationProvenance?.dataSources.single.fields, ['coordinates']);
    expect(copied.endsAt, isNull);
  });

  testWidgets('a place too wide for its link stands above it in the facts',
      (tester) async {
    _installProgrammeFixture(_event);
    await _mountProgrammeOnPhone(tester, size: const Size(800, 2400));
    await _openProgrammeDetail(tester);

    final place = find.byKey(const ValueKey<String>('public-event-place'));
    final venue = find.descendant(
        of: place, matching: find.textContaining('Test Museum'));
    final map = find.byKey(const ValueKey<String>('event-open-map'));
    await _pumpUntil(
      tester,
      () => venue.evaluate().isNotEmpty && map.evaluate().isNotEmpty,
      'The event place links did not render',
    );
    final venueRect = tester.getRect(venue);
    final mapRect = tester.getRect(map);
    expect(mapRect.top, greaterThanOrEqualTo(venueRect.bottom - 1));
    expect(mapRect.left, closeTo(venueRect.left, 1));
    expect(tester.takeException(), isNull);
  });

  for (final (name, failPoap, failRelations) in [
    ('event badge', true, false),
    ('linked exhibitions', false, true),
  ]) {
    testWidgets('$name failure stays in place with Retry and a cached page',
        (tester) async {
      _installProgrammeFixture(
        _event,
        failEventPoap: failPoap,
        failLinkedExhibitions: failRelations,
      );
      await _mountProgrammeOnPhone(tester, size: const Size(390, 1900));
      await _openProgrammeDetail(tester);
      final l10n = AppLocalizations.of(tester.element(_detail))!;
      // Programme ruling 14: the failed part names itself; a visitor hears
      // nothing about a badge that may never have existed.
      if (failPoap) {
        for (var frame = 0; frame < 20; frame++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text(l10n.programmeBadgeLoadFailed), findsNothing);
        expect(find.text(l10n.commonRetry), findsNothing);
      } else {
        await _pumpUntil(
          tester,
          () => find
              .text(l10n.programmeLinkedExhibitionsLoadFailed)
              .evaluate()
              .isNotEmpty,
          'The failed $name part did not show its local error',
        );
        expect(find.text(l10n.commonRetry), findsOneWidget);
      }
      expect(find.byKey(const ValueKey<String>('public-event-title')),
          findsOneWidget);
    });
  }

  testWidgets(
      'a failed collaborators read shows only a generic failure and Retry',
      (tester) async {
    final requests = _installProgrammeFixture(
      {..._event, 'myRole': 'owner'},
      failCollaboratorMembers: true,
    );
    final owner = UserProfile(
      id: 'collaboration-owner',
      walletAddress: 'collaboration-owner-wallet',
      username: 'owner',
      displayName: 'Owner',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    await _mountProgrammeOnPhone(tester,
        signedInProfile: owner, size: const Size(390, 1900));
    await _openProgrammeDetail(tester);

    final l10n = AppLocalizations.of(tester.element(_detail))!;
    await _pumpUntil(
      tester,
      () => find.text(l10n.stateReadFailedTitle).evaluate().isNotEmpty,
      'The failed collaborators read did not show a generic failure',
    );
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text(l10n.collabPanelLoadFailed), findsNothing);
    expect(find.text(l10n.collabPanelNoCollaborators), findsNothing);

    final retry = find.text(l10n.commonRetry);
    await tester.ensureVisible(retry);
    await tester.pump();
    await tester.tap(retry);
    await tester.pump(const Duration(milliseconds: 100));
    await _pumpUntil(
      tester,
      () =>
          requests
                  .where(
                      (uri) => uri.path == '/api/collab/events/event-1/members')
                  .length >=
              2 &&
          find.text(l10n.commonRetry).evaluate().isNotEmpty,
      'Retry did not reload collaborators into the failed state',
    );
    expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
    expect(find.text(l10n.collabPanelNoCollaborators), findsNothing);
  });

  testWidgets('a collaborator refresh keeps members and invite field visible',
      (tester) async {
    final refreshResponse = Completer<http.Response>();
    final requests = _installProgrammeFixture(
      {..._event, 'myRole': 'owner'},
      collaboratorResponses: [
        Future<http.Response>.value(
          _jsonResponse({
            'success': true,
            'data': {
              'members': [
                {
                  'userId': 'member-2',
                  'role': 'viewer',
                  'user': {
                    'id': 'member-2',
                    'username': 'shared_member',
                    'displayName': 'Shared member',
                  },
                },
              ],
            },
          }),
        ),
        refreshResponse.future,
      ],
    );
    final owner = UserProfile(
      id: 'collaboration-owner',
      walletAddress: 'collaboration-owner-wallet',
      username: 'owner',
      displayName: 'Owner',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    await _mountProgrammeOnPhone(tester,
        signedInProfile: owner, size: const Size(390, 1900));
    await _openProgrammeDetail(tester);

    final l10n = AppLocalizations.of(tester.element(_detail))!;
    final panel = find.byType(CollaborationPanel);
    final inviteField = find.text(l10n.collabPanelUsernameOrEmailHint);
    await _pumpUntil(
      tester,
      () =>
          find.text('Shared member').evaluate().isNotEmpty &&
          inviteField.evaluate().isNotEmpty,
      'The first collaboration read did not show members and invite controls',
    );

    final refresh = find.descendant(
      of: panel,
      matching: find.byTooltip(l10n.commonRefresh),
    );
    await tester.ensureVisible(refresh);
    await tester.pump();
    await tester.tap(refresh);
    await _pumpUntil(
      tester,
      () =>
          requests
                  .where(
                      (uri) => uri.path == '/api/collab/events/event-1/members')
                  .length >=
              2 &&
          find
              .descendant(
                of: panel,
                matching: find.byType(InlineLoading),
              )
              .evaluate()
              .isNotEmpty,
      'The refresh did not start a second collaborator read',
    );
    expect(find.text('Shared member'), findsOneWidget);
    expect(inviteField, findsOneWidget);
    expect(
      find.descendant(of: panel, matching: find.byTooltip(l10n.commonRefresh)),
      findsNothing,
    );

    refreshResponse.complete(
      _jsonResponse({'success': false, 'error': 'Unavailable'}, 503),
    );
    final panelRetry = find.descendant(
      of: panel,
      matching: find.text(l10n.commonRetry),
    );
    final failure = find.descendant(
      of: panel,
      matching: find.text(l10n.stateReadFailedTitle),
    );
    await _pumpUntil(
      tester,
      () => panelRetry.evaluate().isNotEmpty && failure.evaluate().isNotEmpty,
      'The failed repeat read did not keep its error and Retry',
    );
    expect(find.text('Shared member'), findsOneWidget);
    expect(inviteField, findsOneWidget);
    expect(
      find.descendant(of: panel, matching: find.byTooltip(l10n.commonRefresh)),
      findsNothing,
    );
    expect(
      tester.getRect(failure).bottom,
      lessThan(tester.getRect(panelRetry).bottom),
    );
  });

  test('date-only event values remain date-only through serialization', () {
    final event = KubusEvent.fromJson({
      'id': 'date-only',
      'title': 'All day',
      'startsAt': '2099-12-17',
      'endsAt': '2099-12-18',
    });
    expect(event.startsAtHasTime, isFalse);
    expect(event.endsAtHasTime, isFalse);
    expect(event.toJson()['startsAt'], '2099-12-17');
    expect(event.toJson()['endsAt'], '2099-12-18');
    expect(KubusEvent.fromJson(event.toJson()).startsAtHasTime, isFalse);
    final midnight = KubusEvent.fromJson({
      'id': 'midnight',
      'title': 'Midnight',
      'startsAt': '2099-12-17T00:00:00Z',
    });
    expect(midnight.startsAtHasTime, isTrue);
    final midnightRoundTrip = KubusEvent.fromJson(midnight.toJson());
    expect(midnightRoundTrip.startsAtHasTime, isTrue);
    expect(midnightRoundTrip.startsAt, DateTime.utc(2099, 12, 17));
    expect(KubusEvent.fromJson(event.toJson()).endsAtHasTime, isFalse);
    final renamed = KubusEvent.fromJson({
      'id': event.id,
      'title': 'Updated programme',
    }).mergePublicSummary(event);
    expect(renamed.startsAtHasTime, isFalse);
    expect(renamed.endsAtHasTime, isFalse);
    final newTime = KubusEvent.fromJson({
      'id': event.id,
      'starts_at': '2099-12-17T00:00:00Z',
    }).mergePublicSummary(renamed);
    expect(newTime.startsAtHasTime, isTrue);
    expect(newTime.endsAtHasTime, isFalse);
  });

  test('verified venue credit does not imply a missing licence', () {
    final event = KubusEvent.fromJson({
      'venue': _venue,
      'locationProvenance': {
        'kind': 'verified_venue',
        'institutionId': 'venue-1',
        'dataSources': [
          {
            'id': 'osm',
            'attribution': '© OpenStreetMap contributors',
            'licenseUrl': 'javascript:alert(1)',
            'fields': ['coordinates'],
          },
        ],
      },
    });
    final copied = KubusEvent.fromJson(event.toJson());
    final source = copied.locationProvenance!.dataSources.single;
    expect(source.attributionLine, '© OpenStreetMap contributors');
    expect(source.license, isNull);
    expect(source.licenseUrl, isNull);
  });

  test(
      'a sparse public revision preserves omitted detail and clears supplied nulls',
      () {
    final old = KubusEvent.fromJson({
      ..._event,
      'description': 'Detail-only notes',
      'myRole': 'editor',
      'host': {'id': 'host-1', 'displayName': 'Curator'},
    });
    final changed = KubusEvent.fromJson({
      'id': old.id,
      'title': 'A different date',
      'starts_at': null,
      'scheduleStatus': 'postponed',
      'venue': null,
      'locationProvenance': null,
      'my_role': null,
    }).mergePublicSummary(old);
    expect(changed.title, 'A different date');
    expect(changed.scheduleStatus, 'postponed');
    expect(changed.startsAt, isNull);
    expect(changed.venue, isNull);
    expect(changed.locationProvenance, isNull);
    expect(changed.sourceAttribution?.sourceUrl, Uri.parse(_sourceUrl));
    expect(changed.description, 'Detail-only notes');
    expect(changed.myRole, 'editor');
    expect(changed.host?.displayName, 'Curator');
  });

  testWidgets('programme opens the singleton and links to the official source',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    final requests = <String>[];
    final detailScreen = find.byType(EventDetailScreen);
    final source = find.descendant(
      of: detailScreen,
      matching: find.text('Uradni vir · Museum programme'),
    );
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      requests.add(path);
      final body = switch (path) {
        '/api/institutions/venue-1/events' => {
            'success': true,
            'institution': _venue,
            'events': [
              {..._event, 'scheduleStatus': 'postponed'}
            ],
            'pagination': {'hasMore': false},
          },
        '/api/events/event-1' => {
            'success': true,
            'data': {
              'event': {
                ..._event,
                'scheduleStatus': 'cancelled',
                'sourceAttribution': {
                  'label': 'Museum programme',
                  'sourceUrl': _sourceUrl,
                  'datasetUrl': 'https://museum.example/dataset',
                  'license': 'CC BY 4.0',
                  'licenseUrl': 'https://museum.example/terms',
                  'adaptation': 'Adapted to event facts',
                },
              },
            },
          },
        '/api/events/event-1/exhibitions' => {
            'success': true,
            'data': {'exhibitions': []},
          },
        '/api/events/event-1/poap' => {
            'success': true,
            'data': {'eventId': 'event-1', 'poap': null},
          },
        '/api/collab/events/event-1/members' => {
            'success': true,
            'data': {'members': []},
          },
        _ => {'success': true, 'data': <String, dynamic>{}},
      };
      return http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json'},
      );
    }));
    final originalLauncher = UrlLauncherPlatform.instance;
    final launcher = _RecordingLauncher();
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = originalLauncher);

    final priorErrorHandler = FlutterError.onError;
    late final List<String> errors;
    try {
      errors = await pumpProductSurface(
        tester,
        // Tall enough for the sources under the opening (R77).
        size: const Size(390, 2400),
        locale: const Locale('sl'),
        child: const MediaQuery(
          data: MediaQueryData(
            size: Size(390, 2400),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: InstitutionProgramme(institutionId: 'venue-1'),
          ),
        ),
      );
      expect(find.text('18.'), findsOneWidget);
      expect(find.text(DateFormat.MMM('sl').format(DateTime(2099, 12, 18))),
          findsOneWidget);
      // The place's own programme does not say the place's name again.
      expect(find.textContaining('Test Museum'), findsNothing);
      expect(find.text('Prestavljen'), findsOneWidget);
      await tester.tap(find.text(_title));
      await tester.pump();

      bool detailIsReady() {
        final detail = detailScreen.evaluate().singleOrNull;
        if (detail == null) return false;
        final route = ModalRoute.of(detail);
        final events = detail.read<EventsProvider>();
        return route?.isCurrent == true &&
            route?.animation?.isCompleted == true &&
            events.isEventDetailHydrated('event-1') &&
            source.evaluate().length == 1;
      }

      // Wait for the finite route transition and the singleton's source label.
      for (var frame = 0; frame < 40 && !detailIsReady(); frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(detailIsReady(), isTrue,
          reason: 'Event detail did not open and render its API source label '
              'within 2 seconds. Requests: $requests');
    } finally {
      FlutterError.onError = priorErrorHandler;
    }
    expect(errors, isEmpty);
    expect(
      requests,
      containsAllInOrder(
          ['/api/institutions/venue-1/events', '/api/events/event-1']),
    );
    expect(
        requests.where((path) => path == '/api/events/event-1'), hasLength(1));
    expect(find.byType(KubusPage), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsOneWidget);
    expect(find.byType(AnimatedGradientBackground), findsNothing);
    expect(find.byType(CustomScrollView), findsWidgets);
    final l10n = AppLocalizations.of(tester.element(detailScreen))!;
    await _pumpUntil(tester, () {
      final context = tester.element(detailScreen);
      return !context.read<EventsProvider>().isRelationSyncing &&
          !context.read<EventsProvider>().isPoapLoading &&
          !context.read<ExhibitionsProvider>().isPoapLoading;
    }, 'The independent event sections did not settle');
    expect(find.text(l10n.eventDetailLinkedExhibitionsTitle), findsNothing);
    expect(find.text(l10n.eventDetailLinkedExhibitionsEmpty), findsNothing);
    // R77: on the phone Share is the first entry of More. An event that is
    // called off invites nobody: its button says Share too.
    expect(find.byTooltip(l10n.commonShare), findsNothing);
    expect(find.text(l10n.commonShare), findsOneWidget);
    await tester.tap(find.byTooltip(l10n.commonMore));
    await tester.pumpAndSettle();
    final share = find.byKey(const ValueKey<String>('option-event-share'));
    expect(share, findsOneWidget);
    Navigator.of(tester.element(share)).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('event-save-action')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey<String>('event-open-map')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('public-event-title')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('public-event-schedule')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('public-event-weekday')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('public-event-day-number')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('public-event-month')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('public-event-time-range')),
        findsOneWidget);
    // R77: without a photograph the date takes the large place, 348 at 390.
    expect(find.byKey(const ValueKey<String>('record-opening-picture')),
        findsNothing);
    expect(
        tester.getSize(
            find.byKey(const ValueKey<String>('record-opening-square'))),
        const Size.square(348));
    final slovenianDay = DateFormat.d('sl').format(DateTime(2099, 12, 18));
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey<String>('public-event-weekday')),
          )
          .data,
      DateFormat.EEEE('sl').format(DateTime(2099, 12, 18)),
    );
    expect(
      tester
          .widget<KubusInkNumeral>(
            find.byKey(const ValueKey<String>('public-event-day-number')),
          )
          .text,
      slovenianDay.endsWith('.') ? slovenianDay : '$slovenianDay.',
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey<String>('public-event-month')),
          )
          .data,
      DateFormat.MMMM('sl').format(DateTime(2099, 12, 18)),
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey<String>('public-event-time-range')),
          )
          .data,
      DateFormat.Hm('sl').format(DateTime(2099, 12, 18, 0, 30)),
    );
    expect(find.text(l10n.eventDetailScheduleTimeZone('Europe/Ljubljana')),
        findsOneWidget);
    expect(find.text('Dogodek · Odpovedan'), findsOneWidget);
    expect(find.text(l10n.commonPublished), findsNothing);
    expect(find.text('Preverjeno prizorišče · Test Museum'), findsOneWidget);
    // The credit is said in the page's own language.
    expect(find.text(l10n.institutionDetailDataSourceOsm), findsOneWidget);
    expect(find.text('ODbL-1.0'), findsOneWidget);
    // The publisher is named once; its data set stands by its site.
    expect(find.text('Museum programme'), findsNothing);
    expect(find.widgetWithText(TextButton, 'museum.example'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'CC BY 4.0'), findsOneWidget);
    expect(
        find.text('Podatki so prirejeni za prikaz dogodka.'), findsOneWidget);
    expect(
      find.ancestor(
        of: source,
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.link == true,
        ),
      ),
      findsOneWidget,
    );
    final detailScroll = find.descendant(
      of: _detail,
      matching: find.byType(Scrollable),
    );
    expect(detailScroll, findsWidgets);
    Future<void> center(Finder target) async {
      await Scrollable.ensureVisible(tester.element(target), alignment: .5);
      await tester.pumpAndSettle();
      expect(target.hitTestable(), findsOneWidget);
    }

    await center(source);
    await tester.tap(source);
    await tester.pump();
    for (final label in ['museum.example', 'CC BY 4.0']) {
      final link = find.widgetWithText(TextButton, label);
      await center(link);
      await tester.tap(link);
      await tester.pump();
    }
    expect(launcher.launches, [
      (_sourceUrl, PreferredLaunchMode.externalApplication),
      (
        'https://museum.example/dataset',
        PreferredLaunchMode.externalApplication
      ),
      ('https://museum.example/terms', PreferredLaunchMode.externalApplication),
    ]);
    await tester.scrollUntilVisible(find.byTooltip(l10n.commonBack), -180,
        scrollable: detailScroll.first);
    await tester.pumpAndSettle();
    expect(find.byTooltip(l10n.commonBack).hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip(l10n.commonBack));
    await tester.pumpAndSettle();
    for (var frame = 0;
        frame < 20 && find.byType(EventDetailScreen).evaluate().isNotEmpty;
        frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(EventDetailScreen), findsNothing);
    expect(find.byType(InstitutionProgramme), findsOneWidget);
    expect(find.text('Odpovedan'), findsOneWidget);
    expect(find.text('Prestavljen'), findsNothing);
  });

  testWidgets(
      'programme detail keeps the image, long title, and actions at desktop dark reduced motion',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    final title =
        'An unusually long event title that wraps naturally across the reading column';
    final event = {
      ..._event,
      'title': title,
      'coverUrl': 'https://museum.example/event-cover.jpg',
      'endsAt': '2099-12-18T21:00:00.000Z',
    };
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      final body = switch (path) {
        '/api/institutions/venue-1/events' => {
            'success': true,
            'institution': _venue,
            'events': [event],
            'pagination': {'hasMore': false},
          },
        '/api/events/event-1' => {
            'success': true,
            'data': {'event': event},
          },
        '/api/events/event-1/exhibitions' => {
            'success': true,
            'data': {'exhibitions': []},
          },
        '/api/events/event-1/poap' => {
            'success': true,
            'data': {'eventId': 'event-1', 'poap': null},
          },
        '/api/collab/events/event-1/members' => {
            'success': true,
            'data': {'members': []},
          },
        _ => {'success': true, 'data': <String, dynamic>{}},
      };
      return http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json'},
      );
    }));

    // The page opens on the drawing until the photograph has arrived, so the
    // photograph has to arrive here.
    final pictures = ProfileImageHttpFixture();
    final previousImageClient = debugNetworkImageHttpClientProvider;
    addTearDown(() {
      debugNetworkImageHttpClientProvider = previousImageClient;
    });
    await tester.runAsync(() async {
      final bytes = await pictures.imageBytes(width: 960, height: 540);
      pictures.registerImage('event-cover.jpg', bytes);
      pictures.registerImage('proxy', bytes);
    });
    debugNetworkImageHttpClientProvider = () => pictures.createHttpClient(null);

    final originalReducedMotion =
        tester.platformDispatcher.accessibilityFeatures.disableAnimations;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final priorErrorHandler = FlutterError.onError;
    try {
      expect(
        await pumpProductSurface(
          tester,
          size: const Size(1440, 900),
          locale: const Locale('en'),
          brightness: Brightness.dark,
          textScale: 1.25,
          child: _programme,
        ),
        isEmpty,
      );
    } finally {
      FlutterError.onError = priorErrorHandler;
    }
    await _openProgrammeDetail(tester);
    final detailScreen = _detail;
    final titleFinder =
        find.byKey(const ValueKey<String>('public-event-title'));
    expect(titleFinder, findsOneWidget);
    final titleWidget = tester.widget<KubusFamilyBrandText>(titleFinder);
    expect(titleWidget.data, title);
    expect(titleWidget.maxLines, isNull);
    expect(titleWidget.style?.fontFamily, 'Sofia Sans');
    final detailContext = tester.element(detailScreen);
    expect(Theme.of(detailContext).brightness, Brightness.dark);
    expect(MediaQuery.disableAnimationsOf(detailContext), isTrue);
    expect(find.byKey(const ValueKey<String>('public-event-schedule')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('public-event-place')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey<String>('event-open-map')), findsOneWidget);
    expect(find.byTooltip(AppLocalizations.of(detailContext)!.commonShare),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('event-save-action')),
        findsOneWidget);
    for (var frame = 0; frame < 8; frame++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 500));
    }
    final cover = find.byKey(const ValueKey<String>('record-opening-picture'));
    expect(cover, findsOneWidget);
    final cachedImage = tester.widget<KubusCachedImage>(
      find.descendant(of: cover, matching: find.byType(KubusCachedImage)),
    );
    expect(cachedImage.fit, BoxFit.cover);
    expect(cachedImage.alignment, const Alignment(0, -.3));
    expect(cachedImage.placeholderBuilder, isNotNull);
    expect(cachedImage.errorBuilder, isNotNull);
    expect(tester.getSize(cover).width, greaterThan(0));
    expect(tester.getSize(cover).height, greaterThan(0));
    expect(
      tester.getRect(cover).left,
      lessThan(tester.getRect(titleFinder).left),
    );
    expect(find.text('Official source · museum.example'), findsOneWidget);
    tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    await tester.pump();
    expect(MediaQuery.disableAnimationsOf(tester.element(_detail)),
        originalReducedMotion);
    // Painting variables are checked before tear-downs run.
    debugNetworkImageHttpClientProvider = previousImageClient;
  });

  testWidgets(
      'manual coordinates without verified provenance have no map action',
      (tester) async {
    _installProgrammeFixture({
      ..._event,
      'venue': null,
      'locationProvenance': null,
    });
    await _mountProgrammeOnPhone(tester);
    await _openProgrammeDetail(tester);

    final context = tester.element(_detail);
    final l10n = AppLocalizations.of(context)!;
    final map = find.byKey(const ValueKey<String>('event-open-map'));
    expect(map, findsNothing);
    expect(
      find.text(l10n.commonOpenOnMap),
      findsNothing,
    );
    expect(find.text('Test Museum'), findsNothing);
    expect(find.text(_credit), findsNothing);
  });

  testWidgets(
      'programme-menu event detail keeps public venue and map actions outside editorial presentation',
      (tester) async {
    const eventId = '33333333-3333-4333-8333-333333333333';
    const institutionId = '22222222-2222-4222-8222-222222222222';
    const markerId = '11111111-1111-4111-8111-111111111111';
    final event = <String, Object?>{
      ..._event,
      'id': eventId,
      'venue': <String, Object?>{..._venue, 'id': institutionId},
      'locationProvenance': <String, Object?>{
        ...(_event['locationProvenance'] as Map<String, Object?>),
        'institutionId': institutionId,
      },
    };
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/public-map/venues') {
        return _jsonResponse({
          'success': true,
          'data': {
            'venues': [
              {
                'markerId': markerId,
                'institutionId': institutionId,
                'name': 'Test Museum',
                'lat': 46.05,
                'lng': 14.5,
                'items': [
                  {'id': eventId, 'type': 'event', 'title': _title},
                ],
              },
            ],
          },
        });
      }
      if (request.url.path == '/api/events/$eventId') {
        return _jsonResponse({
          'success': true,
          'data': {'event': event}
        });
      }
      if (request.url.path == '/api/events/$eventId/exhibitions') {
        return _jsonResponse({
          'success': true,
          'data': {'exhibitions': []}
        });
      }
      return _jsonResponse({'success': true, 'data': <String, Object?>{}});
    }));

    final initial = KubusEvent.fromJson(event);
    await pumpProductSurface(
      tester,
      size: const Size(390, 844),
      locale: const Locale('en'),
      child: EventDetailScreen(eventId: eventId, initialEvent: initial),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<EventDetailScreen>(_detail).programmePresentation,
        isFalse);
    expect(
        find.byKey(const ValueKey<String>('event-open-venue')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('public-venue-map-event')),
        findsOneWidget);
  });

  for (final (language, label, startsAt, hasTime) in [
    for (final language in ['en', 'sl']) ...[
      (language, 'date-only', '2099-12-18', false),
      (language, 'explicit midnight', '2099-12-17T23:00:00Z', true),
    ],
  ]) {
    testWidgets(
        'programme detail distinguishes $label on the same local day in $language',
        (tester) async {
      tester.platformDispatcher.alwaysUse24HourFormatTestValue = true;
      addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
      _installProgrammeFixture({
        ..._event,
        'startsAt': startsAt,
        if (!hasTime) 'scheduleStatus': null,
        if (!hasTime) 'sourceAttribution': {'label': 'Museum archive'},
      });
      await _mountProgrammeOnPhone(tester,
          locale: Locale(language), size: const Size(390, 1900));
      await _openProgrammeDetail(tester);

      final l10n = AppLocalizations.of(tester.element(_detail))!;
      final date =
          find.byKey(const ValueKey<String>('public-event-day-number'));
      final time =
          find.byKey(const ValueKey<String>('public-event-time-range'));
      final zone =
          find.text(l10n.eventDetailScheduleTimeZone('Europe/Ljubljana'));
      expect(tester.widget<KubusInkNumeral>(date).text,
          DateFormat.d(language).format(DateTime(2099, 12, 18)));
      expect(time, hasTime ? findsOneWidget : findsNothing);
      expect(zone, hasTime ? findsOneWidget : findsNothing);
      if (hasTime) expect(tester.widget<Text>(time).data, '00:00');
      if (!hasTime) {
        expect(find.text(l10n.eventScheduleStatus('scheduled')), findsNothing);
        final label =
            find.text(l10n.eventDetailOfficialSource('Museum archive'));
        expect(label, findsOneWidget);
        expect(
            find.ancestor(
                of: label,
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is Semantics && widget.properties.link == true,
                )),
            findsNothing);
      }
    });
  }

  testWidgets('explicit midnight follows the installed 12-hour preference',
      (tester) async {
    tester.platformDispatcher.alwaysUse24HourFormatTestValue = false;
    addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
    _installProgrammeFixture({
      ..._event,
      'startsAt': '2099-12-17T23:00:00Z',
    });
    await _mountProgrammeOnPhone(tester);
    await _openProgrammeDetail(tester);

    final detail = tester.element(_detail);
    final material = MaterialLocalizations.of(detail);
    final expected = material.formatTimeOfDay(
      const TimeOfDay(hour: 0, minute: 0),
      alwaysUse24HourFormat: false,
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey<String>('public-event-time-range')),
          )
          .data,
      expected,
    );
  });

  testWidgets('programme links exhibitions in the shared solid dialog',
      (tester) async {
    const linked = {'id': 'linked-1', 'title': 'Already linked exhibition'};
    const candidate = {'id': 'candidate-1', 'title': 'Exhibition to link'};
    final requests = _installProgrammeFixture(
      {..._event, 'myRole': 'admin'},
      linkedExhibitions: [linked],
      ownExhibitions: [linked, candidate],
    );
    await _mountProgrammeOnPhone(
      tester,
      signedInProfile: UserProfile.fromJson({
        'id': 'fixture-profile',
        'userId': 'fixture-account',
        'displayName': 'Exhibition curator',
      }),
    );
    await letSessionReadsAnswer(tester);
    await _openProgrammeDetail(tester);

    final l10n = AppLocalizations.of(tester.element(_detail))!;
    final action = find.text(l10n.eventDetailLinkExhibition);
    final detailScroll = find.descendant(
      of: _detail,
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(action, 240,
        scrollable: detailScroll.first, maxScrolls: 12);
    final events = tester.element(_detail).read<EventsProvider>();
    await _pumpUntil(
        tester,
        () => events.exhibitionsForEvent('event-1').isNotEmpty,
        'The independent linked-exhibitions request did not settle.');
    expect(
      events.exhibitionsForEvent('event-1').map((exhibition) => exhibition.id),
      [linked['id']],
    );
    final linkButton = find.byKey(
      const ValueKey<String>('event-link-exhibitions'),
    );
    expect(linkButton, findsOneWidget);
    tester.widget<OutlinedButton>(linkButton).onPressed!.call();
    await tester.pump();
    final dialog = find.byType(KubusAlertDialog);
    await _pumpUntil(tester, () {
      final context = dialog.evaluate().singleOrNull;
      return context != null &&
          ModalRoute.of(context)?.animation?.isCompleted == true;
    }, 'The real link exhibitions action did not open the shared dialog');
    await _pumpUntil(
      tester,
      () => find.text(candidate['title']!).evaluate().isNotEmpty,
      'The managed exhibitions page did not populate the picker',
    );

    expect(
        requests.any((uri) =>
            uri.path == '/api/exhibitions' &&
            uri.queryParameters['mine'] == 'true'),
        isTrue);
    expect(tester.widget<KubusAlertDialog>(dialog).opaque, isTrue);
    // R55.2: every dialog is one solid panel.
    final panel = tester.widget<Material>(find
        .descendant(
          of: find.descendant(
              of: dialog,
              matching: find.byKey(const ValueKey('kubus_dialog_panel'))),
          matching: find.byType(Material),
        )
        .first);
    expect(panel.color!.a, 1.0);
    expect(find.ancestor(of: dialog, matching: find.byType(BackdropFilter)),
        findsNothing);
    expect(
        find.descendant(
            of: dialog, matching: find.text(l10n.selectExhibitionsDialogTitle)),
        findsOneWidget);
    expect(
        find.descendant(of: dialog, matching: find.text(candidate['title']!)),
        findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.text(linked['title']!)),
        findsNothing);
  });

  for (final failOnce in [true, false]) {
    testWidgets(
        failOnce
            ? 'a failed managed exhibition read says so and retries'
            : 'an empty managed exhibition list is not a failure',
        (tester) async {
      final requests = _installProgrammeFixture(
        {..._event, 'myRole': 'admin'},
        failOwnedExhibitionReads: failOnce ? 1 : 0,
      );
      await _mountProgrammeOnPhone(
        tester,
        signedInProfile: UserProfile.fromJson({
          'id': 'fixture-profile',
          'userId': 'fixture-account',
          'displayName': 'Exhibition curator',
        }),
      );
      await letSessionReadsAnswer(tester);
      await _openProgrammeDetail(tester);
      final l10n = AppLocalizations.of(tester.element(_detail))!;
      final button = find.byKey(
        const ValueKey<String>('event-link-exhibitions'),
      );
      await _showLinkButton(tester);
      tester.widget<OutlinedButton>(button).onPressed!.call();
      await tester.pump();
      await _pumpUntil(
        tester,
        () => failOnce
            ? find.text(l10n.commonDidNotLoad).evaluate().isNotEmpty
            : find
                .text(l10n.eventCreatorNoExhibitionsToLink)
                .evaluate()
                .isNotEmpty,
        'The managed exhibition read did not show its correct state',
      );
      if (failOnce) {
        expect(find.text(l10n.eventCreatorNoExhibitionsToLink), findsNothing);
        await tester.tap(find.text(l10n.commonRetry));
        await _pumpUntil(
          tester,
          () => find
              .text(l10n.eventCreatorNoExhibitionsToLink)
              .evaluate()
              .isNotEmpty,
          'Retry did not complete the managed exhibition read',
        );
        expect(requests.where((uri) => uri.path == '/api/exhibitions'),
            hasLength(2));
      } else {
        expect(find.text(l10n.commonDidNotLoad), findsNothing);
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    });
  }

  testWidgets('event detail pages through the last managed exhibition',
      (tester) async {
    final own = List<Map<String, Object?>>.generate(
      21,
      (index) => {
        'id': 'exhibition-$index',
        'title': 'Managed exhibition $index',
        'myRole': 'owner',
      },
    );
    final writes = <Map<String, dynamic>>[];
    final requests = _installProgrammeFixture(
      {..._event, 'myRole': 'admin'},
      ownExhibitions: own,
      linkedExhibitionWrites: writes,
    );
    await _mountProgrammeOnPhone(
      tester,
      signedInProfile: UserProfile.fromJson({
        'id': 'fixture-profile',
        'userId': 'fixture-account',
        'displayName': 'Exhibition curator',
      }),
    );
    await letSessionReadsAnswer(tester);
    await _openProgrammeDetail(tester);
    final l10n = AppLocalizations.of(tester.element(_detail))!;
    final button = find.byKey(
      const ValueKey<String>('event-link-exhibitions'),
    );
    await _showLinkButton(tester);
    tester.widget<OutlinedButton>(button).onPressed!.call();
    await tester.pump();
    final last = find.text('Managed exhibition 20');
    await _pumpUntil(
      tester,
      () => last.evaluate().isNotEmpty,
      'The second managed-exhibitions page was not shown',
    );
    expect(
      requests
          .where((uri) => uri.path == '/api/exhibitions')
          .map((uri) => uri.queryParameters['offset'])
          .toList(),
      ['0', '20'],
    );
    await tester.ensureVisible(last);
    await tester.tap(last);
    await tester.pump();
    await tester.tap(find.text(l10n.commonLink));
    await tester.pumpAndSettle();
    expect(writes, hasLength(1));
    expect(writes.single['exhibitionIds'], ['exhibition-20']);
  });

  for (final (locale, label) in [
    (const Locale('en'), 'Add to calendar'),
    (const Locale('sl'), 'Dodaj v koledar'),
  ]) {
    testWidgets('desktop $label is a heading-safe routed calendar action',
        (tester) async {
      _installProgrammeFixture({
        ..._event,
        'startsAt': '2099-12-17T23:30:00Z',
      });
      final priorErrorHandler = FlutterError.onError;
      late final List<String> errors;
      try {
        errors = await pumpProductSurface(
          tester,
          size: const Size(1440, 900),
          locale: locale,
          child: _programme,
        );
      } finally {
        FlutterError.onError = priorErrorHandler;
      }
      expect(errors, isEmpty);
      await _openProgrammeDetail(tester);

      final action = find.byTooltip(label);
      expect(action, findsOneWidget);
      final inkWell = find.descendant(
        of: action,
        matching: find.byType(InkWell),
      );
      expect(inkWell, findsOneWidget);
      final actionData = tester.getSemantics(inkWell).getSemanticsData();
      expect(actionData.hasAction(SemanticsAction.tap), isTrue);
      expect(actionData.label, label);
      final actionInkWell = tester.widget<InkWell>(
        find.descendant(of: action, matching: find.byType(InkWell)),
      );
      expect(actionInkWell.onTap, isNotNull);
      expect(actionInkWell.canRequestFocus, isTrue);

      final heading = tester.getSemantics(
        find.byKey(const ValueKey<String>('public-event-title-heading')),
      );
      final headingData = heading.getSemanticsData();
      expect(headingData.label, _title);
      expect(headingData.flagsCollection.isHeader, isTrue);
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pump();
      expect(calendarShare.calls, hasLength(1));
      expect(calendarShare.calls.single.sharePositionOrigin?.isEmpty, isFalse);
    });

    testWidgets('phone $label in More exports the calendar file',
        (tester) async {
      _installProgrammeFixture({
        ..._event,
        'startsAt': '2099-12-17T23:30:00Z',
      });
      await _mountProgrammeOnPhone(tester, locale: locale);
      await _openProgrammeDetail(tester);
      final l10n = AppLocalizations.of(tester.element(_detail))!;
      final more = find.descendant(
          of: _detail, matching: find.byTooltip(l10n.commonMore));
      expect(find.byTooltip(label), findsNothing);
      await tester.scrollUntilVisible(more, 180,
          scrollable: find
              .descendant(of: _detail, matching: find.byType(Scrollable))
              .first);
      expect(
          tester
              .getSemantics(more)
              .getSemanticsData()
              .hasAction(SemanticsAction.tap),
          isTrue);
      await tester.tap(more);
      await tester.pumpAndSettle();
      final item = find.widgetWithText(KubusOptionRow, label);
      expect(item, findsOneWidget);
      await tester.tap(item);
      await tester.pumpAndSettle();

      final params = calendarShare.calls.single;
      expect(params.fileNameOverrides, ['event.ics']);
      expect(params.downloadFallbackEnabled, isTrue);
      expect(params.sharePositionOrigin?.isEmpty, isFalse);
      final file = params.files!.single;
      expect(file.mimeType, 'text/calendar; charset=utf-8');
      expect(utf8.decode(await file.readAsBytes()),
          contains('DTSTART:20991217T233000Z\r\n'));
    });

    for (final (width, status, startsAt, endsAt) in [
      (390.0, 'scheduled', '2020-12-17T23:30:00Z', '2020-12-18T01:00:00Z'),
      (1440.0, 'scheduled', '2020-12-17T23:30:00Z', '2020-12-18T01:00:00Z'),
      (390.0, 'cancelled', '2099-12-17T23:30:00Z', '2099-12-18T01:00:00Z'),
      (1440.0, 'cancelled', '2099-12-17T23:30:00Z', '2099-12-18T01:00:00Z'),
    ]) {
      testWidgets(
          'does not offer Add to calendar at $width for $status records',
          (tester) async {
        _installProgrammeFixture({
          ..._event,
          'scheduleStatus': status,
          'startsAt': startsAt,
          'endsAt': endsAt,
        }, listed: _event);
        if (width == 390) {
          await _mountProgrammeOnPhone(tester);
        } else {
          expect(
              await pumpProductSurface(
                tester,
                size: Size(width, 900),
                child: _programme,
              ),
              isEmpty);
        }
        await _openProgrammeDetail(tester);
        final l10n = AppLocalizations.of(tester.element(_detail))!;
        if (width == 390) {
          final more = find.descendant(
              of: _detail, matching: find.byTooltip(l10n.commonMore));
          await tester.ensureVisible(more);
          await tester.tap(more);
          await tester.pumpAndSettle();
          expect(
            find.widgetWithText(KubusOptionRow, l10n.eventAddToCalendar),
            findsNothing,
          );
        } else {
          expect(find.byTooltip(l10n.eventAddToCalendar), findsNothing);
        }
      });
    }

    for (final (name, width, crossYear, showYear) in [
      // R77: the square writes no year for this year or the next.
      ('phone cross-year', 390.0, true, false),
      ('wide cross-year', 1440.0, true, false),
      ('phone non-current', 390.0, false, true),
      ('wide non-current', 1440.0, false, true),
      ('phone current-year', 390.0, false, false),
    ]) {
      testWidgets(
          '${locale.languageCode} $name schedule shows the necessary years',
          (tester) async {
        final year = DateTime.now().year;
        final start = crossYear
            ? DateTime.utc(year, 12, 31, 20)
            : DateTime.utc(showYear ? year + 2 : year, 6, 12);
        final end = crossYear ? DateTime.utc(year + 1, 1, 1) : null;
        _installProgrammeFixture({
          ..._event,
          'timeZone': crossYear ? 'Europe/Ljubljana' : null,
          'startsAt': crossYear
              ? start.toIso8601String()
              : DateFormat('yyyy-MM-dd').format(start),
          // Both instants fall on 31 December UTC, but the end is 1 January
          // when shown in the venue's time zone.
          'endsAt': crossYear
              ? DateTime.utc(year, 12, 31, 23, 30).toIso8601String()
              : null,
        }, listed: _event);
        await _mountProgrammeOnPhone(tester,
            size: Size(width, 900), locale: locale);
        await _openProgrammeDetail(tester);
        final schedule =
            find.byKey(const ValueKey<String>('public-event-schedule'));
        expect(
            find.descendant(
                of: schedule,
                matching:
                    find.text(DateFormat.y(locale.languageCode).format(start))),
            showYear ? findsOneWidget : findsNothing);
        // Programme ruling 1a: past midnight is one evening, and a small line
        // names the day it ends.
        if (end != null) {
          final l10n = AppLocalizations.of(tester.element(_detail))!;
          final day = KubusDateFormat.dMMMy(locale.languageCode).format(end);
          // R77: under the hours beside the square, not inside it; a wide page
          // has the end as a fact of its own.
          expect(
              width >= 1024
                  ? find.textContaining('$day, ')
                  : find.text(l10n.programmeEndsDay(day)),
              findsOneWidget);
        }
      });
    }
  }

  testWidgets('public singleton 404 removes the passed programme preview',
      (tester) async {
    final response = Completer<http.Response>();
    final otherResponse = Completer<http.Response>();
    final requests = _installProgrammeFixture(_event,
        detailResponse: response.future,
        otherDetailResponse: otherResponse.future);
    await _mountProgrammeOnPhone(tester);
    await _openProgrammeDetail(tester, requireHydration: false);

    final title = find.byKey(const ValueKey<String>('public-event-title'));
    final unavailable = find.byType(UnavailableEntityScaffold);
    expect(
        tester.widget<EventDetailScreen>(_detail).initialEvent?.title, _title);
    expect(tester.widget<KubusFamilyBrandText>(title).data, _title);
    expect(unavailable, findsNothing);
    expect(requests.where((uri) => uri.path == '/api/events/event-1'),
        hasLength(1));

    // A read for another ID must not keep this confirmed missing event visible.
    final events = tester.element(_detail).read<EventsProvider>();
    final otherLoad = events.fetchEvent('other', force: true);
    response
        .complete(_jsonResponse({'success': false, 'error': 'Not found'}, 404));
    await _pumpUntil(tester, () => unavailable.evaluate().length == 1,
        'The definitive singleton 404 did not invalidate the routed preview');
    expect(tester.widget<UnavailableEntityScaffold>(unavailable).reason,
        UnavailableEntityReason.notFound);
    expect(title, findsNothing);
    expect(find.text('Official source · museum.example'), findsNothing);
    expect(find.byKey(const ValueKey<String>('event-open-map')), findsNothing);
    expect(events.isDetailLoading, isTrue);
    otherResponse.complete(_jsonResponse({
      'success': true,
      'data': {
        'event': {
          'id': 'other',
          'title': 'Another event',
          'status': 'published'
        }
      }
    }));
    await otherLoad;
    await tester.pump();
  });

  testWidgets('confirmed removal survives retry until accepted recreation',
      (tester) async {
    final laterResponses = <Future<http.Response>>[];
    _installProgrammeFixture(_event, eventDetailResponses: laterResponses);
    await _mountProgrammeOnPhone(tester);
    await _openProgrammeDetail(tester);
    final events = tester.element(_detail).read<EventsProvider>();
    final title = find.byKey(const ValueKey<String>('public-event-title'));
    expect(tester.widget<KubusFamilyBrandText>(title).data, _title);

    laterResponses.add(Future.value(
        _jsonResponse({'success': false, 'error': 'Not found'}, 404)));
    await expectLater(
        events.fetchEvent('event-1', force: true), throwsA(anything));
    await tester.pump();
    final unavailable = find.byType(UnavailableEntityScaffold);
    expect(unavailable, findsOneWidget);
    expect(title, findsNothing);

    final retry = Completer<http.Response>();
    laterResponses.add(retry.future);
    // A gone record offers no Retry (lead ruling, 23 December): the page is
    // the map's way on. A later read still has to keep the confirmed absence.
    expect(find.text(AppLocalizations.of(tester.element(_detail))!.commonRetry),
        findsNothing);
    unawaited(events
        .fetchEvent('event-1', force: true)
        .then<void>((_) {}, onError: (Object _) {}));
    await tester.pump();
    expect(title, findsNothing,
        reason: 'A new read must not revive the preview');
    retry.complete(
        _jsonResponse({'success': false, 'error': 'Service unavailable'}, 503));
    await _pumpUntil(tester, () => unavailable.evaluate().length == 1,
        'The confirmed absence was lost after a transient retry failure');
    expect(tester.widget<UnavailableEntityScaffold>(unavailable).reason,
        UnavailableEntityReason.notFound);
    expect(title, findsNothing);

    laterResponses.add(Future.value(_jsonResponse({
      'success': true,
      'data': {
        'event': {..._event, 'title': 'Recreated event'}
      },
    })));
    unawaited(events
        .fetchEvent('event-1', force: true)
        .then<void>((_) {}, onError: (Object _) {}));
    await _pumpUntil(
        tester,
        () => find.text('Recreated event').evaluate().isNotEmpty,
        'An accepted recreation did not replace the stale preview');
    expect(unavailable, findsNothing);
    expect(find.text('Recreated event'), findsOneWidget);
  });

  testWidgets('accepted external recreation clears route local 404',
      (tester) async {
    final firstResponse = Completer<http.Response>();
    final laterResponses = <Future<http.Response>>[firstResponse.future];
    _installProgrammeFixture(_event, eventDetailResponses: laterResponses);
    await _mountProgrammeOnPhone(tester);
    await _openProgrammeDetail(tester, requireHydration: false);

    final unavailable = find.byType(UnavailableEntityScaffold);
    firstResponse
        .complete(_jsonResponse({'success': false, 'error': 'Not found'}, 404));
    await _pumpUntil(tester, () => unavailable.evaluate().length == 1,
        'The route did not report its definitive initial 404');

    final events = tester.element(_detail).read<EventsProvider>();
    laterResponses.add(Future.value(_jsonResponse({
      'success': true,
      'data': {
        'event': {..._event, 'title': 'Externally recreated event'}
      },
    })));
    await events.fetchEvent('event-1', force: true);
    await tester.pump();

    expect(unavailable, findsNothing);
    expect(find.text('Externally recreated event'), findsOneWidget);
    expect(find.text(_title), findsNothing);
  });

  Future<void> mountEvent(
      WidgetTester tester, KubusEvent event, double width) async {
    final previous = FlutterError.onError;
    late final List<String> errors;
    try {
      errors = await pumpProductSurface(
        tester,
        // Tall enough for the sections under the opening (R77).
        size: Size(width, 2400),
        locale: Locale(width == 320 ? 'sl' : 'en'),
        child: Builder(
            builder: (context) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(width == 320 ? 1.3 : 1)),
                  child:
                      EventDetailScreen(eventId: event.id, initialEvent: event),
                )),
      );
    } finally {
      FlutterError.onError = previous;
    }
    expect(errors, isEmpty);
    await tester.pumpAndSettle();
  }

  for (final (width, role, edit, link) in [
    (320.0, 'viewer', false, false),
    (390.0, 'curator', false, true),
    (1440.0, 'editor', true, true),
  ]) {
    testWidgets('event frame wraps long title at $width with $role rights',
        (tester) async {
      final row = {
        ..._event,
        'title':
            'Voden ogled in odprtje razstave o arhitekturi in spominu ob reki',
        'myRole': role
      };
      _installProgrammeFixture(row);
      final event = KubusEvent.fromJson(row);
      await mountEvent(tester, event, width);
      expect(find.byType(KubusPage), findsOneWidget);
      expect(find.byType(KubusPhoneIsland),
          width < 400 ? findsOneWidget : findsNothing);
      final title = find.text(event.title);
      expect(title, findsOneWidget);
      expect(tester.widget<Text>(title).maxLines, isNull);
      final l10n = AppLocalizations.of(tester.element(title))!;
      expect(find.byTooltip(l10n.eventCreatorShellEditTitle),
          edit ? findsOneWidget : findsNothing);
      expect(find.byKey(const ValueKey<String>('event-link-exhibitions')),
          link ? findsOneWidget : findsNothing);
      expect(find.byTooltip(l10n.eventDetailPromoteTooltip), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'event actions follow editor demotion and account clear on a mounted detail',
      (tester) async {
    final row = <String, Object?>{..._event, 'myRole': 'editor'};
    _installProgrammeFixture(row);
    final initial = KubusEvent.fromJson(row);
    await mountEvent(tester, initial, 390);
    final context = tester.element(_detail);
    final events = context.read<EventsProvider>();
    final l10n = AppLocalizations.of(context)!;
    final edit = find.byTooltip(l10n.eventCreatorShellEditTitle);
    final link = find.byKey(const ValueKey<String>('event-link-exhibitions'));
    expect(edit, findsOneWidget);
    expect(link, findsOneWidget);
    row['myRole'] = 'viewer';
    await events.fetchEvent(initial.id, force: true);
    await tester.pumpAndSettle();
    expect(events.eventById(initial.id)?.myRole, 'viewer');
    expect(edit, findsNothing);
    expect(link, findsNothing);
    events.clearAccountScopedState();
    await tester.pump();
    expect(events.eventById(initial.id), isNull);
    expect(tester.element(_detail), same(context));
    expect(edit, findsNothing);
    expect(link, findsNothing);
  });

  testWidgets('desktop hosted detail reads the singleton and keeps actions',
      (tester) async {
    final requests = <String>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      requests.add(path);
      return http.Response(
        jsonEncode({
          'success': true,
          'data': switch (path) {
            '/api/events/event-1' => {
                'event': {..._event, 'myRole': 'admin'},
              },
            '/api/app/promotion-config' => {
                'enabled': true,
                'paymentMethods': {
                  'fiat': {'enabled': true},
                  'kub8': {'enabled': false},
                },
              },
            _ => <String, dynamic>{},
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }));

    final priorErrorHandler = FlutterError.onError;
    late final List<String> errors;
    try {
      errors = await pumpProductSurface(
        tester,
        size: const Size(1440, 900),
        child: DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {Widget? content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: true,
          child: const DesktopSubScreen(
            title: _title,
            child: EventDetailScreen(eventId: 'event-1'),
          ),
        ),
      );
    } finally {
      FlutterError.onError = priorErrorHandler;
    }
    expect(errors, isEmpty);
    expect(requests, contains('/api/events/event-1'));
    expect(find.byType(AppBar), findsNothing);
    final detail = tester.element(find.byType(EventDetailScreen));
    final material = MaterialLocalizations.of(detail);
    final time = material.formatTimeOfDay(
      const TimeOfDay(hour: 0, minute: 30),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(detail),
    );
    final l10n = AppLocalizations.of(detail)!;
    expect(find.text(l10n.eventScheduleStatus('scheduled')), findsNothing);
    expect(find.text(l10n.commonPublished), findsOneWidget);
    final schedule =
        find.byKey(const ValueKey<String>('public-event-schedule'));
    expect(
        find.descendant(
            of: schedule,
            matching: find
                .text(DateFormat.EEEE('en').format(DateTime(2099, 12, 18)))),
        findsOneWidget);
    expect(
        find.descendant(
            of: schedule,
            matching:
                find.byKey(const ValueKey<String>('public-event-day-number'))),
        findsOneWidget);
    expect(
        find.descendant(
            of: schedule,
            matching: find.byKey(const ValueKey<String>('public-event-month'))),
        findsOneWidget);
    // R77: the hours stand beside the square, on the phone to its right.
    expect(
        find.descendant(of: schedule, matching: find.text(time)), findsNothing);
    expect(tester.getTopLeft(find.text(time)).dx,
        greaterThan(tester.getTopRight(schedule).dx));
    expect(find.text('Official source · museum.example'), findsOneWidget);
    expect(find.text('Verified venue · Test Museum'), findsOneWidget);
    expect(find.text(_credit), findsOneWidget);
    // Keep the action under test by returning the enabled promotion policy.
    // Store builds still expose no paid checkout.
    expect(find.byTooltip(l10n.eventDetailPromoteTooltip),
        AppConfig.web3Enabled ? findsOneWidget : findsNothing);
    expect(find.byKey(const ValueKey<String>('event-invite-action')),
        findsOneWidget);
    expect(find.text(l10n.recordOpeningInvite), findsOneWidget);
    // The action is written out beside the place, so it needs no tooltip.
    expect(
        find.descendant(
            of: find.byKey(const ValueKey<String>('event-open-map')),
            matching: find.text(l10n.commonOpenOnMap)),
        findsOneWidget);
  });

  for (final (label, metadata) in [
    ('manual event', <String, dynamic>{}),
    (
      'malformed metadata',
      <String, dynamic>{
        'startsAt': '2099-12-17',
        'sourceAttribution': {'label': ' ', 'sourceUrl': 'javascript:alert(1)'},
        'timeZone': 'Europe/Invalid',
        'venue': {'id': 'venue-2', 'name': 123},
        'locationProvenance': _event['locationProvenance'],
      },
    ),
  ]) {
    testWidgets('$label keeps manual location and omits unsupported metadata',
        (tester) async {
      final event = KubusEvent.fromJson({
        'id': 'manual-1',
        'title': 'Manual event',
        'locationName': 'Riverside steps',
        ...metadata,
      });
      final priorErrorHandler = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: EventDetailScreen(eventId: event.id, initialEvent: event),
      );
      FlutterError.onError = priorErrorHandler;
      expect(errors, isEmpty);
      expect(find.text('Riverside steps'), findsOneWidget);
      // R77: on the phone Share is in More.
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      expect(find.text('Share'), findsOneWidget);
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(find.textContaining('Official source'), findsNothing);
      expect(find.textContaining('Schedule time zone'), findsNothing);
      expect(find.textContaining('Verified venue'), findsNothing);
      expect(find.text(_credit), findsNothing);
      expect(find.text('ODbL-1.0'), findsNothing);
      if (metadata.isNotEmpty) {
        // Programme ruling 2: a date without a time is the large date alone.
        expect(
            tester
                .widget<KubusInkNumeral>(find
                    .byKey(const ValueKey<String>('public-event-day-number')))
                .text,
            '17');
        expect(find.text('17 Dec 2099'), findsNothing);
        expect(find.textContaining('17 Dec 2099 ·'), findsNothing);
        expect(find.textContaining('2099-12-17 ·'), findsNothing);
      }
      expect(event.endsAt, isNull);
    });
  }
}
