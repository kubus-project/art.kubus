import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../support/product_surface_harness.dart';

Map<String, Object?> _event({
  String? eventType,
  double? priceAmount,
  String? priceCurrency,
  bool? isFree,
  int? capacity,
  String? registrationUrl,
  String scheduleStatus = 'scheduled',
  String startsAt = '2099-12-17T18:00:00Z',
  String? endsAt,
}) =>
    <String, Object?>{
      'id': 'event-1',
      'title': 'Facts night',
      'status': 'published',
      'scheduleStatus': scheduleStatus,
      'startsAt': startsAt,
      'timeZone': 'Europe/Ljubljana',
      if (endsAt != null) 'endsAt': endsAt,
      if (eventType != null) 'eventType': eventType,
      if (priceAmount != null) 'priceAmount': priceAmount,
      if (priceCurrency != null) 'priceCurrency': priceCurrency,
      if (isFree != null) 'isFree': isFree,
      if (capacity != null) 'capacity': capacity,
      if (registrationUrl != null) 'registrationUrl': registrationUrl,
    };

http.Response _json(Map<String, Object?> value, [int status = 200]) =>
    http.Response(jsonEncode(value), status,
        headers: const {'content-type': 'application/json'});

void _installEvent(Map<String, Object?> event) {
  FlutterSecureStorage.setMockInitialValues(<String, String>{});
  BackendApiService().resetCredentialStoreForTesting(
    store: AuthCredentialStore(web: true),
  );
  BackendApiService().setHttpClient(MockClient((request) async {
    switch (request.url.path) {
      case '/api/events/event-1':
        return _json({
          'success': true,
          'data': {'event': event},
        });
      case '/api/events/event-1/exhibitions':
        return _json({
          'success': true,
          'data': {'exhibitions': []}
        });
      case '/api/events/event-1/poap':
        return _json({
          'success': true,
          'data': {'eventId': 'event-1', 'poap': null},
        });
      case '/api/app/promotion-config':
        return _json({
          'enabled': false,
          'paymentMethods': {
            'fiat': {'enabled': true},
            'kub8': {'enabled': true},
          },
        });
      case '/api/collab/events/event-1/members':
        return _json({
          'success': true,
          'data': {'members': []}
        });
      default:
        return _json({'success': true, 'data': <String, Object?>{}});
    }
  }));
}

class _RecordingLauncher extends UrlLauncherPlatform {
  _RecordingLauncher({this.launchResult = true});

  final bool launchResult;
  final launches = <(String, PreferredLaunchMode)>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launches.add((url, options.mode));
    return launchResult;
  }
}

Future<void> _pumpEvent(
  WidgetTester tester,
  Map<String, Object?> event, {
  Locale locale = const Locale('en'),
  UserProfile? signedInProfile,
  Size size = const Size(390, 844),
}) async {
  _installEvent(event);
  final errors = await pumpProductSurface(
    tester,
    size: size,
    locale: locale,
    signedInProfile: signedInProfile,
    child: const EventDetailScreen(eventId: 'event-1'),
    settle: const Duration(milliseconds: 600),
  );
  expect(errors, isEmpty);
  for (var frame = 0;
      frame < 40 &&
          find.byKey(const ValueKey('public-event-title')).evaluate().isEmpty;
      frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(find.byKey(const ValueKey('public-event-title')), findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  tearDown(() {
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  for (final (locale, currency) in <(Locale, String)>[
    (const Locale('en'), 'EUR'),
    (const Locale('en'), 'USD'),
    (const Locale('sl'), 'EUR'),
    (const Locale('sl'), 'USD'),
  ]) {
    testWidgets('formats $currency entry price for ${locale.languageCode}',
        (tester) async {
      const amount = 12.5;
      await _pumpEvent(
        tester,
        _event(priceAmount: amount, priceCurrency: currency),
        locale: locale,
      );

      final context = tester.element(find.byType(EventDetailScreen));
      final l10n = AppLocalizations.of(context)!;
      final formatted = NumberFormat.simpleCurrency(
        locale: l10n.localeName,
        name: currency,
        decimalDigits: 2,
      ).format(amount);
      expect(
        find.text(l10n.eventDetailEntryPrice(formatted)),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('event-entry-facts')), findsOneWidget);
    });
  }

  for (final (locale, capacity) in <(Locale, int)>[
    (const Locale('en'), 1),
    (const Locale('en'), 2),
    (const Locale('en'), 3),
    (const Locale('en'), 5),
    (const Locale('sl'), 1),
    (const Locale('sl'), 2),
    (const Locale('sl'), 3),
    (const Locale('sl'), 5),
  ]) {
    testWidgets('localizes capacity $capacity for ${locale.languageCode}',
        (tester) async {
      await _pumpEvent(tester, _event(capacity: capacity), locale: locale);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(EventDetailScreen)),
      )!;
      expect(find.text(l10n.eventDetailCapacity(capacity)), findsOneWidget);
    });
  }

  testWidgets('shows free entry before capacity and keeps event type',
      (tester) async {
    await _pumpEvent(
      tester,
      _event(eventType: 'talk', isFree: true, capacity: 1),
    );

    final l10n = AppLocalizations.of(
      tester.element(find.byType(EventDetailScreen)),
    )!;
    expect(find.text(l10n.eventCreatorEventTypeTalk), findsOneWidget);
    expect(find.text(l10n.eventCreatorFreeEntry), findsOneWidget);
    expect(find.text(l10n.eventDetailCapacity(1)), findsOneWidget);
    final facts = tester.widget<Column>(
      find.descendant(
        of: find.byKey(const ValueKey('event-entry-facts')),
        matching: find.byType(Column),
      ),
    );
    expect((facts.children.first as Text).data, l10n.eventCreatorFreeEntry);
    expect((facts.children[2] as Text).data, l10n.eventDetailCapacity(1));
  });

  testWidgets('a wide window names price and places too', (tester) async {
    await _pumpEvent(
      tester,
      _event(priceAmount: 12, priceCurrency: 'EUR', capacity: 20),
      size: const Size(1440, 900),
    );
    expect(find.text('Up to 20 people'), findsOneWidget);
    expect(find.textContaining('€12'), findsOneWidget);
  });

  testWidgets('a zero price reads Free entry', (tester) async {
    await _pumpEvent(
      tester,
      _event(priceAmount: 0, priceCurrency: 'EUR'),
    );

    final l10n = AppLocalizations.of(
      tester.element(find.byType(EventDetailScreen)),
    )!;
    expect(find.text(l10n.eventCreatorFreeEntry), findsOneWidget);
    final zeroPrice = NumberFormat.simpleCurrency(
      locale: l10n.localeName,
      name: 'EUR',
      decimalDigits: 0,
    ).format(0);
    expect(find.text(l10n.eventDetailEntryPrice(zeroPrice)), findsNothing);
  });

  testWidgets('unknown price does not appear as free or zero', (tester) async {
    await _pumpEvent(tester, _event(isFree: false));

    expect(find.byKey(const ValueKey('event-entry-facts')), findsNothing);
    expect(find.text('Free entry'), findsNothing);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(EventDetailScreen)),
    )!;
    final zeroPrice = NumberFormat.simpleCurrency(
      locale: l10n.localeName,
      name: 'EUR',
      decimalDigits: 0,
    ).format(0);
    expect(find.text(l10n.eventDetailEntryPrice(zeroPrice)), findsNothing);
  });

  testWidgets('formats whole prices without decimal places', (tester) async {
    await _pumpEvent(
      tester,
      _event(priceAmount: 20, priceCurrency: 'EUR'),
    );

    final l10n = AppLocalizations.of(
      tester.element(find.byType(EventDetailScreen)),
    )!;
    final formatted = NumberFormat.simpleCurrency(
      locale: l10n.localeName,
      name: 'EUR',
      decimalDigits: 0,
    ).format(20);
    expect(find.text(l10n.eventDetailEntryPrice(formatted)), findsOneWidget);
  });

  testWidgets('opens a valid registration URL and keeps postponed events open',
      (tester) async {
    final originalLauncher = UrlLauncherPlatform.instance;
    final launcher = _RecordingLauncher();
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = originalLauncher);

    const registration = 'https://registration.example/tickets';
    await _pumpEvent(
      tester,
      _event(
        scheduleStatus: 'postponed',
        registrationUrl: registration,
      ),
    );

    final l10n = AppLocalizations.of(
      tester.element(find.byType(EventDetailScreen)),
    )!;
    expect(find.text(l10n.eventDetailRegister), findsOneWidget);
    expect(
      find.text(l10n.eventDetailRegisterOpens('registration.example')),
      findsOneWidget,
    );
    // R77: registration follows the opening, below the first view.
    await tester.ensureVisible(find.text(l10n.eventDetailRegister));
    await tester.pump();
    await tester.tap(find.text(l10n.eventDetailRegister));
    await tester.pump();
    expect(
      launcher.launches,
      [(registration, PreferredLaunchMode.externalApplication)],
    );
  });

  testWidgets('Save is outlined beside a registration address only',
      (tester) async {
    await _pumpEvent(
      tester,
      _event(registrationUrl: 'https://registration.example/tickets'),
    );
    final save = tester.widget<KubusButton>(
      find.byKey(const ValueKey<String>('event-save-action')),
    );
    expect(save.variant, KubusButtonVariant.secondary);

    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpEvent(tester, _event());
    final saveWithoutRegistration = tester.widget<KubusButton>(
      find.byKey(const ValueKey<String>('event-save-action')),
    );
    expect(saveWithoutRegistration.variant, KubusButtonVariant.primary);
  });

  testWidgets('shows an action failure when registration cannot open',
      (tester) async {
    final originalLauncher = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = _RecordingLauncher(launchResult: false);
    addTearDown(() => UrlLauncherPlatform.instance = originalLauncher);

    await _pumpEvent(
      tester,
      _event(registrationUrl: 'https://registration.example/tickets'),
    );

    final l10n = AppLocalizations.of(
      tester.element(find.byType(EventDetailScreen)),
    )!;
    // R77: registration follows the opening, below the first view.
    await tester.ensureVisible(find.text(l10n.eventDetailRegister));
    await tester.pump();
    await tester.tap(find.text(l10n.eventDetailRegister));
    await tester.pump();
    expect(find.text(l10n.commonActionFailedToast), findsOneWidget);
  });

  for (final (name, status, startsAt, endsAt)
      in <(String, String, String, String?)>[
    ('cancelled', 'cancelled', '2099-12-17T18:00:00Z', null),
    ('ended', 'scheduled', '2000-01-01T10:00:00Z', '2000-01-01T11:00:00Z'),
  ]) {
    testWidgets('hides registration for $name events', (tester) async {
      await _pumpEvent(
        tester,
        _event(
          scheduleStatus: status,
          startsAt: startsAt,
          endsAt: endsAt,
          registrationUrl: 'https://registration.example/tickets',
        ),
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(EventDetailScreen)),
      )!;
      expect(find.text(l10n.eventDetailRegister), findsNothing);
    });
  }

  testWidgets('rejects http registration URLs and keeps exhibition as Event',
      (tester) async {
    await _pumpEvent(
      tester,
      _event(
        eventType: 'exhibition',
        registrationUrl: 'http://registration.example/tickets',
      ),
    );

    final l10n = AppLocalizations.of(
      tester.element(find.byType(EventDetailScreen)),
    )!;
    expect(find.text(l10n.mapMarkerSubjectTypeEvent), findsOneWidget);
    expect(find.text(l10n.eventCreatorEventTypeExhibition), findsNothing);
    expect(find.text(l10n.eventDetailRegister), findsNothing);
    expect(find.byKey(const ValueKey('event-entry-facts')), findsNothing);
  });
}
