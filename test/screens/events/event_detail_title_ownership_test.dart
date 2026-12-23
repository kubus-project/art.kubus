import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

const _eventTitle = 'Winter walk (past)';

KubusEvent _event() => const KubusEvent(
      id: 'event-title-1',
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
      isPublicEntityView: true,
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
    'event on mobile: one event title appears without a brand strip',
    (tester) async {
      final renderErrors = await _pump(
        tester,
        size: const Size(390, 844),
        child: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _shell(EventDetailScreen(
                    eventId: _event().id,
                    initialEvent: _event(),
                  )),
                ),
              ),
              child: const Text('Open event'),
            ),
          ),
        ),
      );
      expect(renderErrors, isEmpty);
      await tester.tap(find.text('Open event'));
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsNothing);
      expect(find.byKey(const Key('page_back')), findsOneWidget);
      expect(find.byType(KubusPhoneIsland), findsOneWidget);
      expect(find.byType(SafeArea), findsWidgets);
      expect(find.text('art.kubus'), findsNothing);
      expect(
        find.text(_eventTitle),
        findsOneWidget,
        reason: 'one entity title, in the body',
      );
      await tester.tap(find.byKey(const Key('page_back')));
      await tester.pumpAndSettle();
      expect(find.text('Open event'), findsOneWidget);
    },
  );

  testWidgets(
    'event inside a desktop sub-screen: no second bar above the shell header',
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

      expect(find.byType(AppBar), findsNothing);
      expect(find.text('art.kubus'), findsNothing);
      expect(
        find.byKey(const Key('page_back')),
        findsOneWidget,
        reason: 'one Back control, owned by the shell header',
      );
    },
  );
}
