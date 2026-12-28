import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../providers/app_mode_provider.dart';
import '../services/public_fallback_service.dart';
import '../core/place_navigation.dart';
import 'navigation/kubus_island.dart';
import 'navigation/kubus_place.dart';
import 'states/kubus_product_states.dart';

class AppModeUnavailableState extends StatelessWidget {
  const AppModeUnavailableState({
    super.key,
    required this.featureLabel,
    required this.title,
    this.icon = Icons.cloud_off_outlined,
    this.padding = EdgeInsets.zero,
  });

  final String featureLabel;
  final String title;
  final IconData icon;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final appModeProvider = context.watch<AppModeProvider?>();
    final l10n = AppLocalizations.of(context)!;
    final description = appModeProvider?.mode == AppRuntimeMode.ipfsFallback
        ? l10n.modeUnavailableSnapshotBody
        : l10n.modeUnavailableBody;
    // The rail's Back already leaves the page (R65).
    final canGoBack = !KubusIslandScope.railHasBackOf(context) &&
        (Navigator.maybeOf(context)?.canPop() ?? false);
    // The same view in the same place as the offline state.
    return Padding(
      padding: padding,
      child: Semantics(
        container: true,
        liveRegion: true,
        child: KubusStateSlot(
          child: KubusStateBody(
            title: title,
            description: description,
            actions: [
              KubusStateAction(
                label: canGoBack ? l10n.commonBack : l10n.commonOpenMap,
                onPressed: canGoBack
                    ? () => unawaited(Navigator.of(context).maybePop())
                    : () =>
                        unawaited(openPlaceOnPhone(context, KubusPlace.map)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
