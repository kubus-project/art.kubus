import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:art_kubus/services/guest_session_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    GuestSessionService.resetLaunchSnapshotForTest();
  });

  test('isGuestActiveSync defaults to false with no stored flag', () async {
    final prefs = await SharedPreferences.getInstance();
    expect(GuestSessionService.isGuestActiveSync(prefs), isFalse);
  });

  test('isGuestActiveSync reads the persisted guest flag', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      GuestSessionService.guestModeKey: true,
    });
    final prefs = await SharedPreferences.getInstance();
    expect(GuestSessionService.isGuestActiveSync(prefs), isTrue);
  });

  test('capture removes obsolete stored intent and preserves guest mode',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'kubus_entry_intent_v1': 'contribute',
      GuestSessionService.guestModeKey: true,
    });
    final prefs = await SharedPreferences.getInstance();

    GuestSessionService.resetLaunchSnapshotForTest();
    await GuestSessionService.captureFromLaunchUrl(prefs: prefs);

    expect(prefs.containsKey('kubus_entry_intent_v1'), isFalse);
    expect(GuestSessionService.isGuestActiveSync(prefs), isTrue);
  });

  test('entryUtmSync returns only the persisted UTM values', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      OptionalAnalyticsConsent.prefsKey:
          '{"v":2,"granted":true,"revision":"fixture"}',
      'kubus_entry_attribution_scope_v2':
          '{"v":2,"granted":true,"revision":"fixture"}:',
      'kubus_entry_utm_utm_source': 'facebook',
      'kubus_entry_utm_utm_campaign': 'early-access',
    });
    final prefs = await SharedPreferences.getInstance();
    await OptionalAnalyticsConsent.instance.refresh();
    final utm = GuestSessionService.entryUtmSync(prefs);
    expect(utm, <String, String>{
      'utm_source': 'facebook',
      'utm_campaign': 'early-access',
    });
  });

  test('clearGuestMode removes the guest flag', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      GuestSessionService.guestModeKey: true,
    });
    final prefs = await SharedPreferences.getInstance();
    await GuestSessionService.clearGuestMode(prefs: prefs);
    expect(GuestSessionService.isGuestActiveSync(prefs), isFalse);
  });

  test('activateGuestMode marks a direct public map session as guest-first',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();

    await GuestSessionService.activateGuestMode(prefs: prefs);

    expect(GuestSessionService.isGuestActiveSync(prefs), isTrue);
  });
}
