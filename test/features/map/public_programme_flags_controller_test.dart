import 'package:art_kubus/features/map/controller/kubus_map_controller.dart';
import 'package:art_kubus/features/map/map_layers_manager.dart';
import 'package:art_kubus/features/map/nearby/public_programme_flags.dart';
import 'package:art_kubus/features/map/shared/map_marker_filtering.dart';
import 'package:art_kubus/features/map/filters/map_filter_state.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const _institutionId = '0349804d-9f7c-4ed9-8089-6597d56ed972';
const _venueMarkerId = '2426988a-d8d3-46bc-a299-c5d3eeb4dab2';

String _uuid(int n) =>
    '00000000-0000-4000-8000-${n.toRadixString(16).padLeft(12, '0')}';

/// What the shared marker controller receives for a venue with programme: its
/// institution marker, flagged, and nothing else.
void main() {
  late KubusMapController controller;
  final now = DateTime(2026, 12, 11, 12);

  PublicVenueProjection venue(List<Map<String, Object?>> items) {
    final parsed = PublicVenueProjection.fromJson(
      <String, Object?>{
        'markerId': _venueMarkerId,
        'institutionId': _institutionId,
        'name': 'Synthetic venue',
        'lat': 47.793987,
        'lng': 13.0562463,
        'items': items,
      },
      expectedInstitutionId: _institutionId,
    );
    if (parsed == null) throw StateError('fixture venue was rejected');
    return parsed;
  }

  Map<String, Object?> event(int n) => <String, Object?>{
        'id': _uuid(n),
        'type': 'event',
        'title': 'Event $n',
        'startsAt': DateTime(2026, 12, 11, 10).toUtc().toIso8601String(),
        'scheduleStatus': 'scheduled',
      };

  Map<String, Object?> exhibition(int n) => <String, Object?>{
        'id': _uuid(n),
        'type': 'exhibition',
        'title': 'Exhibition $n',
        'startsOn': '2026-11-20',
        'endsOn': '2099-01-07',
        'scheduleStatus': 'scheduled',
      };

  final institution = ArtMarker(
    id: _venueMarkerId,
    name: 'Synthetic venue',
    description: '',
    position: const LatLng(47.793987, 13.0562463),
    type: ArtMarkerType.institution,
    createdAt: DateTime.utc(2026, 1, 1),
    createdBy: 'test',
  );
  final street = ArtMarker(
    id: 'street-gallery',
    name: 'Street gallery',
    description: '',
    position: const LatLng(47.8, 13.06),
    type: ArtMarkerType.exhibition,
    createdAt: DateTime.utc(2026, 1, 1),
    createdBy: 'test',
  );

  setUp(() {
    controller = KubusMapController(
      ids: const KubusMapControllerIds(
        layers: MapLayersIds(
          markerSourceId: 'markers',
          markerLayerId: 'marker-layer',
          markerHitboxLayerId: 'marker-hitbox',
          markerHitboxImageId: 'marker-hitbox-image',
          markerDotLayerId: 'marker-dot',
          markerPulseLayerId: 'marker-pulse',
          cubeLayerId: 'cube-layer',
          cubeIconLayerId: 'cube-icon-layer',
          locationSourceId: 'location',
          locationLayerId: 'location-layer',
        ),
      ),
      debugTracing: false,
      tapConfig: const KubusMapTapConfig(),
      distance: const Distance(),
    );
  });

  test('a venue with programme reaches the controller as one flagged marker',
      () {
    final decorator = ProgrammeFlagDecorator();
    final flags = programmeFlagsByVenueMarker(
      [
        venue([for (var i = 1; i <= 9; i++) event(i), exhibition(20)]),
      ],
      now: now,
    );
    controller.setMarkers(
      decorator.apply(<ArtMarker>[institution, street], flags),
    );
    final rendered = controller.buildRenderedMarkers();
    expect(rendered.map((r) => r.marker.id), <String>[
      _venueMarkerId,
      'street-gallery',
    ]);
    expect(rendered.first.marker.programmeFlags.key, 'xe');
    expect(rendered.first.marker.programmeFlags.events, 9);
    expect(rendered.first.position, institution.position);
    // Nothing is stacked or spiderfied: the venue is alone at its place.
    expect(rendered.first.isSpiderfied, isFalse);
    expect(controller.selectedMarkerStack, isEmpty);
  });

  test('selecting the flagged marker selects the institution marker', () {
    final decorator = ProgrammeFlagDecorator();
    final flags = programmeFlagsByVenueMarker(
      [
        venue([event(1)]),
      ],
      now: now,
    );
    final markers = decorator.apply(<ArtMarker>[institution], flags);
    controller.setMarkers(markers);
    controller.selectMarker(markers.single);
    expect(controller.selectedMarkerId, _venueMarkerId);
    expect(controller.selectedMarkerData?.programmeFlags.key, 'e');
    expect(controller.selectedMarkerStack, hasLength(1));
  });

  test('a refresh with a new read updates the flags on the same marker', () {
    final decorator = ProgrammeFlagDecorator();
    void load(List<Map<String, Object?>> items) => controller.setMarkers(
          decorator.apply(
            <ArtMarker>[institution],
            programmeFlagsByVenueMarker([venue(items)], now: now),
          ),
        );

    String flagKey() => controller
        .buildRenderedMarkers()
        .singleWhere((r) => r.marker.id == _venueMarkerId)
        .marker
        .programmeFlags
        .key;

    load([event(1)]);
    expect(flagKey(), 'e');
    load([event(1), exhibition(2)]);
    expect(flagKey(), 'xe');
    load(const []);
    expect(flagKey(), '');
    expect(controller.buildRenderedMarkers(), hasLength(1));
  });

  test('hiding the institution layer hides the flagged marker with it', () {
    final decorator = ProgrammeFlagDecorator();
    final flags = programmeFlagsByVenueMarker(
      [
        venue([event(1)]),
      ],
      now: now,
    );
    final flagged = decorator.apply(<ArtMarker>[institution], flags);
    final visible = filterVisibleMapMarkers(
      markers: flagged,
      context: KubusMapFilterContext(
        state: KubusMapFilterState(
          visibleContentLayers: <ArtMarkerType>{ArtMarkerType.artwork},
        ),
      ),
    );
    expect(visible, isEmpty);
  });

  test('a street exhibition keeps its own marker, in its own colour kind', () {
    final decorator = ProgrammeFlagDecorator();
    final markers = decorator.apply(
      <ArtMarker>[institution, street],
      programmeFlagsByVenueMarker(
        [
          venue([event(1)]),
        ],
        now: now,
      ),
    );
    controller.setMarkers(markers);
    final byId = {
      for (final r in controller.buildRenderedMarkers()) r.marker.id: r.marker,
    };
    expect(byId['street-gallery']?.type, ArtMarkerType.exhibition);
    expect(byId['street-gallery']?.programmeFlags.key, '');
    expect(byId[_venueMarkerId]?.type, ArtMarkerType.institution);
  });
}
