import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:art_kubus/screens/map_screen.dart';
import 'package:art_kubus/widgets/detail/public_venue_map_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
    final projection = PublicVenueProjection.fromJson(
      _payload(),
      expectedInstitutionId: _institutionId,
    )!;
    await tester.pumpWidget(MaterialApp(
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
    ));
    await tester.pumpAndSettle();
    final action = find.byKey(const ValueKey('public-venue-map-exhibition'));
    expect(action, findsOneWidget);
    final context = tester.element(find.byType(Scaffold));
    await tester.tap(action);
    final route = observer.pushed! as MaterialPageRoute<dynamic>;
    final destination = route.builder(context);
    expect(destination, isA<MapScreen>());
    final map = destination as MapScreen;
    expect(map.initialMarkerId, _markerId);
    expect(map.initialSubjectId, _recordId);
    expect(map.initialSubjectType, 'exhibition');
    expect(map.initialTargetLabel, 'Synthetic programme');
    Navigator.of(context).removeRoute(route);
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
}
