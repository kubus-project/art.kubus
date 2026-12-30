import 'dart:async';

import 'package:flutter/material.dart';
import '../../../utils/wallet_transfer.dart';
import '../../../utils/token_amounts.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:kubus_web3_runtime/solana.dart' show Ed25519HDPublicKey;
import '../../../utils/kubus_family_tokens.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../providers/platform_provider.dart';
import '../../../widgets/wallet_custody_status_panel.dart';
import '../../../widgets/common/kubus_flat_link.dart';
import '../../../widgets/common/kubus_problem_line.dart';
import '../../../widgets/common/wallet_holdings_empty.dart';
import '../../../widgets/common/kubus_sheet.dart';
import '../../../widgets/wallet/kubus_token_choice_row.dart';
import '../../../widgets/forms/kubus_form.dart';
import '../../../widgets/kubus_button.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../config/api_keys.dart';
import '../../../models/qr_scan_result.dart';
import '../../../models/wallet.dart';
import '../../../services/account_identity.dart';
import '../../../services/solana_wallet_service.dart';
import '../../../services/external_wallet_signer_service.dart';
import '../../../utils/wallet_action_guard.dart';
import '../../desktop/web3/desktop_connect_wallet_screen.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'qr_scanner_screen.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';

class SendTokenScreen extends StatefulWidget {
  const SendTokenScreen({super.key});

  @override
  State<SendTokenScreen> createState() => _SendTokenScreenState();
}

class _SendTokenScreenState extends State<SendTokenScreen> {
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();
  (String?, String, String)? _unknownFor;

  /// Set while the page says that the earlier equal payment had arrived.
  Future<void> Function()? _acknowledgeArrived;
  (String, BigInt, String)? _arrivedPayment;
  (String?, String, String) _payer(WalletProvider wallet) => (
        wallet.currentWalletAddress,
        wallet.currentSolanaNetwork,
        AccountIdentity.accountKey,
      );

  int _maxRequest = 0;
  void _invalidateMax() => _maxRequest++;

  void _accountChanged() {
    _invalidateMax();
    if (mounted && _unknownFor != null) setState(() => _unknownFor = null);
  }

  WalletProvider? _observed;
  String? _mint;
  String? get _selectedMint => _mint;
  set _selectedMint(String? mint) {
    _invalidateMax();
    _mint = mint;
  }

  Token? get _holding =>
      context.read<WalletProvider>().transactionToken(_selectedMint);
  String get _selectedToken =>
      _holding?.transferLabel(context.read<WalletProvider>().transferTokens) ??
      '–';
  bool _isLoading = false;
  String _addressError = '';
  bool _amountEdited = false;

  @override
  void initState() {
    super.initState();
    _addressController.addListener(_invalidateMax);
    _amountController.addListener(_invalidateMax);
    AccountIdentity.addListener(_accountChanged);
    // Wallet values sync when a wallet screen opens, not at app start.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Provider.of<WalletProvider>(context, listen: false)
          .ensureWalletData()
          .ignore();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wallet = Provider.of<WalletProvider>(context);
    if (identical(wallet, _observed)) return;
    _observed?.removeListener(_invalidateMax);
    _observed = wallet..addListener(_invalidateMax);
    _invalidateMax();
  }

  @override
  void dispose() {
    _observed?.removeListener(_invalidateMax);
    AccountIdentity.removeListener(_accountChanged);
    _addressController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_isLoading,
        child: AbsorbPointer(
          absorbing: _isLoading,
          child:
              ExcludeFocus(excluding: _isLoading, child: _buildPage(context)),
        ),
      );

  Widget _buildPage(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = context.watch<WalletProvider>();
    final authority = walletProvider.authority;
    if (authority.hasWalletIdentity && !authority.canTransact) {
      return _buildSignerRequiredState(walletProvider, l10n);
    }
    final tokens = walletProvider.transferTokens;
    if (_selectedMint == null && tokens.isNotEmpty) {
      _selectedMint = walletProvider
              .transactionToken(ApiKeys.kub8MintAddress)
              ?.contractAddress ??
          tokens.first.contractAddress;
    }
    return KubusPage(
      title: l10n.sendTokenTitle.trim().split(RegExp(r'\s+')).first,
      place: KubusPlace.wallet,
      onBack: () => Navigator.of(context).pop(),
      slivers: <Widget>[
        SliverConstrainedCrossAxis(
          maxExtent: 640,
          sliver: SliverMainAxisGroup(
            slivers: <Widget>[
              SliverToBoxAdapter(child: _buildTokenSelector()),
              SliverToBoxAdapter(child: SizedBox(height: KubusSpace.s34)),
              SliverToBoxAdapter(child: _buildAmountInput()),
              SliverToBoxAdapter(child: SizedBox(height: KubusSpace.s34)),
              SliverToBoxAdapter(child: _buildAddressInput()),
              SliverToBoxAdapter(child: SizedBox(height: KubusSpace.s34)),
              SliverToBoxAdapter(child: _buildTransactionSummary()),
              SliverToBoxAdapter(child: SizedBox(height: KubusSpace.s21)),
              if (_unknownFor == _payer(walletProvider))
                SliverToBoxAdapter(
                  child: KubusProblemLine(_acknowledgeArrived != null
                      ? l10n.walletEarlierPaymentArrived
                      : l10n.walletSubmissionUnknown),
                ),
              SliverToBoxAdapter(child: _buildSendButton()),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: KubusSpace.s34),
                  child: _buildSendSidebar(walletProvider),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSignerRequiredState(
    WalletProvider walletProvider,
    AppLocalizations l10n,
  ) {
    return KubusPage(
      title: l10n.sendTokenTitle.trim().split(RegExp(r'\s+')).first,
      place: KubusPlace.wallet,
      onBack: () => Navigator.of(context).pop(),
      slivers: <Widget>[
        SliverConstrainedCrossAxis(
          maxExtent: 640,
          sliver: SliverMainAxisGroup(
            slivers: <Widget>[
              // The signer can go while the answer is on its way.
              if (_unknownFor == _payer(walletProvider))
                SliverToBoxAdapter(
                  child: KubusProblemLine(_acknowledgeArrived != null
                      ? l10n.walletEarlierPaymentArrived
                      : l10n.walletSubmissionUnknown),
                ),
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    WalletCustodyStatusPanel(
                      authority: walletProvider.authority,
                      hasOtherInkAction: true,
                      onRestoreSigner:
                          walletProvider.authority.canRestoreFromEncryptedBackup
                              ? () => WalletActionGuard.ensureSignerAccess(
                                    context: context,
                                    profileProvider:
                                        context.read<ProfileProvider>(),
                                    walletProvider: walletProvider,
                                  )
                              : null,
                      onConnectExternalWallet: walletProvider.canTransact
                          ? null
                          : () => _connectExternal(walletProvider),
                    ),
                    const SizedBox(height: KubusSpace.s21),
                    KubusButton(
                      form: true,
                      isFullWidth: true,
                      label: l10n.commonReconnect,
                      onPressed: () => WalletActionGuard.ensureSignerAccess(
                        context: context,
                        profileProvider: context.read<ProfileProvider>(),
                        walletProvider: walletProvider,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSendSidebar(WalletProvider walletProvider) {
    final l10n = AppLocalizations.of(context)!;
    final recipients = _recentRecipients(walletProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.sendTokenSidebarRecipientsTitle,
          style: KubusFamilyType.of(context).section,
        ),
        const SizedBox(height: KubusSpace.s8),
        if (recipients.isEmpty)
          Text(
            l10n.sendTokenSidebarNoRecipientsDescription,
            style: KubusFamilyType.of(context).body,
          )
        else
          for (final recipient in recipients)
            _recentRecipientRow(walletProvider, recipient),
        // The wallet's own page says all of this; here only when signing is
        // missing.
        if (!walletProvider.canTransact) ...<Widget>[
          const SizedBox(height: KubusSpace.s34),
          WalletCustodyStatusPanel(
            authority: walletProvider.authority,
            hasOtherInkAction: true,
            compact: true,
            onRestoreSigner:
                walletProvider.authority.canRestoreFromEncryptedBackup
                    ? () => WalletActionGuard.ensureSignerAccess(
                          context: context,
                          profileProvider: context.read<ProfileProvider>(),
                          walletProvider: walletProvider,
                        )
                    : null,
            onConnectExternalWallet: walletProvider.canTransact
                ? null
                : () => _connectExternal(walletProvider),
          ),
        ],
      ],
    );
  }

  /// "Connect external wallet" opens the external wallets. Without a wallet
  /// the account needs one first.
  void _connectExternal(WalletProvider walletProvider) {
    if (walletProvider.hasWalletIdentity) {
      return openConnectWallet(context, external: true);
    }
    unawaited(WalletActionGuard.ensureSignerAccess(
      context: context,
      profileProvider: context.read<ProfileProvider>(),
      walletProvider: walletProvider,
    ));
  }

  void _showRecentRecipients(WalletProvider walletProvider) {
    final l10n = AppLocalizations.of(context)!;
    final recipients = _recentRecipients(walletProvider);
    unawaited(
      showKubusSheet<void>(
        context: context,
        title: l10n.sendTokenSidebarRecipientsTitle,
        builder: (sheetContext) => recipients.isEmpty
            ? Text(
                l10n.sendTokenSidebarNoRecipientsDescription,
                style: KubusFamilyType.of(sheetContext).body,
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: recipients
                    .map(
                      (recipient) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          KubusOptionRow(
                            label: _shortAddress(recipient.address),
                            onTap: () {
                              Navigator.of(sheetContext).pop();
                              _applyRecentRecipient(walletProvider, recipient);
                            },
                          ),
                          Padding(
                            padding: const EdgeInsets.only(left: KubusSpace.s8),
                            child: Text(
                              l10n.sendTokenSidebarRecipientSubtitle(
                                recipient.token,
                                recipient.amount,
                                _formatSidebarTime(recipient.timestamp),
                              ),
                              style: KubusFamilyType.of(sheetContext).small,
                            ),
                          ),
                        ],
                      ),
                    )
                    .toList(),
              ),
      ),
    );
  }

  Widget _recentRecipientRow(
    WalletProvider walletProvider,
    _RecentRecipientEntry recipient,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        KubusOptionRow(
          label: _shortAddress(recipient.address),
          onTap: () => _applyRecentRecipient(walletProvider, recipient),
        ),
        Padding(
          padding: const EdgeInsets.only(left: KubusSpace.s8),
          child: Text(
            l10n.sendTokenSidebarRecipientSubtitle(
              recipient.token,
              recipient.amount,
              _formatSidebarTime(recipient.timestamp),
            ),
            style: KubusFamilyType.of(context).small,
          ),
        ),
      ],
    );
  }

  Widget _buildTokenSelector() {
    final l10n = AppLocalizations.of(context)!;
    return Consumer<WalletProvider>(
      builder: (context, walletProvider, child) {
        final tokens = walletProvider.transferTokens;
        if (tokens.isEmpty && _selectedMint == null) {
          return WalletHoldingsEmpty(
            walletProvider: walletProvider,
            emptyText: l10n.sendTokenNoTokensMessage,
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.sendTokenSelectTokenTitle,
              style: KubusFamilyType.of(context).section,
            ),
            const SizedBox(height: KubusSpace.s8),
            if (walletProvider.holdingsReadFailed)
              WalletHoldingsProblem(walletProvider: walletProvider)
            else if (_selectedMint != null && _holding == null)
              KubusProblemLine(l10n.walletTokenMissing),
            for (final token in tokens)
              KubusTokenChoiceRow(
                selected: token.contractAddress == _selectedMint,
                label:
                    '${token.transferLabel(tokens)} · ${l10n.sendTokenAvailableLabel(
                  token.balanceText,
                  token.symbol,
                )}',
                onTap: () {
                  if (_isLoading) return;
                  setState(() => _selectedMint = token.contractAddress);
                },
              ),
          ],
        );
      },
    );
  }

  Widget _buildAddressInput() {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = context.read<WalletProvider>();
    final field = KubusFieldFrame(
      label: l10n.sendTokenRecipientAddressTitle,
      flat: true,
      child: TextField(
        enabled: !_isLoading,
        controller: _addressController,
        onChanged: _validateAddress,
        style: KubusFamilyType.of(context).body,
        decoration: kubusFlatFieldDecoration(
          context,
          hintText: l10n.sendTokenRecipientAddressHint,
        ),
      ),
    );
    final actions = Wrap(
      children: <Widget>[
        Consumer<PlatformProvider>(
          builder: (context, platformProvider, _) => KubusFlatLink(
            label: platformProvider.supportsQRScanning
                ? l10n.sendTokenScanQrTooltip
                : l10n.sendTokenQrScannerUnavailableTooltip,
            icon: platformProvider.getQRScannerIcon(),
            onPressed: platformProvider.supportsQRScanning
                ? _scanQRCode
                : () => _showUnsupportedFeature(context, platformProvider),
          ),
        ),
        KubusFlatLink(
          label: l10n.sendTokenSidebarRecipientsTitle,
          icon: Icons.contacts_outlined,
          onPressed: () => _showRecentRecipients(walletProvider),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        field,
        actions,
        if (_addressError.isNotEmpty) ...<Widget>[
          const SizedBox(height: KubusSpace.s8),
          KubusProblemLine(_addressError),
        ],
      ],
    );
  }

  Widget _buildAmountInput() {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              l10n.sendTokenAmountTitle,
              style: KubusFamilyType.of(context).section,
            ),
            KubusFlatLink(
              label: l10n.sendTokenMaxButton,
              onPressed: _setMaxAmount,
              padding: EdgeInsets.zero,
              alignment: AlignmentDirectional.centerEnd,
            ),
          ],
        ),
        const SizedBox(height: KubusSpace.s8),
        TextField(
          enabled: !_isLoading,
          controller: _amountController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: _validateAmount,
          style: KubusFamilyType.of(context)
              .numeralLarge
              .copyWith(fontWeight: FontWeight.w300),
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: l10n.sendTokenAmountPlaceholder,
            hintStyle: KubusFamilyType.of(context).numeralLarge.copyWith(
                  fontWeight: FontWeight.w300,
                  color: KubusFamilyColors.of(context).secondary,
                ),
            suffixText: _holding?.symbol,
            suffixStyle: KubusFamilyType.of(context).body,
          ),
        ),
        if (_amountError.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s8),
          KubusProblemLine(_amountError),
        ],
        const SizedBox(height: KubusSpace.s8),
        Text(
          l10n.sendTokenAvailableLabel(
              _holding?.balanceText ?? '–', _selectedToken),
          style: KubusFamilyType.of(context).small,
        ),
      ],
    );
  }

  Widget _buildTransactionSummary() {
    final l10n = AppLocalizations.of(context)!;
    final token = _holding;
    final units = token?.enteredUnits(_amountController.text);
    final fee = units == null ? BigInt.zero : token!.feeUnits(units);
    String show(BigInt? raw) =>
        raw == null ? '–' : '${token!.displayUnits(raw)} $_selectedToken';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.sendTokenTransactionSummaryTitle,
          style: KubusFamilyType.of(context).section,
        ),
        const SizedBox(height: KubusSpace.s13),
        _buildSummaryRow(
          l10n.sendTokenSummaryAmountLabel,
          show(units),
        ),
        if (fee > BigInt.zero) ...<Widget>[
          const SizedBox(height: KubusSpace.s8),
          _buildSummaryRow(
            l10n.sendTokenSummaryFeesLabel(
                _projectFeePercent.toStringAsFixed(1)),
            show(fee),
          ),
        ],
        const SizedBox(height: KubusSpace.s8),
        _buildSummaryRow(
          l10n.sendTokenSummaryEstimatedDebitLabel,
          show(units == null ? null : units + fee),
          isTotal: true,
        ),
        const SizedBox(height: KubusSpace.s13),
        Text(
          l10n.sendTokenNetworkFeeNote,
          style: KubusFamilyType.of(context).small,
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          '${l10n.walletNetworkLabel}: ${context.watch<WalletProvider>().currentSolanaNetwork}',
          style: KubusFamilyType.of(context).small,
        ),
      ],
    );
  }

  Widget _buildSummaryRow(String label, String value, {bool isTotal = false}) {
    final family = KubusFamilyType.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: KubusFamilyBrandText(
            label,
            style: isTotal ? family.rowTitle : family.small,
          ),
        ),
        const SizedBox(width: KubusSpace.s13),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: isTotal ? family.rowTitle : family.smallStrong,
          ),
        ),
      ],
    );
  }

  Widget _buildSendButton() {
    return Consumer<WalletProvider>(
      builder: (context, walletProvider, _) {
        final l10n = AppLocalizations.of(context)!;
        final isValid = _holding != null &&
            _addressController.text.isNotEmpty &&
            _amountController.text.isNotEmpty &&
            _addressError.isEmpty &&
            _amountError.isEmpty &&
            walletProvider.canTransact;

        return KubusButton(
          key: const Key('send_action_submit'),
          form: true,
          isFullWidth: true,
          isLoading: _isLoading,
          onPressed: isValid && !_isLoading ? _sendTransaction : null,
          label: l10n.sendTokenButtonLabel(_selectedToken),
        );
      },
    );
  }

  void _validateAddress(String value) {
    final trimmed = value.trim();
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      if (trimmed.isEmpty) {
        _addressError = l10n.sendTokenAddressRequiredError;
      } else if (!_isValidSolanaAddress(trimmed)) {
        _addressError = l10n.sendTokenAddressInvalidError;
      } else {
        _addressError = '';
      }
    });
  }

  void _validateAmount(String value) => setState(() => _amountEdited = true);

  String get _amountError {
    final token = _holding;
    if (token == null) return '';
    final l10n = AppLocalizations.of(context)!;
    final text = _amountController.text.trim();
    if (text.isEmpty) {
      return _amountEdited ? l10n.sendTokenAmountRequiredError : '';
    }
    final amount = double.tryParse(text);
    if (amount == null || !amount.isFinite || amount <= 0) {
      return l10n.sendTokenAmountGreaterThanZeroError;
    }
    final units = token.enteredUnits(text);
    if (units == null) return l10n.walletAmountPrecision;
    if (units > token.balanceUnits) {
      return l10n.sendTokenInsufficientBalanceError;
    }
    if (units + token.feeUnits(units) > token.balanceUnits) {
      return l10n.sendTokenInsufficientAfterFeesToast;
    }
    if (!token.canFund(units)) return l10n.walletSplitBalance;
    return '';
  }

  Future<void> _setMaxAmount() async {
    final l10n = AppLocalizations.of(context)!;
    final token = _holding;
    if (_isLoading || token == null) return;
    if (token.balance <= 0) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.sendTokenNoBalanceToast),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    var maxSendable = '';
    _invalidateMax();
    final request = _maxRequest;
    final payer = _payer(context.read<WalletProvider>());
    try {
      final fee = token.isSol
          ? await context.read<WalletProvider>().solTransferNetworkFee()
          : 0;
      maxSendable = token.maxSendText(networkFee: fee);
    } catch (_) {
      // Without a network fee quote a safe maximum is unknown.
    }
    if (!mounted ||
        _isLoading ||
        token != _holding ||
        request != _maxRequest ||
        payer != _payer(context.read<WalletProvider>())) {
      return;
    }
    if (token.enteredUnits(maxSendable) == null) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.sendTokenMaxAmountComputeFailedToast),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    _amountController.text = maxSendable;
    _validateAmount(_amountController.text);
  }

  double get _projectFeePercent =>
      (ApiKeys.kubusTeamFeePct + ApiKeys.kubusTreasuryFeePct) * 100;

  bool _isValidSolanaAddress(String value) {
    try {
      Ed25519HDPublicKey.fromBase58(value);
      return true;
    } catch (_) {
      return false;
    }
  }

  String _mapSendError(AppLocalizations l10n, Object error) {
    if (error is MissingWalletToken) return l10n.walletTokenMissing;
    if (error is SplitTokenBalance) return l10n.walletSplitBalance;
    if (error is ExternalWalletNetworkMismatchException) {
      return l10n.sendTokenSendFailedToast;
    }

    final rawMessage =
        error is SolanaWalletSendException ? error.message : error.toString();
    final message = rawMessage.startsWith('Exception:')
        ? rawMessage.substring('Exception:'.length).trim()
        : rawMessage.trim();
    if (message.contains('Insufficient balance')) {
      return l10n.sendTokenInsufficientAfterFeesToast;
    }
    if (message.contains('keypair')) {
      return l10n.sendTokenNoKeypairToast;
    }
    if (message.contains('valid Solana address')) {
      return l10n.sendTokenInvalidAddressBeforeSendToast;
    }
    if (message.contains('Connect wallet')) {
      return l10n.sendTokenConnectWalletBeforeSendToast;
    }
    return l10n.sendTokenSendFailedToast;
  }

  void _showUnsupportedFeature(
      BuildContext context, PlatformProvider platformProvider) {
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(
        content: Text(_qrScannerUnsupportedMessage(l10n, platformProvider)),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Theme.of(context).colorScheme.tertiary,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  String _qrScannerUnsupportedMessage(
      AppLocalizations l10n, PlatformProvider platformProvider) {
    if (platformProvider.isWeb) return l10n.sendTokenQrScannerUnsupportedWeb;
    if (platformProvider.isDesktop) {
      return l10n.sendTokenQrScannerUnsupportedDesktop;
    }
    return l10n.sendTokenQrScannerUnsupportedPlatform;
  }

  String _formatScannedAmount(double amount) =>
      TokenAmounts.formatActivity(amount);

  String _shortAddress(String address) {
    if (address.length <= 14) return address;
    return '${address.substring(0, 6)}...${address.substring(address.length - 6)}';
  }

  String _formatSidebarTime(DateTime timestamp) {
    final localizations = MaterialLocalizations.of(context);
    return localizations.formatShortDate(timestamp.toLocal());
  }

  List<_RecentRecipientEntry> _recentRecipients(WalletProvider walletProvider) {
    if (!walletProvider.holdingsAreCurrent) return const [];
    final sendTransactions = List<WalletTransaction>.from(
      walletProvider.getTransactionsByType(TransactionType.send),
    )..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final seenAddresses = <String>{};
    final recipients = <_RecentRecipientEntry>[];

    for (final transaction in sendTransactions) {
      if (transaction.metadata['isFeeTransfer'] == true) {
        continue;
      }
      final address =
          (transaction.toAddress ?? transaction.primaryCounterparty ?? '')
              .trim();
      if (address.isEmpty || !seenAddresses.add(address)) {
        continue;
      }
      recipients.add(
        _RecentRecipientEntry(
          address: address,
          token: transaction.token,
          mint: transaction.tokenMint,
          amount: transaction.activityAmount,
          timestamp: transaction.timestamp,
        ),
      );
      if (recipients.length >= 4) {
        break;
      }
    }

    return recipients;
  }

  void _applyRecentRecipient(
    WalletProvider walletProvider,
    _RecentRecipientEntry recipient,
  ) {
    if (!mounted || _isLoading || !walletProvider.holdingsAreCurrent) return;
    setState(() {
      _addressController.text = recipient.address;
      _selectedMint = recipient.mint ?? _selectedMint;
    });
    _validateAddress(recipient.address);
    _validateAmount(_amountController.text);
  }

  void _scanQRCode() async {
    _invalidateMax();
    final l10n = AppLocalizations.of(context)!;
    final platformProvider =
        Provider.of<PlatformProvider>(context, listen: false);
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);

    // Check if platform supports QR scanning
    if (!platformProvider.supportsQRScanning) {
      _showUnsupportedFeature(context, platformProvider);
      return;
    }

    try {
      final result = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => const QRScannerScreen(),
        ),
      );
      if (!mounted) return;
      if (result == null) return;

      QRScanResult? structured;
      String? fallbackAddress;

      if (result is QRScanResult) {
        structured = result;
      } else if (result is String && result.trim().isNotEmpty) {
        fallbackAddress = result.trim();
        structured = QRScanResult.tryParse(fallbackAddress);
      } else {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content: Text(l10n.sendTokenQrUnreadableToast),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
        return;
      }

      final address = structured?.address ?? fallbackAddress;
      if (address == null || address.isEmpty) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content: Text(l10n.sendTokenQrInvalidAddressToast),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
        return;
      }

      if (_isLoading) return;
      final mint = structured?.paymentMint;
      final detectedToken = walletProvider.transactionToken(mint);
      final params = Uri.tryParse(structured?.rawValue ?? '')?.queryParameters;
      final amountText = params?['amount'] ??
          params?['amt'] ??
          (structured?.hasAmount == true
              ? _formatScannedAmount(structured!.amount!)
              : null);

      setState(() {
        _addressController.text = address;
        if (mint != null) _selectedMint = mint;
        if (amountText != null) {
          _amountController.text = amountText;
        }
      });

      _validateAddress(address);
      if (amountText != null) _validateAmount(amountText);
      if (mint != null && detectedToken == null) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.walletTokenMissing)),
          tone: KubusSnackBarTone.error,
        );
        return;
      }

      final snackSegments = <String>[l10n.sendTokenQrScannedAddressLabel];
      if (detectedToken != null) {
        snackSegments.add(l10n.sendTokenQrScannedTokenLabel(_selectedToken));
      }
      if (amountText != null) {
        snackSegments.add(l10n.sendTokenQrScannedAmountLabel(amountText));
      }

      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(snackSegments.join(' • ')),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Theme.of(context).colorScheme.tertiary,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.sendTokenQrScanErrorToast),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _sendTransaction() async {
    if (_isLoading) return;
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = context.read<WalletProvider>();
    _invalidateMax();
    final payer = _payer(walletProvider);
    bool current() => payer == _payer(walletProvider);
    final token = _holding;
    final units = token?.enteredUnits(_amountController.text);
    final toAddress = _addressController.text.trim();
    if (token == null ||
        units == null ||
        _amountError.isNotEmpty ||
        !_isValidSolanaAddress(toAddress)) {
      return;
    }
    final amountText = token.displayUnits(units);
    final amount = double.parse(amountText);
    final label = _selectedToken;
    var submitted = false;
    FocusScope.of(context).unfocus();
    final payment = (token.contractAddress, units, toAddress);
    // Only the very payment the page spoke of is sent again on purpose.
    final acknowledge = _unknownFor == payer && _arrivedPayment == payment
        ? _acknowledgeArrived
        : null;
    _acknowledgeArrived = null;
    setState(() {
      _isLoading = true;
      _unknownFor = null;
    });

    try {
      await acknowledge?.call();
      if (!mounted) return;
      final profileProvider =
          Provider.of<ProfileProvider>(context, listen: false);
      final canProceed = await WalletActionGuard.ensureSignerAccess(
        context: context,
        profileProvider: profileProvider,
        walletProvider: walletProvider,
      );
      if (!mounted || !canProceed || !current()) {
        return;
      }
      if (walletProvider.transactionToken(token.contractAddress)?.decimals !=
          token.decimals) {
        throw const MissingWalletToken();
      }

      final result = await walletProvider.sendTransaction(
        token: token.contractAddress,
        amount: amount,
        toAddress: toAddress,
      );
      if (result == null) throw const MissingWalletToken();
      if (!mounted || !current()) return;
      submitted = true;
      final receipt = l10n.sendTokenSendSuccessWithSignatureToast(
        amountText,
        label,
        result.primarySignature,
      );
      final partial = result.feeFailed || result.feeUnknown;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
            content: Text([
          if (result.feeFailed) l10n.walletFeeIncomplete,
          if (result.feeUnknown) l10n.walletFeeUnknown,
          receipt,
          '${l10n.walletTransactionToLabel} $toAddress',
        ].join('\n'))),
        tone: partial ? KubusSnackBarTone.warning : KubusSnackBarTone.success,
        persist: partial,
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!current()) return;
      if (!submitted &&
          (e is SolanaSubmissionUnknown || e is SolanaPaymentArrived)) {
        walletProvider.refreshAfterSubmission().ignore();
        if (!mounted) return;
        _addressController.clear();
        _amountController.clear();
        _addressError = '';
        _amountEdited = false;
        _unknownFor = payer;
        _acknowledgeArrived = e is SolanaPaymentArrived ? e.acknowledge : null;
        _arrivedPayment = payment;
        return;
      }
      if (!mounted || submitted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(_mapSendError(l10n, e)),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
    } finally {
      if (mounted && !submitted) {
        if (!current()) {
          _addressController.clear();
          _amountController.clear();
          _addressError = '';
          _amountEdited = false;
        }
        setState(() => _isLoading = false);
      }
    }
  }
}

class _RecentRecipientEntry {
  const _RecentRecipientEntry({
    required this.address,
    required this.token,
    required this.mint,
    required this.amount,
    required this.timestamp,
  });

  final String address;
  final String token;
  final String? mint;
  final String amount;
  final DateTime timestamp;
}
