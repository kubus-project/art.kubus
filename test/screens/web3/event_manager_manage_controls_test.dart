import 'dart:convert';

import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/screens/web3/institution/event_manager.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/glass_components.dart';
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
        'data': {'events': events, 'mine': true},
      }),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }));
  final provider = EventsProvider();
  addTearDown(provider.dispose);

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

/// Opens the options panel for an event row.
Future<void> _openOptions(WidgetTester tester, String eventId) async {
  await tester.tap(find.byKey(Key('event-manager-more-$eventId')));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  expect(find.byKey(const ValueKey<String>('kubus_sheet')), findsOneWidget);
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
    ('an hour ago', const Duration(hours: -1), 'On now'),
    ('last week', const Duration(days: -7), 'Done'),
  ]) {
    testWidgets('an event without an end that starts $name is $label',
        (tester) async {
      await _pump(
        tester,
        signedInProfile: _profile(),
        events: [open('Night walk', startsIn)],
      );
      await tester.tap(find.text('All').first);
      await tester.pump();
      final status = tester.widget<Text>(
        find.byKey(const Key('event-manager-status-Night walk')),
      );
      expect(status.data, label);
      final count = tester.widget<Text>(
        find.byKey(const Key('event-manager-count-on-now')),
      );
      expect(count.data, label == 'On now' ? '1' : '0');
    });
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().resetCredentialStoreForTesting(
      store: AuthCredentialStore(web: true),
    );
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('edit shows only on events the signed-in account hosts',
      (tester) async {
    await _pump(
      tester,
      signedInProfile: _profile(),
      // The managed response sends no myRole for the hosted event.
      events: [
        _event('e-own', 'Own opening', hostId: _ownAccount),
        _event('e-other', 'Other opening', hostId: _otherAccount),
      ],
    );

    expect(find.text('Own opening'), findsOneWidget);
    expect(find.text('Other opening'), findsOneWidget);
    await tester.tap(find.byKey(const Key('event-manager-more-e-own')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    final more = tester.widget<IconButton>(
      find.byKey(const Key('event-manager-more-e-own')),
    );
    expect(
      more.tooltip,
      'More: Edit, View details, Share, Create exhibition for this event, Delete',
    );
    final actionY = [
      'Edit',
      'View details',
      'Share',
      'Create exhibition for this event',
      'Delete',
    ].map((label) => tester.getTopLeft(find.text(label)).dy).toList();
    expect(actionY, orderedEquals([...actionY]..sort()));

    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('event-manager-more-e-other')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete'), findsNothing);
  });

  testWidgets('event actions open as family option rows', (tester) async {
    await _pump(
      tester,
      signedInProfile: _profile(),
      events: [_event('e-own', 'Own opening', hostId: _ownAccount)],
    );

    await _openOptions(tester, 'e-own');

    final rows = tester.widgetList<KubusOptionRow>(
      find.byType(KubusOptionRow),
    );
    expect(
      rows.map((row) => row.label),
      [
        'Edit',
        'View details',
        'Share',
        'Create exhibition for this event',
        'Delete',
      ],
    );
    expect(rows.last.destructive, isTrue);
  });

  testWidgets('deleting an event asks in the family alert dialog',
      (tester) async {
    await _pump(
      tester,
      signedInProfile: _profile(),
      events: [_event('e-own', 'Own opening', hostId: _ownAccount)],
    );

    await _openOptions(tester, 'e-own');
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.byType(KubusAlertDialog), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Delete'), findsOneWidget);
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

    await _openOptions(tester, 'e-other');
    expect(find.text('Delete'), findsNothing);
    expect(find.text('Edit'), findsNothing);

    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(seconds: 1));

    await _openOptions(tester, 'e-own');
    expect(find.text('Delete'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pump();
    expect(find.text('Delete event'), findsOneWidget);
    expect(find.byType(KubusAlertDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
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

    expect(find.text('Own opening'), findsNothing);
    expect(find.byTooltip('More'), findsNothing);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete'), findsNothing);
  });

  testWidgets(
      'a server-granted role opens another host event as far as it goes',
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

    await _openOptions(tester, 'e-editor');
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);

    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(seconds: 1));
    await _openOptions(tester, 'e-viewer');
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete'), findsNothing);
  });
}
