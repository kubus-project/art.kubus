import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/institution.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/screens/web3/institution/event_creator.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/creator/creator_poap_section.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:file_picker/file_picker.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/verification_fixtures.dart';

/// The event creator keeps every field, never moves a pin on its own, and one
/// form makes at most one event.
const _token = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

const _institution = {
  'id': 'inst-x',
  'name': 'Kubus Gallery',
  'type': 'gallery',
  'description': 'Institution',
  'address': 'Main Street',
  'contactEmail': 'hello@example.com',
  'website': 'https://example.com',
  'imageUrls': <String>[],
  'stats': {
    'totalVisitors': 0,
    'activeEvents': 0,
    'artworkViews': 0,
    'revenue': 0,
    'visitorGrowth': 0,
    'revenueGrowth': 0,
  },
  'latitude': 46.0511,
  'longitude': 14.5051,
  'isVerified': true,
  'createdAt': '2026-07-01T10:00:00.000Z',
};

const _stored = <String, Object?>{
  'id': 'event-9',
  'title': 'Sound walk',
  'description': 'Outside',
  'locationName': 'Tivoli',
  'lat': 46.06,
  'lng': 14.49,
  'status': 'published',
  'myRole': 'owner',
  'startsAt': '2027-05-01T10:00:00.000Z',
  'endsAt': '2027-05-01T12:00:00.000Z',
  'eventType': 'talk',
  'category': 'digital_art',
  'capacity': 30,
  'priceAmount': 12.5,
  'priceCurrency': 'EUR',
  'isFree': false,
  'registrationUrl': 'https://example.org/sign-up',
};

class _PagedExhibitions extends ExhibitionsProvider {
  _PagedExhibitions(this.rows);

  final List<Exhibition> rows;
  final offsets = <int>[];

  @override
  Future<List<Exhibition>?> loadMyExhibitionsPage({
    required int limit,
    required int offset,
  }) async {
    offsets.add(offset);
    return rows.skip(offset).take(limit).toList();
  }
}

class _Picture extends FilePicker with MockPlatformInterfaceMixin {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    dynamic onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');
    return FilePickerResult(
        [PlatformFile(name: 'new.png', size: bytes.length, bytes: bytes)]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final writes = <(String, Map<String, dynamic>)>[];
  final eventLinkBodies = <Map<String, dynamic>>[];
  final eventUnlinkIds = <String>[];
  final poapWrites = <Map<String, dynamic>>[];
  final linkedExhibitionIds = <String>{};
  Map<String, dynamic>? storedBadge;
  Completer<void>? relationReadStarted;
  Completer<http.Response>? heldRelationRead;
  Completer<void>? badgeReadStarted;
  Completer<http.Response>? heldBadgeRead;
  int? badgeReadFailureStatusCode;
  var badgeReadCount = 0;
  var failNextBadgeWrite = false;
  var uploadData = <String, Object>{};

  setUp(() {
    writes.clear();
    eventLinkBodies.clear();
    eventUnlinkIds.clear();
    poapWrites.clear();
    linkedExhibitionIds.clear();
    storedBadge = null;
    relationReadStarted = null;
    heldRelationRead = null;
    badgeReadStarted = null;
    heldBadgeRead = null;
    badgeReadFailureStatusCode = null;
    badgeReadCount = 0;
    failNextBadgeWrite = false;
    uploadData = <String, Object>{};
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService()
        .resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    BackendApiService().setAuthTokenForTesting(_token);
    BackendApiService().setHttpClient(MockClient((request) async {
      Object data = {'events': <Object>[]};
      if (request.url.path == '/api/institutions') {
        return http.Response(
            jsonEncode({
              'success': true,
              'institutions': [_institution],
            }),
            200,
            headers: const {'content-type': 'application/json'});
      }
      if (request.url.path == '/api/upload') {
        data = uploadData;
      } else if (request.method == 'POST' &&
              request.url.path == '/api/events' ||
          request.method == 'PUT' &&
              request.url.path == '/api/events/event-9') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        writes.add((request.method, body));
        data = {
          'event': {..._stored, ...body, 'id': 'event-9'}
        };
      } else if (request.url.path == '/api/events/event-9/exhibitions' &&
          request.method == 'GET') {
        final signal = relationReadStarted;
        if (signal != null && !signal.isCompleted) signal.complete();
        final held = heldRelationRead;
        if (held != null) return held.future;
        data = {
          'exhibitions': [
            for (final id in linkedExhibitionIds)
              {'id': id, 'title': id, 'myRole': 'owner'}
          ]
        };
      } else if (request.url.path == '/api/events/event-9/exhibitions' &&
          request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        eventLinkBodies.add(body);
        linkedExhibitionIds
            .addAll((body['exhibitionIds'] as List<Object?>).cast<String>());
      } else if (request.url.path
              .startsWith('/api/events/event-9/exhibitions/') &&
          request.method == 'DELETE') {
        final id = request.url.path.split('/').last;
        eventUnlinkIds.add(id);
        linkedExhibitionIds.remove(id);
      } else if (request.url.path.endsWith('/exhibitions')) {
        data = {'exhibitions': <Object>[]};
      } else if (request.url.path.endsWith('/poap')) {
        if (request.method == 'GET') {
          badgeReadCount++;
          final signal = badgeReadStarted;
          if (signal != null && !signal.isCompleted) signal.complete();
          final held = heldBadgeRead;
          if (held != null) return held.future;
          final failureStatus = badgeReadFailureStatusCode;
          if (failureStatus != null) {
            return http.Response('{"success":false}', failureStatus,
                headers: const {'content-type': 'application/json'});
          }
          data = {'eventId': 'event-9', 'poap': storedBadge};
        } else if (request.method == 'PUT') {
          poapWrites.add(jsonDecode(request.body) as Map<String, dynamic>);
          if (failNextBadgeWrite) {
            failNextBadgeWrite = false;
            return http.Response('{"success":false}', 500,
                headers: const {'content-type': 'application/json'});
          }
          data = {'poap': storedBadge};
        }
      }
      return http.Response(jsonEncode({'success': true, 'data': data}), 200,
          headers: const {'content-type': 'application/json'});
    }));
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> openWithExhibitions(WidgetTester tester,
      {KubusEvent? event,
      ExhibitionsProvider? exhibitions,
      Size size = const Size(390, 2400)}) async {
    final institutions = InstitutionProvider();
    await institutions.initialize();
    final verification = await readyVerificationProvider(
        verificationState(institutionIds: ['inst-x']));
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: size,
      extraProviders: [
        ChangeNotifierProvider<InstitutionProvider>.value(value: institutions),
        ChangeNotifierProvider<AccountVerificationProvider>.value(
            value: verification),
        ChangeNotifierProvider<EventsProvider>.value(value: EventsProvider()),
        ChangeNotifierProvider<ExhibitionsProvider>.value(
            value: exhibitions ?? ExhibitionsProvider()),
      ],
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => EventCreator(initialEvent: event))),
          child: const Text('before'),
        ),
      ),
    );
    // The harness keeps errors to itself; a failed expectation must show.
    FlutterError.onError = prior;
    await tester.tap(find.text('before'));
    await letSessionReadsAnswer(tester);
    await settle(tester);
  }

  Future<void> open(WidgetTester tester, {KubusEvent? event}) async {
    await openWithExhibitions(tester, event: event);
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    // A focused field may still be scrolling itself into view.
    await settle(tester);
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle(tester);
  }

  Finder key(String name) => find.byKey(Key(name));
  Finder badgeTitleBox(AppLocalizations l10n) =>
      find.byWidgetPredicate((widget) =>
          widget is CreatorTextBox &&
          widget.label == l10n.creatorPoapTitleLabel);
  Finder within(String name) =>
      find.descendant(of: key(name), matching: find.byType(EditableText));

  test('badge title validation counts trimmed database code points', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    String? validate(String value) => creatorPoapTitleValidationError(
          value,
          l10n,
          isRequired: true,
        );
    String letters(int count) => List<String>.filled(count, 'a').join();

    expect(validate(letters(100)), isNull);
    expect(validate(letters(101)), l10n.creatorPoapTitleTooLong);
    expect(validate(' ${letters(99)}\u{1f3a8} '), isNull);

    const family = '\u{1f468}\u200d\u{1f469}\u200d\u{1f467}\u200d\u{1f466}';
    expect(family.runes.length, 7);
    expect(validate('${letters(93)}$family'), isNull);
    expect(validate('${letters(94)}$family'), l10n.creatorPoapTitleTooLong);
  });

  testWidgets(
      'N434: event badges always save marker attendance and show no proof choice',
      (tester) async {
    storedBadge = <String, dynamic>{
      'enabled': true,
      'id': 'badge-9',
      'title': 'Original attendance badge',
      'description': 'Original description',
      'rarity': 'common',
      'proofType': 'scan_proof',
    };
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));

    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
    // The step also asks for the currency of the price.
    final choices = tester.widgetList<CreatorChoice<String>>(
        find.byWidgetPredicate((widget) => widget is CreatorChoice<String>));
    expect(choices.map((choice) => choice.label),
        contains(l10n.creatorPoapRarityLabel));
    for (final choice in choices) {
      expect(choice.options.map((option) => option.$1),
          isNot(anyOf(contains('scan_proof'), contains('marker_attendance'))),
          reason: 'N434: no choice of proof stands beside the rarity');
    }
    expect(find.text(l10n.creatorPoapEventProof), findsOneWidget,
        reason: 'N434: the preview describes a confirmed visit');
    expect(l10n.creatorPoapEventProof, 'Confirmed visit to the event',
        reason: 'N434: event copy does not promise a code scan');

    // A badge is written only when somebody touched it.
    await tester.enterText(
        find.descendant(
            of: badgeTitleBox(l10n), matching: find.byType(EditableText)),
        'Attendance badge');
    await tester.pump();
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));
    expect(poapWrites.single['proofType'], 'marker_attendance',
        reason: 'N434: stored scan proof is normalized on an event write');
  });

  testWidgets(
      'N435: title edits preserve an event badge amount without showing KUB8',
      (tester) async {
    storedBadge = <String, dynamic>{
      'enabled': true,
      'id': 'badge-9',
      'title': 'Original attendance badge',
      'description': 'Original description',
      'rarity': 'common',
      'rewardKub8': 24,
    };
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
    expect(find.textContaining('KUB8'), findsNothing,
        reason: 'N435: an organiser badge has no amount in its editor');
    final titleField = find.descendant(
      of: find.byWidgetPredicate(
        (widget) =>
            widget is CreatorTextBox &&
            widget.label == l10n.creatorPoapTitleLabel,
      ),
      matching: find.byType(EditableText),
    );
    await tester.enterText(titleField, 'Updated attendance badge');
    await tester.pump();
    expect(find.textContaining('KUB8'), findsNothing,
        reason: 'N435: the preview does not show a badge amount');
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));

    expect(poapWrites.single['title'], 'Updated attendance badge');
    expect(poapWrites.single['rewardKub8'], 24,
        reason: 'N435: the stored amount is sent back unchanged');
  });

  testWidgets('a badge picture that got no address is kept and sent again',
      (tester) async {
    storedBadge = <String, dynamic>{
      'enabled': true,
      'id': 'badge-9',
      'title': 'Attendance badge',
      'iconUrl': '/uploads/events/poap/old.png',
      'rarity': 'common',
    };
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
    FilePicker.platform = _Picture();
    await press(tester, find.widgetWithText(CreatorLink, l10n.commonUpload));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));

    expect(find.text(l10n.creatorRelationSyncFailedWarning), findsOneWidget);
    expect(poapWrites, isEmpty);

    uploadData = {'relativeUrl': '/uploads/events/poap/new.png'};
    await press(tester, find.text(l10n.eventCreatorShellEditTitle));
    for (var i = 0; i < 3; i++) {
      await press(tester, key('creator_next'));
    }
    await press(tester, key('creator_publish'));

    expect(poapWrites.single['iconUrl'], '/uploads/events/poap/new.png');
    expect(writes.map((write) => write.$1), everyElement('PUT'));
    expect(find.text(l10n.creatorRelationSyncFailedWarning), findsNothing);
  });

  testWidgets('N436: an existing event badge stays closed during a held read',
      (tester) async {
    final started = Completer<void>();
    final held = Completer<http.Response>();
    badgeReadStarted = started;
    heldBadgeRead = held;
    await open(tester, event: KubusEvent.fromJson(_stored));
    await tester.runAsync(() async => started.future);
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, key('event_badge'));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CreatorTextBox &&
            widget.label == l10n.creatorPoapTitleLabel,
      ),
      findsNothing,
      reason: 'N436: the saved configuration is unknown until the read ends',
    );

    held.complete(http.Response(
      jsonEncode({
        'success': true,
        'data': {
          'eventId': 'event-9',
          'poap': {
            'id': 'badge-9',
            'title': 'Held server badge',
            'description': 'Stored copy',
            'rarity': 'common',
          },
        },
      }),
      200,
      headers: const {'content-type': 'application/json'},
    ));
    await settle(tester);
    expect(
        find.descendant(
            of: find.byWidgetPredicate((widget) =>
                widget is CreatorTextBox &&
                widget.controller.text == 'Held server badge'),
            matching: find.byType(EditableText)),
        findsOneWidget,
        reason: 'N436: the stored badge opens after a successful read');
  });

  testWidgets('N436: a new event badge opens without a server read',
      (tester) async {
    // The wide page lists its steps: the schedule can be filled in later.
    await openWithExhibitions(tester, size: const Size(1440, 2400));
    await press(tester, key('creator_step_2'));
    await press(tester, key('event_badge'));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
    expect(badgeTitleBox(l10n), findsOneWidget,
        reason: 'N436: a new event starts with an open badge row');
    expect(badgeReadCount, 0);
  });

  testWidgets('N436: a failed event badge read stays closed until Retry reads',
      (tester) async {
    badgeReadFailureStatusCode = 503;
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget,
        reason: 'N436: an outage is not an empty badge');
    await press(tester, key('event_badge'));
    expect(badgeTitleBox(l10n), findsNothing,
        reason: 'N436: an unread badge cannot be switched on');

    badgeReadFailureStatusCode = null;
    await press(tester, find.text(l10n.commonRetry));
    expect(badgeReadCount, 2, reason: 'N436: Retry repeats the badge read');
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    await press(tester, key('event_badge'));
    expect(badgeTitleBox(l10n), findsOneWidget,
        reason: 'N436: a successful empty response opens a new badge form');
  });

  for (final (answer, statusCode, badge)
      in <(String, int?, Map<String, dynamic>?)>[
    ('a 404', 404, null),
    ('an answer with no id and title', null, <String, dynamic>{}),
  ]) {
    testWidgets('N436: $answer opens an empty event badge form',
        (tester) async {
      badgeReadFailureStatusCode = statusCode;
      if (badge != null) storedBadge = badge;
      await open(tester, event: KubusEvent.fromJson(_stored));
      await press(tester, key('creator_next'));
      await press(tester, key('creator_next'));
      final l10n =
          AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
      expect(find.text(l10n.commonDidNotLoad), findsNothing,
          reason: 'N436: $answer means no badge exists');
      await press(tester, key('event_badge'));
      expect(badgeTitleBox(l10n), findsOneWidget,
          reason: 'N436: $answer opens an empty badge form');
    });
  }

  testWidgets(
      'N436: an event title save after a failed badge read writes no badge',
      (tester) async {
    badgeReadFailureStatusCode = 503;
    await open(tester, event: KubusEvent.fromJson(_stored));
    await tester.enterText(find.byType(TextFormField).first, 'Renamed event');
    await tester.pump();
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget,
        reason: 'N452: Review says the badge was not read');
    expect(find.text(l10n.artworkCreatorOff), findsNothing,
        reason: 'N452: Review never calls an unread badge off');
    await press(tester, key('creator_publish'));

    expect(writes.single.$2['title'], 'Renamed event');
    expect(poapWrites, isEmpty,
        reason: 'N436: unread badge state must not be overwritten');
  });

  testWidgets(
      'N436: disabling a long-titled event badge omits its title and warning',
      (tester) async {
    const family = '\u{1f468}\u200d\u{1f469}\u200d\u{1f467}\u200d\u{1f466}';
    final title = '${List<String>.filled(94, 'a').join()}$family';
    storedBadge = <String, dynamic>{
      'enabled': true,
      'id': 'badge-9',
      'title': title,
      'description': 'Original description',
      'rarity': 'common',
    };
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
    await press(tester, key('event_badge'));
    expect(find.text(l10n.creatorPoapTitleTooLong), findsNothing,
        reason: 'N436: a disabled title is not validated');
    expect(find.text(l10n.creatorPoapTitleRequired), findsNothing,
        reason: 'N436: a disabled title does not show a required warning');
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));

    expect(poapWrites.single['enabled'], isFalse);
    expect(poapWrites.single, isNot(contains('title')),
        reason: 'N436: disabling preserves the stored server title');
  });

  for (final (changeName, otherEditorsBadge)
      in <(String, Map<String, dynamic>)>[
    (
      'renamed',
      <String, dynamic>{
        'enabled': true,
        'id': 'badge-9',
        'title': 'Renamed by the other editor',
        'description': 'Current badge copy',
        'rarity': 'rare',
      },
    ),
    (
      'disabled',
      <String, dynamic>{
        'enabled': false,
        'id': 'badge-9',
        'title': 'Original badge',
        'description': 'Original badge copy',
        'rarity': 'common',
      },
    ),
  ]) {
    testWidgets('title-only event save preserves a badge $changeName elsewhere',
        (tester) async {
      storedBadge = <String, dynamic>{
        'enabled': true,
        'id': 'badge-9',
        'title': 'Original badge',
        'description': 'Original badge copy',
        'rarity': 'common',
      };
      await open(tester, event: KubusEvent.fromJson(_stored));

      // Another editor changes the stored badge after this form loaded it.
      storedBadge = Map<String, dynamic>.of(otherEditorsBadge);
      await tester.enterText(find.byType(TextFormField).first, 'Renamed event');
      await settle(tester);
      await press(tester, key('creator_next'));
      await press(tester, key('creator_next'));
      await press(tester, key('creator_next'));
      await press(tester, key('creator_publish'));

      expect(writes.single.$2['title'], 'Renamed event');
      expect(poapWrites, isEmpty,
          reason: 'an untouched badge is owned by the other editor now');
    });
  }

  testWidgets('an edit keeps the pin and sends only what changed',
      (tester) async {
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    expect(find.text('30'), findsOneWidget);
    expect(find.text('https://example.org/sign-up'), findsOneWidget);
    await tester.enterText(within('event_capacity'), '40');
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));

    final (method, body) = writes.single;
    expect(method, 'PUT');
    expect(body['capacity'], 40);
    for (final untouched in [
      'lat',
      'lng',
      'startsAt',
      'eventType',
      'category',
      'priceAmount',
      'priceCurrency',
      'isFree',
      'registrationUrl',
    ]) {
      expect(body, isNot(contains(untouched)), reason: untouched);
    }
    expect(find.text('Event updated'), findsOneWidget);
  });

  testWidgets('free entry clears a stored price', (tester) async {
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, key('event_free'));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));

    final body = writes.single.$2;
    expect(body['isFree'], isTrue);
    expect(body, containsPair('priceAmount', null));
    expect(body, isNot(contains('priceCurrency')));
  });

  testWidgets('a link that is not https stays on its step', (tester) async {
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await tester.enterText(within('event_link'), 'http://example.org');
    await press(tester, key('creator_next'));
    expect(find.text('Use a public link that starts with https://.'),
        findsOneWidget);
    expect(key('event_link'), findsOneWidget);
    expect(writes, isEmpty);
  });

  testWidgets('typed input is not lost without a question', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Night walk');
    await tester.pump();
    await press(tester, key('page_back'));
    expect(find.text('Leave without saving?'), findsOneWidget);
    await press(tester, find.text('Keep editing'));
    expect(find.text('Night walk'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await press(tester, find.text('Leave'));
    expect(find.text('before'), findsOneWidget);
  });

  testWidgets('an untouched edit leaves without a question', (tester) async {
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('page_back'));
    expect(find.text('before'), findsOneWidget);
  });

  testWidgets('after a save the form edits that event, and another is empty',
      (tester) async {
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));
    await press(tester, find.text('Edit event'));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));
    expect(writes.map((w) => w.$1), ['PUT', 'PUT']);
  });

  testWidgets(
      'late linked-exhibition hydration keeps a picked exhibition and pages past twenty',
      (tester) async {
    final started = Completer<void>();
    final held = Completer<http.Response>();
    relationReadStarted = started;
    heldRelationRead = held;
    final exhibitions = _PagedExhibitions([
      for (var index = 0; index < 21; index++)
        Exhibition(
          id: 'exhibition-$index',
          title: 'Exhibition $index',
          myRole: 'owner',
        ),
    ]);
    await openWithExhibitions(
      tester,
      event: KubusEvent.fromJson(_stored),
      exhibitions: exhibitions,
    );
    await tester.runAsync(() async => started.future);
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
    await press(tester, find.text(l10n.eventCreatorAddExhibition));
    expect(exhibitions.offsets, [0, 20]);
    await press(tester, find.text('Exhibition 20'));
    await press(tester, find.text(l10n.commonLink));

    held.complete(http.Response(
      jsonEncode({
        'success': true,
        'data': {'exhibitions': <Object>[]}
      }),
      200,
      headers: const {'content-type': 'application/json'},
    ));
    await settle(tester);
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));
    expect(eventLinkBodies, hasLength(1));
    expect(eventLinkBodies.single['exhibitionIds'], ['exhibition-20']);
  });

  testWidgets('N452: Review follows a badge that is still being read',
      (tester) async {
    final started = Completer<void>();
    final held = Completer<http.Response>();
    badgeReadStarted = started;
    heldBadgeRead = held;
    await open(tester, event: KubusEvent.fromJson(_stored));
    await tester.runAsync(() async => started.future);
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
    expect(find.text(l10n.commonLoading), findsOneWidget,
        reason: 'N452: the waiting switch says why it cannot be pressed');
    await press(tester, key('creator_next'));
    expect(find.text(l10n.commonLoading), findsOneWidget);
    expect(find.text(l10n.artworkCreatorOff), findsNothing);

    held.complete(http.Response(
      jsonEncode({
        'success': true,
        'data': {
          'eventId': 'event-9',
          'poap': {'id': 'badge-9', 'title': 'Stored', 'rarity': 'common'},
        }
      }),
      200,
      headers: const {'content-type': 'application/json'},
    ));
    await settle(tester);
    expect(find.text(l10n.commonLoading), findsNothing);
    expect(find.text(l10n.artworkCreatorOff), findsNothing);
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text(l10n.creatorPoapSectionTitle),
          matching: find.byType(Wrap),
        ),
        matching: find.text(l10n.artworkCreatorOn),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'N436: late badge hydration unlocks the stored title and description',
      (tester) async {
    final started = Completer<void>();
    final held = Completer<http.Response>();
    badgeReadStarted = started;
    heldBadgeRead = held;
    await open(tester, event: KubusEvent.fromJson(_stored));
    await tester.runAsync(() async => started.future);
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, key('event_badge'));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
    Finder badgeField(String label) => find.descendant(
          of: find.byWidgetPredicate(
            (widget) => widget is CreatorTextBox && widget.label == label,
          ),
          matching: find.byType(EditableText),
        );
    expect(
      badgeField(l10n.creatorPoapTitleLabel),
      findsNothing,
      reason: 'N436: an unread saved badge cannot be edited or replaced',
    );

    held.complete(http.Response(
      jsonEncode({
        'success': true,
        'data': {
          'eventId': 'event-9',
          'poap': {
            'id': 'badge-9',
            'title': 'Old attendance title',
            'description': 'Old attendance copy',
            'rarity': 'common',
          }
        }
      }),
      200,
      headers: const {'content-type': 'application/json'},
    ));
    await settle(tester);
    expect(
      tester
          .widget<CreatorTextBox>(find.byWidgetPredicate(
            (widget) =>
                widget is CreatorTextBox &&
                widget.label == l10n.creatorPoapTitleLabel,
          ))
          .controller
          .text,
      'Old attendance title',
      reason: 'N436: the stored title is used after a successful read',
    );
    expect(
      tester
          .widget<CreatorTextBox>(find.byWidgetPredicate(
            (widget) =>
                widget is CreatorTextBox &&
                widget.label == l10n.creatorPoapDescriptionLabel,
          ))
          .controller
          .text,
      'Old attendance copy',
      reason: 'N436: the stored description is used after a successful read',
    );
  });

  testWidgets('a link saved before badge failure remains removable on retry',
      (tester) async {
    final exhibitions = _PagedExhibitions([
      const Exhibition(
        id: 'retry-exhibition',
        title: 'Retry exhibition',
        myRole: 'owner',
      ),
    ]);
    await openWithExhibitions(
      tester,
      event: KubusEvent.fromJson(_stored),
      exhibitions: exhibitions,
    );
    await settle(tester);
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
    await press(tester, find.text(l10n.eventCreatorAddExhibition));
    await press(tester, find.text('Retry exhibition'));
    await press(tester, find.text(l10n.commonLink));
    await press(tester, key('event_badge'));
    final badgeName = find.descendant(
      of: find.byWidgetPredicate(
        (widget) =>
            widget is CreatorTextBox &&
            widget.label == l10n.creatorPoapTitleLabel,
      ),
      matching: find.byType(EditableText),
    );
    await tester.enterText(badgeName, 'Retry badge');
    await settle(tester);
    await press(tester, key('creator_next'));
    failNextBadgeWrite = true;
    await press(tester, key('creator_publish'));
    expect(find.text(l10n.creatorRelationSyncFailedWarning), findsOneWidget);
    expect(eventLinkBodies, hasLength(1));
    expect(linkedExhibitionIds, {'retry-exhibition'});

    await press(tester, find.text(l10n.eventCreatorShellEditTitle));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, find.byTooltip(l10n.commonRemove).first);
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));

    expect(eventLinkBodies, hasLength(1));
    expect(eventUnlinkIds, ['retry-exhibition']);
    expect(linkedExhibitionIds, isEmpty);
    expect(poapWrites, hasLength(2));
  });

  testWidgets('a link removed before badge failure can be reattached on retry',
      (tester) async {
    linkedExhibitionIds.add('retry-exhibition');
    final exhibitions = _PagedExhibitions([
      const Exhibition(
        id: 'retry-exhibition',
        title: 'Retry exhibition',
        myRole: 'owner',
      ),
    ]);
    await openWithExhibitions(
      tester,
      event: KubusEvent.fromJson(_stored),
      exhibitions: exhibitions,
    );
    await settle(tester);
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
    await press(tester, find.byTooltip(l10n.commonRemove).first);
    await press(tester, key('event_badge'));
    final badgeName = find.descendant(
      of: find.byWidgetPredicate(
        (widget) =>
            widget is CreatorTextBox &&
            widget.label == l10n.creatorPoapTitleLabel,
      ),
      matching: find.byType(EditableText),
    );
    await tester.enterText(badgeName, 'Retry badge');
    await settle(tester);
    await press(tester, key('creator_next'));
    failNextBadgeWrite = true;
    await press(tester, key('creator_publish'));
    expect(eventUnlinkIds, ['retry-exhibition']);
    expect(linkedExhibitionIds, isEmpty);
    expect(find.text(l10n.creatorRelationSyncFailedWarning), findsOneWidget);

    await press(tester, find.text(l10n.eventCreatorShellEditTitle));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, find.text(l10n.eventCreatorAddExhibition));
    await press(tester, find.text('Retry exhibition'));
    await press(tester, find.text(l10n.commonLink));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));

    expect(eventUnlinkIds, ['retry-exhibition']);
    expect(eventLinkBodies, hasLength(1));
    expect(eventLinkBodies.single['exhibitionIds'], ['retry-exhibition']);
    expect(linkedExhibitionIds, {'retry-exhibition'});
    expect(poapWrites, hasLength(2));
  });

  test('the model keeps the stored facts and names them rightly', () {
    final event = KubusEvent.fromJson(_stored);
    final again = KubusEvent.fromJson(<String, dynamic>{
      ...event.toJson(),
      'title': 'x',
    });
    expect(again.capacity, 30);
    expect(again.priceAmount, 12.5);
    expect(again.priceCurrency, 'EUR');
    expect(again.isFree, isFalse);
    expect(again.registrationUrl, 'https://example.org/sign-up');
    final shown = Event.fromKubusEvent(event);
    expect(shown.type, EventType.talk);
    expect(shown.category, EventCategory.digital);
    expect(shown.capacity, 30);
    expect(KubusEvent.fromJson({'id': 'e'}).isFree, isNull);
  });
}
