import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../models/public_venue_projection.dart';
import '../../utils/map_coordinate_rules.dart';
import '../../utils/map_navigation.dart';
import '../../utils/kubus_family_tokens.dart';
import 'place_square.dart' show placeLinkStyle;

/// The written link to the map. Beside another line its words stand in the
/// target's middle, under one they start at its top.
Widget openOnMapLink(
  BuildContext context, {
  Key? key,
  required String label,
  required VoidCallback? onPressed,
  required bool beside,
}) =>
    TextButton(
      key: key,
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        alignment: beside
            ? AlignmentDirectional.centerStart
            : AlignmentDirectional.topStart,
        minimumSize: const Size(44, 48),
        textStyle: placeLinkStyle(context),
        foregroundColor: KubusFamilyColors.of(context).active,
      ),
      child: Text(label),
    );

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
    this.beside = false,
  });

  final String institutionId;
  final String itemId;
  final String itemType;
  final String label;
  final Future<PublicVenueProjection?> projection;

  /// Shown once the read has settled without a marker for this record.
  final Widget? fallback;

  /// See [openOnMapLink].
  final bool beside;

  @override
  Widget build(BuildContext context) => FutureBuilder<PublicVenueProjection?>(
        future: projection,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            // Under a line the place of the link is kept while the answer is
            // on its way, so that the actions below do not move when it comes.
            return beside
                ? const SizedBox.shrink()
                : Visibility(
                    visible: false,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: _link(context, null),
                  );
          }
          final none = fallback ?? const SizedBox.shrink();
          final venue = snapshot.data;
          if (venue == null ||
              !isUsableMapCoordinate(venue.latitude, venue.longitude)) {
            return none;
          }
          final item = venue.institutionId == institutionId
              ? venue.itemForTarget(itemId, itemType)
              : null;
          if (item == null) return none;
          return _link(
            context,
            () => MapNavigation.open(
              context,
              center: LatLng(venue.latitude, venue.longitude),
              zoom: 16,
              autoFollow: false,
              initialMarkerId: venue.markerId,
              initialSubjectId: item.id,
              initialSubjectType: item.type,
              initialTargetLabel: item.title,
            ),
          );
        },
      );

  Widget _link(BuildContext context, VoidCallback? onPressed) => openOnMapLink(
        context,
        key: onPressed == null
            ? null
            : ValueKey<String>('public-venue-map-$itemType'),
        label: label,
        onPressed: onPressed,
        beside: beside,
      );
}
