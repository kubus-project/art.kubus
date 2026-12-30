import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:kubus_web3_runtime/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../../../widgets/common/kubus_copy.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/token_identity_rules.dart';
import '../../../utils/wallet_transfer.dart';
import '../../../widgets/common/kubus_problem_line.dart';
import '../../../widgets/common/wallet_holdings_empty.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../providers/wallet_provider.dart';
import '../../../models/wallet.dart';
import '../../../widgets/common/kubus_flat_link.dart';
import '../../../widgets/common/kubus_sheet.dart';
import '../../../widgets/wallet/kubus_token_choice_row.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';

class ReceiveTokenScreen extends StatefulWidget {
  const ReceiveTokenScreen({super.key});

  @override
  State<ReceiveTokenScreen> createState() => _ReceiveTokenScreenState();
}

class _ReceiveTokenScreenState extends State<ReceiveTokenScreen> {
  String? _selectedMint;
  String get _selectedToken {
    final wallet = context.read<WalletProvider>();
    return wallet
            .transactionToken(_selectedMint)
            ?.transferLabel(wallet.transferTokens) ??
        'SOL';
  }

  @override
  void initState() {
    super.initState();
    // Wallet values sync when a wallet screen opens, not at app start.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Provider.of<WalletProvider>(context, listen: false)
          .ensureWalletData()
          .ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context);
    final walletAddress = walletProvider.currentWalletAddress;
    final hasWalletAddress = walletAddress != null && walletAddress.isNotEmpty;
    final tokens = walletProvider.transferTokens;
    if (_selectedMint == null && tokens.isNotEmpty) {
      _selectedMint = tokens
          .firstWhere(
            (token) =>
                TokenIdentityRules.isCanonicalKub8(token.contractAddress),
            orElse: () => tokens.first,
          )
          .contractAddress;
    }
    final selectedToken = walletProvider.transactionToken(_selectedMint);
    final missing = _selectedMint != null && selectedToken == null;

    return KubusPage(
      title: l10n.receiveTokenTitle.trim().split(RegExp(r'\s+')).first,
      place: KubusPlace.wallet,
      onBack: () => Navigator.of(context).pop(),
      slivers: <Widget>[
        SliverConstrainedCrossAxis(
          maxExtent: 640,
          sliver: SliverMainAxisGroup(
            slivers: <Widget>[
              if (!hasWalletAddress)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: KubusSpace.s21),
                    child: Text(
                      l10n.receiveTokenQrRequiresWallet,
                      style: KubusFamilyType.of(context).body,
                    ),
                  ),
                )
              else ...<Widget>[
                SliverToBoxAdapter(child: _buildTokenSelector()),
                if (missing)
                  SliverToBoxAdapter(
                      child: KubusProblemLine(l10n.walletTokenMissing))
                else
                  SliverToBoxAdapter(
                    child: _buildQRCode(
                        walletAddress, hasWalletAddress, selectedToken),
                  ),
                SliverToBoxAdapter(
                  child: _buildAddressSection(
                    walletAddress,
                    hasWalletAddress,
                    selectedToken,
                  ),
                ),
                if (!missing) SliverToBoxAdapter(child: _buildInstructions()),
                SliverToBoxAdapter(
                  child: _buildReceiveSidebar(walletProvider,
                      token: selectedToken),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTokenSelector() {
    final l10n = AppLocalizations.of(context)!;
    return Consumer<WalletProvider>(
      builder: (context, walletProvider, _) {
        final tokens = walletProvider.transferTokens;

        if (tokens.isEmpty) {
          return WalletHoldingsEmpty(
            walletProvider: walletProvider,
            emptyText: l10n.receiveTokenNoTokensMessage,
            problemMessage: walletProvider.balanceReadFailed
                ? l10n.receiveTokenBalanceDidNotLoad
                : walletProvider.tokenListReadFailed
                    ? l10n.receiveTokenListDidNotLoad
                    : null,
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.receiveTokenSelectTokenTitle,
              style: KubusFamilyType.of(context).section,
            ),
            const SizedBox(height: KubusSpace.s8),
            if (walletProvider.balanceReadFailed)
              WalletHoldingsProblem(
                walletProvider: walletProvider,
                message: l10n.receiveTokenBalanceDidNotLoad,
              )
            else if (walletProvider.tokenListReadFailed)
              WalletHoldingsProblem(
                walletProvider: walletProvider,
                message: l10n.receiveTokenListDidNotLoad,
              ),
            for (final token in tokens)
              KubusTokenChoiceRow(
                selected: token.contractAddress == _selectedMint,
                label: '${token.transferLabel(tokens)} · '
                    '${l10n.receiveTokenBalanceLabel(token.balanceText)}',
                onTap: () =>
                    setState(() => _selectedMint = token.contractAddress),
              ),
          ],
        );
      },
    );
  }

  Widget _buildQRCode(
    String? walletAddress,
    bool hasWalletAddress,
    Token? token,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final family = KubusFamilyColors.light;
    final tokenSymbol = _selectedToken;
    final qrData = hasWalletAddress && walletAddress != null
        ? _buildQrPayload(walletAddress, token)
        : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SizedBox(height: KubusSpace.s21),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            width: 320,
            height: 320,
            decoration: BoxDecoration(
              color: family.ground,
              border: KubusBorders.outline(family.ink),
            ),
            padding: const EdgeInsets.all(KubusSpace.s21),
            child: hasWalletAddress
                ? QrImageView(
                    key: ValueKey(qrData),
                    data: qrData,
                    version: QrVersions.auto,
                    size: 274,
                    backgroundColor: family.ground,
                    eyeStyle: QrEyeStyle(color: family.ink),
                    dataModuleStyle: QrDataModuleStyle(color: family.ink),
                    errorStateBuilder: (_, __) => Center(
                      child: Text(
                        l10n.receiveTokenQrError,
                        textAlign: TextAlign.center,
                        style: KubusFamilyType.of(context).body,
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      l10n.receiveTokenQrRequiresWallet,
                      textAlign: TextAlign.center,
                      style: KubusFamilyType.of(context).body,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        Text(
          l10n.receiveTokenScanToSend(tokenSymbol),
          style: KubusFamilyType.of(context).section,
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          hasWalletAddress
              ? l10n.receiveTokenAnyoneCanSend(tokenSymbol)
              : l10n.receiveTokenFinishSetupToShare,
          style: KubusFamilyType.of(context).body,
        ),
      ],
    );
  }

  Widget _buildAddressSection(
    String? walletAddress,
    bool hasWalletAddress,
    Token? token,
  ) {
    if (!hasWalletAddress) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final missing = token == null && _selectedMint != null;
    final tokenSymbol = missing ? '–' : _selectedToken;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SizedBox(height: KubusSpace.s21),
        Text(
          l10n.receiveTokenYourAddressTitle(tokenSymbol),
          style: KubusFamilyType.of(context).section,
        ),
        const SizedBox(height: KubusSpace.s8),
        if (hasWalletAddress && walletAddress != null)
          SelectableText(
            walletAddress,
            style: KubusFamilyType.of(context).machine,
          )
        else
          Text(
            l10n.receiveTokenRequiresWalletToReceive,
            style: KubusFamilyType.of(context).small,
          ),
        const SizedBox(height: KubusSpace.s8),
        Wrap(
          children: <Widget>[
            KubusFlatLink(
              label: l10n.receiveTokenCopyAddressButton,
              onPressed:
                  hasWalletAddress ? () => _copyAddress(walletAddress) : null,
            ),
            if (!missing && walletAddress != null && hasWalletAddress)
              KubusFlatLink(
                label: l10n.postDetailCopyLink,
                onPressed: () => _copyAddress(
                    _buildQrPayload(walletAddress, token),
                    request: true),
              ),
            KubusFlatLink(
              label: l10n.receiveTokenSidebarShareAction,
              onPressed: !missing && hasWalletAddress && walletAddress != null
                  ? () => _shareAddress(walletAddress, token)
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildInstructions() {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(top: KubusSpace.s34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l10n.receiveTokenHowToReceiveTitle(_selectedToken),
            style: KubusFamilyType.of(context).section,
          ),
          const SizedBox(height: KubusSpace.s13),
          _buildInstructionStep(
            '1',
            l10n.receiveTokenStep1Title,
            l10n.receiveTokenStep1Description(_selectedToken),
          ),
          const SizedBox(height: KubusSpace.s13),
          _buildInstructionStep(
            '2',
            l10n.receiveTokenStep2Title,
            l10n.receiveTokenStep2Description,
          ),
          const SizedBox(height: KubusSpace.s13),
          _buildInstructionStep(
            '3',
            l10n.receiveTokenStep3Title,
            l10n.receiveTokenStep3Description,
          ),
          const SizedBox(height: KubusSpace.s13),
          Text(
            l10n.receiveTokenWarningOnlySend(_selectedToken),
            style: KubusFamilyType.of(context).small,
          ),
        ],
      ),
    );
  }

  Widget _buildReceiveSidebar(
    WalletProvider walletProvider, {
    required Token? token,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final recentInbound = _recentInboundTransfers(walletProvider);

    return Padding(
      padding: const EdgeInsets.only(top: KubusSpace.s21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l10n.receiveTokenSidebarShareTitle,
            style: KubusFamilyType.of(context).section,
          ),
          const SizedBox(height: KubusSpace.s8),
          _receiveMetric(
            l10n.receiveTokenSelectTokenTitle,
            token == null ? '–' : _selectedToken,
          ),
          Text(
            l10n.receiveTokenBalanceLabel(
              token?.balanceText ?? '–',
            ),
            style: KubusFamilyType.of(context).small,
          ),
          const SizedBox(height: KubusSpace.s34),
          Text(
            l10n.receiveTokenSidebarActivityTitle,
            style: KubusFamilyType.of(context).section,
          ),
          const SizedBox(height: KubusSpace.s8),
          if (walletProvider.transactionHistoryReadFailed)
            WalletHoldingsProblem(
              walletProvider: walletProvider,
              message: l10n.receiveTokenActivityDidNotLoad,
            ),
          if (recentInbound.isNotEmpty)
            for (final entry in recentInbound)
              KubusOptionRow(
                label: '${_shortAddress(entry.counterparty)} · '
                    '${l10n.receiveTokenSidebarTransferSubtitle(
                  entry.token,
                  entry.amount,
                  _formatSidebarDate(entry.timestamp),
                )}',
                onTap: () => _copyAddress(entry.counterparty),
              )
          else if (walletProvider.transactionHistoryWasRead)
            Text(
              l10n.receiveTokenSidebarNoActivityDescription,
              style: KubusFamilyType.of(context).body,
            ),
        ],
      ),
    );
  }

  Widget _receiveMetric(String label, String value) {
    final family = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Expanded(child: Text(label, style: family.small)),
          const SizedBox(width: KubusSpace.s8),
          Flexible(child: Text(value, style: family.smallStrong)),
        ],
      ),
    );
  }

  Widget _buildInstructionStep(
      String number, String title, String description) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$number.', style: KubusFamilyType.of(context).smallStrong),
        const SizedBox(width: KubusSpace.s13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: KubusFamilyType.of(context).smallStrong,
              ),
              const SizedBox(height: KubusSpace.s8),
              Text(
                description,
                style: KubusFamilyType.of(context).small,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _copyAddress(
    String? walletAddress, {
    bool request = false,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    if (walletAddress == null || walletAddress.isEmpty) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.receiveTokenNoWalletAddressToast),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }
    if (!await copyOrShow(context, walletAddress)) return;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(
        content: Text(request
            ? l10n.shareLinkCopiedToast
            : l10n.walletHomeAddressCopiedToast),
        backgroundColor: KubusColorRoles.of(context).statBlue,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _shortAddress(String address) {
    if (address.length <= 14) return address;
    return '${address.substring(0, 6)}...${address.substring(address.length - 6)}';
  }

  String _formatSidebarDate(DateTime timestamp) {
    final localizations = MaterialLocalizations.of(context);
    return localizations.formatShortDate(timestamp.toLocal());
  }

  List<_ReceiveSidebarEntry> _recentInboundTransfers(WalletProvider wallet) {
    if (!wallet.holdingsAreCurrent) {
      return const <_ReceiveSidebarEntry>[];
    }
    final transactions = List<WalletTransaction>.from(
      wallet.getTransactionsByType(TransactionType.receive),
    )..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final seen = <String>{};
    final entries = <_ReceiveSidebarEntry>[];

    for (final transaction in transactions) {
      final counterparty =
          (transaction.fromAddress ?? transaction.primaryCounterparty ?? '')
              .trim();
      if (counterparty.isEmpty || !seen.add(counterparty)) {
        continue;
      }
      entries.add(
        _ReceiveSidebarEntry(
          counterparty: counterparty,
          token: transaction.token,
          amount: transaction.activityAmount,
          timestamp: transaction.timestamp,
        ),
      );
      if (entries.length >= 4) {
        break;
      }
    }

    return entries;
  }

  Future<void> _shareAddress(String address, Token? token) async {
    final l10n = AppLocalizations.of(context)!;
    final tokenSymbol = _selectedToken;
    final payload = _buildQrPayload(address, token);
    await SharePlus.instance.share(
      ShareParams(
          text: l10n.receiveTokenShareText(tokenSymbol, address, payload)),
    );
  }

  String _buildQrPayload(String address, Token? token) {
    if (address.isEmpty) return '';
    if (token == null || token.isSol) {
      return 'solana:$address';
    }

    final uri = Uri(
      scheme: 'solana',
      path: address,
      queryParameters: {
        'spl-token': token.contractAddress,
        'label': token.symbol,
      },
    );
    return uri.toString();
  }
}

class _ReceiveSidebarEntry {
  const _ReceiveSidebarEntry({
    required this.counterparty,
    required this.token,
    required this.amount,
    required this.timestamp,
  });

  final String counterparty;
  final String token;
  final String amount;
  final DateTime timestamp;
}
