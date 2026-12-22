import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/guest_session_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/services/telemetry/kubus_client_context.dart';
import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:art_kubus/services/telemetry/telemetry_config.dart';
import 'package:art_kubus/services/telemetry/telemetry_event_queue.dart';
import 'package:art_kubus/services/telemetry/telemetry_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _accountUserId = '51b2c3d4-e5f6-4789-8a01-23456789abcd';

String _syntheticTokenForActor(String actor) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode(<String, Object>{
        'id': actor,
        'exp': 2100000000,
      })))
      .replaceAll('=', '');
  return 'e30.$payload.synthetic';
}

Widget _postAuthHarness(Widget child) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<WalletProvider>(
        create: (_) => WalletProvider(deferInit: true),
      ),
      ChangeNotifierProvider<ProfileProvider>(create: (_) => ProfileProvider()),
      ChangeNotifierProvider<SavedItemsProvider>(
        create: (_) => SavedItemsProvider(),
      ),
      ChangeNotifierProvider<SecurityGateProvider>(
        create: (_) => SecurityGateProvider(),
      ),
      ChangeNotifierProvider<ChatProvider>(create: (_) => ChatProvider()),
    ],
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

Future<void> _persistQueueAtFakeTime(WidgetTester tester) async {
  // SharedPreferencesTelemetryEventQueue persists on its 250 ms timer.
  await tester.pump(const Duration(milliseconds: 251));
  await tester.pump();
}

Future<void> _waitForAccountActivationPersistence({
  required WidgetTester tester,
  required SharedPreferences prefs,
}) async {
  for (var attempt = 0; attempt < 20; attempt += 1) {
    await tester.pump(const Duration(milliseconds: 251));
    await tester.pump();
    final persisted = await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await prefs.reload();
      final events =
          await SharedPreferencesTelemetryEventQueue().peekBatch(200);
      return events.any(
        (event) => event.eventType == 'account_session_created',
      );
    });
    if (persisted == true) return;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final consent = OptionalAnalyticsConsent.instance;

  setUp(() async {
    await consent.resetForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    GuestSessionService.resetLaunchSnapshotForTest();
    KubusClientContext.instance.setEnabled(false);
  });

  tearDown(() {
    GuestSessionService.resetLaunchSnapshotForTest();
    KubusClientContext.instance.setEnabled(false);
  });

  testWidgets(
    'persists account activation under the post-auth actor and session',
    (tester) async {
      final api = BackendApiService();
      api.setAuthTokenForTesting(null);
      api.setHttpClient(
        MockClient((_) async => http.Response(
              jsonEncode(<String, Object?>{
                'success': true,
                'data': <String, Object?>{},
              }),
              200,
              headers: const <String, String>{
                'content-type': 'application/json',
              },
            )),
      );
      addTearDown(() {
        api.setHttpClient(createPlatformHttpClient());
        api.setAuthTokenForTesting(null);
      });

      await consent.setGranted(true);
      final prefs = await SharedPreferences.getInstance();
      final campaign = Uri.parse(
        'https://app.kubus.site/register?utm_source=search'
        '&utm_medium=organic&utm_campaign=actor-transition-proof',
      );
      GuestSessionService.snapshotLaunchUrl(override: campaign);
      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

      final telemetry = TelemetryService();
      addTearDown(telemetry.dispose);
      await telemetry.ensureInitialized();
      final guestSessionId = telemetry.currentSessionId;
      expect(guestSessionId, isNotNull);

      await telemetry.trackAppEntry();
      await _persistQueueAtFakeTime(tester);
      final guestEvents =
          await SharedPreferencesTelemetryEventQueue().peekBatch(200);
      final guestEntry = guestEvents.singleWhere(
        (event) => event.eventType == 'app_entry',
      );
      expect(guestEntry.actorUserId, isNull);
      expect(guestEntry.sessionId, guestSessionId);
      expect(
        guestEntry.metadata['utm_campaign'],
        'actor-transition-proof',
      );

      late BuildContext context;
      await tester.pumpWidget(_postAuthHarness(
        Builder(
          builder: (value) {
            context = value;
            return const SizedBox.shrink();
          },
        ),
      ));

      late PostAuthResult result;
      api.setAuthTokenForTesting(_syntheticTokenForActor(_accountUserId));
      expect(api.getCurrentAuthTokenClaims()?['id'], _accountUserId);
      await tester.runAsync(() async {
        result = await PostAuthCoordinator().complete(
          context: context,
          origin: AuthOrigin.emailPassword,
          payload: <String, dynamic>{
            'isNewUser': false,
            'data': <String, dynamic>{
              'user': <String, dynamic>{'id': _accountUserId},
            },
          },
          onStageChanged: (_) {},
        );
      });
      expect(result.completed, isTrue);
      await tester.pump();
      await _waitForAccountActivationPersistence(tester: tester, prefs: prefs);

      final accountSessionId = telemetry.currentSessionId;
      expect(accountSessionId, isNotNull);
      expect(accountSessionId, isNot(guestSessionId));

      // Read through a fresh queue instance so this assertion covers the
      // persisted record and its actor scope, not only the service's memory.
      final accountEvents =
          await SharedPreferencesTelemetryEventQueue().peekBatch(200);
      final activation = accountEvents.singleWhere(
        (event) => event.eventType == 'account_session_created',
      );
      expect(activation.actorUserId, _accountUserId);
      expect(activation.sessionId, accountSessionId);
      expect(
        prefs.getString(
          '${AppTelemetryConfig.queuePrefsKey}_scope',
        ),
        '$_accountUserId:${prefs.getString(OptionalAnalyticsConsent.prefsKey)}',
      );
      for (final event in accountEvents) {
        expect(event.actorUserId, _accountUserId);
        expect(event.sessionId, accountSessionId);
        expect(
          event.metadata.keys.where((key) => key.startsWith('utm_')),
          isEmpty,
        );
        expect(event.metadata['entry_route'], isNull);
        expect(event.metadata['guest'], isNull);
      }
      expect(GuestSessionService.entryUtmSync(prefs), isEmpty);
      expect(GuestSessionService.entryRouteSync(prefs), isNull);

      // A withdrawal denies the account activation path as well.
      await tester.runAsync(() async {
        await consent.setGranted(false);
      });
      await tester.pump();
      expect(telemetry.currentSessionId, isNull);
      await tester.runAsync(() async {
        await telemetry.trackAccountSessionCreated(
          method: 'email',
          isNewAccount: false,
        );
      });
      await _persistQueueAtFakeTime(tester);
      expect(
        await SharedPreferencesTelemetryEventQueue().peekBatch(200),
        isEmpty,
      );
    },
    // Runs in its own CI step with --dart-define=ANALYTICS_APP_ENABLED=true.
    skip: !AppConfig.enableAnalytics,
  );
}
