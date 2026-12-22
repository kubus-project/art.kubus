import 'dart:async';

import 'package:art_kubus/services/guest_session_service.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:art_kubus/services/telemetry/telemetry_config.dart';
import 'package:art_kubus/services/telemetry/telemetry_event.dart';
import 'package:art_kubus/services/telemetry/telemetry_event_queue.dart';
import 'package:art_kubus/services/telemetry/telemetry_sender.dart';
import 'package:art_kubus/services/telemetry/telemetry_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

/// Regression for 2026-11-05. Once optional analytics became an explicit
/// opt-in, a visitor who accepted after landing produced nothing until the next
/// navigation and never any campaign attribution. A grant now starts the
/// consented session from the current state, and only from it.
class _Sender implements TelemetrySender {
  final batches = <List<AppTelemetryEvent>>[];
  @override
  Future<TelemetrySendResult> sendBatch(List<AppTelemetryEvent> events) async {
    batches.add(List.of(events));
    return TelemetrySendResult.ok();
  }
}

/// Holds the first removal of a stored value, as slow storage does.
class _SlowRemoval extends InMemorySharedPreferencesStore {
  _SlowRemoval() : super.empty();
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<bool> remove(String key) async {
    if (!started.isCompleted) {
      started.complete();
      await release.future;
    }
    return super.remove(key);
  }
}

class _HeldQueue extends InMemoryTelemetryEventQueue {
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<void> init() async {
    if (!started.isCompleted) started.complete();
    await release.future;
  }
}

Future<void> settle() async {
  for (var i = 0; i < 60; i += 1) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final consent = OptionalAnalyticsConsent.instance;

  setUp(() async {
    await consent.resetForTesting();
    SharedPreferences.setMockInitialValues({});
    GuestSessionService.resetLaunchSnapshotForTest();
  });

  Future<(TelemetryService, InMemoryTelemetryEventQueue)> service() async {
    final queue = InMemoryTelemetryEventQueue();
    final svc = TelemetryService.createForTest(
        queue: queue, sender: _Sender(), analyticsEnabledByBuildFlag: true);
    addTearDown(svc.dispose);
    await svc.ensureInitialized();
    return (svc, queue);
  }

  Future<List<AppTelemetryEvent>> queued(InMemoryTelemetryEventQueue q) =>
      q.peekBatch(500);

  test('before a choice nothing is recorded, not even the screen on display',
      () async {
    final (svc, queue) = await service();
    svc.setActiveScreen(screenName: 'Explore', screenRoute: '/map');
    await svc.trackAppEntry();
    await settle();
    expect(await queue.count(), 0);
    expect(svc.optionalCollectionPossible, isTrue);
  });

  test('a grant after landing emits the app entry and the screen on display',
      () async {
    final (svc, queue) = await service();
    svc.setActiveScreen(screenName: 'Explore', screenRoute: '/map');
    await settle();
    expect(await queue.count(), 0);

    await consent.setGranted(true);
    await settle();

    final events = await queued(queue);
    final types = events.map((e) => e.eventType).toList();
    expect(
        types.where((t) => t == AppTelemetryEventTypes.appEntry), hasLength(1));
    final views =
        events.where((e) => e.eventType == AppTelemetryEventTypes.screenView);
    expect(views, hasLength(1));
    expect(views.single.metadata['screen_name'], 'Explore');
    // One consented session, created after the grant.
    expect(events.map((e) => e.sessionId).toSet(), hasLength(1));
  });

  test(
      'a route reached before the choice (web /register landing) is the screen '
      'the grant starts from: screen_view and signup_view', () async {
    final (svc, queue) = await service();
    svc.notifyRoute(MaterialPageRoute<void>(
      settings: const RouteSettings(
          name: '/register?utm_source=instagram&utm_campaign=nov-launch'),
      builder: (_) => const SizedBox.shrink(),
    ));
    await settle();
    expect(await queue.count(), 0);
    await consent.setGranted(true);
    await settle();
    final types = (await queued(queue)).map((e) => e.eventType).toList();
    expect(types, contains(AppTelemetryEventTypes.appEntry));
    expect(types, contains(AppTelemetryEventTypes.screenView));
    expect(types, contains(AppTelemetryEventTypes.signUpView));
    final view = (await queued(queue))
        .firstWhere((e) => e.eventType == AppTelemetryEventTypes.screenView);
    // path only: the query is never a screen dimension
    expect(view.metadata['screen_route'], '/register');
  });

  test('a later navigation is ordinary measurement; the entry is not repeated',
      () async {
    final (svc, queue) = await service();
    svc.setActiveScreen(screenName: 'Explore', screenRoute: '/map');
    await settle();
    await consent.setGranted(true);
    await settle();
    svc.setActiveScreen(screenName: 'Artwork', screenRoute: '/artwork/1');
    await settle();
    await svc.trackAppEntry();
    await settle();
    final types = (await queued(queue)).map((e) => e.eventType).toList();
    expect(
        types.where((t) => t == AppTelemetryEventTypes.appEntry), hasLength(1));
    expect(types.where((t) => t == AppTelemetryEventTypes.screenView),
        hasLength(2));
  });

  test('withdrawal stops everything, including the queued consented events',
      () async {
    final (svc, queue) = await service();
    svc.setActiveScreen(screenName: 'Explore', screenRoute: '/map');
    await settle();
    await consent.setGranted(true);
    await settle();
    expect(await queue.count(), greaterThan(0));
    await consent.setGranted(false);
    await settle();
    expect(await queue.count(), 0);
    svc.setActiveScreen(screenName: 'Artwork', screenRoute: '/artwork/1');
    await svc.trackAppEntry();
    await settle();
    expect(await queue.count(), 0);
  });

  test(
      'a returning visitor who had consented is measured from launch as before',
      () async {
    SharedPreferences.setMockInitialValues({
      OptionalAnalyticsConsent.prefsKey:
          '{"v":2,"granted":true,"revision":"recorded-earlier"}',
    });
    final (svc, queue) = await service();
    await svc.trackAppEntry();
    await settle();
    final types = (await queued(queue)).map((e) => e.eventType).toList();
    expect(
        types.where((t) => t == AppTelemetryEventTypes.appEntry), hasLength(1));
  });

  group('launch attribution requires consent at launch', () {
    final campaign = Uri.parse(
        'https://app.kubus.site/register?utm_source=instagram&utm_medium=paid'
        '&utm_campaign=nov-launch&utm_content=reel-a&fbclid=x');

    test('granting after landing does not backfill the current entry',
        () async {
      GuestSessionService.snapshotLaunchUrl(override: campaign);
      final (svc, queue) = await service();
      await GuestSessionService.captureFromLaunchUrl();
      GuestSessionService.currentEntryUrlOverrideForTesting = Uri.parse(
        'https://app.kubus.site/register',
      );
      await consent.setGranted(true);
      await settle();
      await svc.refreshEntryAttribution();
      svc.setActiveScreen(screenName: 'Register', screenRoute: '/register');
      await settle();
      final prefs = await SharedPreferences.getInstance();
      expect(GuestSessionService.entryUtmSync(prefs), isEmpty);
      expect(GuestSessionService.entryRouteSync(prefs), isNull);
      for (final event in await queued(queue)) {
        expect(event.metadata['utm_campaign'], isNull);
        expect(event.metadata['utm_source'], isNull);
        expect(event.metadata['entry_route'], isNull);
      }
    });

    test(
        'a fresh grant reads current web tags for app_entry without reusing the frozen URL',
        () async {
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.parse(
          'https://app.kubus.site/register?utm_source=old&'
          'utm_campaign=pre-consent',
        ),
      );
      final (svc, queue) = await service();
      expect(svc.currentSessionId, isNull);
      await GuestSessionService.captureFromLaunchUrl();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('kubus_entry_utm_utm_campaign'), isNull);

      GuestSessionService.currentEntryUrlOverrideForTesting = Uri.parse(
        'https://app.kubus.site/map?utm_source=meta&'
        'utm_campaign=post-consent',
      );
      await consent.setGranted(true);
      await settle();

      final entry = (await queued(queue)).singleWhere(
        (event) => event.eventType == AppTelemetryEventTypes.appEntry,
      );
      expect(entry.metadata['entry_route'], '/map');
      expect(entry.metadata['utm_source'], 'meta');
      expect(entry.metadata['utm_campaign'], 'post-consent');
      expect(prefs.getString('kubus_entry_utm_utm_campaign'), 'post-consent');
    });

    for (final (withdrawn, expected) in <(bool, String?)>[
      (false, 'at-the-grant'),
      (true, null),
    ]) {
      test(
          'a grant while the service is still starting keeps its address '
          '(withdrawn again: $withdrawn)', () async {
        final queue = _HeldQueue();
        final svc = TelemetryService.createForTest(
            queue: queue, sender: _Sender(), analyticsEnabledByBuildFlag: true);
        addTearDown(svc.dispose);
        final starting = svc.ensureInitialized();
        await queue.started.future;

        GuestSessionService.currentEntryUrlOverrideForTesting = Uri.parse(
            'https://app.kubus.site/register?utm_campaign=at-the-grant');
        await consent.setGranted(true);
        if (withdrawn) await consent.setGranted(false);
        GuestSessionService.currentEntryUrlOverrideForTesting =
            Uri.parse('https://app.kubus.site/map?utm_campaign=later');
        queue.release.complete();
        await starting;
        await svc.trackAppEntry();
        await settle();

        final entries = (await queue.peekBatch(500)).where(
            (event) => event.eventType == AppTelemetryEventTypes.appEntry);
        if (expected == null) {
          expect(entries, isEmpty);
        } else {
          expect(entries.single.metadata['utm_campaign'], expected);
          expect(entries.single.metadata['entry_route'], '/register');
        }
      });
    }

    test('an address read under a withdrawn grant is not kept by the next one',
        () async {
      final store = _SlowRemoval();
      SharedPreferencesStorePlatform.instance = store;
      SharedPreferences.resetStatic();
      await consent.setGranted(true);
      final first = GuestSessionService.captureAttributionAtConsent(
        currentUrl: Uri.parse('https://app.kubus.site/map?utm_campaign=first'),
      );
      await store.started.future;
      await consent.setGranted(false);
      await consent.setGranted(true);
      final second = GuestSessionService.captureAttributionAtConsent(
        currentUrl:
            Uri.parse('https://app.kubus.site/register?utm_campaign=second'),
      );
      store.release.complete();

      expect(await first, isEmpty);
      expect((await second)['utm_campaign'], 'second');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('kubus_entry_utm_utm_campaign'), 'second');
      expect(prefs.getString(GuestSessionService.entryRouteKey), '/register');
    });

    for (final (atGrant, expected) in <(String, String?)>[
      ('/register?utm_source=meta&utm_campaign=at-the-grant', 'at-the-grant'),
      ('/register', null),
    ]) {
      test(
          'an address that changes while the grant is settling is not the entry '
          '(${expected ?? 'no campaign'})', () async {
        final (_, queue) = await service();
        GuestSessionService.currentEntryUrlOverrideForTesting =
            Uri.parse('https://app.kubus.site$atGrant');
        final session = consent.setGranted(true);
        // The grant is announced, its clean-up and storage still wait.
        void moveOn() {
          if (!consent.granted) return;
          scheduleMicrotask(() {
            GuestSessionService.currentEntryUrlOverrideForTesting = Uri.parse(
              'https://app.kubus.site/map?utm_source=later&'
              'utm_campaign=after-the-grant',
            );
          });
        }

        consent.addListener(moveOn);
        addTearDown(() => consent.removeListener(moveOn));
        await session;
        await settle();

        final entry = (await queued(queue)).singleWhere(
          (event) => event.eventType == AppTelemetryEventTypes.appEntry,
        );
        expect(entry.metadata['utm_campaign'], expected);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('kubus_entry_utm_utm_campaign'), expected);
      });
    }
  });

  test('the prompt is pointless (and hidden) when the build disables analytics',
      () async {
    final queue = InMemoryTelemetryEventQueue();
    final svc = TelemetryService.createForTest(
        queue: queue, sender: _Sender(), analyticsEnabledByBuildFlag: false);
    addTearDown(svc.dispose);
    await svc.ensureInitialized();
    expect(svc.optionalCollectionPossible, isFalse);
    await consent.setGranted(true);
    await settle();
    expect(await queue.count(), 0);
  });

  test('keys used here are the stored attribution contract', () {
    expect(
        GuestSessionService.utmKeys,
        containsAll(
            ['utm_source', 'utm_medium', 'utm_campaign', 'utm_content']));
    expect(AppTelemetryConfig.sessionIdPrefsKey, isNotEmpty);
  });
}
