import 'dart:async';

import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/utils/creator_shell_navigation.dart';
import 'package:art_kubus/widgets/navigation/kubus_phone_detail_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/quiet_promotions.dart';

const _event =
    KubusEvent(id: 'hosted-programme-event', title: 'Print workshop');

class _Visits extends EventsProvider {
  final views = <String>[];
  final loads = <String>[];

  @override
  Future<void> recordEventView(String id, {String? source}) async {
    views.add(id);
  }

  @override
  Future<KubusEvent?> fetchEvent(String id, {bool force = false}) async {
    loads.add(id);
    return _event;
  }

  @override
  Future<EventPoapStatus?> fetchEventPoap(
    String eventId, {
    bool force = false,
  }) async =>
      null;

  @override
  Future<List<Exhibition>> loadEventExhibitions(
    String eventId, {
    bool refresh = true,
    int limit = 50,
    int offset = 0,
  }) async =>
      const [];
}

class _LiveViewMediaQuery extends StatelessWidget {
  const _LiveViewMediaQuery({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      MediaQuery.fromView(view: View.of(context), child: child);
}

class _HostedShellLauncher extends StatefulWidget {
  const _HostedShellLauncher();

  @override
  State<_HostedShellLauncher> createState() => _HostedShellLauncherState();
}

class _HostedShellLauncherState extends State<_HostedShellLauncher> {
  Widget? _screen;

  @override
  Widget build(BuildContext context) => DesktopShellScope(
        pushScreen: (screen) => setState(() => _screen = screen),
        popScreen: () => setState(() => _screen = null),
        navigateToRoute: (_) {},
        openNotifications: () {},
        openFunctionsPanel: (_, {Widget? content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: _screen != null,
        child: _screen ??
            Builder(
              builder: (context) => Center(
                child: TextButton(
                  key: const ValueKey('open-hosted-event'),
                  onPressed: () => unawaited(
                    CreatorShellNavigation.openEventDetailWorkspace(
                      context,
                      eventId: _event.id,
                      initialEvent: _event,
                      programmePresentation: true,
                    ),
                  ),
                  child: const Text('Open event'),
                ),
              ),
            ),
      );
}

void main() {
  testWidgets(
    'hosted event keeps one Back and one visit across a phone resize',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final events = _Visits();
      addTearDown(events.dispose);

      final renderErrors = await pumpProductSurface(
        tester,
        size: const Size(1440, 900),
        extraProviders: [
          ChangeNotifierProvider<EventsProvider>.value(value: events),
          ChangeNotifierProvider<PromotionProvider>(
              create: (_) => QuietPromotions()),
        ],
        child: const _LiveViewMediaQuery(child: _HostedShellLauncher()),
      );
      expect(renderErrors, isEmpty);

      await tester.tap(find.byKey(const ValueKey('open-hosted-event')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final detail = find.byType(EventDetailScreen);
      expect(detail, findsOneWidget);
      final originalState = tester.state(detail);
      expect(find.byType(DesktopSubScreen), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text(_event.title), findsOneWidget);
      expect(find.byKey(const Key('page_back')), findsOneWidget);
      expect(
        Navigator.of(tester.element(detail)).canPop(),
        isFalse,
        reason: 'the hosted route is owned by the desktop shell stack',
      );
      expect(events.views, [_event.id]);
      expect(events.loads, [_event.id]);

      tester.view.physicalSize = const Size(390, 844);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(detail, findsOneWidget);
      expect(tester.state(detail), same(originalState));
      expect(find.byType(DesktopSubScreen), findsOneWidget);
      expect(find.byType(KubusPhoneDetailFrame), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text(_event.title), findsOneWidget);
      expect(find.byKey(const Key('page_back')), findsOneWidget);
      expect(events.views, [_event.id]);
      expect(events.loads, [_event.id]);

      tester.view.physicalSize = const Size(1440, 900);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(detail, findsOneWidget);
      expect(tester.state(detail), same(originalState));
      expect(find.byType(DesktopSubScreen), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text(_event.title), findsOneWidget);
      expect(find.byKey(const Key('page_back')), findsOneWidget);
      expect(events.views, [_event.id]);
      expect(events.loads, [_event.id]);

      await tester.tap(find.byKey(const Key('page_back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('open-hosted-event')), findsOneWidget);
      expect(detail, findsNothing);
      expect(events.views, [_event.id]);
      expect(renderErrors, isEmpty);
    },
  );
}
