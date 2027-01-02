import 'package:flutter/material.dart';

import '../../../services/share/share_types.dart';
import '../../../widgets/artwork_detail/artwork_detail_page.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../desktop_shell_scope.dart';

class DesktopArtworkDetailScreen extends StatelessWidget
    with DesktopPageHead
    implements KubusIslandAware {
  final String artworkId;
  final bool showAppBar;
  final String? attendanceMarkerId;
  final ShareEntityType publicEntityType;
  final String? publicEntityId;
  String get publicEntryId => publicEntityId ?? artworkId;

  /// The reader came from the map, so a find can lead back to it.
  final bool openedFromMap;

  const DesktopArtworkDetailScreen({
    super.key,
    required this.artworkId,
    this.showAppBar = false,
    this.attendanceMarkerId,
    this.publicEntityType = ShareEntityType.artwork,
    this.publicEntityId,
    this.openedFromMap = false,
  });

  @override
  KubusPlace get desktopPlace => KubusPlace.map;

  @override
  bool get ownsDesktopBack => true;

  @override
  Widget build(BuildContext context) => ArtworkDetailPage(
        key: ValueKey(
            (artworkId, publicEntityType, publicEntryId, attendanceMarkerId)),
        desktop: true,
        artworkId: artworkId,
        attendanceMarkerId: attendanceMarkerId,
        publicEntityType: publicEntityType,
        publicEntryId: publicEntryId,
        openedFromMap: openedFromMap,
      );
}
