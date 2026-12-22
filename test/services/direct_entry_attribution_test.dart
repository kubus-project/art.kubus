import 'dart:async';

import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/providers/platform_deep_link_listener_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/guest_session_service.dart';
import 'package:art_kubus/services/telemetry/browser_privacy_signal.dart';
import 'package:art_kubus/services/telemetry/contribution_type.dart';
import 'package:art_kubus/services/telemetry/kubus_client_context.dart';
import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:art_kubus/services/telemetry/telemetry_event.dart';
import 'package:art_kubus/services/telemetry/telemetry_event_queue.dart';
import 'package:art_kubus/services/telemetry/telemetry_sender.dart';
import 'package:art_kubus/services/telemetry/telemetry_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoopSender implements TelemetrySender {
  @override
  Future<TelemetrySendResult> sendBatch(List<AppTelemetryEvent> events) async =>
      TelemetrySendResult.ok();
}

class _BlockingQueue extends InMemoryTelemetryEventQueue {
  final Completer<void> _ready = Completer<void>();

  @override
  Future<void> init() => _ready.future;

  void release() => _ready.complete();
}

/// Real preferences whose write of one key waits until [release].
class _HeldWritePrefs implements SharedPreferences {
  _HeldWritePrefs(this._inner, this._heldKey);

  final SharedPreferences _inner;
  final String _heldKey;
  final Completer<void> _gate = Completer<void>();
  bool held = false;

  void release() => _gate.complete();

  @override
  Future<bool> setString(String key, String value) async {
    if (key == _heldKey) {
      held = true;
      await _gate.future;
    }
    return _inner.setString(key, value);
  }

  @override
  Future<bool> setInt(String key, int value) => _inner.setInt(key, value);
  @override
  Future<bool> setBool(String key, bool value) => _inner.setBool(key, value);
  @override
  Future<bool> remove(String key) => _inner.remove(key);
  @override
  String? getString(String key) => _inner.getString(key);
  @override
  int? getInt(String key) => _inner.getInt(key);
  @override
  bool? getBool(String key) => _inner.getBool(key);
  @override
  bool containsKey(String key) => _inner.containsKey(key);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _consentPrefs = <String, Object>{
  OptionalAnalyticsConsent.prefsKey:
      '{"v":2,"granted":true,"revision":"direct-entry-fixture"}',
};

/// A direct ad landing: straight on `/register`, no `mode=guest`, no `intent`.
final _directRegisterEntry = Uri.parse(
  'https://app.kubus.site/register'
  '?utm_source=meta'
  '&utm_medium=paid_social'
  '&utm_campaign=open_call_en_aug_2026'
  '&utm_content=carousel_card_4_add_your_art',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    // Campaign attribution is optional analytics: it is captured only for a
    // visitor with durable consent, so the fixture is a consenting visitor.
    await OptionalAnalyticsConsent.instance.resetForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{..._consentPrefs});
    await OptionalAnalyticsConsent.instance.refresh();
    GuestSessionService.resetLaunchSnapshotForTest();
    browserPrivacySignalOverrideForTesting = null;
    KubusClientContext.instance.setEnabled(false);
  });

  tearDown(() async {
    await OptionalAnalyticsConsent.instance.resetForTesting();
    GuestSessionService.resetLaunchSnapshotForTest();
    browserPrivacySignalOverrideForTesting = null;
    AccountIdentity.resetForTesting();
    KubusClientContext.instance.setEnabled(false);
  });

  group('GuestSessionService direct-entry capture', () {
    test(
      'direct registration stays on the auth route while guest discovery wraps the map',
      () {
        expect(ShellRoutes.shouldWrapInitialUri(_directRegisterEntry), isFalse);
        expect(
          ShellRoutes.shouldWrapInitialUri(
            Uri.parse(
              'https://app.kubus.site/map?mode=guest&intent=discover&utm_source=meta',
            ),
          ),
          isTrue,
        );
      },
    );

    test(
      'a direct /register landing persists every UTM and the entry route',
      () async {
        GuestSessionService.snapshotLaunchUrl(
          override: Uri.parse(
            'https://app.kubus.site/register'
            '?utm_source=meta'
            '&utm_medium=paid_social'
            '&utm_campaign=open_call_en_aug_2026'
            '&utm_content=carousel_card_4_add_your_art'
            '&utm_term=street_art',
          ),
        );
        final prefs = await SharedPreferences.getInstance();

        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        expect(GuestSessionService.entryUtmSync(prefs), <String, String>{
          'utm_source': 'meta',
          'utm_medium': 'paid_social',
          'utm_campaign': 'open_call_en_aug_2026',
          'utm_content': 'carousel_card_4_add_your_art',
          'utm_term': 'street_art',
        });
        expect(prefs.getString(GuestSessionService.entryRouteKey), '/register');
        expect(GuestSessionService.entryRouteSync(prefs), '/register');
      },
    );

    test('address-like tags are dropped without removing valid neighbours',
        () async {
      final invalidValues = <String>[
        'person@example.com',
        'person%40example.com',
        'person%2540example.com',
        'https://commons.wikimedia.org/work',
        'paid?owner=Rok',
        'paid&owner=Rok',
        'paid=owner',
        'paid#private',
        'paid/owner',
        r'paid\owner',
        '<private>',
        'paid\u0001tag',
        'https%3A%2F%2Fexample.com%2Fregister%3Fphone%3D15551234567',
        'https%253A%252F%252Fexample.com%252Fregister%253Fphone%253D15551234567',
        'paid%2525252Fowner',
        'paid%3downer',
        'paid%0Atag',
        'paid%C2%80tag',
        'paid%25C2%2580tag',
        'paid%25c2%25259ftag',
        '${List<String>.filled(201, 'x').join()}@private.example',
      ];

      for (final invalid in invalidValues) {
        SharedPreferences.setMockInitialValues(<String, Object>{
          ..._consentPrefs,
        });
        await OptionalAnalyticsConsent.instance.refresh();
        GuestSessionService.resetLaunchSnapshotForTest();
        final prefs = await SharedPreferences.getInstance();
        final url = Uri.https('app.kubus.site', '/register', {
          'utm_source': invalid,
          'utm_medium': 'commons.wikimedia.org',
          'utm_campaign': 'linkedin-owner',
        });
        GuestSessionService.snapshotLaunchUrl(override: url);

        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        const validNeighbours = <String, String>{
          'utm_medium': 'commons.wikimedia.org',
          'utm_campaign': 'linkedin-owner',
        };
        expect(GuestSessionService.entryUtmSync(prefs), validNeighbours,
            reason: 'unsafe tag: $invalid');
        expect(
            GuestSessionService.appEntryMetadataSync(prefs),
            {
              ...validNeighbours,
              'entry_route': '/register',
            },
            reason: 'app_entry must use the same validated snapshot: $invalid');
        expect(
          await GuestSessionService.captureAttributionAtConsent(
            currentUrl: url,
            prefs: prefs,
          ),
          {
            ...validNeighbours,
            'entry_route': '/register',
          },
          reason: 'current consent must use the same validator: $invalid',
        );
      }
    });

    test('a visit with only dropped tags has no campaign attribution',
        () async {
      final prefs = await SharedPreferences.getInstance();
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.https('app.kubus.site', '/register', {
          'utm_source': 'person%2540example.com',
          'utm_campaign': 'https://private.example/path',
        }),
      );

      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

      expect(GuestSessionService.entryUtmSync(prefs), isEmpty);
      expect(prefs.getString('kubus_entry_utm_utm_source'), isNull);
      expect(prefs.getString('kubus_entry_utm_utm_campaign'), isNull);
      expect(GuestSessionService.entryRouteSync(prefs), '/register');
    });

    test('real campaign tag values stay intact', () async {
      const values = <String>[
        'commons.wikimedia.org',
        'linkedin-owner',
        '120210000000000000',
        'Look twice | Ljubljana',
        'Prešeren',
        '100% art',
        'Look%20twice',
      ];

      for (final value in values) {
        SharedPreferences.setMockInitialValues(<String, Object>{
          ..._consentPrefs,
        });
        await OptionalAnalyticsConsent.instance.refresh();
        GuestSessionService.resetLaunchSnapshotForTest();
        final prefs = await SharedPreferences.getInstance();
        GuestSessionService.snapshotLaunchUrl(
          override: Uri.https('app.kubus.site', '/register', {
            'utm_source': '  $value  ',
          }),
        );

        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        expect(
            GuestSessionService.entryUtmSync(prefs),
            {
              'utm_source': value,
            },
            reason: value);
        expect(GuestSessionService.appEntryMetadataSync(prefs)['utm_source'],
            value,
            reason: value);
      }

      SharedPreferences.setMockInitialValues(<String, Object>{
        ..._consentPrefs,
      });
      await OptionalAnalyticsConsent.instance.refresh();
      GuestSessionService.resetLaunchSnapshotForTest();
      final prefs = await SharedPreferences.getInstance();
      final longValue = List<String>.filled(201, 'x').join();
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.https('app.kubus.site', '/register', {
          'utm_source': longValue,
        }),
      );
      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);
      expect(
        GuestSessionService.entryUtmSync(prefs)['utm_source'],
        List<String>.filled(200, 'x').join(),
      );
    });

    test(
        'older stored address-like tags and direct telemetry extras are dropped',
        () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'kubus_entry_attribution_scope_v2',
        '${_consentPrefs[OptionalAnalyticsConsent.prefsKey]}:',
      );
      await prefs.setString(
        'kubus_entry_utm_utm_source',
        'older-owner@example.com',
      );
      expect(GuestSessionService.entryUtmSync(prefs), isEmpty);

      final queue = InMemoryTelemetryEventQueue();
      final service = TelemetryService.createForTest(
        queue: queue,
        sender: _NoopSender(),
      );
      addTearDown(service.dispose);

      await service.trackEvent(
        'screen_view',
        extra: const <String, Object?>{
          'utm_source': 'https://owner@example.com/private',
          'utm_medium': 'paid_social',
        },
      );

      final events = await queue.peekBatch(20);
      expect(events, hasLength(1));
      expect(events.single.metadata, isNot(contains('utm_source')));
      expect(events.single.metadata['utm_medium'], 'paid_social');
    });

    test('a consented bare allowlisted entry persists only its route',
        () async {
      final prefs = await SharedPreferences.getInstance();
      for (final route in <String>[
        '/',
        '/register',
        '/map',
        '/en',
        '/sl',
        '/main',
      ]) {
        GuestSessionService.resetLaunchSnapshotForTest();
        await prefs.clear();
        await prefs.setString(
          OptionalAnalyticsConsent.prefsKey,
          _consentPrefs[OptionalAnalyticsConsent.prefsKey]! as String,
        );
        await OptionalAnalyticsConsent.instance.refresh();
        GuestSessionService.snapshotLaunchUrl(
          override: Uri.parse('https://app.kubus.site$route'),
        );

        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        expect(GuestSessionService.entryRouteSync(prefs), route);
        expect(GuestSessionService.entryUtmSync(prefs), isEmpty);
      }
    });

    test('a bare entry preserves a still-valid earlier campaign touch',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final consentRevision =
          prefs.getString(OptionalAnalyticsConsent.prefsKey);
      await prefs.setString(
        'kubus_entry_attribution_scope_v2',
        '$consentRevision:',
      );
      await prefs.setString(GuestSessionService.entryRouteKey, '/register');
      await prefs.setString('kubus_entry_utm_utm_source', 'old-source');
      await prefs.setString('kubus_entry_utm_utm_campaign', 'old-campaign');
      await prefs.setInt(
        GuestSessionService.attributionCapturedAtKey,
        DateTime.now().toUtc().millisecondsSinceEpoch,
      );
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.parse('https://app.kubus.site/map'),
      );

      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

      expect(GuestSessionService.entryRouteSync(prefs), '/register');
      expect(GuestSessionService.entryUtmSync(prefs), {
        'utm_source': 'old-source',
        'utm_campaign': 'old-campaign',
      });
    });

    test('a pre-consent bare route is not attributed after a later grant',
        () async {
      await OptionalAnalyticsConsent.instance.resetForTesting();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      GuestSessionService.resetLaunchSnapshotForTest();
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.parse('https://app.kubus.site/register'),
      );
      final prefs = await SharedPreferences.getInstance();

      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);
      expect(prefs.getString(GuestSessionService.entryRouteKey), isNull);
      expect(prefs.getString('kubus_entry_attribution_scope_v2'), isNull);

      await OptionalAnalyticsConsent.instance.setGranted(true);

      expect(GuestSessionService.entryRouteSync(prefs), isNull);
      expect(GuestSessionService.entryUtmSync(prefs), isEmpty);
    });

    test('functional guest routing does not persist optional intent', () async {
      await OptionalAnalyticsConsent.instance.resetForTesting();
      SharedPreferences.setMockInitialValues(<String, Object>{
        'kubus_entry_intent_v1': 'contribute',
      });
      GuestSessionService.resetLaunchSnapshotForTest();
      final prefs = await SharedPreferences.getInstance();
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.parse('https://app.kubus.site/map?intent=join'),
      );

      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);
      expect(prefs.containsKey('kubus_entry_intent_v1'), isFalse);
      expect(prefs.getBool(GuestSessionService.guestModeKey), isTrue);
      expect(GuestSessionService.isGuestActiveSync(prefs), isTrue);

      GuestSessionService.resetLaunchSnapshotForTest();
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.parse('https://app.kubus.site/map'),
      );
      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

      expect(prefs.containsKey('kubus_entry_intent_v1'), isFalse);
      expect(GuestSessionService.isGuestActiveSync(prefs), isTrue);
      expect(prefs.getString('kubus_entry_attribution_scope_v2'), isNull);
      expect(prefs.getString(GuestSessionService.entryRouteKey), isNull);
    });

    test(
      'a pre-consent functional intent is not reported by a later bare touch',
      () async {
        await OptionalAnalyticsConsent.instance.resetForTesting();
        SharedPreferences.setMockInitialValues(<String, Object>{});
        GuestSessionService.resetLaunchSnapshotForTest();
        final prefs = await SharedPreferences.getInstance();
        GuestSessionService.snapshotLaunchUrl(
          override: Uri.parse('https://app.kubus.site/map?intent=join'),
        );
        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        await OptionalAnalyticsConsent.instance.setGranted(true);
        await OptionalAnalyticsConsent.instance.refresh();
        expect(OptionalAnalyticsConsent.hasStoredPermission(prefs), isTrue);

        GuestSessionService.resetLaunchSnapshotForTest();
        GuestSessionService.snapshotLaunchUrl(
          override: Uri.parse('https://app.kubus.site/map'),
        );
        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        expect(prefs.containsKey('kubus_entry_intent_v1'), isFalse);
        expect(GuestSessionService.isGuestActiveSync(prefs), isTrue);
        expect(GuestSessionService.measuredEntryIntentSync(prefs), isNull);
        final queue = InMemoryTelemetryEventQueue();
        final svc = TelemetryService.createForTest(
          queue: queue,
          sender: _NoopSender(),
        );
        addTearDown(svc.dispose);
        await svc.ensureInitialized();
        await svc.refreshEntryAttribution(prefs: prefs);
        svc.setActiveScreen(screenName: 'Map', screenRoute: '/map');
        await pumpEventQueue();

        final views = (await queue.peekBatch(200))
            .where((event) => event.eventType == 'screen_view');
        expect(views, isNotEmpty);
        for (final view in views) {
          expect(view.metadata.containsKey('entry_intent'), isFalse);
        }
      },
    );

    test('a grant that races ahead of launch capture does not backfill route',
        () async {
      await OptionalAnalyticsConsent.instance.resetForTesting();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      GuestSessionService.resetLaunchSnapshotForTest();
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.parse('https://app.kubus.site/map'),
      );
      final prefs = await SharedPreferences.getInstance();

      await OptionalAnalyticsConsent.instance.setGranted(true);
      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

      expect(prefs.getString(GuestSessionService.entryRouteKey), isNull);
      expect(prefs.getString('kubus_entry_attribution_scope_v2'), isNull);
      expect(GuestSessionService.entryRouteSync(prefs), isNull);
    });

    test(
        'a fresh grant reads current tagged URL without copying frozen pre-consent tags',
        () async {
      await OptionalAnalyticsConsent.instance.resetForTesting();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      GuestSessionService.resetLaunchSnapshotForTest();
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.parse(
          'https://app.kubus.site/register?utm_source=old&utm_campaign=pre-consent',
        ),
      );
      final prefs = await SharedPreferences.getInstance();

      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);
      expect(prefs.getString('kubus_entry_utm_utm_campaign'), isNull);

      await OptionalAnalyticsConsent.instance.setGranted(true);
      final appEntry = await GuestSessionService.captureAttributionAtConsent(
        currentUrl: Uri.parse(
          'https://app.kubus.site/map?utm_source=meta&'
          'utm_campaign=post-consent&intent=discover',
        ),
        prefs: prefs,
      );

      expect(appEntry, {
        'utm_source': 'meta',
        'utm_campaign': 'post-consent',
        'entry_intent': 'discover',
        'entry_route': '/map',
        'guest': true,
      });
      expect(prefs.containsKey('kubus_entry_intent_v1'), isFalse);
      expect(GuestSessionService.measuredEntryIntentSync(prefs), 'discover');
      expect(prefs.getBool(GuestSessionService.guestModeKey), isNull);
      expect(GuestSessionService.entryUtmSync(prefs), {
        'utm_source': 'meta',
        'utm_campaign': 'post-consent',
      });
      expect(GuestSessionService.entryRouteSync(prefs), '/map');

      final queue = InMemoryTelemetryEventQueue();
      final svc = TelemetryService.createForTest(
        queue: queue,
        sender: _NoopSender(),
      );
      addTearDown(svc.dispose);
      await svc.ensureInitialized();
      await svc.refreshEntryAttribution(prefs: prefs);
      svc.setActiveScreen(screenName: 'Map', screenRoute: '/map');
      await pumpEventQueue();

      final views = (await queue.peekBatch(200))
          .where((event) => event.eventType == 'screen_view');
      expect(views, isNotEmpty);
      for (final view in views) {
        expect(view.metadata['utm_campaign'], 'post-consent');
        expect(view.metadata['entry_route'], '/map');
        expect(view.metadata['entry_intent'], 'discover');
      }
    });

    test(
      'a late grant does not reuse a frozen route for an unlisted current path',
      () async {
        await OptionalAnalyticsConsent.instance.resetForTesting();
        SharedPreferences.setMockInitialValues(<String, Object>{});
        GuestSessionService.resetLaunchSnapshotForTest();
        GuestSessionService.snapshotLaunchUrl(
          override: Uri.parse(
            'https://app.kubus.site/register?utm_campaign=pre-consent',
          ),
        );
        final prefs = await SharedPreferences.getInstance();
        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        await OptionalAnalyticsConsent.instance.setGranted(true);
        final appEntry = await GuestSessionService.captureAttributionAtConsent(
          currentUrl: Uri.parse(
            'https://app.kubus.site/artwork/1?utm_campaign=post-consent',
          ),
          prefs: prefs,
        );

        expect(appEntry['utm_campaign'], 'post-consent');
        expect(appEntry.containsKey('entry_route'), isFalse);
        expect(prefs.getString(GuestSessionService.entryRouteKey), isNull);
        expect(GuestSessionService.entryRouteSync(prefs), isNull);
        expect(prefs.containsKey('kubus_entry_intent_v1'), isFalse);
        expect(prefs.getBool(GuestSessionService.guestModeKey), isNull);
      },
    );

    test('DNT or GPC prevents campaign storage but preserves guest routing',
        () async {
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.parse(
          'https://app.kubus.site/map?mode=guest&intent=discover'
          '&utm_source=privacy-test',
        ),
      );
      browserPrivacySignalOverrideForTesting = true;
      final prefs = await SharedPreferences.getInstance();

      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

      expect(prefs.getString(GuestSessionService.entryRouteKey), isNull);
      expect(prefs.getString('kubus_entry_attribution_scope_v2'), isNull);
      expect(prefs.getString('kubus_entry_utm_utm_source'), isNull);
      expect(prefs.getBool(GuestSessionService.guestModeKey), isTrue);
    });

    test('an account switch cannot reuse a stored entry attribution', () async {
      AccountIdentity.setAccountKey('synthetic-account-one');
      GuestSessionService.snapshotLaunchUrl(override: _directRegisterEntry);
      final prefs = await SharedPreferences.getInstance();
      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);
      expect(GuestSessionService.entryRouteSync(prefs), '/register');

      AccountIdentity.setAccountKey('synthetic-account-two');

      expect(GuestSessionService.entryRouteSync(prefs), isNull);
      expect(GuestSessionService.entryUtmSync(prefs), isEmpty);
    });

    test('an account switch before capture cannot adopt the launch route',
        () async {
      AccountIdentity.setAccountKey('synthetic-account-one');
      GuestSessionService.snapshotLaunchUrl(override: _directRegisterEntry);
      AccountIdentity.setAccountKey('synthetic-account-two');
      final prefs = await SharedPreferences.getInstance();

      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

      expect(prefs.getString(GuestSessionService.entryRouteKey), isNull);
      expect(prefs.getString('kubus_entry_attribution_scope_v2'), isNull);
      expect(GuestSessionService.entryRouteSync(prefs), isNull);
    });

    test(
      'campaign attribution is captured without mode=guest or intent',
      () async {
        // The regression this whole change exists for: a paid campaign that
        // links straight to /register carries no `mode=guest` and no `intent`,
        // so the capture must not be gated on either of them.
        GuestSessionService.snapshotLaunchUrl(override: _directRegisterEntry);
        final prefs = await SharedPreferences.getInstance();

        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        expect(
          GuestSessionService.isGuestActiveSync(prefs),
          isFalse,
          reason: 'a direct signup landing is not a guest-first session',
        );
        expect(GuestSessionService.measuredEntryIntentSync(prefs), isNull);

        final utm = GuestSessionService.entryUtmSync(prefs);
        expect(utm['utm_source'], 'meta');
        expect(utm['utm_medium'], 'paid_social');
        expect(utm['utm_campaign'], 'open_call_en_aug_2026');
        expect(utm['utm_content'], 'carousel_card_4_add_your_art');
        expect(GuestSessionService.entryRouteSync(prefs), '/register');
      },
    );

    test(
      'a guest map landing still activates guest mode and captures UTM',
      () async {
        GuestSessionService.snapshotLaunchUrl(
          override: Uri.parse(
            'https://app.kubus.site/map'
            '?mode=guest'
            '&intent=discover'
            '&utm_source=meta'
            '&utm_campaign=open_call_en_aug_2026',
          ),
        );
        final prefs = await SharedPreferences.getInstance();

        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        expect(GuestSessionService.isGuestActiveSync(prefs), isTrue);
        expect(prefs.getBool(GuestSessionService.guestModeKey), isTrue);
        expect(GuestSessionService.measuredEntryIntentSync(prefs), 'discover');

        final utm = GuestSessionService.entryUtmSync(prefs);
        expect(utm['utm_source'], 'meta');
        expect(utm['utm_campaign'], 'open_call_en_aug_2026');
        expect(GuestSessionService.entryRouteSync(prefs), '/map');
      },
    );

    test(
      'the launch snapshot is first-touch and cannot be overwritten',
      () async {
        GuestSessionService.snapshotLaunchUrl(override: _directRegisterEntry);
        // A later navigation rewrites the browser URL; re-snapshotting it must
        // not replace the campaign that actually brought the visitor in.
        GuestSessionService.snapshotLaunchUrl(
          override: Uri.parse('https://app.kubus.site/map'),
        );
        final prefs = await SharedPreferences.getInstance();

        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        expect(
          GuestSessionService.entryUtmSync(prefs)['utm_campaign'],
          'open_call_en_aug_2026',
        );
        expect(GuestSessionService.entryRouteSync(prefs), '/register');
      },
    );

    test('a native bare startup does not claim a later deep link', () async {
      // Android/iOS have no launch URL at main() time. The default `/` is not
      // frozen, so the platform initial-link probe can supply the actual entry.
      GuestSessionService.snapshotLaunchUrl();
      expect(GuestSessionService.hasLaunchSnapshot, isFalse);
      final prefs = await SharedPreferences.getInstance();
      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);
      expect(prefs.getString(GuestSessionService.entryRouteKey), isNull);

      GuestSessionService.snapshotLaunchUrl(override: _directRegisterEntry);

      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

      expect(
        GuestSessionService.entryUtmSync(prefs)['utm_campaign'],
        'open_call_en_aug_2026',
      );
      expect(GuestSessionService.entryRouteSync(prefs), '/register');
    });

    test(
      'a mobile deep link captures attribution with no web launch URL',
      () async {
        // On Android/iOS `main()` has no launch URL to freeze, and a `/register`
        // deep link never builds AppInitializer — so attribution has to survive
        // on the platform initial route alone.
        GuestSessionService.snapshotLaunchUrl(override: _directRegisterEntry);
        final prefs = await SharedPreferences.getInstance();

        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        final utm = GuestSessionService.entryUtmSync(prefs);
        expect(utm['utm_source'], 'meta');
        expect(utm['utm_content'], 'carousel_card_4_add_your_art');
        expect(GuestSessionService.entryRouteSync(prefs), '/register');
      },
    );

    test(
      'late mobile initial-route attribution survives an early empty capture',
      () async {
        final prefs = await SharedPreferences.getInstance();

        // initState can run before Android/iOS dispatches its initial route.
        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);
        GuestSessionService.snapshotLaunchUrl(override: _directRegisterEntry);
        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        expect(
          GuestSessionService.entryUtmSync(prefs)['utm_campaign'],
          'open_call_en_aug_2026',
        );
        expect(GuestSessionService.entryRouteSync(prefs), '/register');
      },
    );

    test(
      'platform initial-link probe captures before attribution is released',
      () async {
        GuestSessionService.expectPlatformInitialLinkResolution();
        var released = false;
        final wait = GuestSessionService.waitForPlatformInitialLinkResolution()
            .then((_) => released = true);
        await Future<void>.delayed(Duration.zero);
        expect(released, isFalse);

        final listener = PlatformDeepLinkListenerProvider();
        await listener.handleInitialLinkForTesting(_directRegisterEntry);
        GuestSessionService.completePlatformInitialLinkResolution();
        await wait;

        final prefs = await SharedPreferences.getInstance();
        expect(released, isTrue);
        expect(
          GuestSessionService.entryUtmSync(prefs)['utm_campaign'],
          'open_call_en_aug_2026',
        );
        expect(GuestSessionService.entryRouteSync(prefs), '/register');
        listener.dispose();
      },
    );

    test('a bare native initial link captures its route without navigating',
        () async {
      GuestSessionService.expectPlatformInitialLinkResolution();
      final listener = PlatformDeepLinkListenerProvider();
      await listener.handleInitialLinkForTesting(
        Uri.parse('https://app.kubus.site/map'),
      );
      final prefs = await SharedPreferences.getInstance();

      expect(GuestSessionService.entryRouteSync(prefs), '/map');
      expect(GuestSessionService.entryUtmSync(prefs), isEmpty);
      listener.dispose();
    });

    test('the persisted entry route wins over a later snapshot', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ..._consentPrefs,
        GuestSessionService.entryRouteKey: '/register',
        'kubus_entry_attribution_scope_v2':
            '${_consentPrefs[OptionalAnalyticsConsent.prefsKey]}:',
      });
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.parse('https://app.kubus.site/map'),
      );
      final prefs = await SharedPreferences.getInstance();

      expect(GuestSessionService.entryRouteSync(prefs), '/register');
    });

    test(
      'a later attributed campaign replaces the route with its UTMs',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          ..._consentPrefs,
          GuestSessionService.entryRouteKey: '/map',
          'kubus_entry_utm_utm_campaign': 'old_map_campaign',
        });
        GuestSessionService.snapshotLaunchUrl(
          override: Uri.parse(
            'https://app.kubus.site/register'
            '?utm_source=meta&utm_campaign=new_register_campaign',
          ),
        );
        final prefs = await SharedPreferences.getInstance();

        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        expect(GuestSessionService.entryRouteSync(prefs), '/register');
        expect(
          GuestSessionService.entryUtmSync(prefs)['utm_campaign'],
          'new_register_campaign',
        );
      },
    );

    test('a replacement touch clears omitted optional UTM values', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ..._consentPrefs,
        GuestSessionService.entryRouteKey: '/map',
        'kubus_entry_utm_utm_campaign': 'old_map_campaign',
        'kubus_entry_utm_utm_content': 'old_creative',
        'kubus_entry_utm_utm_term': 'old_term',
      });
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.parse(
          'https://app.kubus.site/register'
          '?utm_source=meta&utm_campaign=new_register_campaign',
        ),
      );
      final prefs = await SharedPreferences.getInstance();

      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

      expect(GuestSessionService.entryRouteSync(prefs), '/register');
      expect(GuestSessionService.entryUtmSync(prefs), <String, String>{
        'utm_source': 'meta',
        'utm_campaign': 'new_register_campaign',
      });
    });

    test(
      'a disallowed campaign route cannot inherit the prior campaign route',
      () async {
        final prefs = await SharedPreferences.getInstance();
        GuestSessionService.snapshotLaunchUrl(
          override: Uri.parse(
            'https://app.kubus.site/register?utm_campaign=campaign-a',
          ),
        );
        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);
        expect(GuestSessionService.entryRouteSync(prefs), '/register');

        GuestSessionService.resetLaunchSnapshotForTest();
        GuestSessionService.snapshotLaunchUrl(
          override: Uri.parse(
            'https://app.kubus.site/artwork/1?utm_campaign=campaign-b',
          ),
        );
        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);
        expect(prefs.getString(GuestSessionService.entryRouteKey), isNull);
        expect(GuestSessionService.entryUtmSync(prefs)['utm_campaign'],
            'campaign-b');

        GuestSessionService.resetLaunchSnapshotForTest();
        GuestSessionService.snapshotLaunchUrl(
          override: Uri.parse('https://app.kubus.site/register'),
        );
        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        expect(GuestSessionService.entryRouteSync(prefs), isNull);
        expect(GuestSessionService.entryUtmSync(prefs)['utm_campaign'],
            'campaign-b');
        expect(
          GuestSessionService.appEntryMetadataSync(prefs)['entry_route'],
          '/register',
          reason: 'the current app entry keeps its own allowlisted route',
        );
      },
    );

    test(
      'entryRouteSync falls back to the snapshot with nothing persisted',
      () async {
        GuestSessionService.snapshotLaunchUrl(override: _directRegisterEntry);
        final prefs = await SharedPreferences.getInstance();

        expect(GuestSessionService.entryRouteSync(prefs), '/register');
      },
    );
  });

  group('GuestSessionService.normalizeEntryRoute', () {
    test('keeps a plain path', () {
      expect(GuestSessionService.normalizeEntryRoute('/register'), '/register');
    });

    test('collapses a trailing slash', () {
      expect(
        GuestSessionService.normalizeEntryRoute('/register/'),
        '/register',
      );
    });

    test('drops the query string', () {
      expect(
        GuestSessionService.normalizeEntryRoute('/register?x=1'),
        '/register',
      );
    });

    test('maps an empty path to the root', () {
      expect(GuestSessionService.normalizeEntryRoute(''), '/');
    });

    test('maps a null path to the root', () {
      expect(GuestSessionService.normalizeEntryRoute(null), '/');
    });

    test('rejects arbitrary paths as analytics dimensions', () {
      expect(
        GuestSessionService.normalizeEntryRoute('/en/artworks/private-id'),
        isNull,
      );
      expect(
        GuestSessionService.normalizeEntryRoute('/this-route-does-not-exist'),
        isNull,
      );
    });
  });

  group('a platform initial-link probe that does not answer in time', () {
    // Longer than the startup limit on purpose: a hang fails here, not at the
    // runner's timeout.
    const patience = Duration(seconds: 6);

    Future<List<AppTelemetryEvent>> appEntries(
      InMemoryTelemetryEventQueue queue,
    ) async =>
        (await queue.peekBatch(200))
            .where((event) => event.eventType == 'app_entry')
            .toList(growable: false);

    /// The order `main.dart` runs: capture, then count the entry.
    Future<(TelemetryService, InMemoryTelemetryEventQueue)> enter({
      Uri? bareEntryUri,
    }) async {
      final queue = InMemoryTelemetryEventQueue();
      final svc = TelemetryService.createForTest(
        queue: queue,
        sender: _NoopSender(),
      );
      addTearDown(svc.dispose);
      await GuestSessionService.captureLaunchAttribution(
        bareEntryUri: bareEntryUri,
      ).timeout(patience);
      await svc.ensureInitialized();
      await svc.refreshEntryAttribution();
      await svc.trackAppEntry();
      return (svc, queue);
    }

    Future<PlatformDeepLinkListenerProvider> answer(Uri uri) async {
      final listener = PlatformDeepLinkListenerProvider();
      addTearDown(listener.dispose);
      await listener.handleInitialLinkForTesting(uri);
      GuestSessionService.completePlatformInitialLinkResolution();
      return listener;
    }

    test('the entry is still counted, once', () async {
      GuestSessionService.expectPlatformInitialLinkResolution();

      final (_, queue) = await enter();

      expect(await appEntries(queue), hasLength(1));
      expect(GuestSessionService.isPlatformInitialLinkPending, isTrue);
    });

    test('a link that arrives later is captured without a second entry',
        () async {
      GuestSessionService.expectPlatformInitialLinkResolution();
      final (svc, queue) = await enter();

      await answer(_directRegisterEntry);
      await GuestSessionService.captureLaunchAttribution();
      await svc.refreshEntryAttribution();
      await svc.trackAppEntry();

      final prefs = await SharedPreferences.getInstance();
      expect(
        GuestSessionService.entryUtmSync(prefs)['utm_campaign'],
        'open_call_en_aug_2026',
      );
      expect(GuestSessionService.entryRouteSync(prefs), '/register');
      expect(await appEntries(queue), hasLength(1));
    });

    test('the provisional bare route gives way to the late campaign link',
        () async {
      GuestSessionService.expectPlatformInitialLinkResolution();
      final (_, queue) = await enter(
        bareEntryUri: Uri.parse('https://app.kubus.site/map'),
      );
      expect((await appEntries(queue)).single.metadata['entry_route'], '/map');

      await answer(_directRegisterEntry);
      await GuestSessionService.captureLaunchAttribution();

      final prefs = await SharedPreferences.getInstance();
      expect(
        GuestSessionService.entryUtmSync(prefs)['utm_campaign'],
        'open_call_en_aug_2026',
      );
      expect(GuestSessionService.entryRouteSync(prefs), '/register');
      expect(await appEntries(queue), hasLength(1));
    });

    test('a late link without a query leaves the bare route in place',
        () async {
      GuestSessionService.expectPlatformInitialLinkResolution();
      await enter(bareEntryUri: Uri.parse('https://app.kubus.site/map'));

      await answer(Uri.parse('https://app.kubus.site/register'));
      await GuestSessionService.captureLaunchAttribution();

      final prefs = await SharedPreferences.getInstance();
      expect(GuestSessionService.entryRouteSync(prefs), '/map');
      expect(GuestSessionService.entryUtmSync(prefs), isEmpty);
    });

    test('a late link adds no campaign without permission', () async {
      await OptionalAnalyticsConsent.instance.resetForTesting();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await OptionalAnalyticsConsent.instance.refresh();
      GuestSessionService.expectPlatformInitialLinkResolution();
      await enter(bareEntryUri: Uri.parse('https://app.kubus.site/map'));

      await answer(_directRegisterEntry);
      await GuestSessionService.captureLaunchAttribution();

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getKeys().where((key) => key.startsWith('kubus_entry_utm_')),
        isEmpty,
      );
      expect(prefs.getString(GuestSessionService.entryRouteKey), isNull);
    });
  });

  group('the bare route while the launch link is unanswered', () {
    final bare = Uri.parse('https://app.kubus.site/map');

    /// What `AppInitializer` and the route table do with the address they are
    /// given.
    void offer(Uri uri) => GuestSessionService.snapshotLaunchUrl(override: uri);

    Future<void> answerWith(Uri? uri) async {
      final listener = PlatformDeepLinkListenerProvider();
      addTearDown(listener.dispose);
      await listener.handleInitialLinkForTesting(uri);
      GuestSessionService.completePlatformInitialLinkResolution();
    }

    Future<SharedPreferences> captured() async {
      await GuestSessionService.captureFromLaunchUrl();
      return SharedPreferences.getInstance();
    }

    String? campaign(SharedPreferences prefs) =>
        GuestSessionService.entryUtmSync(prefs)['utm_campaign'];

    setUp(GuestSessionService.expectPlatformInitialLinkResolution);

    test('frozen by AppInitializer, it gives way to the late link', () async {
      offer(bare);
      await captured();

      await answerWith(_directRegisterEntry);
      final prefs = await captured();

      expect(campaign(prefs), 'open_call_en_aug_2026');
      expect(GuestSessionService.entryRouteSync(prefs), '/register');
    });

    test('a link offered by the route table is not the launch link', () async {
      offer(bare);
      await captured();

      offer(_directRegisterEntry);
      final prefs = await captured();

      expect(campaign(prefs), isNull);
      expect(GuestSessionService.entryRouteSync(prefs), '/map');
    });

    test('it is final once the platform answered with nothing', () async {
      offer(bare);
      await captured();
      await answerWith(null);

      await answerWith(_directRegisterEntry);
      final prefs = await captured();

      expect(campaign(prefs), isNull);
      expect(GuestSessionService.entryRouteSync(prefs), '/map');
    });

    test('it is final once the platform answered with a bare link', () async {
      offer(bare);
      await captured();
      await answerWith(Uri.parse('https://app.kubus.site/register'));

      await answerWith(_directRegisterEntry);
      final prefs = await captured();

      expect(campaign(prefs), isNull);
      expect(GuestSessionService.entryRouteSync(prefs), '/map');
    });

    test('a late query without campaign fields changes neither route',
        () async {
      offer(bare);
      await captured();

      await answerWith(Uri.parse('https://app.kubus.site/register?lang=sl'));
      final prefs = await captured();

      expect(prefs.getString(GuestSessionService.entryRouteKey), '/map');
      expect(
        GuestSessionService.appEntryMetadataSync(prefs)['entry_route'],
        '/map',
      );
    });

    test('a late link keeps the permission period of the launch', () async {
      await OptionalAnalyticsConsent.instance.resetForTesting();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await OptionalAnalyticsConsent.instance.refresh();
      offer(bare);
      await captured();
      await OptionalAnalyticsConsent.instance.setGranted(true);

      await answerWith(_directRegisterEntry);
      final prefs = await captured();

      expect(campaign(prefs), isNull);
      expect(GuestSessionService.appEntryMetadataSync(prefs), isEmpty);
    });

    test('a late link keeps the account of the launch', () async {
      offer(bare);
      await captured();
      AccountIdentity.setAccountKey('somebody-else');

      await answerWith(_directRegisterEntry);
      final prefs = await captured();

      expect(campaign(prefs), isNull);
      expect(GuestSessionService.appEntryMetadataSync(prefs), isEmpty);
    });

    test('a late link keeps the time of the launch', () async {
      offer(bare);
      GuestSessionService.setLaunchSnapshotCapturedAtForTest(
        DateTime.now().subtract(const Duration(days: 8)),
      );

      await answerWith(_directRegisterEntry);
      final prefs = await SharedPreferences.getInstance();

      expect(GuestSessionService.appEntryMetadataSync(prefs), isEmpty);
    });

    test('a capture still running cannot overwrite the late link', () async {
      final prefs = await SharedPreferences.getInstance();
      final slow = _HeldWritePrefs(prefs, GuestSessionService.entryRouteKey);
      offer(bare);
      final first = GuestSessionService.captureFromLaunchUrl(prefs: slow);
      await pumpEventQueue();
      expect(slow.held, isTrue);

      final late = answerWith(_directRegisterEntry);
      await pumpEventQueue();
      slow.release();
      await Future.wait(<Future<void>>[first, late]);

      expect(prefs.getString(GuestSessionService.entryRouteKey), '/register');
      expect(campaign(prefs), 'open_call_en_aug_2026');
    });

    for (final during in <bool>[false, true]) {
      test(
          'main reads a link that answers '
          '${during ? 'during' : 'after'} the first read', () async {
        final queue = InMemoryTelemetryEventQueue();
        final svc = TelemetryService.createForTest(
          queue: queue,
          sender: _NoopSender(),
        );
        addTearDown(svc.dispose);
        await svc.ensureInitialized();
        var reads = 0;

        await GuestSessionService.runEntryBootstrap(
          refresh: () async {
            await captured();
            await svc.refreshEntryAttribution();
            // The limit has passed and the probe answers before this returns.
            if (++reads == 1 && during) {
              await answerWith(_directRegisterEntry);
            }
          },
          countEntry: svc.trackAppEntry,
        );
        if (!during) await answerWith(_directRegisterEntry);
        await pumpEventQueue();
        svc.notifyRoute(MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/register'),
          builder: (_) => const SizedBox.shrink(),
        ));
        await pumpEventQueue();

        final view = (await queue.peekBatch(200))
            .lastWhere((event) => event.eventType == 'signup_view');
        expect(view.metadata['utm_campaign'], 'open_call_en_aug_2026');
      });
    }
  });

  group('TelemetryService route attribution', () {
    Future<(TelemetryService, InMemoryTelemetryEventQueue)>
        makeService() async {
      final queue = InMemoryTelemetryEventQueue();
      final svc = TelemetryService.createForTest(
        queue: queue,
        sender: _NoopSender(),
      );
      await svc.ensureInitialized();
      // Not setAnalyticsPreferenceEnabled(false): that schedules a privacy wipe
      // which finishes during the next test and erases its attribution.
      addTearDown(svc.dispose);
      return (svc, queue);
    }

    PageRoute<void> routeNamed(String name) => MaterialPageRoute<void>(
          settings: RouteSettings(name: name),
          builder: (_) => const SizedBox.shrink(),
        );

    test(
      'concurrent initialization callers await the same completion',
      () async {
        final queue = _BlockingQueue();
        final svc = TelemetryService.createForTest(
          queue: queue,
          sender: _NoopSender(),
        );
        addTearDown(svc.dispose);
        var secondCompleted = false;

        final first = svc.ensureInitialized();
        final second = svc.ensureInitialized().then((_) {
          secondCompleted = true;
        });
        await pumpEventQueue();

        expect(secondCompleted, isFalse);
        expect(svc.currentSessionId, isNull);

        queue.release();
        await Future.wait(<Future<void>>[first, second]);

        expect(secondCompleted, isTrue);
        expect(svc.currentSessionId, isNotNull);
        svc.setAnalyticsPreferenceEnabled(false);
      },
    );

    test('a campaign route name reports the path without its query', () async {
      final (svc, queue) = await makeService();

      svc.notifyRoute(
        routeNamed(
          '/register?utm_source=meta&utm_campaign=open_call_en_aug_2026',
        ),
      );
      await pumpEventQueue();

      final events = await queue.peekBatch(200);
      expect(events, isNotEmpty);
      for (final event in events) {
        expect(
          event.metadata['screen_route'],
          '/register',
          reason: 'screen_route must stay low-cardinality',
        );
        expect(event.metadata['screen_name'], 'Register');
      }
    });

    test('a campaign landing on /register still emits signup_view', () async {
      final (svc, queue) = await makeService();

      svc.notifyRoute(
        routeNamed(
          '/register?utm_source=meta&utm_campaign=open_call_en_aug_2026',
        ),
      );
      await pumpEventQueue();

      final events = await queue.peekBatch(200);
      expect(events.map((e) => e.eventType), contains('signup_view'));
    });

    test(
      'app_entry is emitted once per session with the entry route',
      () async {
        GuestSessionService.snapshotLaunchUrl(override: _directRegisterEntry);
        final prefs = await SharedPreferences.getInstance();
        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        final (svc, queue) = await makeService();
        await svc.refreshEntryAttribution(prefs: prefs);

        await svc.trackAppEntry();
        await svc.trackAppEntry();

        final entries = (await queue.peekBatch(
          200,
        ))
            .where((e) => e.eventType == 'app_entry');
        expect(entries, hasLength(1));
        final entry = entries.single;
        expect(entry.metadata['entry_route'], '/register');
        expect(entry.metadata['utm_source'], 'meta');
        expect(entry.metadata['utm_campaign'], 'open_call_en_aug_2026');
        expect(entry.metadata['utm_content'], 'carousel_card_4_add_your_art');
        expect(
          entry.metadata.containsKey('guest'),
          isFalse,
          reason: 'a direct signup landing is not a guest session',
        );
      },
    );

    test(
      'app_entry is emitted for a bare launch without attribution',
      () async {
        final (svc, queue) = await makeService();

        await svc.trackAppEntry();

        final entries = (await queue.peekBatch(200))
            .where((event) => event.eventType == 'app_entry')
            .toList(growable: false);
        expect(entries, hasLength(1));
        expect(entries.single.metadata.containsKey('entry_route'), isFalse);
      },
    );

    test('app_entry carries a consented bare entry route once per session',
        () async {
      GuestSessionService.snapshotLaunchUrl(
        override: Uri.parse('https://app.kubus.site/register'),
      );
      final prefs = await SharedPreferences.getInstance();
      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);
      final (svc, queue) = await makeService();
      await svc.refreshEntryAttribution(prefs: prefs);

      await svc.trackAppEntry();
      await svc.trackAppEntry();

      final entries = (await queue.peekBatch(200))
          .where((event) => event.eventType == 'app_entry')
          .toList(growable: false);
      expect(entries, hasLength(1));
      expect(entries.single.metadata['entry_route'], '/register');
      expect(
        entries.single.metadata.keys.where((key) => key.startsWith('utm_')),
        isEmpty,
      );
    });

    test('an actor change during entry preference IO drops the old snapshot',
        () async {
      final (svc, queue) = await makeService();
      svc.setActorUserId('11111111-1111-4111-8111-111111111111');
      await pumpEventQueue();

      final pendingEntry = svc.trackAppEntry(
        entryAttribution: const <String, Object?>{
          'utm_campaign': 'actor-a-campaign',
          'entry_route': '/register',
        },
      );
      svc.setActorUserId('22222222-2222-4222-8222-222222222222');
      await pendingEntry;
      await pumpEventQueue();

      final entries = (await queue.peekBatch(200))
          .where((event) => event.eventType == 'app_entry');
      expect(entries, isEmpty);
    });

    test(
      'direct registration and activation stages retain first-touch attribution',
      () async {
        GuestSessionService.snapshotLaunchUrl(override: _directRegisterEntry);
        final prefs = await SharedPreferences.getInstance();
        await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

        final (svc, queue) = await makeService();
        await svc.refreshEntryAttribution(prefs: prefs);
        svc.notifyRoute(routeNamed(_directRegisterEntry.path));
        await pumpEventQueue();
        await svc.trackSignUpAttempt(method: 'email');
        await svc.trackRegistrationSubmitted(
          method: 'email',
          requiresEmailVerification: true,
        );
        await svc.trackAccountSessionCreated(
          method: 'email',
          isNewAccount: true,
        );
        await svc.trackOnboardingComplete(reason: 'step_flow_complete');
        await svc.trackContributionStarted(type: ContributionType.marker);
        await svc.trackContributionSubmitted(type: ContributionType.marker);

        final events = await queue.peekBatch(200);
        const expectedStages = <String>{
          'signup_view',
          'signup_attempt',
          'registration_submitted',
          'account_session_created',
          'onboarding_complete',
          'contribution_started',
          'contribution_submitted',
        };
        final stages = events
            .where((event) => expectedStages.contains(event.eventType))
            .toList(growable: false);
        expect(stages.map((event) => event.eventType).toSet(), expectedStages);
        for (final event in stages) {
          expect(event.metadata['utm_source'], 'meta', reason: event.eventType);
          expect(
            event.metadata['utm_medium'],
            'paid_social',
            reason: event.eventType,
          );
          expect(
            event.metadata['utm_campaign'],
            'open_call_en_aug_2026',
            reason: event.eventType,
          );
          expect(
            event.metadata['utm_content'],
            'carousel_card_4_add_your_art',
            reason: event.eventType,
          );
          expect(
            event.metadata['entry_route'],
            '/register',
            reason: event.eventType,
          );
        }
        final screenViews = events.where(
          (event) => event.eventType == 'screen_view',
        );
        expect(screenViews, isNotEmpty);
        for (final event in screenViews) {
          expect(event.metadata['utm_campaign'], 'open_call_en_aug_2026');
          expect(event.metadata['entry_route'], '/register');
        }
      },
    );
  });
}
