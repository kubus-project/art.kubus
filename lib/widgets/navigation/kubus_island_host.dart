import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/place_navigation.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import 'kubus_island.dart';
import 'kubus_island_entries.dart';
import 'kubus_island_panel.dart';
import 'kubus_place.dart';

/// The island at the bottom of a phone screen, connected to the app.
///
/// The main shell gives [onMainPlace]. A page opened over the shell leaves it
/// out and gets the same island: a main place then goes back to the tabs.
class KubusPhoneIsland extends StatelessWidget {
  const KubusPhoneIsland({super.key, required this.current, this.onMainPlace});

  /// The place this screen belongs to.
  final KubusPlace current;
  final ValueChanged<KubusPlace>? onMainPlace;

  @override
  Widget build(BuildContext context) {
    final entries = watchKubusIslandEntries(
      context,
      selected: {current},
      desktop: false,
    );

    void choose(KubusPlace place) {
      final shell = onMainPlace;
      if (shell != null && KubusPlace.main.contains(place)) {
        shell(place);
      } else {
        unawaited(openPlaceOnPhone(context, place));
      }
    }

    Future<void> open() async {
      final place = await showKubusIslandPanel(context, {current});
      if (place != null && context.mounted) choose(place);
    }

    return SizedBox(
      height: KubusIslandMetrics.slot(context),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            KubusSpace.s8,
            0,
            KubusSpace.s8,
            KubusIslandMetrics.bottomGap(context),
          ),
          child: KubusIsland(
            semanticLabel: AppLocalizations.of(context)!.mobileNavSemanticLabel,
            entries: [
              for (final entry in entries)
                if (KubusPlace.main.contains(entry.place)) entry,
            ],
            onOpen: open,
            onPressed: (place) {
              // In the shell the current place is where the person already is,
              // so pressing it opens the island.
              if (place == current && onMainPlace != null) {
                unawaited(open());
              } else {
                choose(place);
              }
            },
          ),
        ),
      ),
    );
  }
}
