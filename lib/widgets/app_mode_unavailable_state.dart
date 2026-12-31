import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../providers/app_mode_provider.dart';
import '../core/place_navigation.dart';
import 'navigation/kubus_island.dart';
import 'navigation/kubus_place.dart';
import 'states/kubus_product_states.dart';

/// Asks for kubus again while it cannot be reached. The page that was closed
/// comes back by itself as soon as the answer is good.
class KubusTryAgain extends StatefulWidget {
  const KubusTryAgain({super.key});

  @override
  State<KubusTryAgain> createState() => _KubusTryAgainState();
}

class _KubusTryAgainState extends State<KubusTryAgain> {
  bool _asking = false;

  Future<void> _ask() async {
    if (_asking) return;
    setState(() => _asking = true);
    try {
      await context.read<AppModeProvider>().checkRecovery();
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return KubusStateAction(
      label: _asking ? l10n.commonLoading : l10n.commonRetry,
      onPressed: () => unawaited(_ask()),
    );
  }
}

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
    final unreached = appModeProvider?.isIpfsFallbackMode ?? false;
    final description =
        unreached ? l10n.modeUnavailableSnapshotBody : l10n.modeUnavailableBody;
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
              if (unreached) const KubusTryAgain(),
              KubusStateAction(
                primary: !unreached,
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
