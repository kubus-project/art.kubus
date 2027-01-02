import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/features/map/session/kubus_map_session_memory.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('home nearby falls back to a meaningful remembered map area', () {
    final camera = KubusMapSessionCamera(
      center: const LatLng(46.05, 14.5),
      zoom: 12,
    );
    final scope = resolveHomeNearbyScope(mapCamera: camera);
    expect(scope.origin, const LatLng(46.05, 14.5));
    expect(scope.isMapArea, isTrue);
  });

  test('home nearby ignores world view and prefers an available device fix',
      () {
    final world = resolveHomeNearbyScope(
      mapCamera: const KubusMapSessionCamera(center: LatLng(0, 0), zoom: 4.9),
    );
    expect(world.origin, isNull);
    expect(world.isMapArea, isFalse);

    const device = LatLng(46.1, 14.6);
    final scope = resolveHomeNearbyScope(
      currentPosition: device,
      mapCamera: const KubusMapSessionCamera(center: LatLng(0, 0), zoom: 12),
    );
    expect(scope.origin, device);
    expect(scope.isMapArea, isFalse);
  });

  test('map-area nearby rows do not claim a distance from the visitor', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    const camera = KubusMapSessionCamera(
      center: LatLng(46.05, 14.5),
      zoom: 12,
    );
    final mapScope = resolveHomeNearbyScope(mapCamera: camera);
    expect(mapScope.detailLabel(l10n, 840), l10n.mapNearArea);

    final deviceScope = resolveHomeNearbyScope(
      currentPosition: const LatLng(46.05, 14.5),
      mapCamera: camera,
    );
    expect(deviceScope.detailLabel(l10n, 840), '840 m');
    expect(deviceScope.detailLabel(AppLocalizationsSl(), 4812), '4,8 km');
  });

  test('session memory exposes the last remembered camera', () {
    final memory = KubusMapSessionMemory();
    memory.rememberCamera(const LatLng(46.05, 14.5), 12);
    expect(memory.camera?.center, const LatLng(46.05, 14.5));
    expect(memory.camera?.zoom, 12);
    memory.dispose();
  });
}
