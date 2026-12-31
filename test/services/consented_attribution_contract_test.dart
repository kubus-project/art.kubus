import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/introduction_journey.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/guest_session_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/services/telemetry/kubus_client_context.dart';
import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:art_kubus/services/telemetry/telemetry_event.dart';
import 'package:art_kubus/services/telemetry/telemetry_event_queue.dart';
import 'package:art_kubus/services/telemetry/telemetry_sender.dart';
import 'package:art_kubus/services/telemetry/telemetry_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _taggedRegistration = Uri.parse(
  'https://app.kubus.site/register?utm_source=instagram&utm_medium=paid'
  '&utm_campaign=nov-launch&utm_content=reel-a&fbclid=x',
);

const _accountUserId = '51b2c3d4-e5f6-4789-8a01-23456789abcd';

class _NoopSender implements TelemetrySender {
  @override
  Future<TelemetrySendResult> sendBatch(List<AppTelemetryEvent> events) async =>
      TelemetrySendResult.ok();
}

class _ReadyAuthRedirectController extends AuthRedirectController {
  const _ReadyAuthRedirectController();

  @override
  Future<PostAuthRedirectResult> resolvePostAuthRedirect({
    required SharedPreferences prefs,
    required Map<String, dynamic> payload,
    required bool hasHydratedProfile,
    required bool hasUsableProfile,
    bool accountUnknown = false,
    required bool requiresWalletBackup,
    String? walletAddress,
    String? userId,
    String? redirectRoute,
    Object? redirectArguments,
    String? heuristicNextStepId,
    String? persona,
    bool removeAuthStack = true,
    AuthOrigin origin = AuthOrigin.emailPassword,
    bool requiresWalletSetup = false,
    bool hasKeptAction = false,
    bool? emailConfirmed,
    IntroductionApprovalStatus? approvalStatus,
    bool registrationOpenedFromSignIn = false,
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
  }) async {
    return const PostAuthRedirectResult(
      state: PostAuthRouteState.ready,
      routeName: '/main',
      completionRoute: '/main',
    );
  }
}

Widget _postAuthHarness({
  required PendingActionProvider pendingActionProvider,
  required Widget child,
}) {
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
      ChangeNotifierProvider<PendingActionProvider>.value(
        value: pendingActionProvider,
      ),
    ],
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

Future<void> _waitForQueuePersistence(WidgetTester tester) async {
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
      final eventTypes = events.map((event) => event.eventType).toSet();
      return eventTypes.containsAll(<String>[
        'account_session_created',
        'signup_success',
      ]);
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

  Future<(TelemetryService, InMemoryTelemetryEventQueue)> service() async {
    final queue = InMemoryTelemetryEventQueue();
    final telemetry = TelemetryService.createForTest(
      queue: queue,
      sender: _NoopSender(),
    );
    addTearDown(telemetry.dispose);
    await telemetry.ensureInitialized();
    return (telemetry, queue);
  }

  Future<List<AppTelemetryEvent>> queued(InMemoryTelemetryEventQueue queue) =>
      queue.peekBatch(500);

  Future<void> settle() async {
    for (var i = 0; i < 60; i += 1) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  group('campaign attribution at the moment of consent', () {
    test(
      'is read from the current address only once the visitor has accepted',
      () async {
        await service();
        await GuestSessionService.captureAttributionAtConsent(
          currentUrl: _taggedRegistration,
        );
        final prefs = await SharedPreferences.getInstance();
        expect(GuestSessionService.entryUtmSync(prefs), isEmpty);

        await consent.setGranted(true);
        await settle();
        await GuestSessionService.captureAttributionAtConsent(
          currentUrl: _taggedRegistration,
        );
        final utm = GuestSessionService.entryUtmSync(prefs);
        expect(utm['utm_source'], 'instagram');
        expect(utm['utm_medium'], 'paid');
        expect(utm['utm_campaign'], 'nov-launch');
        expect(utm['utm_content'], 'reel-a');
        expect(GuestSessionService.entryRouteSync(prefs), '/register');
      },
    );

    test('the campaign reaches the consented events', () async {
      final (telemetry, queue) = await service();
      await consent.setGranted(true);
      await settle();
      await GuestSessionService.captureAttributionAtConsent(
        currentUrl: _taggedRegistration,
      );
      await telemetry.refreshEntryAttribution();
      telemetry.setActiveScreen(
        screenName: 'Register',
        screenRoute: '/register',
      );
      await settle();
      final view = (await queued(queue)).lastWhere(
        (event) => event.eventType == 'screen_view',
      );
      expect(view.metadata['utm_campaign'], 'nov-launch');
      expect(view.metadata['entry_route'], '/register');
    });
  });

  test('a frozen pre-consent registration campaign is never backfilled',
      () async {
    GuestSessionService.snapshotLaunchUrl(override: _taggedRegistration);
    final (telemetry, queue) = await service();
    await GuestSessionService.captureFromLaunchUrl();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('kubus_entry_utm_utm_campaign'), isNull);

    await consent.setGranted(true);
    await settle();
    await GuestSessionService.captureAttributionAtConsent(
      currentUrl: Uri.parse('https://app.kubus.site/register'),
      prefs: prefs,
    );
    await telemetry.refreshEntryAttribution(prefs: prefs);
    telemetry.setActiveScreen(
      screenName: 'Register',
      screenRoute: '/register',
    );
    await settle();

    expect(GuestSessionService.entryUtmSync(prefs), isEmpty);
    expect(GuestSessionService.entryRouteSync(prefs), isNull);
    for (final event in await queued(queue)) {
      expect(event.metadata['utm_campaign'], isNull);
      expect(event.metadata['utm_source'], isNull);
      expect(event.metadata['entry_route'], isNull);
    }
  });

  test('a previously stored grant permits a tagged registration launch',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      OptionalAnalyticsConsent.prefsKey:
          '{"v":2,"granted":true,"revision":"stored-before-launch"}',
    });
    await consent.refresh();
    GuestSessionService.snapshotLaunchUrl(override: _taggedRegistration);
    final prefs = await SharedPreferences.getInstance();
    await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

    final (telemetry, queue) = await service();
    await telemetry.trackAppEntry();
    final entry = (await queued(queue)).singleWhere(
      (event) => event.eventType == 'app_entry',
    );

    expect(entry.metadata['utm_source'], 'instagram');
    expect(entry.metadata['utm_campaign'], 'nov-launch');
    expect(entry.metadata['entry_route'], '/register');
  });

  test(
    'a route-only first touch is stamped during capture before its first event',
    () async {
      await consent.setGranted(true);
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.parse('https://app.kubus.site/register'),
      );
      final prefs = await SharedPreferences.getInstance();
      final captureStartedAt = DateTime.now().toUtc();
      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

      expect(GuestSessionService.entryRouteSync(prefs), '/register');
      final capturedAt = GuestSessionService.storedAttributionCapturedAt(prefs);
      expect(
        capturedAt,
        isNotNull,
        reason: 'the route-only touch needs a bounded clock at capture time',
      );
      expect(
        capturedAt!.difference(captureStartedAt).inSeconds.abs(),
        lessThanOrEqualTo(1),
      );

      final (telemetry, queue) = await service();
      await telemetry.trackAppEntry();
      final entry = (await queued(queue)).singleWhere(
        (event) => event.eventType == 'app_entry',
      );
      expect(entry.metadata['entry_route'], '/register');
      expect(
        entry.metadata.keys.where((key) => key.startsWith('utm_')),
        isEmpty,
      );
      expect(capturedAt.isAfter(entry.eventTimeUtc), isFalse);
    },
  );

  test('a campaign touch expires after the seven-day attribution window',
      () async {
    await consent.setGranted(true);
    GuestSessionService.snapshotLaunchUrl(override: _taggedRegistration);
    final prefs = await SharedPreferences.getInstance();
    await GuestSessionService.captureFromLaunchUrl(prefs: prefs);
    final capturedAt = GuestSessionService.storedAttributionCapturedAt(prefs);
    expect(capturedAt, isNotNull);

    GuestSessionService.resetLaunchSnapshotForTest();
    final expiresAt = capturedAt!.add(GuestSessionService.attributionWindow);
    expect(
      GuestSessionService.isStoredAttributionFreshSync(prefs, now: expiresAt),
      isTrue,
      reason: 'the full seven-day window remains attributable',
    );
    final expiredAt = expiresAt.add(const Duration(milliseconds: 1));
    expect(
      GuestSessionService.isStoredAttributionFreshSync(prefs, now: expiredAt),
      isFalse,
    );

    await GuestSessionService.pruneExpiredAttribution(
      prefs: prefs,
      now: expiredAt,
    );
    expect(prefs.getString('kubus_entry_utm_utm_campaign'), isNull);
    expect(prefs.getString(GuestSessionService.entryRouteKey), isNull);
    expect(prefs.getInt(GuestSessionService.attributionCapturedAtKey), isNull);
    expect(prefs.getString('kubus_entry_attribution_scope_v2'), isNull);
  });

  test('withdrawal clears the consent-scoped acquisition touch and queue',
      () async {
    await consent.setGranted(true);
    final prefs = await SharedPreferences.getInstance();
    await GuestSessionService.captureAttributionAtConsent(
      currentUrl: _taggedRegistration,
      prefs: prefs,
    );
    final storedScope = prefs.getString('kubus_entry_attribution_scope_v2');
    expect(storedScope, isNotNull);

    final (telemetry, queue) = await service();
    await telemetry.trackAppEntry();
    expect(await queue.count(), greaterThan(0));

    await consent.setGranted(false);
    await settle();

    expect(await queue.count(), 0);
    expect(GuestSessionService.entryUtmSync(prefs), isEmpty);
    expect(GuestSessionService.entryRouteSync(prefs), isNull);
    expect(prefs.getString('kubus_entry_attribution_scope_v2'), isNull);
    expect(prefs.getString('kubus_entry_utm_utm_campaign'), isNull);
    expect(prefs.getInt(GuestSessionService.attributionCapturedAtKey), isNull);
  });

  testWidgets(
    'post-auth rotates the actor before account events and isolates '
    'guest attribution',
    (tester) async {
      await consent.setGranted(true);
      final prefs = await SharedPreferences.getInstance();
      final campaign = Uri.parse(
        'https://app.kubus.site/register?utm_source=meta'
        '&utm_campaign=auth-boundary-fixture',
      );
      GuestSessionService.snapshotLaunchUrl(override: campaign);
      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);
      expect(
        GuestSessionService.entryUtmSync(prefs)['utm_campaign'],
        'auth-boundary-fixture',
      );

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

      final telemetry = TelemetryService();
      addTearDown(telemetry.dispose);
      await telemetry.ensureInitialized();
      final guestSessionId = telemetry.currentSessionId;
      expect(guestSessionId, isNotNull);
      await telemetry.trackAppEntry();
      await _waitForQueuePersistence(tester);

      final guestQueue = SharedPreferencesTelemetryEventQueue();
      final guestEntry = (await guestQueue.peekBatch(200)).singleWhere(
        (event) => event.eventType == 'app_entry',
      );
      expect(guestEntry.sessionId, guestSessionId);
      expect(guestEntry.metadata['utm_campaign'], 'auth-boundary-fixture');

      final pendingActionProvider = PendingActionProvider();
      addTearDown(pendingActionProvider.dispose);
      late BuildContext context;
      await tester.pumpWidget(_postAuthHarness(
        pendingActionProvider: pendingActionProvider,
        child: Builder(
          builder: (value) {
            context = value;
            return const SizedBox.shrink();
          },
        ),
      ));

      final coordinator = PostAuthCoordinator(
        redirectController: const _ReadyAuthRedirectController(),
      );
      late PostAuthResult result;
      final tokenPayload = base64Url
          .encode(utf8.encode(jsonEncode(<String, Object>{
            'id': _accountUserId,
            'exp': 2100000000,
          })))
          .replaceAll('=', '');
      api.setAuthTokenForTesting('e30.$tokenPayload.synthetic');
      expect(api.getCurrentAuthTokenClaims()?['id'], _accountUserId);
      await tester.runAsync(() async {
        result = await coordinator.complete(
          context: context,
          origin: AuthOrigin.emailPassword,
          payload: <String, dynamic>{
            'isNewUser': true,
            'data': <String, dynamic>{
              'user': <String, dynamic>{'id': _accountUserId},
            },
          },
          onStageChanged: (_) {},
        );
      });
      expect(result.completed, isTrue);
      await _waitForAccountActivationPersistence(tester: tester, prefs: prefs);

      final accountSessionId = telemetry.currentSessionId;
      expect(accountSessionId, isNotNull);
      expect(accountSessionId, isNot(guestSessionId));

      final accountQueue = SharedPreferencesTelemetryEventQueue();
      final events = await accountQueue.peekBatch(200);
      final accountEvents = events
          .where((event) =>
              event.eventType == 'account_session_created' ||
              event.eventType == 'signup_success')
          .toList(growable: false);
      expect(
        accountEvents.map((event) => event.eventType),
        containsAll(<String>['account_session_created', 'signup_success']),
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
    },
    // Runs in its own CI step with --dart-define=ANALYTICS_APP_ENABLED=true.
    skip: !AppConfig.enableAnalytics,
  );
}
