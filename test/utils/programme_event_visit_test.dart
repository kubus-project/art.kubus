import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/utils/creator_shell_navigation.dart';
import 'package:art_kubus/widgets/navigation/kubus_phone_detail_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/quiet_promotions.dart';

const _event = KubusEvent(id: 'programme-visit', title: 'Print workshop');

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

void main() {
  testWidgets('one event visit across desktop to phone and back',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final events = _Visits();
    addTearDown(events.dispose);
    final previous = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [
        ChangeNotifierProvider<EventsProvider>.value(value: events),
        ChangeNotifierProvider<PromotionProvider>(
            create: (_) => QuietPromotions()),
      ],
      child: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => CreatorShellNavigation.openEventDetailWorkspace(
              context,
              eventId: _event.id,
              initialEvent: _event,
              programmePresentation: true,
            ),
            child: const Text('Visit'),
          ),
        ),
      ),
    );
    FlutterError.onError = previous;
    expect(errors, isEmpty);
    await tester.tap(find.text('Visit'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final detail = find.byType(EventDetailScreen);
    final original = tester.state(detail);
    expect(events.views, [_event.id]);
    expect(find.byType(KubusPhoneDetailFrame), findsNothing);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    expect(find.byType(KubusPhoneDetailFrame), findsOneWidget);
    expect(events.views, [_event.id]);
    expect(tester.state(detail), same(original));

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pump();
    expect(find.byType(KubusPhoneDetailFrame), findsNothing);
    expect(events.views, [_event.id]);
    expect(events.loads, [_event.id]);
    expect(tester.state(detail), same(original));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Visit'), findsOneWidget);
  });
}
