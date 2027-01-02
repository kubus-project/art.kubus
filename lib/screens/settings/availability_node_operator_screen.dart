import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/web3/web3_entry_gate.dart';
import '../../l10n/app_localizations.dart';
import '../../models/kubus_node_models.dart';
import '../../providers/availability_operator_provider.dart';
import '../../providers/kubus_node_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/node_state_presentation.dart';
import '../../utils/wallet_action_guard.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/kubus_kit.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/node/node_ui.dart';
import '../node/kubus_node_screen.dart' show showKubusNodeAbout;
import '../../widgets/common/settings_check.dart';

/// The advanced, operator side of a Node: its standing, pairing and the access
/// tokens a self-run Node signs in with.
class AvailabilityNodeOperatorScreen extends StatelessWidget
    implements KubusIslandAware {
  const AvailabilityNodeOperatorScreen({super.key});

  @override
  Widget build(BuildContext context) => const _AvailabilityNodeOperatorBody();
}

class _AvailabilityNodeOperatorBody extends StatefulWidget {
  const _AvailabilityNodeOperatorBody();

  @override
  State<_AvailabilityNodeOperatorBody> createState() =>
      _AvailabilityNodeOperatorBodyState();
}

class _AvailabilityNodeOperatorBodyState
    extends State<_AvailabilityNodeOperatorBody> {
  final TextEditingController _labelController = TextEditingController();
  final TextEditingController _pairingController = TextEditingController();
  int _expiresInDays = 90;
  int _section = 0;
  String? _loadedWallet;
  int? _loadedEpoch;

  /// Set when the session ended while a token was being made: true once the
  /// account it was for is back.
  bool Function()? _unseenTokenOwner;
  bool _initializedDefaultLabel = false;

  /// The tokens and the node's standing could not be read.
  bool _loadFailed = false;
  bool _createSubmitting = false;

  AppLocalizations get l10n => AppLocalizations.of(context)!;

  @override
  void dispose() {
    _labelController.dispose();
    _pairingController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedDefaultLabel && _labelController.text.trim().isEmpty) {
      _labelController.text = l10n.availabilityNodeDefaultLabel;
      _labelController.selection = TextSelection.collapsed(
        offset: _labelController.text.length,
      );
      _initializedDefaultLabel = true;
    }
    final wallet = _resolveWallet(listen: true);
    final epoch = Provider.of<AvailabilityOperatorProvider>(context).epoch;
    // A new session has an empty list: read it again once somebody is in.
    if (wallet.isNotEmpty &&
        (wallet != _loadedWallet ||
            epoch != _loadedEpoch &&
                context.read<ProfileProvider>().isSignedIn)) {
      _loadedWallet = wallet;
      _loadedEpoch = epoch;
      _loadFailed = false;
      unawaited(_load(wallet));
    }
  }

  Future<void> _load(String wallet) async {
    // Not during the build that asked for it: the provider announces at once.
    await null;
    if (!mounted) return;
    final operator = context.read<AvailabilityOperatorProvider>();
    final epoch = operator.epoch;
    try {
      await operator.loadTokens(walletAddress: wallet);
    } catch (_) {
      if (mounted && wallet == _loadedWallet && epoch == operator.epoch) {
        setState(() => _loadFailed = true);
      }
    }
  }

  void _retry() {
    final wallet = _resolveWallet();
    if (wallet.isEmpty) return;
    setState(() => _loadFailed = false);
    unawaited(_load(wallet));
  }

  String _resolveWallet({bool listen = false}) {
    final walletProvider = Provider.of<WalletProvider>(
      context,
      listen: listen,
    );
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: listen,
    );
    return (walletProvider.currentWalletAddress ??
            profileProvider.currentUser?.walletAddress ??
            '')
        .trim();
  }

  Future<void> _copyText(
      String value, String toast, bool Function() sameAccount) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted || !sameAccount()) return;
    ScaffoldMessenger.of(context)
        .showKubusSnackBar(SnackBar(content: Text(toast)));
  }

  Future<void> _createToken() async {
    if (_createSubmitting) return;
    setState(() => _createSubmitting = true);
    try {
      await _createTokenOnce();
    } finally {
      if (mounted) {
        setState(() => _createSubmitting = false);
      } else {
        _createSubmitting = false;
      }
    }
  }

  Future<void> _createTokenOnce() async {
    const route = '/settings/availability-node/advanced';
    if (!Web3EntryGate.canOpenRoute(route)) return;
    final wallet = _resolveWallet();
    if (wallet.isEmpty) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.availabilityNodeConnectWalletToast)));
      return;
    }

    final walletProvider = context.read<WalletProvider>();
    final sameAccount = kubusSameAccount(context);
    if (!await WalletActionGuard.ensureAccountWallet(
      context: context,
      walletProvider: walletProvider,
      returnRoute: route,
    )) {
      return;
    }
    final signed = await walletProvider.ensureBackendSessionForActiveSigner(
      walletAddress: wallet,
    );
    if (!mounted || !sameAccount()) return;
    if (!signed) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.availabilityNodeSigningRequiredToast)),
      );
      return;
    }

    final operator = context.read<AvailabilityOperatorProvider>();
    final epoch = operator.epoch;
    try {
      final created = await operator.createToken(
        label: _labelController.text,
        walletAddress: wallet,
        expiresInDays: _expiresInDays,
      );
      if (!mounted || !sameAccount()) return;
      await showKubusDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          final snippet = operator.buildEnvSnippet(
              token: created.token, walletAddress: wallet);
          var copied = false;
          return StatefulBuilder(
              builder: (dialogContext, setDialogState) => KubusAlertDialog(
                    title: Text(l10n.availabilityNodeCreatedTitle),
                    content: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l10n.availabilityNodeCreatedBody),
                            const SizedBox(height: KubusSpace.s13),
                            _CodeBlock(text: created.token),
                            const SizedBox(height: KubusSpace.s13),
                            Text(
                              l10n.availabilityNodeEnvSnippetLabel,
                              style:
                                  KubusFamilyType.of(dialogContext).smallStrong,
                            ),
                            const SizedBox(height: KubusSpace.s13),
                            _CodeBlock(text: snippet),
                            if (copied) ...[
                              const SizedBox(height: KubusSpace.s8),
                              // Said here: a notice would be behind the dialog.
                              Semantics(
                                liveRegion: true,
                                child:
                                    Text(l10n.availabilityNodeTokenCopiedToast),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () async {
                          await Clipboard.setData(
                              ClipboardData(text: created.token));
                          if (!dialogContext.mounted) return;
                          setDialogState(() => copied = true);
                        },
                        child: Text(l10n.availabilityNodeCopyTokenButton),
                      ),
                      KubusButton(
                        form: true,
                        label: l10n.availabilityNodeCopySnippetButton,
                        onPressed: () {
                          unawaited(_copyText(
                            snippet,
                            l10n.availabilityNodeSnippetCopiedToast,
                            sameAccount,
                          ));
                          Navigator.of(dialogContext).pop();
                        },
                      ),
                    ],
                  ));
        },
      );
    } catch (_) {
      if (mounted && epoch != operator.epoch) {
        setState(() => _unseenTokenOwner = sameAccount);
      }
      if (!mounted || !sameAccount()) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.availabilityNodeCreateFailedToast)),
      );
    }
  }

  Future<void> _revokeToken(AvailabilityOperatorTokenRecord token) async {
    final wallet = _resolveWallet();
    final sameAccount = kubusSameAccount(context);
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (context) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        title: Text(l10n.availabilityNodeRevokeTitle),
        content: Text(l10n.availabilityNodeRevokeBody(token.label)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            style: kubusDestructiveStyle(context),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<AvailabilityOperatorProvider>().revokeToken(
            tokenId: token.id,
            walletAddress: wallet,
          );
    } catch (_) {
      // Said aloud: a token that still works must not look revoked.
      if (!mounted || !sameAccount()) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.availabilityNodeRevokeFailedToast)),
      );
    }
  }

  Future<void> _pairLocalNode() async {
    try {
      final decoded = jsonDecode(_pairingController.text.trim());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid pairing payload');
      }
      await context.read<KubusNodeProvider>().pair(
            KubusNodePairingPayload.fromJson(decoded),
          );
      if (!mounted) return;
      _pairingController.clear();
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.kubusNodePairedToast)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.kubusNodePairRefused)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final localNode = context.watch<KubusNodeProvider>();
    final operator = context.watch<AvailabilityOperatorProvider>();
    final wallet = _resolveWallet(listen: true);
    final sections = <String>[
      l10n.kubusNodeOverview,
      l10n.kubusNodeArchive,
      l10n.kubusNodeSpatial,
      l10n.kubusNodeCompute,
      l10n.kubusNodeRewards,
      l10n.kubusNodeSecuritySetup,
    ];
    final ink = KubusFamilyColors.of(context).ink;

    return KubusPage(
      title: l10n.kubusNodeOperatorTitle,
      place: KubusPlace.node,
      onRefresh: localNode.isPaired ? localNode.refresh : null,
      actions: Wrap(
        children: [
          if (localNode.isPaired)
            IconButton(
              tooltip: l10n.commonRefresh,
              onPressed: localNode.refresh,
              icon: KubusIcon(KubusGlyph.refresh, color: ink),
            ),
          IconButton(
            tooltip: l10n.kubusNodeAbout,
            onPressed: () => showKubusNodeAbout(context),
            icon: KubusIcon(KubusGlyph.info, color: ink),
          ),
        ],
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _LocalNodeStanding(provider: localNode),
                  const SizedBox(height: KubusSpace.s13),
                  Wrap(
                    spacing: KubusSpace.s21,
                    runSpacing: KubusSpace.s8,
                    children: [
                      HomeLink(
                        l10n.kubusNodeDownloadAction,
                        () => launchUrl(
                            Uri.https('node.kubus.site', '/releases/'),
                            mode: LaunchMode.externalApplication),
                        start: true,
                      ),
                      HomeLink(
                        l10n.kubusNodeInstallAction,
                        () => launchUrl(
                            Uri.https('node.kubus.site', '/install/'),
                            mode: LaunchMode.externalApplication),
                        start: true,
                      ),
                      HomeLink(
                        l10n.kubusNodePairGuideAction,
                        () => setState(() => _section = 5),
                        start: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: KubusSpace.s34),
                  HomeChoices(
                    sections,
                    _section,
                    (index) => setState(() => _section = index),
                    choiceKeyPrefix: 'node-section',
                  ),
                  const SizedBox(height: KubusSpace.s34),
                  if (_section == 0)
                    _NodeStatusSection(
                      status: operator.nodeStatus,
                      failed: _loadFailed,
                      loading: operator.isLoading,
                      noWallet: wallet.isEmpty,
                      onRetry: _retry,
                    ),
                  if (_section == 1)
                    _ArchiveSection(
                      local: localNode.snapshot,
                      network: operator.nodeStatus,
                    ),
                  if (_section == 2) _SpatialSection(provider: localNode),
                  if (_section == 3) _ComputeSection(provider: localNode),
                  if (_section == 4)
                    _RewardsSection(status: operator.nodeStatus),
                  if (_section == 5) ..._setup(localNode, operator),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _setup(
    KubusNodeProvider localNode,
    AvailabilityOperatorProvider operator,
  ) {
    final type = KubusFamilyType.of(context);
    return [
      _PairingSection(
        controller: _pairingController,
        provider: localNode,
        onPair: _pairLocalNode,
      ),
      const SizedBox(height: KubusSpace.s34),
      NodeDisclosure(
        title: l10n.kubusNodeAdvancedOperatorSetup,
        children: [
          Text(l10n.kubusNodeAdvancedOperatorSetupBody, style: type.body),
          const SizedBox(height: KubusSpace.s21),
          NodeHeading(l10n.availabilityNodeCreateTitle),
          const SizedBox(height: KubusSpace.s13),
          TextField(
            controller: _labelController,
            decoration: InputDecoration(labelText: l10n.availabilityNodeLabel),
          ),
          const SizedBox(height: KubusSpace.s13),
          Text(l10n.availabilityNodeExpiry, style: type.smallStrong),
          const SizedBox(height: KubusSpace.s8),
          HomeChoices(
            [
              for (final days in _expiryChoices)
                l10n.availabilityNodeExpiryDaysOption(days),
            ],
            _expiryChoices.indexOf(_expiresInDays),
            (index) {
              if (operator.isLoading) return;
              setState(() => _expiresInDays = _expiryChoices[index]);
            },
            choiceKeyPrefix: 'node-expiry',
          ),
          const SizedBox(height: KubusSpace.s13),
          NodeButton(
            key: const ValueKey<String>('availability-node-create'),
            label: l10n.commonCreate,
            solid: false,
            busy: operator.isLoading || _createSubmitting,
            onPressed: _createSubmitting ? null : _createToken,
          ),
          const SizedBox(height: KubusSpace.s21),
          NodeHeading(l10n.availabilityNodeExistingTokensTitle),
          const SizedBox(height: KubusSpace.s8),
          if (_unseenTokenOwner?.call() ?? false)
            Text(l10n.availabilityNodeUnseenTokenHint, style: type.body),
          if (_loadFailed)
            KubusProblemLine(
              l10n.commonDidNotLoad,
              retryLabel: l10n.commonRetry,
              onRetry: _retry,
            )
          else if (operator.tokens.isEmpty)
            operator.isLoading
                ? const _Loading()
                : Text(l10n.availabilityNodeEmptyState, style: type.body)
          else
            for (final token in operator.tokens)
              _TokenRow(
                token: token,
                detail: _buildTokenSubtitle(token),
                onRevoke: token.status != 'active'
                    ? null
                    : operator.isLoading
                        ? () {}
                        : () => unawaited(_revokeToken(token)),
                busy: operator.isLoading,
              ),
        ],
      ),
    ];
  }

  static const List<int> _expiryChoices = <int>[30, 90, 180, 365];

  String _formatDate(DateTime? date) {
    if (date == null) return '-';
    return KubusDateFormat.dateTime(context, date);
  }

  String? _tokenStatusLabel(String status) =>
      switch (status.trim().toLowerCase()) {
        'active' => l10n.securityHubStatusActive,
        'revoked' => l10n.verificationRequestStatusRevoked,
        'expired' => l10n.spatialNetworkStateExpired,
        _ => null,
      };

  String _buildTokenSubtitle(AvailabilityOperatorTokenRecord token) {
    final status = _tokenStatusLabel(token.status);
    final parts = <String>[
      token.tokenPrefix,
      if (status != null) status,
      '${l10n.availabilityNodeExpiresLabel}: ${_formatDate(token.expiresAt)}',
    ];
    if (token.lastUsedAt != null) {
      parts.add(
        '${l10n.availabilityNodeLastUsedLabel}: ${_formatDate(token.lastUsedAt)}',
      );
    }
    return parts.join(' · ');
  }
}

/// How the paired Node on this device stands.
class _LocalNodeStanding extends StatelessWidget {
  const _LocalNodeStanding({required this.provider});
  final KubusNodeProvider provider;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final snapshot = provider.snapshot;
    final paired = provider.isPaired;
    final online = provider.state == KubusNodeConnectionState.paired;
    // A Node that cannot be reached keeps its last reading; what it did then
    // is not what it does now.
    final participationLabel = !online
        ? l10n.kubusNodeOffline
        : switch (snapshot?.participationState) {
            'CONTRIBUTING' => l10n.kubusNodeParticipationContributing,
            'DEGRADED' => l10n.kubusNodeParticipationDegraded,
            'LOCKED' => l10n.kubusNodeParticipationLocked,
            _ => l10n.kubusNodeOnline,
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NodeStatusLabel(
          label: snapshot?.info['label']?.toString() ??
              (paired ? l10n.kubusNodeUnavailable : l10n.kubusNodeNotPaired),
          severity: online ? NodeSeverity.good : NodeSeverity.neutral,
        ),
        Text(
          participationLabel,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: type.small,
        ),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Align(
        alignment: AlignmentDirectional.centerStart,
        child: InlineLoading(width: 40, height: 40),
      );
}

/// A label and what was read for it, on one ruled line.
class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return MergeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: KubusFamilyColors.of(context).offset),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: KubusSpace.s13,
              children: [
                KubusFamilyBrandText(label, style: type.body),
                Text(value, style: type.smallStrong),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A heading, what it means, its ruled lines and anything else.
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.body,
    this.rows = const [],
    this.footer = const [],
  });
  final String title;
  final String body;
  final List<_Row> rows;
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NodeHeading(title),
        const SizedBox(height: KubusSpace.s8),
        KubusFamilyBrandText(body, style: type.body),
        if (rows.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s13),
          ...rows,
        ],
        if (footer.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s21),
          ...footer,
        ],
      ],
    );
  }
}

/// A figure nobody read.
const String _unread = '–';

class _ArchiveSection extends StatelessWidget {
  const _ArchiveSection({required this.local, required this.network});
  final KubusNodeSnapshot? local;
  final AvailabilityNodeStatusSnapshot? network;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bytes = _asInt(local?.storage['publicReplicaBytes']);
    final records = network?.publicCidsPinned ??
        _asInt(local?.network['publicPinSetCount']);
    return _Section(
      title: l10n.kubusNodeArchiveTitle,
      body: l10n.kubusNodeArchiveBody,
      rows: [
        _Row(l10n.kubusNodeBytesStored,
            bytes == null ? _unread : _formatBytes(bytes)),
        _Row(l10n.kubusNodeRecords, records?.toString() ?? _unread),
        _Row(
          l10n.availabilityNodePublicCoverageLabel,
          network == null
              ? _unread
              : '${(network!.publicArchiveCoverage * 100).toStringAsFixed(1)}%',
        ),
        _Row(
          l10n.kubusNodeRetrievalHealth,
          network?.status ?? local?.status['status']?.toString() ?? _unread,
        ),
      ],
    );
  }
}

class _SpatialSection extends StatelessWidget {
  const _SpatialSection({required this.provider});
  final KubusNodeProvider provider;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final snapshot = provider.snapshot;
    String availability(String capability) => snapshot == null
        ? _unread
        : snapshot.capabilityAvailable(capability)
            ? l10n.kubusNodeAvailable
            : l10n.kubusNodeUnavailable;
    return _Section(
      title: l10n.kubusNodeSpatialTitle,
      body: l10n.kubusNodeSpatialBody,
      rows: [
        _Row(l10n.kubusNodeWorker, availability('spatial.reconstruction')),
        _Row(l10n.kubusNodeGpu, availability('compute.gpu')),
        _Row(l10n.kubusNodeRunningJobs,
            snapshot?.runningJobs.toString() ?? _unread),
        _Row(l10n.kubusNodeLocalCaptures,
            _asInt(snapshot?.status['captures'])?.toString() ?? _unread),
      ],
      footer: [
        Text(l10n.kubusNodePrivacyBody,
            style: KubusFamilyType.of(context).small),
      ],
    );
  }
}

class _RewardsSection extends StatelessWidget {
  const _RewardsSection({required this.status});
  final AvailabilityNodeStatusSnapshot? status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return _Section(
      title: l10n.kubusNodeRewardsTitle,
      body: l10n.kubusNodeRewardsBody,
      rows: [
        _Row(l10n.kubusNodeArchiveContribution,
            status?.archivePendingKub8.toStringAsFixed(2) ?? _unread),
        _Row(l10n.kubusNodeComputeContribution,
            status?.computePendingKub8.toStringAsFixed(2) ?? _unread),
        _Row(l10n.kubusNodePendingTotal,
            status?.pendingKub8.toStringAsFixed(2) ?? _unread),
      ],
      footer: [
        Text(l10n.kubusNodeVerifiedArchiveCopy, style: type.small),
        const SizedBox(height: KubusSpace.s8),
        Text(l10n.kubusNodeVerifiedComputeCopy, style: type.small),
        const SizedBox(height: KubusSpace.s8),
        Text(l10n.kubusNodeSettlementPending, style: type.small),
      ],
    );
  }
}

class _ComputeSection extends StatelessWidget {
  const _ComputeSection({required this.provider});

  final KubusNodeProvider provider;

  Future<void> _update(
    BuildContext context,
    Map<String, dynamic> settings,
  ) async {
    try {
      await provider.updateComputeSettings(settings);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
            content:
                Text(AppLocalizations.of(context)!.commonActionFailedToast)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final settings = provider.computeSettings;
    final known = settings.isNotEmpty;
    final settingsAvailable = provider.computeSettingsAvailable;
    final enabled = settings['enabled'] == true;
    final paused = settings['paused'] == true;
    final maxConcurrency =
        int.tryParse((settings['maxConcurrency'] ?? 1).toString()) ?? 1;
    final concurrencyOptions = <int>{1, 2, 3, 4, 8, maxConcurrency}.toList()
      ..sort();
    final snapshot = provider.snapshot;
    return _Section(
      title: l10n.kubusNodeComputeTitle,
      body: l10n.kubusNodeComputeBody,
      rows: [
        _Row(l10n.kubusNodeRunningJobs,
            snapshot?.runningJobs.toString() ?? _unread),
        _Row(l10n.kubusNodeRemoteJobsCompleted,
            '${snapshot?.status['remoteJobsCompleted'] ?? _unread}'),
      ],
      footer: [
        SettingsCheck(
          title: l10n.kubusNodeOfferGpu,
          help: l10n.kubusNodeOfferGpuBody,
          value: known ? enabled : null,
          onChanged: settingsAvailable
              ? (value) => unawaited(_update(context, {'enabled': value}))
              : null,
        ),
        SettingsCheck(
          title: l10n.kubusNodePauseRemoteJobs,
          value: known ? paused : null,
          onChanged: settingsAvailable && enabled
              ? (value) => unawaited(_update(context, {'paused': value}))
              : null,
        ),
        const SizedBox(height: KubusSpace.s13),
        Text(l10n.kubusNodeMaxRemoteJobs, style: type.smallStrong),
        const SizedBox(height: KubusSpace.s8),
        if (!known)
          Text(_unread, style: type.body)
        else
          Wrap(
            spacing: KubusSpace.s8,
            runSpacing: KubusSpace.s8,
            children: [
              for (final value in concurrencyOptions)
                NodeChoice(
                  label: '$value',
                  selected: value == maxConcurrency,
                  onTap: settingsAvailable && enabled && value != maxConcurrency
                      ? () =>
                          unawaited(_update(context, {'maxConcurrency': value}))
                      : null,
                ),
            ],
          ),
      ],
    );
  }
}

class _PairingSection extends StatelessWidget {
  const _PairingSection({
    required this.controller,
    required this.provider,
    required this.onPair,
  });
  final TextEditingController controller;
  final KubusNodeProvider provider;
  final Future<void> Function() onPair;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _Section(
      title: l10n.kubusNodePairTitle,
      body: l10n.kubusNodePairBody,
      footer: [
        TextField(
          controller: controller,
          minLines: 2,
          maxLines: 5,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: l10n.kubusNodePairingPayload,
            hintText: '{"sessionId":"…","secret":"…","node":{…}}',
          ),
        ),
        const SizedBox(height: KubusSpace.s13),
        NodeButton(
          label: l10n.kubusNodePairAction,
          wide: true,
          onPressed: provider.state == KubusNodeConnectionState.connecting
              ? null
              : onPair,
        ),
        if (provider.isPaired)
          NodeButton(
            label: l10n.kubusNodeUnpairAction,
            solid: false,
            destructive: true,
            onPressed: provider.unpair,
          ),
      ],
    );
  }
}

/// One access token: what it is called, its prefix and dates, never the token.
class _TokenRow extends StatelessWidget {
  const _TokenRow({
    required this.token,
    required this.detail,
    required this.onRevoke,
    required this.busy,
  });

  final AvailabilityOperatorTokenRecord token;
  final String detail;

  /// Null for a token that is no longer active.
  final VoidCallback? onRevoke;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: KubusFamilyColors.of(context).offset),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NodeStatusLabel(
              label: token.label.isEmpty ? token.tokenPrefix : token.label,
              severity: token.status == 'active'
                  ? NodeSeverity.good
                  : NodeSeverity.neutral,
            ),
            Text(detail, style: KubusFamilyType.of(context).small),
            if (onRevoke != null)
              NodeButton(
                label: l10n.commonDelete,
                solid: false,
                destructive: true,
                onPressed: busy ? null : onRevoke,
              ),
          ],
        ),
      ),
    );
  }
}

/// Null when the node did not say.
int? _asInt(Object? value) => int.tryParse('${value ?? ''}');

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KiB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GiB';
}

class _NodeStatusSection extends StatelessWidget {
  const _NodeStatusSection({
    required this.status,
    required this.failed,
    required this.loading,
    required this.noWallet,
    required this.onRetry,
  });

  final AvailabilityNodeStatusSnapshot? status;
  final bool failed;
  final bool loading;

  /// No account to read the standing of.
  final bool noWallet;
  final VoidCallback onRetry;

  static const String _guiUrl = 'http://my.node.kubus.site:8787/gui';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final current = status;
    final copy = HomeLink(
      l10n.availabilityNodeCopyGuiUrlButton,
      () => Clipboard.setData(const ClipboardData(text: _guiUrl)),
      start: true,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NodeHeading(l10n.availabilityNodeStatusTitle),
        const SizedBox(height: KubusSpace.s8),
        if (failed)
          KubusProblemLine(
            l10n.commonDidNotLoad,
            retryLabel: l10n.commonRetry,
            onRetry: onRetry,
          ),
        if (current == null) ...[
          if (noWallet)
            Text(l10n.availabilityNodeConnectWalletToast, style: type.body)
          else if (loading)
            const _Loading()
          else if (!failed) ...[
            Text(l10n.availabilityNodeNoNodeTitle, style: type.rowTitle),
            Text(l10n.availabilityNodeRunNodeCta, style: type.body),
          ],
          const SizedBox(height: KubusSpace.s8),
          Align(alignment: AlignmentDirectional.centerStart, child: copy),
        ] else ...[
          NodeStatusLabel(
              label: current.status, severity: NodeSeverity.neutral),
          const SizedBox(height: KubusSpace.s8),
          _Row(l10n.availabilityNodeUptimeTodayLabel,
              '${current.uptimeTodayHours.toStringAsFixed(1)} h'),
          _Row(
            l10n.availabilityNodePublicCoverageLabel,
            '${(current.publicArchiveCoverage * 100).clamp(0, 100).toStringAsFixed(1)}%',
          ),
          _Row(l10n.availabilityNodeContributionScoreLabel,
              current.estimatedContributionScore.toStringAsFixed(0)),
          _Row(l10n.availabilityNodePendingKub8Label,
              current.pendingKub8.toStringAsFixed(2)),
          _Row(l10n.availabilityNodePublicCidsPinnedLabel,
              '${current.publicCidsPinned}/${current.publicCidsTracked}'),
          _Row(l10n.availabilityNodeRewardableCidsPinnedLabel,
              '${current.rewardableCidsPinned}/${current.rewardableCidsTracked}'),
          const SizedBox(height: KubusSpace.s21),
          Text(l10n.availabilityNodeFormulaExplanation, style: type.small),
          const SizedBox(height: KubusSpace.s13),
          SelectableText(_guiUrl, style: type.machine),
          Align(alignment: AlignmentDirectional.centerStart, child: copy),
        ],
      ],
    );
  }
}

class _CodeBlock extends StatelessWidget {
  const _CodeBlock({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: KubusFamilyColors.of(context).offset,
        child: Padding(
          padding: const EdgeInsets.all(KubusSpace.s13),
          child: SizedBox(
            width: double.infinity,
            child: SelectableText(
              text,
              style: KubusFamilyType.of(context).machine,
            ),
          ),
        ),
      );
}
