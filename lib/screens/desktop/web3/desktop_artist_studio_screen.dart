import 'package:flutter/material.dart';

import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../web3/artist/artist_studio.dart';
import '../desktop_shell_scope.dart';

/// Desktop hosts the same Studio page as phone, across the desktop grid.
/// KubusPage asks the upright rail whether it already owns Back.
class DesktopArtistStudioScreen extends StatelessWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const DesktopArtistStudioScreen({super.key});

  @override
  KubusPlace? get desktopPlace => KubusPlace.studio;

  @override
  Widget build(BuildContext context) => const ArtistStudio(
        embedded: true,
        showVerificationCard: false,
      );
}
