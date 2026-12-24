import 'package:art_kubus/features/map/shared/map_target_marker_read_state.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('a view confirmation keeps late target hydration available to Nearby',
      () {
    final state = MapTargetMarkerReadState();
    final marker = ArtMarker(
      id: 'target-marker',
      name: 'Target',
      description: '',
      position: const LatLng(46, 14),
      type: ArtMarkerType.artwork,
      artworkId: 'target-work',
      createdAt: DateTime(2026),
      createdBy: 'test',
    );
    final artwork = Artwork(
      id: 'target-work',
      title: 'Target work',
      artist: 'Test artist',
      description: '',
      position: const LatLng(46, 14),
      rewards: 0,
      createdAt: DateTime(2026),
      arMarkerId: marker.id,
    );

    expect(state.recordSupersededTargetArtworks([marker]), isTrue);
    expect(state.artworksForNearby([artwork]), isEmpty);

    state.confirmViewRead([marker]);

    expect(state.artworksForNearby([artwork]), [artwork]);
    expect(state.recordSupersededTargetArtworks([marker]), isFalse);
    expect(state.artworksForNearby([artwork]), [artwork]);
  });
}
