import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/utils/token_amounts.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:art_kubus/widgets/common/kubus_flat_link.dart';
import 'package:art_kubus/widgets/common/kubus_flat_tap.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/kubus_snackbar.dart';

/// What happened, as it is said of a payment that is over: Sent, Received.
String walletTransactionTitle(AppLocalizations l10n, WalletTransaction tx) {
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
                    KubusIcon(_iconForTransaction(tx), size: 24),
                    const SizedBox(width: KubusSpace.s13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          // What happened on the left, the amount at the right
                          // edge. An amount too long for that goes below it.
                          _titleAndAmount(
                            context,
                            Text(
                              walletTransactionTitle(l10n, tx),
                              key: const Key('wallet_transaction_title'),
                              style: type.rowTitle,
                            ),
                            Text(
                              _amountText(tx),
                              key: const Key('wallet_transaction_amount'),
                              textAlign: TextAlign.end,
                              style: type.body.copyWith(
                                fontWeight: FontWeight.w700,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          if (!_settled(tx.status))
                            Text(
                              _statusLabel(l10n, tx.status),
                              style: type.small.copyWith(
                                color: _statusColor(roles, tx.status),
                              ),
                            ),
                          Text(
                            <String>[
                              KubusDateFormat.dateTime(context, tx.timestamp),
                              _subtitleForTransaction(l10n, tx),
                            ].where((part) => part.isNotEmpty).join(' · '),
                            style: type.small,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: KubusSpace.s8),
                    // On the middle of the first line, as the sign before it.
                    SizedBox(
                      height: 24,
                      child: Center(
                        widthFactor: 1,
                        child: KubusIcon(
                          KubusGlyph.chevron,
                          size: 16,
                          color: family.secondary,
                          quarterTurns: _expanded ? 0 : 3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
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
                          if ((tx.primaryCounterparty ?? '')
                                  .trim()
                                  .isNotEmpty &&
                              tx.primaryCounterparty != tx.fromAddress &&
                              tx.primaryCounterparty != tx.toAddress)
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
                              value: _finalityText(l10n, tx),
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
                              label: l10n.walletTransactionFeeModeLabel,
                              value: feeSettlementMode!,
                            ),
                          if (tx.type == TransactionType.swap &&
                              (feeSettlementStatus ?? '').trim().isNotEmpty)
                            _DetailRowData(
                              label: l10n.walletTransactionFeeStatusLabel,
                              value: feeSettlementStatus!,
                            ),
                          if (tx.type == TransactionType.swap &&
                              (feeSettlementDetail ?? '').trim().isNotEmpty)
                            _DetailRowData(
                              label: l10n.walletTransactionFeeDetailLabel,
                              value: feeSettlementDetail!,
                            ),
                          if (tx.type == TransactionType.swap &&
                              (feeSettlementSignature ?? '').trim().isNotEmpty)
                            _DetailRowData(
                              label: l10n.walletTransactionFeeSignatureLabel,
                              value: feeSettlementSignature!,
                              onTap: () => _copySignature(
                                  context, feeSettlementSignature),
                            ),
                        ],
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
                      // One change is the amount above, said again.
                      if (tx.assetChanges.length > 1 &&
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
                                label: change.isFee
                                    ? l10n.walletTransactionNetworkFeeLabel
                                    : change.label ?? change.symbol,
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

  String _subtitleForTransaction(AppLocalizations l10n, WalletTransaction tx) {
    if (tx.type == TransactionType.swap &&
        tx.swapToToken != null &&
        tx.swapToAmount != null) {
      return l10n.walletTransactionSwapSubtitle(tx.token, tx.swapToToken!);
    }
    final counterpart = (tx.primaryCounterparty ?? '').trim();
    // The whole address stands in the details.
    if (counterpart.isNotEmpty) return WalletUtils.shortAddress(counterpart);
    return tx.shortAddress.isEmpty ? tx.shortSignature : tx.shortAddress;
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

  bool _settled(TransactionStatus status) =>
      status == TransactionStatus.confirmed ||
      status == TransactionStatus.finalized;

  /// How far it is, and counted only while it can still change.
  String _finalityText(AppLocalizations l10n, WalletTransaction tx) {
    final label = _finalityLabel(l10n, tx.finality);
    final count = tx.confirmationCount ?? 0;
    return count > 0 && tx.finality != WalletTransactionFinality.finalized
        ? '$label · ${l10n.walletTransactionConfirmationsLabel(count)}'
        : label;
  }

  /// One line while both fit it. Otherwise the amount goes below, still at the
  /// right edge, and what happened keeps the left one.
  Widget _titleAndAmount(BuildContext context, Text title, Text amount) {
    double widthOf(Text text) {
      final painter = TextPainter(
        text: TextSpan(
          text: text.data,
          style: DefaultTextStyle.of(context).style.merge(text.style),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    return LayoutBuilder(
      builder: (context, box) =>
          widthOf(title) + KubusSpace.s13 + widthOf(amount) <= box.maxWidth
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[title, amount],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[title, amount],
                ),
    );
  }

  /// Only what is not over yet, or failed, has a colour.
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

  String _amountText(WalletTransaction tx) {
    final received = _resolveSecondarySwapChange(tx);
    if (received != null && received.symbol.isNotEmpty) {
      return '${tx.activityAmount} ${tx.token} → '
          '${TokenAmounts.formatActivity(received.absoluteAmount, received.decimals)} '
          '${received.symbol}';
    }
    final sign = switch (tx.direction) {
      WalletTransactionDirection.incoming => '+',
      WalletTransactionDirection.outgoing => '-',
      _ => '',
    };
    return '$sign${tx.activityAmount} ${tx.token}';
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
