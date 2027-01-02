import 'dart:async';

import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:art_kubus/core/mobile_shell_registry.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/widgets/detail/public_venue_map_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/qa_font_loader.dart';

const _institutionId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
const _markerId = 'a8de5833-288e-4d5a-8d0a-328b54aa218d';
const _recordId = 'a6efce55-ed20-494a-a40f-67cbe051c8c8';

Map<String, Object?> _payload({String type = 'exhibition'}) => {
      'markerId': _markerId,
      'institutionId': _institutionId,
      'name': 'Synthetic venue',
      'lat': 46.05,
      'lng': 14.5,
      'items': [
        {'id': _recordId, 'type': type, 'title': 'Synthetic programme'},
      ],
    };

class _RouteObserver extends NavigatorObserver {
  Route<dynamic>? pushed;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed = route;
  }
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  test('projection rejects malformed target IDs and unknown types', () {
    expect(
      PublicVenueProjection.fromJson(
        _payload()
          ..['items'] = [
            {'id': 'not-a-uuid', 'type': 'exhibition', 'title': 'Fake'},
          ],
        expectedInstitutionId: _institutionId,
      ),
      isNull,
    );
    expect(
      PublicVenueProjection.fromJson(
        _payload(type: 'organizer'),
        expectedInstitutionId: _institutionId,
      ),
      isNull,
    );
  });

  testWidgets(
      'map action appears only for exact venue and target; routes via marker ID',
      (tester) async {
    final observer = _RouteObserver();
    final tabs = MainTabProvider()..setIndex(3);
    final requests = MapDeepLinkProvider();
    addTearDown(tabs.dispose);
    addTearDown(requests.dispose);
    final projection = PublicVenueProjection.fromJson(
      _payload(),
      expectedInstitutionId: _institutionId,
    )!;
    await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: tabs),
          ChangeNotifierProvider.value(value: requests),
        ],
        child: MaterialApp(
          navigatorObservers: [observer],
          home: Scaffold(
            body: PublicVenueMapAction(
              institutionId: _institutionId,
              itemId: _recordId,
              itemType: 'exhibition',
              label: 'View on map',
              projection: Future.value(projection),
            ),
          ),
        )));
    await tester.pumpAndSettle();
    final action = find.byKey(const ValueKey('public-venue-map-exhibition'));
    expect(action, findsOneWidget);
    final context = tester.element(find.byType(Scaffold));
    MobileShellRegistry.instance.register(context);
    addTearDown(() => MobileShellRegistry.instance.unregister(context));
    observer.pushed = null;
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(tabs.index, 0);
    expect(observer.pushed, isNull);
    final target = requests.takeShellRequest()!.target;
    expect(target.exactMarkerId, _markerId);
    expect(target.subjectId, _recordId);
    expect(target.subjectType, 'exhibition');
    expect(target.preferredLabel, 'Synthetic programme');
    expect(target.preferredPosition?.latitude, 46.05);
    expect(target.preferredPosition?.longitude, 14.5);
    expect(requests.takeShellRequest(), isNull);
  });

  testWidgets('map action is hidden for a different record', (tester) async {
    final projection = PublicVenueProjection.fromJson(
      _payload(),
      expectedInstitutionId: _institutionId,
    )!;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PublicVenueMapAction(
          institutionId: _institutionId,
          itemId: '4c4a9e3f-6a93-4583-aafc-15a6ba0a41ef',
          itemType: 'exhibition',
          label: 'View on map',
          projection: Future.value(projection),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('public-venue-map-exhibition')),
        findsNothing);
  });

  for (final (letters, width) in [(1.0, 390.0), (2.0, 390.0), (2.0, 167.5)]) {
    testWidgets(
        'the place of the link is kept until the answer comes, so nothing '
        'under it moves (letters $letters, width $width)', (tester) async {
      final projection = PublicVenueProjection.fromJson(
        _payload(),
        expectedInstitutionId: _institutionId,
      );
      Future<void> pump(Future<PublicVenueProjection?> answer) =>
          tester.pumpWidget(MaterialApp(
            key: UniqueKey(),
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(letters)),
              child: Scaffold(
                body: SizedBox(
                  width: width,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PublicVenueMapAction(
                        institutionId: _institutionId,
                        itemId: _recordId,
                        itemType: 'exhibition',
                        label: 'Odpri na zemljevidu',
                        projection: answer,
                      ),
                      const SizedBox(key: ValueKey('below'), height: 55),
                    ],
                  ),
                ),
              ),
            ),
          ));
      final link = find.byKey(const ValueKey('public-venue-map-exhibition'));
      double below() =>
          tester.getTopLeft(find.byKey(const ValueKey('below'))).dy;

      final late = Completer<PublicVenueProjection?>();
      await pump(late.future);
      await tester.pump();
      // Kept, and neither seen, spoken nor pressed.
      expect(link, findsNothing);
      expect(find.text('Odpri na zemljevidu').hitTestable(), findsNothing);
      expect(find.semantics.byLabel('Odpri na zemljevidu'), findsNothing);
      final before = below();
      expect(before, width < 200 ? greaterThan(80) : 48);
      late.complete(projection);
      await tester.pumpAndSettle();
      expect(link, findsOneWidget);
      expect(below(), before);

      // Once the answer is "no such place", no empty line stays behind.
      await pump(Future.value(null));
      await tester.pumpAndSettle();
      expect(link, findsNothing);
      expect(below(), 0);
    });
  }
}
