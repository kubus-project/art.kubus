import 'package:flutter/material.dart';

import '../../../widgets/navigation/kubus_island.dart';
import 'artwork_creator_screen.dart';

class ArtworkCreator extends StatelessWidget implements KubusIslandAware {
  final String draftId;
  final VoidCallback? onCreated;
  final bool forceDraftOnly;

  const ArtworkCreator({
    super.key,
    required this.draftId,
    this.onCreated,
    this.forceDraftOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return ArtworkCreatorScreen(
      draftId: draftId,
      onCreated: onCreated,
      forceDraftOnly: forceDraftOnly,
    );
  }
}
