import 'dart:convert';

import 'package:art_kubus/widgets/common/kubus_date_picker.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/screens/web3/institution/event_creator.dart';
import 'package:art_kubus/screens/web3/institution/event_manager.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/verification_fixtures.dart';

const _validAuthToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

UserProfile _managerProfile() => UserProfile(
      id: 'manager-profile-row',
      userId: 'manager-account',
      walletAddress: '',
      username: 'manager_account',
      displayName: 'Manager account',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

/// Ownership phrasing the event creator must never use: the backend stores no
/// institution-event relation, so an event cannot "belong to" an institution.
final _ownershipClaim = RegExp(
  r'belong|pripad|institution events|dogodke institucije',
  caseSensitive: false,
);

Map<String, Object?> _institution() => {
      'id': 'inst-x',
      'name': 'Kubus Gallery',
      'description': 'Institution',
      'type': 'gallery',
      'address': 'Main Street',
      'latitude': 46.0511,
      'longitude': 14.5051,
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
      'isVerified': true,
      'createdAt': '2026-07-01T10:00:00.000Z',
    };

Future<List<String>> _pump(
  WidgetTester tester, {
  required Locale locale,
  required bool withMembership,
  bool embedded = false,
}) async {
  BackendApiService().setHttpClient(MockClient((request) async {
    final data = request.url.path == '/api/institutions'
        ? {
            'success': true,
            'institutions': [_institution()],
          }
        : {
            'success': true,
            'data': {'events': <Object>[]},
          };
    return http.Response(jsonEncode(data), 200,
        headers: const {'content-type': 'application/json'});
  }));

  final institutions = InstitutionProvider();
  await institutions.initialize();
  final AccountVerificationProvider verification =
      await readyVerificationProvider(
    // R62.13: "none" is said only after a read that came back empty.
    verificationState(institutionIds: [if (withMembership) 'inst-x']),
  );

  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: embedded ? const Size(1400, 900) : const Size(390, 844),
    locale: locale,
    extraProviders: [
      ChangeNotifierProvider<InstitutionProvider>.value(value: institutions),
      ChangeNotifierProvider<AccountVerificationProvider>.value(
        value: verification,
      ),
    ],
    child: Scaffold(body: EventCreator(embedded: embedded)),
  );
  FlutterError.onError = prior;
  await tester.pump();
  return errors;
}

Iterable<String> _visibleTexts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
    .where((t) => t.isNotEmpty);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService()
        .resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    BackendApiService().setAuthTokenForTesting(_validAuthToken);
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  for (final (label, start, end, zone, expectedHour, expectedDay) in [
    (
      'Kathmandu noon',
      '2027-01-15T12:00:00',
      '2027-01-15T13:00:00',
      'Asia/Kathmandu',
      12,
      15
    ),
    (
      'Kathmandu on the device spring transition',
      '2027-03-28T02:30:00',
      '2027-03-28T03:30:00',
      'Asia/Kathmandu',
      2,
      28
    ),
    (
      'Kathmandu with a changed end time',
      '2027-01-15T12:00:00',
      '2027-01-15T13:00:00',
      'Asia/Kathmandu',
      12,
      15
    ),
    (
      'new Rome end in the spring gap',
      '2027-03-28T00:15:00',
      '2027-03-28T01:15:00',
      'Europe/Rome',
      0,
      28
    ),
    (
      'unresolved Rome start',
      '2027-03-28T02:30:00',
      '2027-03-28T04:30:00',
      'Europe/Rome',
      2,
      28
    ),
    (
      'Santiago civil-only start',
      '2027-09-05',
      null,
      'America/Santiago',
      null,
      5
    ),
    (
      'explicit Rome fold offset and fractional precision',
      '2027-10-31T02:30:00.1234567+01:00',
      null,
      'Europe/Rome',
      2,
      31
    ),
  ]) {
    testWidgets(
        'manager Edit and Save retains untouched source fields for $label',
        (tester) async {
      final event = <String, Object?>{
        'id': 'event-1',
        'title': 'Programme',
        'description': 'Venue programme',
        'locationName': 'Gallery',
        'status': 'published',
        'myRole': 'owner',
        'startsAt': start,
        'endsAt': end,
        'timeZone': zone
      };
      final writes = <Map<String, dynamic>>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        final Map<String, Object?> response;
        if (request.url.path == '/api/institutions') {
          response = {
            'success': true,
            'institutions': [_institution()]
          };
        } else if (request.url.path == '/api/events/event-1' &&
            request.method == 'PUT') {
          final updates = jsonDecode(request.body) as Map<String, dynamic>;
          writes.add(updates);
          response = {
            'success': true,
            'data': {
              'event': {...event, ...updates}
            }
          };
        } else if (request.url.path == '/api/events' &&
            request.method == 'GET') {
          response = {
            'success': true,
            'data': {
              'events': [event],
              'mine': true,
            },
          };
        } else if (request.url.path == '/api/events/event-1' &&
            request.method == 'GET') {
          response = {
            'success': true,
            'data': {'event': event},
          };
        } else if (request.url.path.endsWith('/exhibitions')) {
          response = {
            'success': true,
            'data': {'exhibitions': []}
          };
        } else if (request.url.path.endsWith('/poap')) {
          response = {
            'success': true,
            'data': {'poap': null}
          };
        } else {
          response = {
            'success': true,
            'data': {
              'events': [event]
            }
          };
        }
        return http.Response(jsonEncode(response), 200,
            headers: {'content-type': 'application/json'});
      }));
      final institutions = InstitutionProvider();
      await institutions.initialize();
      final verification = await readyVerificationProvider(
          verificationState(institutionIds: ['inst-x']));
      final events = EventsProvider();
      addTearDown(events.dispose);
      final prior = FlutterError.onError;
      try {
        expect(
            await pumpProductSurface(tester,
                size: const Size(390, 1400),
                locale: const Locale('en'),
                signedInProfile: _managerProfile(),
                extraProviders: [
                  ChangeNotifierProvider<InstitutionProvider>.value(
                      value: institutions),
                  ChangeNotifierProvider<AccountVerificationProvider>.value(
                      value: verification),
                  ChangeNotifierProvider<EventsProvider>.value(value: events),
                ],
                child: const Scaffold(body: EventManager())),
            isEmpty);
      } finally {
        FlutterError.onError = prior;
      }
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('event-manager-more-event-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      final l10n =
          AppLocalizations.of(tester.element(find.byType(EventCreator)))!;
      Future<void> tapAction(String key) async {
        final action = find.byKey(Key(key));
        await tester.ensureVisible(action);
        // A scroll that is still running would swallow the tap.
        await tester.pumpAndSettle();
        await tester.ensureVisible(action);
        await tester.pump();
        await tester.tap(action);
        await tester.pumpAndSettle();
      }

      await tapAction('creator_next');
      final dates = tester
          .widgetList<CreatorPickBox<DateTime>>(
              find.byType(CreatorPickBox<DateTime>))
          .toList();
      final times = tester
          .widgetList<CreatorPickBox<TimeOfDay>>(
              find.byType(CreatorPickBox<TimeOfDay>))
          .toList();
      expect(dates.first.value?.day, expectedDay);
      expect(times.first.value?.hour, expectedHour);
      final changeEnd = label == 'Kathmandu with a changed end time';
      final invalidEnd = label == 'new Rome end in the spring gap';
      if (changeEnd || invalidEnd) {
        times.last.onPick();
        await tester.pumpAndSettle();
        final picker = find.byType(KubusTimeWindow);
        expect(
            tester.widget<KubusTimeWindow>(picker).initial,
            invalidEnd
                ? const TimeOfDay(hour: 1, minute: 15)
                : const TimeOfDay(hour: 13, minute: 0));
        Navigator.of(tester.element(picker)).pop(invalidEnd
            ? const TimeOfDay(hour: 2, minute: 30)
            : const TimeOfDay(hour: 14, minute: 15));
        await tester.pumpAndSettle();
      }
      if (end == null) {
        expect(dates.last.value, isNull);
        expect(times.last.value, isNull);
      }
      await tapAction('creator_next');
      await tester.enterText(
          find.descendant(
              of: find.byKey(const Key('event_capacity')),
              matching: find.byType(EditableText)),
          '25');
      await tapAction('creator_next');
      await tapAction('creator_publish');
      if (invalidEnd) {
        expect(find.text(l10n.eventCreatorUnresolvedVenueTime), findsOneWidget);
        expect(writes, isEmpty);
        return;
      }
      for (var frame = 0; frame < 50 && writes.isEmpty; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(writes, hasLength(1));
      expect(writes.single, isNot(contains('startsAt')));
      final expectedEnd = changeEnd ? '2027-01-15T08:30:00.000Z' : end;
      if (changeEnd) {
        expect(writes.single['endsAt'], expectedEnd);
      } else {
        expect(writes.single, isNot(contains('endsAt')));
      }
      expect(events.eventById('event-1')?.toJson()['startsAt'], start);
      expect(events.eventById('event-1')?.toJson()['endsAt'], expectedEnd);
    });
  }

  testWidgets(
      'without membership the creator says institutions are unavailable (EN)',
      (tester) async {
    final errors = await _pump(
      tester,
      locale: const Locale('en'),
      withMembership: false,
    );
    expect(errors, isEmpty);
    expect(
      find.text('There are no institutions to choose from for this event.'),
      findsOneWidget,
    );
    expect(_visibleTexts(tester).where(_ownershipClaim.hasMatch), isEmpty);
  });

  testWidgets(
      'without membership the creator says institutions are unavailable in Slovenian',
      (tester) async {
    final errors = await _pump(
      tester,
      locale: const Locale('sl'),
      withMembership: false,
    );
    expect(errors, isEmpty);
    expect(
      find.text('Za ta dogodek ni na voljo nobene institucije.'),
      findsOneWidget,
    );
    expect(_visibleTexts(tester).where(_ownershipClaim.hasMatch), isEmpty);
  });

  testWidgets('a membership offers a map location label (EN)', (tester) async {
    final errors = await _pump(
      tester,
      locale: const Locale('en'),
      withMembership: true,
    );
    expect(errors, isEmpty);
    expect(find.text('Event location on the map'), findsWidgets);
    expect(find.text('Institution'), findsNothing);
    expect(_visibleTexts(tester).where(_ownershipClaim.hasMatch), isEmpty);
  });

  testWidgets('the readiness note uses the approved map placement wording (EN)',
      (tester) async {
    final errors = await _pump(
      tester,
      locale: const Locale('en'),
      withMembership: true,
      embedded: true,
    );
    expect(errors, isEmpty);
    expect(
      find.text(
        "We'll use Kubus Gallery only to place your event on the map. "
        'The event will be saved to your account.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('will belong'), findsNothing);
    expect(_visibleTexts(tester).where(_ownershipClaim.hasMatch), isEmpty);
  });

  testWidgets(
      'the readiness note uses the approved map placement wording in Slovenian',
      (tester) async {
    final errors = await _pump(
      tester,
      locale: const Locale('sl'),
      withMembership: true,
      embedded: true,
    );
    expect(errors, isEmpty);
    expect(
      find.text(
        'Za dogodek uporabimo le lokacijo izbrane institucije (Kubus Gallery). '
        'Dogodek bo shranjen v tvojem računu.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('bo pripadal'), findsNothing);
    expect(_visibleTexts(tester).where(_ownershipClaim.hasMatch), isEmpty);
  });
}
