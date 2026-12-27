import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/spatial_library_provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_sheet.dart';

/// What the user picked in the processing sheet.
enum SpatialProcessorChoice {
  /// The user's own paired Node, wherever it currently is.
  ownNode,

  /// A request for compute from someone else's GPU on the kubus network.
  kubusNetwork,

  /// No Node is paired yet — the user asked to pair one from here.
  connectOwnNode,
}

/// Asks who should process a capture.
///
/// There are exactly two answers, and they are different in kind rather than
/// in degree: your own Node, or a stranger's. Reaching your own Node over
/// HTTPS instead of the LAN changes the route, not the trust — so it is one
/// option with a connection note, never a third processor.
///
/// Provider discovery is asynchronous, so "nobody answered in the last two
/// seconds" is a fact about right now, not a reason to hide the network
/// option; choosing it opens a durable request that waits for a provider to
/// appear.
///
/// Network processing still uploads the raw capture through the user's own
/// paired Node first (there is no other place today that stages it for a
/// third-party processor to reach), so pairing is a real prerequisite for
/// both options. The network choice remains a network choice while the
/// caller connects the staging Node, so the original action can resume.
class SpatialProcessSheet extends StatelessWidget {
  const SpatialProcessSheet({
    super.key,
    required this.ownNode,
    required this.providersAvailableNow,
  });

  final SpatialOwnNodeReachability ownNode;

  /// Whether provider discovery found anyone at the moment the sheet opened.
  /// Informational only — it never gates the option.
  final bool providersAvailableNow;

  static Future<SpatialProcessorChoice?> show(
    BuildContext context, {
    required SpatialOwnNodeReachability ownNode,
    required bool providersAvailableNow,
  }) =>
      showKubusSheet<SpatialProcessorChoice>(
        context: context,
        title: AppLocalizations.of(context)!.spatialProcessTitle,
        builder: (_) => SpatialProcessSheet(
          ownNode: ownNode,
          providersAvailableNow: providersAvailableNow,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final secondary = KubusFamilyColors.of(context).secondary;
    final unpaired = ownNode == SpatialOwnNodeReachability.unpaired;

    // What it is, and under it how it stands right now.
    Widget words(String body, String? note) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            KubusFamilyBrandText(body, style: type.body),
            if (note != null)
              Text(note, style: type.small.copyWith(color: secondary)),
          ],
        );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KubusOptionRow(
          label: l10n.spatialProcessLocalTitle,
          // The connection note is the whole difference between LAN and
          // remote: same Node, same data, different route. Unpaired is not a
          // disabled state: it is an invitation to pair, reachable from the
          // exact moment the user needs a processor.
          subtitle: words(
            l10n.spatialProcessOwnNodeSubtitle,
            switch (ownNode) {
              SpatialOwnNodeReachability.localNetwork =>
                l10n.spatialProcessOwnNodeLocal,
              SpatialOwnNodeReachability.remote =>
                l10n.spatialProcessOwnNodeRemote,
              SpatialOwnNodeReachability.unpaired =>
                l10n.spatialProcessOwnNodeUnpaired,
            },
          ),
          onTap: () => Navigator.of(context).pop(
            unpaired
                ? SpatialProcessorChoice.connectOwnNode
                : SpatialProcessorChoice.ownNode,
          ),
        ),
        const SizedBox(height: KubusSpace.s13),
        KubusOptionRow(
          label: l10n.spatialProcessNetworkTitle,
          subtitle: words(
            l10n.spatialProcessNetworkSubtitle,
            unpaired
                ? l10n.spatialProcessOwnNodeUnpaired
                : providersAvailableNow
                    ? null
                    : l10n.spatialProcessNoProviderNow,
          ),
          onTap: () => Navigator.of(context).pop(
            SpatialProcessorChoice.kubusNetwork,
          ),
        ),
      ],
    );
  }
}
