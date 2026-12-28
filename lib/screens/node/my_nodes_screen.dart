import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../models/kubus_node_models.dart';
import '../../providers/kubus_node_provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/node_state_presentation.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/node/node_ui.dart';
import '../../widgets/node/owned_nodes.dart';
import 'add_node_screen.dart';
import 'node_pairing_screen.dart';

/// The single front door to connecting a kubus Node.
///
/// There is one primary action, [NodePairingScreen]'s one-time handoff, with a
/// single quiet alternative for a Node that cannot be scanned, and honest
/// states around them:
///
/// * **Looking**: one indicator, no controls competing with it.
/// * **Nodes on this account**: each one named, with its reachability stated
///   plainly and a single Connect, enabled only when it can be reached.
/// * **Could not load**: said as itself, never as "no Nodes", with one Retry.
/// * **No Node yet**: what a Node is for, then the one action.
///
/// Operator internals (network identity, operator token, environment) are
/// deliberately not here; they live in the Node page's settings.
class MyNodesScreen extends StatefulWidget implements KubusIslandAware {
  const MyNodesScreen({super.key, this.networkProcessing = false});

  final bool networkProcessing;

  static Future<bool?> show(BuildContext context,
      {bool networkProcessing = false}) {
    // The rollout flag governs the whole Node surface. Bootstrap skips
    // KubusNodeProvider.initialize() when it is off, so discovering and
    // navigating here anyway would issue authenticated Node calls against a
    // provider that was deliberately never started.
    if (!AppConfig.isFeatureEnabled('availabilityNodes')) {
      return Future<bool?>.value(null);
    }
    unawaited(context.read<KubusNodeProvider>().loadOwnedNodes());
    return Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => MyNodesScreen(networkProcessing: networkProcessing),
    ));
  }

  @override
  State<MyNodesScreen> createState() => _MyNodesScreenState();
}

class _MyNodesScreenState extends State<MyNodesScreen> {
  /// The account whose list was asked for; [MyNodesScreen.show] asks first.
  int? _askedFor;

  void _readAgainAfterSwitch(KubusNodeProvider provider) {
    final epoch = provider.ownedNodesEpoch;
    if (_askedFor == epoch) return;
    final first = _askedFor == null;
    _askedFor = epoch;
    if (first) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(provider.loadOwnedNodes());
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<KubusNodeProvider>();
    final attaching = provider.state == KubusNodeConnectionState.connecting;
    _readAgainAfterSwitch(provider);

    return KubusPage(
      title: l10n.kubusNodeNodesCube,
      place: KubusPlace.node,
      slivers: [
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              width: 480,
              child: Builder(
                builder: (context) {
                  final type = KubusFamilyType.of(context);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.networkProcessing) ...[
                        KubusFamilyBrandText(
                            l10n.kubusNetworkStagingExplanation,
                            style: type.body),
                        const SizedBox(height: KubusSpace.s21),
                      ],
                      if (provider.ownedNodes.isNotEmpty) ...[
                        NodeHeading(l10n.kubusNodeOwnedNodesHeading),
                        const SizedBox(height: KubusSpace.s13),
                      ],
                      OwnedNodeList(
                        node: provider,
                        onConnected: () {
                          if (context.mounted) Navigator.of(context).pop(true);
                        },
                      ),
                      const SizedBox(height: KubusSpace.s34),
                      NodeButton(
                        key: const ValueKey<String>(
                            'node_connect_primary_action'),
                        label: l10n.kubusNodeConnectAction,
                        wide: true,
                        onPressed: attaching ? null : () => _pair(context),
                      ),
                      const SizedBox(height: KubusSpace.s8),
                      KubusFamilyBrandText(l10n.kubusNodeConnectHandoffBody,
                          style: type.small),
                      const SizedBox(height: KubusSpace.s13),
                      // The one alternative, kept quiet: a Node whose code
                      // cannot be scanned (no camera, a headless install).
                      NodeButton(
                        label: l10n.kubusAddNodeTitle,
                        solid: false,
                        onPressed: attaching
                            ? null
                            : () async {
                                await AddNodeScreen.show(context);
                                if (!context.mounted) return;
                                await provider.loadOwnedNodes();
                              },
                      ),
                      if (provider.error != null) ...[
                        const SizedBox(height: KubusSpace.s21),
                        KubusFamilyBrandText(
                          NodeStatePresentation.connection(
                              l10n, provider.connectionDetail),
                          style: type.body,
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pair(BuildContext context) async {
    final paired = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const NodePairingScreen()),
    );
    if (!context.mounted || paired != true) return;
    // Connected: land in the dashboard rather than back in a setup menu.
    Navigator.of(context).pop(true);
  }
}
