import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/kubus_node_models.dart';
import '../../providers/kubus_node_provider.dart';
import '../../services/contextual_auth_gate.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/node_state_presentation.dart';
import '../common/kubus_family_brand.dart';
import '../inline_loading.dart';
import 'node_ui.dart';

/// The Nodes registered to this account, or what is true instead: still
/// looking, no account yet, could not load, or none. Each Node is named, its reachability is
/// stated in words, and Connect is enabled only when it can be reached.
class OwnedNodeList extends StatelessWidget {
  const OwnedNodeList({
    super.key,
    required this.node,
    required this.onConnected,
    this.showEmpty = true,
  });

  final KubusNodeProvider node;
  final VoidCallback onConnected;

  /// Whether to say what a Node is for when there is none.
  final bool showEmpty;

  Future<void> _connect(Map<String, dynamic> owned) async {
    try {
      await node.attachOwnedNode(owned);
      onConnected();
    } catch (_) {
      // The provider owns the error and keeps any durable pairing; the
      // connection sentence on the page reports it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final attaching = node.state == KubusNodeConnectionState.connecting;
    if (node.loadingOwnedNodes && node.ownedNodes.isEmpty) {
      return const Align(
        alignment: AlignmentDirectional.centerStart,
        child: InlineLoading(width: 40, height: 40),
      );
    }
    final owned = node.ownedNodes;
    if (owned.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, entry) in owned.indexed) ...[
            if (index > 0) const SizedBox(height: KubusSpace.s21),
            _OwnedNodeRow(
              node: entry,
              attaching: attaching,
              onConnect: () => _connect(entry),
            ),
          ],
        ],
      );
    }
    // N206: a guest has no list that could fail. Pairing by code stays open to
    // them, and an account's own Nodes appear once they sign in.
    if (node.ownedNodesNeedAccount) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showEmpty) ...[
            KubusFamilyBrandText(l10n.kubusNodeNoNodeTitle,
                style: type.rowTitle),
            const SizedBox(height: KubusSpace.s8),
            KubusFamilyBrandText(l10n.kubusNodeEntrySubtitle, style: type.body),
            const SizedBox(height: KubusSpace.s21),
          ],
          KubusFamilyBrandText(l10n.kubusMyNodesGuest, style: type.body),
          NodeButton(
            label: l10n.commonSignIn,
            solid: false,
            onPressed: attaching
                ? null
                : () =>
                    unawaited(const ContextualAuthGate().ensureAuthenticated(
                      context,
                      actionLabel: l10n.kubusMyNodesGuestAction,
                      returnRoute: '/kubus-node',
                    )),
          ),
        ],
      );
    }
    // Said as itself, not as "no Nodes": a failed lookup and an account with
    // no Node are different facts.
    if (node.discoveryError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KubusFamilyBrandText(l10n.kubusMyNodesDiscoveryFailed,
              style: type.body),
          NodeButton(
            label: l10n.commonRetry,
            solid: false,
            onPressed: attaching ? null : node.loadOwnedNodes,
          ),
        ],
      );
    }
    // An empty list that was not read says nothing.
    if (!showEmpty || !node.ownedNodesRead) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KubusFamilyBrandText(l10n.kubusNodeNoNodeTitle, style: type.rowTitle),
        const SizedBox(height: KubusSpace.s8),
        KubusFamilyBrandText(l10n.kubusNodeEntrySubtitle, style: type.body),
      ],
    );
  }
}

class _OwnedNodeRow extends StatelessWidget {
  const _OwnedNodeRow({
    required this.node,
    required this.attaching,
    required this.onConnect,
  });

  final Map<String, dynamic> node;
  final bool attaching;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final reachable = node['remoteAttachAvailable'] == true;
    final label = (node['label'] as String?)?.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KubusFamilyBrandText(
          (label == null || label.isEmpty) ? l10n.kubusNodeEntryTitle : label,
          style: type.rowTitle,
        ),
        const SizedBox(height: KubusSpace.s8),
        NodeStatusLabel(
          label: reachable ? l10n.kubusNodeAvailable : l10n.kubusNodeOffline,
          severity: reachable ? NodeSeverity.good : NodeSeverity.neutral,
          dense: true,
        ),
        KubusFamilyBrandText(
          reachable ? l10n.kubusMyNodesAvailable : l10n.kubusMyNodesUnavailable,
          style: type.small,
        ),
        // Connect stands only where it can work.
        if (reachable)
          NodeButton(
            label: attaching
                ? l10n.kubusMyNodesAttaching
                : l10n.kubusNodeConfirmAction,
            busy: attaching,
            solid: false,
            onPressed: attaching ? null : onConnect,
          ),
      ],
    );
  }
}
