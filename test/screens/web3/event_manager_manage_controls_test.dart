import 'dart:convert';

import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/screens/web3/institution/event_manager.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

const _ownAccount = 'account-own-1';
const _otherAccount = 'account-other-2';

Map<String, Object?> _event(
  String id,
  String title, {
  required String hostId,
  String? myRole,
}) =>
    {
      'id': id,
      'title': title,
      'status': 'published',
      'startsAt': '2099-01-01T10:00:00.000Z',
      'endsAt': '2099-01-01T12:00:00.000Z',
      'host': {'id': hostId, 'username': 'host_$hostId'},
      if (myRole != null) 'myRole': myRole,
    };

UserProfile _profile() => UserProfile(
      id: 'profile-row-own',
      userId: _ownAccount,
      walletAddress: '',
      username: 'own_account',
      displayName: 'Own account',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

Future<void> _pump(
  WidgetTester tester, {
  required List<Map<String, Object?>> events,
  UserProfile? signedInProfile,
}) async {
  BackendApiService().setHttpClient(MockClient((request) async {
    return http.Response(
      jsonEncode({
        'success': true,
        'data': {'events': events},
      }),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }));
  final provider = EventsProvider();
  await provider.loadEvents(refresh: true);
  expect(provider.events, hasLength(events.length));

  // A failing expect under the harness's error collector hangs the test, so
  // the handler is put back before any assertion runs.
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: const Size(390, 1400),
    signedInProfile: signedInProfile,
    extraProviders: [
      ChangeNotifierProvider<EventsProvider>.value(value: provider),
    ],
    child: const Scaffold(body: EventManager()),
  );
  FlutterError.onError = prior;
  expect(errors, isEmpty);
}

/// Opens the options sheet of the [index]th card (the "more" button).
Future<void> _openOptions(WidgetTester tester, int index) async {
  await tester.tap(find.byTooltip('More').at(index));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String at(Duration fromNow) =>
      DateTime.now().add(fromNow).toUtc().toIso8601String();

  Map<String, Object?> open(String title, Duration startsIn) => {
        'id': title,
        'title': title,
        'status': 'published',
        'startsAt': at(startsIn),
        'host': {'id': _ownAccount, 'username': 'host'},
      };

  for (final (name, startsIn, label) in [
    ('next month', const Duration(days: 30), 'Upcoming'),
    ('an hour ago', const Duration(hours: -1), 'Active'),
    ('last week', const Duration(days: -7), 'Completed'),
  ]) {
    testWidgets('an event without an end that starts $name is $label',
        (tester) async {
      await _pump(tester, events: [open('Night walk', startsIn)]);
      // The card's status badge is written in capitals.
      for (final other in ['Upcoming', 'Active', 'Completed']) {
        expect(find.text(other.toUpperCase()),
            other == label ? findsOneWidget : findsNothing,
            reason: other);
      }
      // "Active now" counts it only while it is on.
      expect(find.text('0'),
          label == 'Active' ? findsOneWidget : findsNWidgets(2));
    });
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('edit shows only on events the signed-in account hosts',
      (tester) async {
    await _pump(
      tester,
      signedInProfile: _profile(),
      // The public list is unauthenticated, so the server sends no myRole.
      events: [
        _event('e-own', 'Own opening', hostId: _ownAccount),
        _event('e-other', 'Other opening', hostId: _otherAccount),
      ],
    );

    expect(find.text('Own opening'), findsOneWidget);
    expect(find.text('Other opening'), findsOneWidget);
    expect(find.byTooltip('Edit'), findsOneWidget);

    final editTop = tester.getTopLeft(find.byTooltip('Edit')).dy;
    expect(
        editTop, greaterThan(tester.getTopLeft(find.text('Own opening')).dy));
    expect(editTop, lessThan(tester.getTopLeft(find.text('Other opening')).dy));
  });

  testWidgets('delete is offered only for the event the account hosts',
      (tester) async {
    await _pump(
      tester,
      signedInProfile: _profile(),
      events: [
        _event('e-own', 'Own opening', hostId: _ownAccount),
        _event('e-other', 'Other opening', hostId: _otherAccount),
      ],
    );

    await _openOptions(tester, 1);
    expect(find.text('Delete'), findsNothing);
    expect(find.text('Edit'), findsNothing);

    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(seconds: 1));

    await _openOptions(tester, 0);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('a signed-out visitor can edit or delete nothing',
      (tester) async {
    await _pump(
      tester,
      events: [
        _event('e-own', 'Own opening', hostId: _ownAccount),
        _event('e-other', 'Other opening', hostId: _otherAccount),
      ],
    );

    expect(find.text('Own opening'), findsOneWidget);
    expect(find.byTooltip('Edit'), findsNothing);

    await _openOptions(tester, 0);
    expect(find.text('Delete'), findsNothing);
  });

  testWidgets('a server-granted role still allows managing another host event',
      (tester) async {
    await _pump(
      tester,
      signedInProfile: _profile(),
      events: [
        _event('e-editor', 'Shared opening',
            hostId: _otherAccount, myRole: 'editor'),
        _event('e-viewer', 'Viewer opening',
            hostId: _otherAccount, myRole: 'viewer'),
      ],
    );

    expect(find.byTooltip('Edit'), findsOneWidget);
    await _openOptions(tester, 0);
    expect(find.text('Delete'), findsOneWidget);
  });
}
