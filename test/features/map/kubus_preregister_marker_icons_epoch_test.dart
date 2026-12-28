import 'dart:async';
import 'dart:typed_data';

import 'package:art_kubus/features/map/shared/map_screen_shared_helpers.dart';
import 'package:art_kubus/features/map/shared/map_marker_lod.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/utils/map_marker_icon_ids.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/map/kubus_map_marker_features.dart';
import 'package:art_kubus/widgets/map/kubus_map_marker_rendering.dart';
import 'package:art_kubus/widgets/map/marker_model.dart';
import 'package:art_kubus/widgets/map_marker_style_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

class _ControlledImageController implements ml.MapLibreMapController {
  _ControlledImageController({this.onAddImage, this.rejectAdds = false});

  final void Function(String imageId)? onAddImage;
  final bool rejectAdds;
  final Completer<void> firstAddEntered = Completer<void>();
  final Completer<void> releaseAdds = Completer<void>();
  final List<String> addedIds = <String>[];

  @override
  Future<void> addImage(String imageId, Uint8List bytes, [bool sdf = false]) {
    addedIds.add(imageId);
    if (!firstAddEntered.isCompleted) firstAddEntered.complete();
    onAddImage?.call(imageId);
    if (rejectAdds) {
      return Future<void>.error(
        StateError('test: image registration refused'),
      );
    }
    return releaseAdds.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ArtMarker _marker() => ArtMarker(
      id: 'epoch-test-marker',
      name: 'Epoch test marker',
      description: 'Canonical marker icon test',
      position: const LatLng(46.056946, 14.505751),
      type: ArtMarkerType.artwork,
      artworkId: 'epoch-test-artwork',
      createdAt: DateTime.utc(2026, 10, 13),
      createdBy: 'test-user',
    );

Future<void> _preregister({
  required ml.MapLibreMapController controller,
  required Set<String> registry,
  required bool Function() shouldAbort,
  double zoom = 13,
  Set<String> streetImageMarkerIds = const <String>{},
  KubusMarkerImageRegistrationBudget? registrationBudget,
}) =>
    kubusPreregisterMarkerIcons(
      controller: controller,
      registeredMapImages: registry,
      markers: <ArtMarker>[_marker()],
      isDark: false,
      useClustering: false,
      zoom: zoom,
      streetImageMarkerIds: streetImageMarkerIds,
      registrationBudget: registrationBudget,
      clusterGridLevelForZoom: (_) => 8,
      sortClustersBySizeDesc: true,
      scheme: ThemeData.light().colorScheme,
      roles: KubusColorRoles.light,
      pixelRatio: 1,
      resolveMarkerIcon: KubusMapMarkerHelpers.resolveArtMarkerIcon,
      resolveMarkerBaseColor: (_) => Colors.blue,
      shouldAbort: shouldAbort,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'canonical icon registration completes when healthy and drops stale epoch results',
    (tester) async {
      await tester.runAsync(() async {
        final healthyRegistry = <String>{};
        final healthyController = _ControlledImageController();
        final healthyRun = _preregister(
          controller: healthyController,
          registry: healthyRegistry,
          shouldAbort: () => false,
        );
        await healthyController.firstAddEntered.future
            .timeout(const Duration(seconds: 10));
        healthyController.releaseAdds.complete();
        await healthyRun.timeout(const Duration(seconds: 10));
        expect(healthyController.addedIds, hasLength(2));
        expect(healthyRegistry, hasLength(2));

        var styleEpoch = 7;
        final capturedEpoch = styleEpoch;
        final staleBudget = KubusMarkerImageRegistrationBudget();
        final staleRegistry = <String>{...healthyRegistry};
        final staleController = _ControlledImageController(
          onAddImage: (_) {
            styleEpoch += 1;
            // A new style epoch replaces the registry while addImage is
            // outstanding. Completion from the old style must not re-add it.
            staleRegistry.clear();
          },
        );
        final staleRun = _preregister(
          controller: staleController,
          registry: staleRegistry,
          shouldAbort: () => styleEpoch != capturedEpoch,
          zoom: 18,
          streetImageMarkerIds: <String>{_marker().id},
          registrationBudget: staleBudget,
        );
        await staleController.firstAddEntered.future
            .timeout(const Duration(seconds: 10));
        expect(staleController.addedIds, isNotEmpty);
        staleController.releaseAdds.complete();
        await staleRun.timeout(const Duration(seconds: 10));
        expect(staleRegistry, isEmpty);
        expect(staleBudget.streetImageCount, 0,
            reason: 'a stale epoch must not consume the street-image budget');

        final refusedRegistry = <String>{...healthyRegistry};
        final refusedBudget = KubusMarkerImageRegistrationBudget();
        final refusedController = _ControlledImageController(rejectAdds: true);
        final refusedRun = _preregister(
          controller: refusedController,
          registry: refusedRegistry,
          shouldAbort: () => false,
          zoom: 18,
          streetImageMarkerIds: <String>{_marker().id},
          registrationBudget: refusedBudget,
        );
        await refusedController.firstAddEntered.future
            .timeout(const Duration(seconds: 10));
        await refusedRun.timeout(const Duration(seconds: 10));
        expect(
          refusedBudget.streetImageCount,
          0,
          reason: 'a refused image must not consume the street-image budget',
        );
        expect(refusedRegistry, equals(healthyRegistry));
      }).timeout(const Duration(seconds: 20));
    },
  );

  testWidgets('spent street image budget keeps the normal artwork and size',
      (tester) async {
    await tester.runAsync(() async {
      final marker = _marker();
      final registry = <String>{};
      final budget = KubusMarkerImageRegistrationBudget();
      final streetBytes = KubusMarkerLod.maxRegisteredStreetImagePixelBytes;
      expect(budget.tryReserveStreetPair(<int>[streetBytes]), isTrue);
      budget.completeStreetPair(
        reservedPixelBytes: <int>[streetBytes],
        registeredPixelBytes: <int>[streetBytes],
      );
      final controller = _ControlledImageController();
      final run = _preregister(
        controller: controller,
        registry: registry,
        shouldAbort: () => false,
        zoom: 18,
        streetImageMarkerIds: <String>{marker.id},
        registrationBudget: budget,
      );
      await controller.firstAddEntered.future.timeout(
        const Duration(seconds: 10),
      );
      controller.releaseAdds.complete();
      await run.timeout(const Duration(seconds: 10));

      final model = MarkerModel.forMarker(marker);
      final baseId = MapMarkerIconIds.markerBase(
        typeName: model.key,
        tierName: marker.signalTier.name,
        isDark: false,
        promoted: marker.isPromoted,
        flagKey: marker.programmeFlags.key,
      );
      final selectedId = MapMarkerIconIds.markerSelected(
        typeName: model.key,
        tierName: marker.signalTier.name,
        isDark: false,
        promoted: marker.isPromoted,
        flagKey: marker.programmeFlags.key,
      );
      expect(registry, containsAll(<String>[baseId, selectedId]));
      expect(registry.where((id) => id.contains('_street')), isEmpty);
      expect(budget.streetImageCount, 1);
      expect(budget.streetPixelBytesRegistered, streetBytes);

      final feature = await kubusMarkerFeatureFor(
        controller: controller,
        registeredMapImages: registry,
        marker: marker,
        isDark: false,
        scheme: ThemeData.light().colorScheme,
        roles: KubusColorRoles.light,
        pixelRatio: 1,
        zoom: 18,
        shouldAbort: () => false,
        resolveMarkerIcon: KubusMapMarkerHelpers.resolveArtMarkerIcon,
        resolveMarkerBaseColor: (_) => Colors.blue,
      );
      final properties = feature['properties']! as Map<String, dynamic>;
      expect(properties['icon'], baseId);
      expect(properties['iconSelected'], selectedId);
      expect(properties['iconRasterScale'], 1);
      expect(properties['symbolClass'], 'artwork');
      expect(
        MapMarkerStyleConfig.symbolSquareWidthPx(18, pitched: true),
        closeTo(116, 0.5),
        reason: 'the fallback keeps the approved artwork curve at zoom 18',
      );
    }).timeout(const Duration(seconds: 20));
  });
}
