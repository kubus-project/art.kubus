import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../features/web3/web3_entry_gate.dart';
import '../../l10n/app_localizations.dart';
import '../../models/kubus_node_models.dart';
import '../../providers/availability_operator_provider.dart';
import '../../providers/kubus_node_provider.dart';
import '../../services/account_identity.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_labs_feature.dart';
import '../../utils/node_state_presentation.dart';
import '../../widgets/common/kubus_cube.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_labs_adornment.dart';
import '../../widgets/kubus_kit.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/node/node_installation_pairing.dart';
import '../../widgets/node/node_ui.dart';
import '../../widgets/node/owned_nodes.dart';
import '../settings/settings_check.dart';
import 'add_node_screen.dart';
import 'my_nodes_screen.dart';
import 'node_pairing_screen.dart';

/// The kubus Node experience inside art.kubus.
///
/// This screen serves an operator, not a general visitor, so it is allowed to
/// be technical, and it opens by answering "is my node alright?". Machine
/// states never reach the screen directly; everything passes through
/// [NodeStatePresentation] so the app and the node speak with one voice. A
/// figure the node or the network did not report is left out.
class KubusNodeScreen extends StatefulWidget implements KubusIslandAware {
  const KubusNodeScreen({super.key, this.embedded = false});

  /// True where a shell hosts the page as a destination and owns its Back.
  final bool embedded;

  @override
  State<KubusNodeScreen> createState() => _KubusNodeScreenState();
}

/// Where the page is wide enough for two columns of content.
const double _twoColumns = 720;

class _KubusNodeScreenState extends State<KubusNodeScreen> {
  bool _refreshing = false;
  int? _askedForNodes;
  final _spatialKey = GlobalKey();
  final _archiveKey = GlobalKey();
  final _nodesKey = GlobalKey();
  final _codeKey = GlobalKey();
  final _codeFocus = FocusNode();

  @override
  void dispose() {
    _codeFocus.dispose();
    super.dispose();
  }

  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  /// The page lists the account's Nodes, so a paired Node asks for them once,
  /// and once more for each account that signs in after.
  void _askForNodes(KubusNodeProvider node) {
    final epoch = node.ownedNodesEpoch;
    if (_askedForNodes == epoch ||
        !node.isPaired ||
        !AppConfig.isFeatureEnabled('availabilityNodes')) {
      return;
    }
    final first = _askedForNodes == null;
    _askedForNodes = epoch;
    if (!first && AccountIdentity.accountKey.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(node.loadOwnedNodes());
    });
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      final node = context.read<KubusNodeProvider>();
      await Future.wait([
        node.refresh(),
        if (AppConfig.isFeatureEnabled('availabilityNodes'))
          node.loadOwnedNodes(),
      ]);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _openPairing() async {
    final paired = await MyNodesScreen.show(context);
    if (paired == true && mounted) unawaited(_refresh());
  }

  Future<void> _openCodePairing() async {
    if (!AppConfig.isFeatureEnabled('availabilityNodes')) return;
    final paired = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const NodePairingScreen()),
    );
    if (paired == true && mounted) unawaited(_refresh());
  }

  /// The "Add." page, with the cursor in the setup code.
  Future<void> _openSetupCode() async {
    if (!AppConfig.isFeatureEnabled('availabilityNodes')) return;
    await AddNodeScreen.show(context, focusSetupCode: true);
    if (mounted) unawaited(_refresh());
  }

  /// Where the setup code stands on this page the open cube leads to it,
  /// otherwise to the pairing page.
  void _pairCube() {
    if (_codeKey.currentContext == null) {
      unawaited(_openCodePairing());
      return;
    }
    _scrollTo(_codeKey);
    _codeFocus.requestFocus();
  }

  void _nodesCube() {
    if (_nodesKey.currentContext == null) {
      unawaited(_openPairing());
      return;
    }
    _scrollTo(_nodesKey);
  }

  void _scrollTo(GlobalKey key) {
    final target = key.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
    );
  }

  Widget _iconAction(KubusGlyph glyph, String tooltip, VoidCallback? onPressed,
          {Key? key}) =>
      IconButton(
        key: key,
        tooltip: tooltip,
        onPressed: onPressed,
        icon: KubusIcon(glyph, color: KubusFamilyColors.of(context).ink),
      );

  void _showAbout() {
    showKubusDialog<void>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        scrollable: true,
        title: Text(_l10n.kubusNodeAbout),
        content: Builder(builder: (context) {
          final type = KubusFamilyType.of(context);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (index, (lead, body)) in [
                (_l10n.kubusNodeArchive, _l10n.kubusNodeAboutArchiveBody),
                (
                  _l10n.kubusNodeAboutCaptures,
                  _l10n.kubusNodeAboutCapturesBody
                ),
                (
                  _l10n.kubusNodeAboutPublishing,
                  _l10n.kubusNodeAboutPublishingBody
                ),
                (_l10n.kubusNodeRemoteHeading, _l10n.kubusNodeAboutGpuBody),
                // Rewards name KUB8, so they belong to web3 builds.
                if (AppConfig.web3Enabled)
                  (
                    _l10n.kubusNodeAboutRewards,
                    _l10n.kubusNodeAboutRewardsBody
                  ),
              ].indexed)
                Padding(
                  padding:
                      EdgeInsets.only(top: index == 0 ? 0 : KubusSpace.s13),
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: '$lead. ', style: type.smallStrong),
                      KubusFamilyBrandText.span(body),
                    ]),
                    key: ValueKey<String>('node_about_$index'),
                    style: type.body,
                  ),
                ),
            ],
          );
        }),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(MaterialLocalizations.of(context).closeButtonLabel),
          ),
        ],
      ),
    );
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _NodeSettingsPage(onPair: _openPairing),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final node = context.watch<KubusNodeProvider>();
    final l10n = _l10n;
    final paired = node.isPaired;
    _askForNodes(node);
    final desktop =
        KubusGrid.forWidth(MediaQuery.sizeOf(context).width).isDesktop;

    // No answer from the node yet: say that, not a standing it never sent.
    final reading = paired &&
        node.snapshot == null &&
        (node.state == KubusNodeConnectionState.connecting ||
            node.state == KubusNodeConnectionState.unpaired);
    // Nothing read at all: the sections that would show it are left out.
    final read = node.snapshot != null;
    final answered =
        context.watch<AvailabilityOperatorProvider?>()?.nodeStatus != null;
    // Beside the title there is no room for large text on a narrow page.
    final crowded = MediaQuery.textScalerOf(context).scale(1) > 1.3 && !desktop;
    final status = _PageStatus(node: node, reading: reading);
    // On desktop the title column holds the stair, so the standing opens the
    // content beside it.
    final stands = paired && !reading;
    final statusInContent = desktop && stands;
    // From 900 to 1199 the title column holds three cubes; the way to pair
    // stands under them as a link (R58.1, amended).
    final width = MediaQuery.sizeOf(context).width;
    final pairAsLink = stands && width >= 900 && width < 1200;

    return KubusPage(
      title: l10n.kubusNodeTitle,
      place: KubusPlace.node,
      embedded: widget.embedded,
      onRefresh: paired ? _refresh : null,
      // The narrow desktop title column takes them on two lines.
      actions: Wrap(
        children: [
          if (paired)
            _iconAction(
              KubusGlyph.refresh,
              MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
              _refreshing ? null : _refresh,
              key: const ValueKey<String>('node_refresh_action'),
            ),
          _iconAction(KubusGlyph.info, l10n.kubusNodeAbout, _showAbout),
          if (paired)
            _iconAction(
                KubusGlyph.settings, l10n.kubusNodeSettings, _openSettings),
        ],
      ),
      underHighEnd: crowded || statusInContent ? null : status,
      side: [
        if (crowded) status,
        if (pairAsLink)
          NodeButton(
            key: const ValueKey<String>('node_pair_link'),
            label: l10n.kubusNodePairLink,
            solid: false,
            onPressed: _openSetupCode,
          ),
      ],
      stair: !stands
          ? const []
          : [
              if (read) ...[
                KubusCubeItem.place(
                  label: l10n.kubusNodeJobsCube,
                  glyph: KubusGlyph.layers,
                  onPressed: () => _scrollTo(_spatialKey),
                ),
                KubusCubeItem.place(
                  label: l10n.kubusNodeArchive,
                  glyph: KubusGlyph.save,
                  onPressed: () => _scrollTo(_archiveKey),
                ),
              ],
              KubusCubeItem.place(
                label: l10n.kubusNodeNodesCube,
                glyph: KubusGlyph.list,
                onPressed: desktop ? _nodesCube : _openPairing,
              ),
              if (!pairAsLink)
                KubusCubeItem.action(
                  label: l10n.kubusNodePairCube,
                  glyph: KubusGlyph.add,
                  onPressed: desktop ? _pairCube : _openCodePairing,
                  semanticLabel: l10n.kubusNodePairLink,
                ),
            ],
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: KubusSpace.s34),
            child: reading
                ? _Reading(
                    checking: node.state != KubusNodeConnectionState.connecting)
                : paired
                    ? _paired(node,
                        status: statusInContent ? status : null,
                        answered: answered)
                    : _unpaired(node),
          ),
        ),
      ],
    );
  }

  /// Value before configuration. Someone who has never run a node reads what it
  /// is for, not a form.
  Widget _unpaired(KubusNodeProvider node) {
    return Builder(
      builder: (context) {
        final l10n = _l10n;
        final type = KubusFamilyType.of(context);
        final colors = KubusFamilyColors.of(context);
        if (node.state == KubusNodeConnectionState.connecting) {
          return const _Reading();
        }
        return Align(
          alignment: AlignmentDirectional.topStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (node.state == KubusNodeConnectionState.error) ...[
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      NodeStatePresentation.connection(
                          l10n, node.connectionDetail),
                      style: type.body
                          .copyWith(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
                  const SizedBox(height: KubusSpace.s21),
                ],
                KubusFamilyBrandText(l10n.kubusNodeEntrySubtitle,
                    style: type.lede),
                const SizedBox(height: KubusSpace.s21),
                for (final feature in [
                  l10n.kubusNodeEntryFeatureArchive,
                  l10n.kubusNodeEntryFeatureSpatial,
                  l10n.kubusNodeEntryFeatureNetwork,
                  if (AppConfig.web3Enabled)
                    l10n.kubusNodeEntryFeatureContribution,
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: KubusSpace.s13),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: ColoredBox(
                            color: colors.ink,
                            child: const SizedBox.square(
                                dimension: KubusSpace.s13),
                          ),
                        ),
                        const SizedBox(width: KubusSpace.s13),
                        Expanded(
                            child: KubusFamilyBrandText(feature,
                                style: type.body)),
                      ],
                    ),
                  ),
                const SizedBox(height: KubusSpace.s21),
                // One primary action. Operator setup lives in the settings of a
                // paired Node; connecting never needs it.
                NodeButton(
                  key: const ValueKey<String>('node_home_connect_action'),
                  label: l10n.kubusNodeConnectAction,
                  wide: true,
                  onPressed: _openPairing,
                ),
                const SizedBox(height: KubusSpace.s21),
                KubusFamilyBrandText(l10n.kubusNodeReciprocity,
                    style: type.small),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _paired(KubusNodeProvider node,
      {Widget? status, required bool answered}) {
    final read = node.snapshot != null;
    // A contribution is stated only once the network has answered.
    final contribution = AppConfig.web3Enabled && answered;
    return LayoutBuilder(
      builder: (context, constraints) {
        final two = constraints.maxWidth >= _twoColumns;
        final first = <Widget>[
          if (status != null) ...[
            Align(alignment: AlignmentDirectional.topStart, child: status),
            const SizedBox(height: KubusSpace.s21),
          ],
          _Condition(node: node, onCheck: _refresh),
          _Permission(node: node, onDone: _refresh),
          if (read) ...[
            _Spatial(key: _spatialKey, node: node),
            const SizedBox(height: KubusSpace.s34),
            _Archive(key: _archiveKey, snapshot: node.snapshot),
            const SizedBox(height: KubusSpace.s34),
            _Compute(node: node),
          ],
        ];
        if (!two) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...first,
              // The standing already ends with the gap. With no Node to name,
              // the Nodes cube is the one way there (R61.4).
              if (node.ownedNodes.isNotEmpty) ...[
                if (read) const SizedBox(height: KubusSpace.s34),
                _NodesBlock(key: _nodesKey, node: node, onTap: _openPairing),
              ],
              if (contribution) ...[
                if (read || node.ownedNodes.isNotEmpty)
                  const SizedBox(height: KubusSpace.s34),
                const _Contribution(),
              ],
            ],
          );
        }
        final type = KubusFamilyType.of(context);
        final second = <Widget>[
          NodeHeading(_l10n.kubusMyNodesTitle,
              key: _nodesKey, fact: _l10n.kubusNodeOwnedNodesHeading),
          const SizedBox(height: KubusSpace.s13),
          OwnedNodeList(
            node: node,
            showEmpty: false,
            onConnected: () => unawaited(_refresh()),
          ),
          NodeButton(
            label: _l10n.kubusNodePairTitle,
            solid: false,
            onPressed: _openCodePairing,
          ),
          const SizedBox(height: KubusSpace.s34),
          NodeHeading(_l10n.kubusNodePairLink),
          const SizedBox(height: KubusSpace.s13),
          NodeInstallationPairing(key: _codeKey, focusNode: _codeFocus),
          if (contribution) ...[
            const SizedBox(height: KubusSpace.s34),
            const _Contribution(),
          ],
          const SizedBox(height: KubusSpace.s21),
          KubusFamilyBrandText(_l10n.kubusNodePublishNote, style: type.small),
        ];
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: first,
              ),
            ),
            const SizedBox(width: KubusSpace.s34),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: second,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A node that cannot be reached keeps its last known figures; only its
/// standing says so. One never read has no standing to show.
NodeStateDescription _participation(
        AppLocalizations l10n, KubusNodeProvider node) =>
    node.state == KubusNodeConnectionState.unavailable || node.snapshot == null
        ? NodeStatePresentation.unreachable(l10n)
        : NodeStatePresentation.participation(
            l10n,
            node.snapshot!.participationState,
          );

/// One indicator and what is happening.
class _Reading extends StatelessWidget {
  const _Reading({this.checking = false});

  /// True before the first attempt, when nothing is being connected yet.
  final bool checking;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const InlineLoading(width: 40, height: 40),
          const SizedBox(height: KubusSpace.s13),
          Text(
            checking
                ? AppLocalizations.of(context)!.kubusNodeChecking
                : AppLocalizations.of(context)!.kubusMyNodesAttaching,
            style: KubusFamilyType.of(context).body,
          ),
        ],
      );
}

/// Under the title: how the node stands, and which node it is.
class _PageStatus extends StatelessWidget {
  const _PageStatus({required this.node, required this.reading});

  final KubusNodeProvider node;
  final bool reading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final label = (node.snapshot?.info['label'] ?? '').toString().trim();
    final state = node.isPaired && !reading ? _participation(l10n, node) : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (state != null) ...[
          NodeStatusLabel(label: state.title, severity: state.severity),
          Text(
            l10n.kubusNodeStatusPaired(
                label.isEmpty ? l10n.kubusNodeEntryTitle : label),
            style: type.small,
          ),
          const SizedBox(height: KubusSpace.s8),
        ],
        // The one Labs identity of the Node surface.
        const KubusLabsAdornment.inlinePill(
          feature: KubusLabsFeature.node,
          emphasized: true,
        ),
      ],
    );
  }
}

/// What the standing means, and how this device reaches the node.
class _Condition extends StatelessWidget {
  const _Condition({required this.node, required this.onCheck});

  final KubusNodeProvider node;
  final Future<void> Function() onCheck;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final state = _participation(l10n, node);
    final connection =
        NodeStatePresentation.connection(l10n, node.connectionDetail);
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s34),
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KubusFamilyBrandText(state.body, style: type.body),
            // An unreachable node's standing already says it.
            if (connection != state.body)
              KubusFamilyBrandText(connection, style: type.small),
            if (state.actionLabel case final action?)
              NodeButton(
                label: action,
                solid: false,
                onPressed: () => unawaited(onCheck()),
              ),
          ],
        ),
      ),
    );
  }
}

/// Detection alone leaves an under-scoped Node stuck. This is the explicit
/// authorization that lets a replacement credential be issued; nothing rotates
/// without the person choosing it here.
class _Permission extends StatelessWidget {
  const _Permission({required this.node, required this.onDone});

  final KubusNodeProvider node;
  final Future<void> Function() onDone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final required = node.connectionDetail ==
        KubusNodeConnectionDetail.computeAuthorizationRequired;
    final result = switch (node.permissionUpdatePhase) {
      'COMPLETED' => l10n.kubusPermissionUpdateDone,
      'DECLINED' => l10n.kubusPermissionUpdateDeclined,
      'FAILED' => l10n.kubusPermissionUpdateFailed,
      _ => null,
    };
    if (!required && result == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (required) ...[
            NodeHeading(l10n.kubusPermissionUpdateTitle),
            const SizedBox(height: KubusSpace.s8),
            KubusFamilyBrandText(l10n.kubusPermissionUpdateBody,
                style: type.body),
            const SizedBox(height: KubusSpace.s13),
            NodeButton(
              label: node.updatingPermissions
                  ? l10n.kubusPermissionUpdateWorking
                  : l10n.kubusPermissionUpdateAction,
              onPressed: node.updatingPermissions
                  ? null
                  : () async {
                      await node.updateComputePermissions();
                      if (context.mounted) await onDone();
                    },
            ),
          ],
          if (result != null) Text(result, style: type.body),
        ],
      ),
    );
  }
}

/// A figure the node sent, or null when it did not.
num? _reported(Map<String, dynamic> from, String key) =>
    num.tryParse((from[key] ?? '').toString());

String _jobName(AppLocalizations l10n, KubusNodeJob job) => switch (job.type) {
      'spatial.optimize' => l10n.kubusNodeOptimiseJob,
      'spatial.generate_preview' => l10n.kubusNodePreviewJob,
      _ => l10n.kubusNodeCaptureJob,
    };

class _Spatial extends StatelessWidget {
  const _Spatial({super.key, required this.node});

  final KubusNodeProvider node;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final snapshot = node.snapshot;
    final status = snapshot?.status ?? const <String, dynamic>{};
    final worker = snapshot?.worker ?? const <String, dynamic>{};
    final state = NodeStatePresentation.worker(l10n, worker);
    final gpu = NodeStatePresentation.gpuLabel(worker, locale: l10n.localeName);
    final jobCounts = status['jobs'];
    final running = jobCounts is Map
        ? int.tryParse((jobCounts['running'] ?? '').toString())
        : null;
    final captures = _reported(status, 'captures')?.toInt();
    final jobs = node.jobs
        .where((job) => job.state == 'running' || job.state == 'queued');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NodeHeading(
          l10n.kubusNodeSpatialHeading,
          fact: running == null ? null : l10n.kubusNodeRunningCount(running),
        ),
        const SizedBox(height: KubusSpace.s8),
        if (worker.isNotEmpty) ...[
          NodeStatusLabel(label: state.title, severity: state.severity),
          KubusFamilyBrandText(state.body, style: type.small),
          if (gpu != null)
            Text('${l10n.kubusNodeGpu}: $gpu', style: type.small),
        ],
        // One row each: the name, its state, and a bar only while it runs.
        for (final job in jobs) ...[
          const SizedBox(height: KubusSpace.s13),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: KubusSpace.s13,
            children: [
              Text(_jobName(l10n, job), style: type.body),
              Text(
                job.state == 'queued'
                    ? l10n.kubusNodeJobQueued
                    : l10n.kubusNodeJobRunning,
                style: type.small,
              ),
            ],
          ),
          if (job.progress case final progress? when job.state != 'queued') ...[
            const SizedBox(height: KubusSpace.s8),
            NodeSquareBar(
              parts: [(progress.clamp(0.0, 1.0), colors.ink)],
              label: '${_jobName(l10n, job)}, '
                  '${NodeStatePresentation.formatPercent(progress, locale: l10n.localeName)}',
            ),
          ],
        ],
        const SizedBox(height: KubusSpace.s13),
        if (captures == 0) ...[
          Text(l10n.kubusNodeEmptyCapturesTitle, style: type.rowTitle),
          Text(l10n.kubusNodeEmptyCapturesBody, style: type.body),
          const SizedBox(height: KubusSpace.s13),
        ] else if (captures != null)
          Text('${l10n.kubusNodeLocalCaptures}: $captures', style: type.body),
        Text(l10n.kubusNodeCapturesNote, style: type.small),
      ],
    );
  }
}

class _Archive extends StatelessWidget {
  const _Archive({super.key, required this.snapshot});

  final KubusNodeSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final storage = snapshot?.storage ?? const <String, dynamic>{};
    final public = _reported(storage, 'publicReplicaBytes');
    final private = _reported(storage, 'privateCaptureBytes');
    final repo = _reported(storage, 'repoBytes');
    final max = _reported(storage, 'storageMaxBytes');
    final other = repo == null || public == null
        ? null
        : (repo - public).clamp(0, double.infinity);
    final used = public == null && private == null && repo == null
        ? null
        : (public ?? 0) + (private ?? 0) + (other ?? 0);
    final limit = max != null && max > 0 && used != null ? max : null;

    // Coverage only means something once the network has asked the node to
    // keep something, so it is left out until then.
    final network = context.watch<AvailabilityOperatorProvider?>()?.nodeStatus;
    final tracked = network?.publicCidsTracked ?? 0;
    final pinned = network?.publicCidsPinned ?? 0;

    final parts = <(String, num, Color)>[
      if (public != null && public > 0)
        (l10n.kubusNodeArchive, public, colors.ink),
      if (private != null && private > 0)
        (l10n.kubusNodeLocalCaptures, private, colors.active),
      if (other != null && other > 0)
        (l10n.kubusNodeOtherData, other, colors.secondary),
    ];
    String bytes(num value) =>
        NodeStatePresentation.formatBytes(value, locale: l10n.localeName);
    final fact = limit == null
        ? null
        : l10n.kubusNodeStorageUsed(bytes(used!), bytes(limit));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NodeHeading(l10n.kubusNodeArchive, fact: fact),
        const SizedBox(height: KubusSpace.s13),
        if (limit != null) ...[
          NodeSquareBar(
            parts: [
              for (final (_, value, color) in parts) (value / limit, color)
            ],
            label: fact!,
          ),
          const SizedBox(height: KubusSpace.s13),
        ],
        for (final (name, value, color) in parts)
          _Legend(color: color, label: name, value: bytes(value)),
        if (limit != null)
          _Legend(
            color: colors.offset,
            label: l10n.kubusNodeAvailable,
            value: bytes((limit - used!).clamp(0, limit)),
          ),
        const SizedBox(height: KubusSpace.s13),
        KubusFamilyBrandText(l10n.kubusNodeArchiveBody, style: type.small),
        // A stored zero has no legend line, so it stands as a figure.
        if (public == 0 || tracked > 0 || pinned > 0) ...[
          const SizedBox(height: KubusSpace.s13),
          Wrap(
            spacing: KubusSpace.s34,
            runSpacing: KubusSpace.s13,
            children: [
              if (public == 0)
                _Figure(value: bytes(0), label: l10n.kubusNodeStoredLabel),
              if (pinned > 0)
                _Figure(
                    value: '$pinned', label: l10n.kubusNodePublicRecordsLabel),
              if (tracked > 0)
                _Figure(
                  value: NodeStatePresentation.formatPercent(pinned / tracked,
                      locale: l10n.localeName),
                  label: '${l10n.kubusNodeCoverageLabel} · $pinned / $tracked',
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(
      {required this.color, required this.label, required this.value});

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Row(
      children: [
        ColoredBox(
          color: color,
          child: const SizedBox.square(dimension: KubusSpace.s13),
        ),
        const SizedBox(width: KubusSpace.s8),
        Expanded(child: KubusFamilyBrandText(label, style: type.small)),
        Text(value, style: type.smallStrong),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: type.numeral),
          Text(label, style: type.small),
        ],
      ),
    );
  }
}

/// Archive participation and GPU sharing are separate controls: one is
/// required, the other is a choice.
class _Compute extends StatefulWidget {
  const _Compute({required this.node});

  final KubusNodeProvider node;

  @override
  State<_Compute> createState() => _ComputeState();
}

class _ComputeState extends State<_Compute> {
  bool _busy = false;

  Future<void> _update(Map<String, dynamic> patch) async {
    setState(() => _busy = true);
    try {
      await widget.node.updateComputeSettings(patch);
    } catch (error) {
      AppConfig.debugPrint(
          'KubusNodeScreen: setting not saved (${error.runtimeType})');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
        content: Text(AppLocalizations.of(context)!.kubusNodeSettingsFailed),
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final settings = widget.node.computeSettings;
    final known = settings.isNotEmpty;
    final ready = widget.node.computeSettingsAvailable && !_busy;
    final enabled = settings['enabled'] == true;
    final jobs = int.tryParse((settings['maxConcurrency'] ?? '').toString());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NodeHeading(l10n.kubusNodeRemoteHeading),
        const SizedBox(height: KubusSpace.s8),
        SettingsCheck(
          title: l10n.kubusNodeOfferRemoteGpu,
          help: l10n.kubusNodeOfferRemoteGpuHint,
          value: known ? enabled : null,
          onChanged:
              ready ? (value) => unawaited(_update({'enabled': value})) : null,
        ),
        if (enabled) ...[
          SettingsCheck(
            title: l10n.kubusNodePauseRemoteJobs,
            value: settings['paused'] == true,
            onChanged:
                ready ? (value) => unawaited(_update({'paused': value})) : null,
          ),
          if (jobs != null) ...[
            const SizedBox(height: KubusSpace.s8),
            Text(l10n.kubusNodeMaxRemoteJobs, style: type.smallStrong),
            const SizedBox(height: KubusSpace.s8),
            Wrap(
              spacing: KubusSpace.s8,
              runSpacing: KubusSpace.s8,
              children: [
                // The node's own value stands even when it is none of these.
                for (final choice in {1, 2, 4, jobs}.toList()..sort())
                  _Choice(
                    label: '$choice',
                    selected: choice == jobs,
                    onTap: ready && choice != jobs
                        ? () => unawaited(_update({'maxConcurrency': choice}))
                        : null,
                  ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice(
      {required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 48,
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border.all(
              color: selected ? colors.ink : colors.offset,
              width: 2,
            ),
          ),
          child: Text(label, style: type.control),
        ),
      ),
    );
  }
}

/// The phone's way to the account's Nodes: how many there are, and their names.
class _NodesBlock extends StatelessWidget {
  const _NodesBlock({super.key, required this.node, required this.onTap});

  final KubusNodeProvider node;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final owned = node.ownedNodes;
    final names = owned
        .map((entry) => (entry['label'] ?? '').toString().trim())
        .where((name) => name.isNotEmpty)
        .join(' · ');
    return Semantics(
      button: true,
      child: Material(
        color: colors.ink,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(KubusSpace.s21),
            child: Row(
              children: [
                KubusIcon(KubusGlyph.list, color: colors.ground),
                const SizedBox(width: KubusSpace.s21),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.kubusNodesOnAccount(owned.length),
                        style: type.rowTitle.copyWith(color: colors.ground),
                      ),
                      if (names.isNotEmpty)
                        Text(
                          names,
                          style: type.small.copyWith(color: colors.ground),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: KubusSpace.s13),
                KubusIcon(KubusGlyph.chevron,
                    color: colors.ground, quarterTurns: 3),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Contribution, not a wallet. No fiat, no chart, no "earnings". Web3 builds
/// only.
class _Contribution extends StatelessWidget {
  const _Contribution();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final status = context.watch<AvailabilityOperatorProvider?>()?.nodeStatus;

    final archive = status?.archivePendingKub8 ?? 0;
    final compute = status?.computePendingKub8 ?? 0;
    final total = archive + compute;
    String kub8(num value) =>
        '${NodeStatePresentation.formatKub8(value, locale: l10n.localeName)} KUB8';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NodeHeading(l10n.kubusNodeContribution),
        const SizedBox(height: KubusSpace.s8),
        if (total <= 0) ...[
          Text(l10n.kubusNodeEmptyContributionTitle, style: type.rowTitle),
          Text(l10n.kubusNodeEmptyContributionBody, style: type.body),
        ] else ...[
          Wrap(
            spacing: KubusSpace.s34,
            runSpacing: KubusSpace.s13,
            children: [
              if (archive > 0)
                _Figure(
                    value: kub8(archive),
                    label: l10n.kubusNodeArchiveContribution),
              if (compute > 0)
                _Figure(
                    value: kub8(compute),
                    label: l10n.kubusNodeComputeContribution),
              _Figure(value: kub8(total), label: l10n.kubusNodePendingTotal),
            ],
          ),
          const SizedBox(height: KubusSpace.s13),
          Text(l10n.kubusNodeSettlementPending, style: type.small),
          NodeDisclosure(
            title: l10n.kubusNodeHowCalculated,
            children: [
              Text(l10n.kubusNodeVerifiedArchiveCopy, style: type.body),
              const SizedBox(height: KubusSpace.s8),
              Text(l10n.kubusNodeVerifiedComputeCopy, style: type.body),
            ],
          ),
        ],
      ],
    );
  }
}

/// Everyday controls first; identifiers and the destructive action kept apart.
class _NodeSettingsPage extends StatelessWidget implements KubusIslandAware {
  const _NodeSettingsPage({required this.onPair});

  final VoidCallback onPair;

  Future<void> _confirmUnpair(
      BuildContext context, KubusNodeProvider node) async {
    final l10n = AppLocalizations.of(context)!;
    final epoch = node.pairingEpoch;
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        title: Text(l10n.kubusNodeUnpairAction),
        content: KubusFamilyBrandText(l10n.kubusNodeUnpairBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: KubusColorRoles.of(dialogContext).destructive,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.kubusNodeUnpairAction),
          ),
        ],
      ),
    );
    // Asked about one account's Node: it may no longer be the one shown.
    if (confirmed != true || epoch != node.pairingEpoch) return;
    await node.unpair();
    if (context.mounted) await Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final node = context.watch<KubusNodeProvider>();
    final snapshot = node.snapshot;
    final info = snapshot?.info ?? const <String, dynamic>{};
    final network = snapshot?.network ?? const <String, dynamic>{};
    final peerId = (network['peerId'] ?? '').toString();
    final nodeId = (network['nodeId'] ?? info['nodeId'] ?? '').toString();

    return KubusPage(
      title: l10n.settingsTitle,
      place: KubusPlace.node,
      slivers: [
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              width: 560,
              child: Builder(
                builder: (context) {
                  final type = KubusFamilyType.of(context);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      NodeHeading(l10n.kubusNodePairTitle),
                      const SizedBox(height: KubusSpace.s8),
                      KubusFamilyBrandText(l10n.kubusNodePairBody,
                          style: type.body),
                      NodeButton(
                        label: l10n.kubusNodePairAction,
                        solid: false,
                        onPressed: onPair,
                      ),
                      if (AppConfig.web3Enabled)
                        NodeDisclosure(
                          title: l10n.kubusNodeAdvancedDetails,
                          children: [
                            if (nodeId.isNotEmpty)
                              NodeIdentifierRow(
                                label: l10n.kubusNodeEntryTitle,
                                value: nodeId,
                              ),
                            if (peerId.isNotEmpty)
                              NodeIdentifierRow(
                                  label: 'Peer ID', value: peerId),
                            // Recovery, not the normal path: kept behind this
                            // disclosure with its cost stated.
                            NodeDetailRow(
                              label: l10n.kubusNodeAdvancedOperatorSetup,
                              value: l10n.kubusNodeAdvancedOperatorSetupBody,
                            ),
                            NodeButton(
                              key: const ValueKey<String>(
                                  'node_advanced_operator_setup'),
                              label: l10n.kubusNodeAdvancedOperatorSetup,
                              solid: false,
                              onPressed: () {
                                const route =
                                    '/settings/availability-node/advanced';
                                if (!Web3EntryGate.canOpenRoute(route)) return;
                                Navigator.of(context).pushNamed(route);
                              },
                            ),
                          ],
                        ),
                      const SizedBox(height: KubusSpace.s55),
                      NodeButton(
                        label: l10n.kubusNodeUnpairAction,
                        solid: false,
                        destructive: true,
                        onPressed: () =>
                            unawaited(_confirmUnpair(context, node)),
                      ),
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
}
