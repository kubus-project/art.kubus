import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/utils/token_amounts.dart';
import 'package:art_kubus/widgets/common/kubus_flat_link.dart';
import 'package:art_kubus/widgets/common/kubus_flat_tap.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/kubus_snackbar.dart';

class WalletTransactionCard extends StatefulWidget {
  const WalletTransactionCard({
    super.key,
    required this.transaction,
    this.compact = false,
    this.margin,
    this.initiallyExpanded = false,
  });

  final WalletTransaction transaction;
  final bool compact;
  final EdgeInsetsGeometry? margin;
  final bool initiallyExpanded;

  @override
  State<WalletTransactionCard> createState() => _WalletTransactionCardState();
}

class _WalletTransactionCardState extends State<WalletTransactionCard> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final family = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final tx = widget.transaction;
    final isCompact = widget.compact;
    final primaryChange = tx.primaryAssetChange;
    final secondaryChange = _resolveSecondarySwapChange(tx);
    final feeSettlementMode = tx.metadata['feeSettlementMode']?.toString();
    final feeSettlementStatus = tx.metadata['feeSettlementStatus']?.toString();
    final feeSettlementDetail = tx.metadata['feeSettlementDetail']?.toString();
    final feeSettlementSignature =
        tx.metadata['feeSettlementSignature']?.toString();

    return Padding(
      padding: widget.margin ?? EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 420;
              final transactionColor = _colorForTransaction(roles, tx);
              final statusColor = _statusColor(roles, tx.status);
              final statusDetails = <Widget>[
                Text(
                  _statusLabel(l10n, tx.status),
                  style: type.smallStrong.copyWith(color: statusColor),
                ),
                if (tx.confirmationCount != null)
                  Text(
                    l10n.walletTransactionConfirmationsLabel(
                      tx.confirmationCount!,
                    ),
                    style: type.small.copyWith(color: roles.statTeal),
                  )
                else if (tx.finality != WalletTransactionFinality.unknown)
                  Text(
                    _finalityLabel(l10n, tx.finality),
                    style: type.small.copyWith(color: roles.foregroundMuted),
                  ),
              ];
              final amount = _TransactionAmount(
                transaction: tx,
                secondaryChange: secondaryChange,
                amountColor: transactionColor,
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  KubusFlatTap.around(
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 55),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: isCompact ? KubusSpace.s8 : KubusSpace.s13,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            KubusIcon(
                              _iconForTransaction(tx),
                              size: 24,
                              color: transactionColor,
                            ),
                            const SizedBox(width: KubusSpace.s13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  Wrap(
                                    spacing: KubusSpace.s8,
                                    runSpacing: KubusSpace.s8,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: <Widget>[
                                      Text(
                                        _titleForTransaction(l10n, tx),
                                        style: type.rowTitle,
                                      ),
                                      ...statusDetails,
                                    ],
                                  ),
                                  if (narrow) ...<Widget>[
                                    const SizedBox(height: KubusSpace.s8),
                                    Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      child: amount,
                                    ),
                                  ],
                                  const SizedBox(height: KubusSpace.s8),
                                  Text(
                                    '${_formatTimestamp(context, tx.timestamp)} '
                                    '· ${_subtitleForTransaction(l10n, tx)}',
                                    style: type.small.copyWith(
                                      color: family.secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!narrow) ...<Widget>[
                              const SizedBox(width: KubusSpace.s13),
                              KubusIcon(
                                KubusGlyph.chevron,
                                size: 16,
                                color: family.secondary,
                                quarterTurns: _expanded ? 0 : 3,
                              ),
                              const SizedBox(width: KubusSpace.s8),
                              Flexible(child: amount),
                            ] else ...<Widget>[
                              const SizedBox(width: KubusSpace.s8),
                              KubusIcon(
                                KubusGlyph.chevron,
                                size: 16,
                                color: family.secondary,
                                quarterTurns: _expanded ? 0 : 3,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: KubusSpace.s8),
                  Wrap(
                    spacing: KubusSpace.s13,
                    runSpacing: KubusSpace.s8,
                    children: <Widget>[
                      KubusFlatLink(
                        label: tx.shortSignature,
                        onPressed: () => _copySignature(context, tx.signature),
                        glyph: KubusGlyph.copy,
                        padding: EdgeInsets.zero,
                      ),
                      if (tx.explorerUrl != null &&
                          tx.explorerUrl!.trim().isNotEmpty)
                        KubusFlatLink(
                          label: l10n.walletTransactionExplorerAction,
                          onPressed: () =>
                              _openExplorer(context, tx.explorerUrl!),
                          glyph: KubusGlyph.external,
                          padding: EdgeInsets.zero,
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ColoredBox(
                    color: family.offset, child: const SizedBox(height: 1)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _DetailList(
                        compact: isCompact,
                        rows: <_DetailRowData>[
                          _DetailRowData(
                            label: l10n.walletTransactionSignatureLabel,
                            value: tx.signature,
                            onTap: () => _copySignature(context, tx.signature),
                          ),
                          if ((tx.fromAddress ?? '').trim().isNotEmpty)
                            _DetailRowData(
                              label: l10n.walletTransactionFromLabel,
                              value: tx.fromAddress!,
                            ),
                          if ((tx.toAddress ?? '').trim().isNotEmpty)
                            _DetailRowData(
                              label: l10n.walletTransactionToLabel,
                              value: tx.toAddress!,
                            ),
                          if ((tx.primaryCounterparty ?? '').trim().isNotEmpty)
                            _DetailRowData(
                              label: l10n.walletTransactionCounterpartyLabel,
                              value: tx.primaryCounterparty!,
                            ),
                          if (tx.slot != null)
                            _DetailRowData(
                              label: l10n.walletTransactionSlotLabel,
                              value: tx.slot.toString(),
                            ),
                          if (tx.finality != WalletTransactionFinality.unknown)
                            _DetailRowData(
                              label: l10n.walletTransactionFinalityLabel,
                              value: _finalityLabel(l10n, tx.finality),
                            ),
                          if (tx.feeAmount != null)
                            _DetailRowData(
                              label: l10n.walletTransactionNetworkFeeLabel,
                              value:
                                  '${TokenAmounts.formatActivity(tx.feeAmount!, tx.feeTokenMint == 'native' ? 9 : null)} ${tx.feeToken}',
                            ),
                          if (tx.type == TransactionType.swap &&
                              (feeSettlementMode ?? '').trim().isNotEmpty)
                            _DetailRowData(
                              label: 'Fee settlement mode',
                              value: feeSettlementMode!,
                            ),
                          if (tx.type == TransactionType.swap &&
                              (feeSettlementStatus ?? '').trim().isNotEmpty)
                            _DetailRowData(
                              label: 'Fee settlement status',
                              value: feeSettlementStatus!,
                            ),
                          if (tx.type == TransactionType.swap &&
                              (feeSettlementDetail ?? '').trim().isNotEmpty)
                            _DetailRowData(
                              label: 'Fee settlement detail',
                              value: feeSettlementDetail!,
                            ),
                          if (tx.type == TransactionType.swap &&
                              (feeSettlementSignature ?? '').trim().isNotEmpty)
                            _DetailRowData(
                              label: 'Settlement signature',
                              value: feeSettlementSignature!,
                              onTap: () => _copySignature(
                                  context, feeSettlementSignature),
                            ),
                        ],
                      ),
                      if (primaryChange != null &&
                          tx.type != TransactionType.swap) ...<Widget>[
                        const SizedBox(height: KubusSpace.s13),
                        Text(
                          l10n.walletTransactionAssetChangesLabel,
                          style: type.body.copyWith(color: family.secondary),
                        ),
                        const SizedBox(height: KubusSpace.s8),
                        _DetailList(
                          compact: isCompact,
                          rows: <_DetailRowData>[
                            for (final change in tx.assetChanges)
                              _DetailRowData(
                                label: change.label ?? change.symbol,
                                value:
                                    '${change.amount >= 0 ? '+' : '-'}${TokenAmounts.formatActivity(change.absoluteAmount, change.decimals)} ${change.symbol}',
                              ),
                          ],
                        ),
                      ],
                      if (tx.relatedTransactions.isNotEmpty) ...<Widget>[
                        const SizedBox(height: KubusSpace.s13),
                        Text(
                          l10n.walletTransactionRelatedActionsLabel,
                          style: type.body.copyWith(color: family.secondary),
                        ),
                        const SizedBox(height: KubusSpace.s8),
                        ...tx.relatedTransactions.map(
                          (related) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: KubusSpace.s13,
                            ),
                            child: _RelatedTransactionRow(
                              related: related,
                              statusLabel: _statusLabel(l10n, related.status),
                              statusColor: _statusColor(roles, related.status),
                              onCopy: () =>
                                  _copySignature(context, related.signature),
                              onOpen: related.explorerUrl == null
                                  ? null
                                  : () => _openExplorer(
                                        context,
                                        related.explorerUrl!,
                                      ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 180),
          ),
          ColoredBox(color: family.offset, child: const SizedBox(height: 1)),
        ],
      ),
    );
  }

  Future<void> _copySignature(BuildContext context, String signature) async {
    await Clipboard.setData(ClipboardData(text: signature));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(
        content: Text(
          AppLocalizations.of(context)!.walletTransactionCopiedToast,
        ),
      ),
    );
  }

  Future<void> _openExplorer(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !await canLaunchUrl(uri)) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(
              context,
            )!
                .walletTransactionExplorerUnavailableToast,
          ),
        ),
      );
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  KubusGlyph _iconForTransaction(WalletTransaction tx) {
    if (tx.metadata['isFeeTransfer'] == true) {
      return KubusGlyph.token;
    }
    switch (tx.type) {
      case TransactionType.send:
        return tx.direction == WalletTransactionDirection.self
            ? KubusGlyph.swap
            : KubusGlyph.send;
      case TransactionType.receive:
        return KubusGlyph.download;
      case TransactionType.swap:
        return KubusGlyph.swap;
      case TransactionType.stake:
        return KubusGlyph.lock;
      case TransactionType.unstake:
        return KubusGlyph.unlock;
      case TransactionType.governanceVote:
        return KubusGlyph.vote;
    }
  }

  /// Value leaving is warm, value arriving is positive, everything else is a
  /// distinct neutral — the same mapping the wallet action cards use, so a
  /// send card and a send transaction read as the same thing.
  Color _colorForTransaction(KubusColorRoles roles, WalletTransaction tx) {
    if (tx.metadata['isFeeTransfer'] == true) {
      return roles.statAmber;
    }
    switch (tx.type) {
      case TransactionType.send:
        return roles.negativeAction;
      case TransactionType.receive:
        return roles.positiveAction;
      case TransactionType.swap:
        return roles.statBlue;
      case TransactionType.stake:
        return roles.statTeal;
      case TransactionType.unstake:
        return roles.statTeal;
      case TransactionType.governanceVote:
        return roles.statBlue;
    }
  }

  String _titleForTransaction(AppLocalizations l10n, WalletTransaction tx) {
    if (tx.metadata['isFeeTransfer'] == true) {
      return l10n.walletTransactionFeeTransferTitle;
    }
    switch (tx.type) {
      case TransactionType.send:
        return tx.direction == WalletTransactionDirection.self
            ? l10n.walletTransactionMovedTitle
            : l10n.settingsTxSentLabel;
      case TransactionType.receive:
        return l10n.settingsTxReceivedLabel;
      case TransactionType.swap:
        return l10n.walletHomeTxSwapLabel;
      case TransactionType.stake:
        return l10n.walletHomeTxStakeLabel;
      case TransactionType.unstake:
        return l10n.walletHomeTxUnstakeLabel;
      case TransactionType.governanceVote:
        return l10n.walletHomeTxGovernanceVoteLabel;
    }
  }

  String _subtitleForTransaction(AppLocalizations l10n, WalletTransaction tx) {
    if (tx.type == TransactionType.swap &&
        tx.swapToToken != null &&
        tx.swapToAmount != null) {
      return l10n.walletTransactionSwapSubtitle(tx.token, tx.swapToToken!);
    }
    final counterpart = (tx.primaryCounterparty ?? tx.shortAddress).trim();
    if (counterpart.isEmpty) {
      return tx.shortSignature;
    }
    return counterpart;
  }

  String _statusLabel(AppLocalizations l10n, TransactionStatus status) {
    switch (status) {
      case TransactionStatus.submitted:
        return l10n.walletTransactionStatusSubmitted;
      case TransactionStatus.pending:
        return l10n.walletTransactionStatusPending;
      case TransactionStatus.confirmed:
        return l10n.walletTransactionStatusConfirmed;
      case TransactionStatus.finalized:
        return l10n.walletTransactionStatusFinalized;
      case TransactionStatus.failed:
        return l10n.walletTransactionStatusFailed;
    }
  }

  String _finalityLabel(
    AppLocalizations l10n,
    WalletTransactionFinality finality,
  ) {
    switch (finality) {
      case WalletTransactionFinality.unknown:
        return l10n.walletTransactionFinalityUnknown;
      case WalletTransactionFinality.processed:
        return l10n.walletTransactionFinalityProcessed;
      case WalletTransactionFinality.confirmed:
        return l10n.walletTransactionFinalityConfirmed;
      case WalletTransactionFinality.finalized:
        return l10n.walletTransactionFinalityFinalized;
    }
  }

  /// Settlement reads as a progression: in flight (blue) → landing (amber) →
  /// on chain (teal) → irreversible (green), with failure in red.
  Color _statusColor(KubusColorRoles roles, TransactionStatus status) {
    switch (status) {
      case TransactionStatus.submitted:
        return roles.statBlue;
      case TransactionStatus.pending:
        return roles.warningAction;
      case TransactionStatus.confirmed:
        return roles.statTeal;
      case TransactionStatus.finalized:
        return roles.positiveAction;
      case TransactionStatus.failed:
        return roles.negativeAction;
    }
  }

  String _formatTimestamp(BuildContext context, DateTime timestamp) {
    final localizations = MaterialLocalizations.of(context);
    final localTime = timestamp.toLocal();
    return '${localizations.formatMediumDate(localTime)} ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(localTime), alwaysUse24HourFormat: true)}';
  }

  WalletTransactionAssetChange? _resolveSecondarySwapChange(
    WalletTransaction tx,
  ) {
    if (tx.type != TransactionType.swap) {
      return null;
    }

    for (final change in tx.assetChanges) {
      if (!change.isFee && change.amount > 0) {
        return change;
      }
    }

    final swapToToken = tx.swapToToken;
    final swapToAmount = tx.swapToAmount;
    if (swapToToken != null &&
        swapToToken.trim().isNotEmpty &&
        swapToAmount != null &&
        swapToAmount > 0) {
      return WalletTransactionAssetChange(
        symbol: swapToToken,
        amount: swapToAmount,
        direction: WalletTransactionDirection.incoming,
      );
    }

    return null;
  }
}

/// Amount figures keep the model's available decimal places and wrap in full.
class _TransactionAmount extends StatelessWidget {
  const _TransactionAmount({
    required this.transaction,
    required this.secondaryChange,
    required this.amountColor,
  });

  final WalletTransaction transaction;
  final WalletTransactionAssetChange? secondaryChange;
  final Color amountColor;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final roles = KubusColorRoles.of(context);
    final tx = transaction;
    final isSwap = tx.type == TransactionType.swap &&
        secondaryChange != null &&
        secondaryChange!.symbol.isNotEmpty;

    Widget figure(String text, Color color, {bool emphasized = true}) {
      return Text(
        text,
        softWrap: true,
        textAlign: TextAlign.end,
        style: type.body.copyWith(
          color: color,
          fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      );
    }

    if (isSwap) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          figure(
            '-${TokenAmounts.formatActivity(tx.amount, tx.activityDecimals, 4)} ${tx.token}',
            roles.foreground,
          ),
          const SizedBox(height: KubusSpace.s8),
          figure(
            '+${TokenAmounts.formatActivity(secondaryChange!.absoluteAmount, secondaryChange!.decimals, 4)} '
            '${secondaryChange!.symbol}',
            roles.positiveAction,
            emphasized: false,
          ),
        ],
      );
    }

    final sign = tx.direction == WalletTransactionDirection.incoming
        ? '+'
        : tx.direction == WalletTransactionDirection.outgoing
            ? '-'
            : '';
    return figure(
      '$sign${TokenAmounts.formatActivity(tx.amount, tx.activityDecimals, 4)} ${tx.token}',
      amountColor,
    );
  }
}

class _DetailList extends StatelessWidget {
  const _DetailList({required this.rows, required this.compact});

  final List<_DetailRowData> rows;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final family = KubusFamilyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows
          .map(
            (row) => Padding(
              padding: EdgeInsets.only(
                bottom: compact ? KubusSpace.s8 : KubusSpace.s13,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    row.label,
                    style: type.body.copyWith(color: family.secondary),
                  ),
                  const SizedBox(height: KubusSpace.s8),
                  if (row.onTap == null)
                    Text(row.value, softWrap: true, style: type.body)
                  else
                    KubusFlatLink(
                      label: row.value,
                      onPressed: row.onTap,
                      padding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}

class _DetailRowData {
  const _DetailRowData({required this.label, required this.value, this.onTap});

  final String label;
  final String value;
  final VoidCallback? onTap;
}

class _RelatedTransactionRow extends StatelessWidget {
  const _RelatedTransactionRow({
    required this.related,
    required this.statusLabel,
    required this.statusColor,
    required this.onCopy,
    this.onOpen,
  });

  final WalletRelatedTransaction related;
  final String statusLabel;
  final Color statusColor;
  final VoidCallback onCopy;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final l10n = AppLocalizations.of(context)!;
    final decimals = related.tokenMint == 'native'
        ? 9
        : int.tryParse(related.metadata['decimals']?.toString() ?? '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: KubusSpace.s13,
          runSpacing: KubusSpace.s8,
          children: <Widget>[
            Text(related.label, style: type.body),
            Text(
              statusLabel,
              style: type.body.copyWith(color: statusColor),
            ),
          ],
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(related.signature, softWrap: true, style: type.body),
        if (related.amount != null && related.token != null) ...<Widget>[
          const SizedBox(height: KubusSpace.s8),
          Text(
            '${TokenAmounts.formatActivity(related.amount!, decimals)} ${related.token}',
            softWrap: true,
            style: type.body,
          ),
        ],
        const SizedBox(height: KubusSpace.s8),
        Wrap(
          spacing: KubusSpace.s13,
          runSpacing: KubusSpace.s8,
          children: <Widget>[
            KubusFlatLink(
              onPressed: onCopy,
              label: l10n.walletTransactionCopySignatureTooltip,
              glyph: KubusGlyph.copy,
              padding: EdgeInsets.zero,
            ),
            if (onOpen != null)
              KubusFlatLink(
                onPressed: onOpen,
                label: l10n.walletTransactionExplorerAction,
                glyph: KubusGlyph.external,
                padding: EdgeInsets.zero,
              ),
          ],
        ),
      ],
    );
  }
}
