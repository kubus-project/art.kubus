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
    // The bar holds the five places. What is one's own and not among them
    // (the island opened lists it) lights Profile here.
    final barPlace = switch (current) {
      KubusPlace.saved ||
      KubusPlace.invites ||
      KubusPlace.settings ||
      KubusPlace.wallet =>
        KubusPlace.profile,
      _ => current,
    };
    final entries = watchKubusIslandEntries(
      context,
      selected: {barPlace},
      desktop: false,
    );

    // The IME removes the bar, even underneath a pushed sign-in route.
    final page = ModalRoute.of(context)?.subtreeContext ?? context;
    void choose(KubusPlace place) {
      final shell = onMainPlace;
      if (shell != null && KubusPlace.main.contains(place)) {
        shell(place);
      } else {
        unawaited(openPlaceOnPhone(page, place));
      }
    }

    Future<void> open() async {
      final place = await showKubusIslandPanel(context, {current},
          desktopShell: onMainPlace == null ? null : false);
      if (place != null && page.mounted) choose(place);
    }

    return SizedBox(
      height: KubusIslandMetrics.slot(context),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            KubusSpace.s8 + (MediaQuery.sizeOf(context).width < 360 ? 0 : 6),
            0,
            KubusSpace.s8 + 6,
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
