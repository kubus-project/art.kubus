import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../models/public_venue_projection.dart';
import '../../utils/map_coordinate_rules.dart';
import '../../utils/map_navigation.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';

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
    this.fallback,
  });

  final String institutionId;
  final String itemId;
  final String itemType;
  final String label;
  final Future<PublicVenueProjection?> projection;

  /// Shown once the read has settled without a marker for this record.
  final Widget? fallback;

  @override
  Widget build(BuildContext context) => FutureBuilder<PublicVenueProjection?>(
        future: projection,
        builder: (context, snapshot) {
          final none = snapshot.connectionState == ConnectionState.done
              ? fallback ?? const SizedBox.shrink()
              : const SizedBox.shrink();
          final venue = snapshot.data;
          if (venue == null ||
              !isUsableMapCoordinate(venue.latitude, venue.longitude)) {
            return none;
          }
          final item = venue.institutionId == institutionId
              ? venue.itemForTarget(itemId, itemType)
              : null;
          if (item == null) return none;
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
            icon: const KubusIcon(KubusGlyph.map, size: 20),
            label: Text(label),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              alignment: AlignmentDirectional.topStart,
              minimumSize: const Size(44, 48),
              textStyle: KubusFamilyType.of(context).small.copyWith(
                    fontSize: 15,
                    height: 21 / 15,
                    letterSpacing: 0,
                  ),
              foregroundColor: KubusFamilyColors.of(context).active,
            ),
          );
        },
      );
}
