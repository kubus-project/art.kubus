import 'dart:async';

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

const _eventTitle = 'Winter walk (past)';

KubusEvent _event() => const KubusEvent(
      id: 'event-title-hosted-1',
      title: _eventTitle,
      description: 'A guided winter walk past the riverside murals.',
      locationName: 'Ljubljana riverside',
      city: 'Ljubljana',
      country: 'SI',
    );

DesktopShellScope _shell(Widget child) => DesktopShellScope(
      pushScreen: (_) {},
      popScreen: () {},
      navigateToRoute: (_) {},
      openNotifications: () {},
      openFunctionsPanel: (_, {Widget? content}) {},
      setFunctionsPanelContent: (_) {},
      closeFunctionsPanel: () {},
      canPop: true,
      child: child,
    );

/// Renders the surface and restores FlutterError.onError before any expect(),
/// so a failing expectation reports instead of hanging the binding.
Future<List<String>> _pump(
  WidgetTester tester, {
  required Size size,
  required Widget child,
}) async {
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(tester, size: size, child: child);
  FlutterError.onError = prior;
  return errors;
}

Finder _bodyTitle(String title) => find.descendant(
      of: find.byType(KubusPage),
      matching: find.text(title),
    );

void main() {
  // The record reads load the stored session first; without a mock the secure
  // storage plugin never answers in a widget test.
  setUp(() {
    // A store of its own: a read left in an earlier test's fake clock would
    // never finish in this one.
    BackendApiService().resetCredentialStoreForTesting();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  testWidgets(
    'a matching route label leaves the event title in the body',
    (tester) async {
      final renderErrors = await _pump(
        tester,
        size: const Size(1440, 900),
        child: _shell(
          DesktopSubScreen(
            title: _eventTitle,
            child: EventDetailScreen(
              eventId: _event().id,
              initialEvent: _event(),
            ),
          ),
        ),
      );
      expect(renderErrors, isEmpty);

      expect(find.byType(KubusPage), findsOneWidget);
      expect(find.byType(KubusPhoneIsland), findsNothing);
      expect(
        _bodyTitle(_eventTitle),
        findsOneWidget,
        reason: 'the record owns the event title',
      );
      expect(find.text(_eventTitle), findsOneWidget);
      expect(
        find.text('Event'),
        findsOneWidget,
        reason: 'the kicker stays in the body',
      );
    },
  );

  for (final kind in ['event', 'exhibition']) {
    testWidgets('on a very wide window the $kind keeps the 1440 grid, centred',
        (tester) async {
      final renderErrors = await _pump(
        tester,
        size: const Size(2400, 1300),
        child: _shell(
          DesktopSubScreen(
            title: kind,
            child: kind == 'event'
                ? EventDetailScreen(
                    eventId: _event().id,
                    initialEvent: _event(),
                  )
                : const ExhibitionDetailScreen(
                    exhibitionId: 'exhibition-wide-1',
                    initialExhibition: Exhibition(
                      id: 'exhibition-wide-1',
                      title: _eventTitle,
                    ),
                  ),
          ),
        ),
      );
      expect(renderErrors, isEmpty);
      final page = tester.getRect(find.byType(KubusPage));
      expect(page.left, 480);
      expect(page.width, 1440);
      expect(
          tester.getRect(_bodyTitle(_eventTitle)).left, closeTo(480 + 920, 1));
    });
  }

  testWidgets(
    'a raw deep link (sub-screen labelled Event) keeps the body title',
    (tester) async {
      final renderErrors = await _pump(
        tester,
        size: const Size(1440, 900),
        child: _shell(
          DesktopSubScreen(
            title: 'Event',
            child: EventDetailScreen(
              eventId: _event().id,
              initialEvent: _event(),
            ),
          ),
        ),
      );
      expect(renderErrors, isEmpty);

      expect(
        _bodyTitle(_eventTitle),
        findsOneWidget,
        reason: 'no shell header carries the event title, so the body keeps it',
      );
    },
  );

  testWidgets(
    'mobile (no desktop shell): the body keeps the event title',
    (tester) async {
      final renderErrors = await _pump(
        tester,
        size: const Size(390, 844),
        child: EventDetailScreen(
          eventId: _event().id,
          initialEvent: _event(),
        ),
      );
      expect(renderErrors, isEmpty);

      expect(_bodyTitle(_eventTitle), findsOneWidget);
    },
  );

  testWidgets('a past event shows its end state and a single date head',
      (tester) async {
    final event = KubusEvent(
      id: 'event-ended-head',
      title: 'Pastellzeichnungen und Druckgrafik aus der Sammlung',
      startsAt: DateTime.utc(2020, 5, 6, 18),
      endsAt: DateTime.utc(2020, 5, 6, 20),
      scheduleStatus: 'scheduled',
      locationName: 'Stadtgalerie',
      city: 'Ljubljana',
    );
    final renderErrors = await _pump(
      tester,
      size: const Size(390, 844),
      child: EventDetailScreen(eventId: event.id, initialEvent: event),
    );
    expect(renderErrors, isEmpty);

    expect(find.text('Pastellzeichnungen und Druckgrafik aus der Sammlung'),
        findsOneWidget);
    expect(find.text('Event · Ended'), findsOneWidget);
    expect(find.textContaining('Scheduled'), findsNothing);
    expect(find.byKey(const ValueKey<String>('programme-schedule-head')),
        findsOneWidget);
    expect(find.text('Stadtgalerie, Ljubljana'), findsOneWidget);
  });

  testWidgets('a cancelled event carries a warning', (tester) async {
    final event = KubusEvent(
      id: 'event-cancelled-head',
      title: 'Cancelled workshop',
      startsAt: DateTime.utc(2030, 5, 6, 18),
      endsAt: DateTime.utc(2030, 5, 6, 20),
      scheduleStatus: 'cancelled',
    );
    await _pump(
      tester,
      size: const Size(390, 844),
      child: EventDetailScreen(eventId: event.id, initialEvent: event),
    );

    expect(find.text('Event · Cancelled'), findsOneWidget);
    expect(find.textContaining('Ended'), findsNothing);
    expect(find.textContaining('Scheduled'), findsNothing);
  });

  testWidgets('an ordinary coming event does not say Scheduled',
      (tester) async {
    final event = KubusEvent(
      id: 'event-coming-head',
      title: 'Future workshop',
      startsAt: DateTime.utc(2030, 5, 6, 18),
      endsAt: DateTime.utc(2030, 5, 6, 20),
      scheduleStatus: 'scheduled',
    );
    await _pump(
      tester,
      size: const Size(390, 844),
      child: EventDetailScreen(eventId: event.id, initialEvent: event),
    );

    expect(find.textContaining('Scheduled'), findsNothing);
    expect(find.textContaining('Postponed'), findsNothing);
    expect(find.textContaining('Cancelled'), findsNothing);
    expect(find.textContaining('Ended'), findsNothing);
  });

  testWidgets('a postponed event carries its warning', (tester) async {
    final event = KubusEvent(
      id: 'event-postponed-head',
      title: 'Postponed workshop',
      startsAt: DateTime.utc(2030, 5, 6, 18),
      endsAt: DateTime.utc(2030, 5, 6, 20),
      scheduleStatus: 'postponed',
    );
    await _pump(
      tester,
      size: const Size(390, 844),
      child: EventDetailScreen(eventId: event.id, initialEvent: event),
    );

    expect(find.text('Event · Postponed'), findsOneWidget);
    expect(find.textContaining('Scheduled'), findsNothing);
    expect(find.textContaining('Ended'), findsNothing);
  });

  testWidgets('unknown programme records show a square mark, not a top line',
      (tester) async {
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    for (final kind in ['event', 'exhibition']) {
      // The answer is on its way until the page has been measured.
      final answer = Completer<http.Response>();
      BackendApiService().setHttpClient(MockClient((_) => answer.future));
      final page = kind == 'event'
          ? const EventDetailScreen(eventId: 'event-loading')
          : const ExhibitionDetailScreen(exhibitionId: 'exhibition-loading');
      final renderErrors = await _pump(
        tester,
        size: const Size(1440, 900),
        child: _shell(DesktopSubScreen(title: kind, child: page)),
      );
      expect(renderErrors, isEmpty);

      final square = find.byWidgetPredicate(
        (widget) =>
            widget is InlineLoading &&
            widget.width == 34 &&
            widget.height == 34 &&
            widget.semanticLabel != null,
      );
      final rect = tester.getRect(square);
      expect(rect.width, closeTo(34, 0.1));
      expect(rect.height, closeTo(34, 0.1));
      expect(
        find.byWidgetPredicate(
          (widget) => widget is InlineLoading && widget.height == 4,
        ),
        findsNothing,
      );
      final cover = tester.widget<KubusPage>(find.byType(KubusPage)).cover!;
      expect(
        rect.top,
        greaterThanOrEqualTo(tester.getRect(find.byWidget(cover)).bottom),
      );
      answer.complete(http.Response('{}', 404));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
