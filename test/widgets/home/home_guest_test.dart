import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_programme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

void main() {
  testWidgets('a guest sees near first, no cubes, no portrait, one action',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // The link into Community follows an answered read, so the server answers.
    final api = BackendApiService();
    api.setHttpClient(MockClient((_) async => http.Response(
          '{"success":true,"data":[]}',
          200,
          headers: const {'content-type': 'application/json'},
        )));
    addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
    final previous = FlutterError.onError;
    await pumpProductSurface(tester,
        child: const HomeScreen(), size: const Size(390, 2400));
    FlutterError.onError = previous;
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 3));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }

    final titles = tester
        .widgetList<KubusSquareTitle>(find.byType(KubusSquareTitle))
        .toList();
    expect(titles.where((title) => title.stair.isNotEmpty), isEmpty);
    double top(String word) => tester
        .getTopLeft(find
            .byWidgetPredicate((w) => w is KubusSquareTitle && w.title == word))
        .dy;
    expect(top('Near'), lessThan(top('Events')));

    expect(tester.widget<HomeHeader>(find.byType(HomeHeader)).photo, isNull);
    expect(
        find.descendant(
            of: find.byType(HomeHeader), matching: find.byType(HomePhoto)),
        findsNothing);
    expect(tester.getTopLeft(find.text('Welcome')).dx, 21);

    // The community once, at the end of the feed; under Follow the sentence
    // and Sign in. A guest's You has no tabs (review 2, finding 9): its
    // sentence, then the feed under its own name.
    final follow = find.ancestor(
        of: find.textContaining('Follow people and venues'),
        matching: find.byType(HomeMessage));
    expect(tester.widget<HomeMessage>(follow).action?.label, 'Sign in');
    expect(find.byType(HomeTabs), findsNothing);
    expect(find.widgetWithText(HomeHeading, 'Feed'), findsOneWidget);
    expect(find.text('Explore the community', skipOffstage: false),
        findsOneWidget);
    expect(find.text('Use my location'), findsOneWidget);
    // Without a location Near offers only that; the events have their own way
    // to the map.
    expect(
        find.descendant(
            of: find.byType(HomeProgramme), matching: find.text('On the map')),
        findsOneWidget);
    expect(find.text('On the map'), findsOneWidget);

    // Pressed where the device gives no location, the button says so.
    const refused =
        'Unable to determine your location. Turn on location or search for a '
        'place.';
    expect(find.text(refused), findsNothing);
    await tester.tap(find.text('Use my location'));
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text(refused), findsOneWidget);
    expect(find.text('Use my location'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });
}
