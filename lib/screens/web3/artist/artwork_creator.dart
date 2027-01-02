import 'package:flutter/material.dart';

import '../../../widgets/navigation/kubus_island.dart';
import 'artwork_creator_screen.dart';

class ArtworkCreator extends StatelessWidget implements KubusIslandAware {
  final String draftId;

  const ArtworkCreator({super.key, required this.draftId});

  @override
  Widget build(BuildContext context) {
    return ArtworkCreatorScreen(draftId: draftId);
  }
}
