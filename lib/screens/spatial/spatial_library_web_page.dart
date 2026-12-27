import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../widgets/common/kubus_empty_state.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';

/// The library opened in a browser. The web build keeps no recordings, so
/// there is no list to read or retry, and nothing to do from here.
class SpatialLibraryWebPage extends StatelessWidget
    implements KubusIslandAware {
  const SpatialLibraryWebPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return KubusPage(
      title: l10n.spatialLibraryWord,
      place: KubusPlace.ar,
      slivers: [
        SliverToBoxAdapter(
          child: KubusEmptyState(message: l10n.spatialLibraryOnPhone),
        ),
      ],
    );
  }
}
