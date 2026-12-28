import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/services/ar_integration_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('AR discovery preserves an unknown total and increments a known total',
      () async {
    final service = ARIntegrationService();
    const location = LatLng(46.051, 14.5088);
    service.setCurrentLocationForTesting(location);
    Artwork? discovered;
    service.onArtworkDiscovered = (artwork) => discovered = artwork;

    Artwork artwork(int? count) => Artwork(
          id: 'synthetic-artwork',
          title: 'Synthetic mural',
          artist: 'Synthetic maker',
          description: '',
          rewards: 0,
          position: location,
          createdAt: DateTime.utc(2020, 1, 1),
          discoveryCount: count,
        );

    await service.discoverArtwork(artwork(null));
    expect(discovered?.reportedDiscoveryCount, isNull);

    await service.discoverArtwork(artwork(7));
    expect(discovered?.reportedDiscoveryCount, 8);

    service.onArtworkDiscovered = null;
    service.setCurrentLocationForTesting(null);
  });
}
