import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../models/public_venue_projection.dart';
import '../../utils/map_coordinate_rules.dart';
import '../../utils/map_navigation.dart';

/// Shows a map action only after the anonymous projection proves that this
/// exact public record is on this institution's canonical venue marker.
class PublicVenueMapAction extends StatelessWidget {
  const PublicVenueMapAction({
    super.key,
    required this.institutionId,
    required this.itemId,
    required this.itemType,
    required this.label,
    required this.projection,
  });

  final String institutionId;
  final String itemId;
  final String itemType;
  final String label;
  final Future<PublicVenueProjection?> projection;

  @override
  Widget build(BuildContext context) => FutureBuilder<PublicVenueProjection?>(
        future: projection,
        builder: (context, snapshot) {
          final venue = snapshot.data;
          if (venue == null ||
              !isUsableMapCoordinate(venue.latitude, venue.longitude)) {
            return const SizedBox.shrink();
          }
          final item = venue.institutionId == institutionId
              ? venue.itemForTarget(itemId, itemType)
              : null;
          if (item == null) return const SizedBox.shrink();
          return TextButton.icon(
            key: ValueKey<String>('public-venue-map-$itemType'),
            onPressed: () => MapNavigation.open(
              context,
              center: LatLng(venue.latitude, venue.longitude),
              zoom: 16,
              autoFollow: false,
              initialMarkerId: venue.markerId,
              initialSubjectId: item.id,
              initialSubjectType: item.type,
              initialTargetLabel: item.title,
            ),
            icon: const Icon(Icons.map_outlined, size: 18),
            label: Text(label),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              alignment: Alignment.centerLeft,
              minimumSize: const Size(44, 44),
            ),
          );
        },
      );
}
