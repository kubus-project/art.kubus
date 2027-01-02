import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:art_kubus/services/telemetry/kubus_client_context.dart';
import 'package:art_kubus/services/telemetry/telemetry_config.dart';
import 'package:art_kubus/services/telemetry/telemetry_event.dart';
import 'package:art_kubus/services/telemetry/telemetry_event_queue.dart';
import 'package:art_kubus/services/telemetry/telemetry_sender.dart';
import 'package:art_kubus/services/telemetry/telemetry_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeTelemetrySender implements TelemetrySender {
  FakeTelemetrySender(this._results);

  final List<TelemetrySendResult> _results;
  int calls = 0;
  final List<List<AppTelemetryEvent>> batches = <List<AppTelemetryEvent>>[];

  @override
  Future<TelemetrySendResult> sendBatch(List<AppTelemetryEvent> events) async {
    calls += 1;
    batches.add(List<AppTelemetryEvent>.from(events));
    if (calls <= _results.length) return _results[calls - 1];
    return TelemetrySendResult.ok();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await OptionalAnalyticsConsent.instance.resetForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{
      OptionalAnalyticsConsent.prefsKey:
          '{"v":2,"granted":true,"revision":"fixture"}',
    });
    KubusClientContext.instance.setEnabled(false);
  });

  tearDown(() {
    KubusClientContext.instance.setEnabled(false);
  });

  test('once-per-session events are not repeated after a reload', () async {
    final firstQueue = InMemoryTelemetryEventQueue();
    final first = TelemetryService.createForTest(
      queue: firstQueue,
      sender: FakeTelemetrySender(<TelemetrySendResult>[]),
    );
    await first.ensureInitialized();
    await first.trackAppEntry();
    await first.trackMapEngaged(kind: 'marker_open');
    // Let the fire-and-forget guard persistence finish.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(await firstQueue.count(), 2);
    final sessionId = (await firstQueue.peekBatch(10)).first.sessionId;
    first.dispose();

    // A full page reload builds a new service over the same stored session.
    final secondQueue = InMemoryTelemetryEventQueue();
    final second = TelemetryService.createForTest(
      queue: secondQueue,
      sender: FakeTelemetrySender(<TelemetrySendResult>[]),
    );
    await second.ensureInitialized();
    await second.trackAppEntry();
    await second.trackMapEngaged(kind: 'pan');
    expect(await secondQueue.count(), 0,
        reason: 'the session already recorded app_entry and map_engaged');

    // A different event of the same session still goes through.
    await second.trackEvent(AppTelemetryEventTypes.screenView);
    final batch = await secondQueue.peekBatch(10);
    expect(batch, hasLength(1));
    expect(batch.single.sessionId, sessionId);
    second.dispose();
  });

  test('a rotated session records its entry again', () async {
    final queue = InMemoryTelemetryEventQueue();
    final svc = TelemetryService.createForTest(
      queue: queue,
      sender: FakeTelemetrySender(<TelemetrySendResult>[]),
    );
    await svc.ensureInitialized();
    await svc.trackAppEntry();
    await svc.rotateSession();
    await svc.trackAppEntry();
    expect(await queue.count(), 1,
        reason: 'rotation discards the previous identity/session queue');
    svc.dispose();
  });

  test('TelemetryService queues allowed events', () async {
    final queue = InMemoryTelemetryEventQueue();
    final sender =
        FakeTelemetrySender(<TelemetrySendResult>[TelemetrySendResult.ok()]);
    final svc = TelemetryService.createForTest(queue: queue, sender: sender);

    await svc.ensureInitialized();
    await svc.trackEvent(AppTelemetryEventTypes.screenView);

    expect(await queue.count(), 1);
    final batch = await queue.peekBatch(10);
    expect(batch, hasLength(1));
    expect(batch.first.eventType, AppTelemetryEventTypes.screenView);
    expect(batch.first.sessionId, isNotEmpty);
    expect(batch.first.metadata['property'], AppTelemetryConfig.property);
    expect(batch.first.metadata['screen_name'], isNotEmpty);
    expect(batch.first.metadata['platform'], isNotEmpty);
    expect(batch.first.metadata['env'], isNotEmpty);

    // Avoid leaving timers running across tests.
    svc.dispose();
  });

  test('activation and auth failures retain event names and payloads',
      () async {
    final queue = InMemoryTelemetryEventQueue();
    final svc = TelemetryService.createForTest(
      queue: queue,
      sender: FakeTelemetrySender(<TelemetrySendResult>[]),
    );

    await svc.trackProtectedActionClicked(
      actionType: 'save',
      targetType: 'artwork',
      sourceScreen: 'profile',
    );
    await svc.trackProtectedActionClicked(
      actionType: 'save',
      targetType: 'artwork',
      sourceScreen: 'profile',
    );
    await svc.trackAuthGateViewed(
      actionType: 'save',
      targetType: 'artwork',
      sourceScreen: 'profile',
    );
    await svc.trackAuthGateViewed(
      actionType: 'save',
      targetType: 'artwork',
      sourceScreen: 'other',
    );
    await svc.trackAuthGateViewed(
      actionType: 'save',
      targetType: 'event',
      sourceScreen: 'profile',
    );
    await svc.trackAuthGateViewed(actionType: '', targetType: '');
    await svc.trackAuthGateDismissed(
      actionType: 'save',
      targetType: 'artwork',
    );
    await svc.trackSignInFailure(method: 'm' * 40, errorClass: 'E' * 70);
    await svc.trackSignUpFailure(method: 'email', errorClass: 'invalid');

    final events = await queue.peekBatch(20);
    expect(
      events.map((event) => event.eventType),
      <String>[
        AppTelemetryEventTypes.protectedActionClicked,
        AppTelemetryEventTypes.protectedActionClicked,
        // The same action on the same kind of thing counts once, whatever page.
        AppTelemetryEventTypes.authGateViewed,
        AppTelemetryEventTypes.authGateViewed,
        AppTelemetryEventTypes.authGateViewed,
        AppTelemetryEventTypes.authGateDismissed,
        AppTelemetryEventTypes.signInFailure,
        AppTelemetryEventTypes.signUpFailure,
      ],
    );
    expect(events[0].metadata['action_type'], 'save');
    expect(events[0].metadata['target_type'], 'artwork');
    expect(events[0].metadata['source_screen'], 'profile');
    expect(events[2].metadata['source_screen'], 'profile');
    expect(events[3].metadata['target_type'], 'event');
    expect(events[4].metadata['source_screen'], isNull);
    expect(events[6].metadata['method'], 'm' * 32);
    expect(events[6].metadata['error_class'], 'E' * 64);
    expect(events[6].metadata['success'], isFalse);
    expect(events[7].metadata['method'], 'email');
    expect(events[7].metadata['error_class'], 'invalid');

    svc.dispose();
  });

  testWidgets('TelemetryService backs off then retries flush', (tester) async {
    final queue = InMemoryTelemetryEventQueue();
    final sender = FakeTelemetrySender(<TelemetrySendResult>[
      TelemetrySendResult.retry(
          retryAfter: const Duration(seconds: 5), statusCode: 429),
      TelemetrySendResult.ok(),
    ]);
    final svc = TelemetryService.createForTest(queue: queue, sender: sender);

    await svc.ensureInitialized();
    await svc.trackEvent(
      AppTelemetryEventTypes.signInAttempt,
      extra: const <String, Object?>{'method': 'email', 'success': false},
    );

    await svc.flushNow();
    expect(sender.calls, 1);
    expect(await queue.count(), 1);

    // Backoff should prevent immediate retry.
    await svc.flushNow();
    expect(sender.calls, 1);

    // Wait for Retry-After to elapse and let the scheduled timer flush.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();

    expect(sender.calls, 2);
    expect(await queue.count(), 0);

    // Avoid leaving timers running across tests.
    svc.dispose();
  });
}
