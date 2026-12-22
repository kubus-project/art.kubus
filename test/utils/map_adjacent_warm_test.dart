import 'package:art_kubus/services/map_marker_service.dart';
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:art_kubus/utils/map_marker_helper.dart';
import 'package:flutter_test/flutter_test.dart';

class _Warm extends Fake implements MapMarkerService {
  final List<double> padding = [];
  final List<(int?, String?, int?)> signature = [];
  void Function()? duringRead;

  @override
  Future<void> prefetchAdjacentBounds({
    required GeoBounds bounds,
    int? limit,
    int? zoomBucket,
    String? filtersKey,
    double paddingFraction = .30,
  }) async {
    signature.add((zoomBucket, filtersKey, limit));
    padding.add(paddingFraction);
    duringRead?.call();
  }
}

void main() {
  const vienna =
      GeoBounds(south: 48.20, north: 48.24, west: 16.35, east: 16.36);
  late _Warm service;
  late bool current;
  late int updates;

  setUp(() {
    service = _Warm();
    current = true;
    updates = 0;
  });

  Future<void> warm({int zoom = 14, int count = 7, GeoBounds area = vienna}) =>
      MapMarkerHelper.warmAfterSettling(
        bounds: area,
        zoomBucket: zoom,
        markerCount: count,
        limit: 200,
        filtersKey: 'art',
        service: service,
        stillCurrent: () => current,
        onReady: () => updates++,
      );

  testWidgets('only a settled view warms up to one kilometre beyond its edges',
      (tester) async {
    final request = warm();
    await tester.pump(const Duration(milliseconds: 899));
    expect(service.padding, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await request;
    expect(service.padding.single, closeTo(1000 / 4448, .001));
    expect(service.signature.single, (14, 'art', 200));
    expect(updates, 1);
  });

  testWidgets('a late response cannot repaint another view', (tester) async {
    service.duringRead = () => current = false;
    final request = warm();
    await tester.pump(const Duration(seconds: 1));
    await request;
    expect(service.padding, hasLength(1));
    expect(updates, 0);
  });

  testWidgets('close views do not request an outsized neighbourhood',
      (tester) async {
    final request = warm(
        area: const GeoBounds(
      south: 48.20,
      north: 48.201,
      west: 16.35,
      east: 16.351,
    ));
    await tester.pump(const Duration(seconds: 1));
    await request;
    expect(service.padding, [.45]);
  });

  testWidgets(
      'no background demand after navigation, in dense or distant views',
      (tester) async {
    await warm(zoom: 12);
    await warm(count: 100);
    final request = warm();
    current = false;
    await tester.pump(const Duration(seconds: 1));
    await request;
    expect(service.padding, isEmpty);
  });
}
