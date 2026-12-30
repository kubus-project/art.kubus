import 'dart:async';

import 'package:flutter/material.dart';
import '../../../widgets/inline_loading.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:provider/provider.dart';

import '../../../config/config.dart';
import '../../../utils/wallet_transfer.dart';
import '../../../services/account_identity.dart';
import '../../../services/solana_wallet_service.dart'
    show SolanaPaymentArrived, SolanaSubmissionUnknown;
import '../../../models/swap_quote.dart';
import '../../../models/wallet.dart';
import '../../../providers/wallet_provider.dart';
import '../../../utils/wallet_presentation_state.dart';
import '../../../providers/profile_provider.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../widgets/wallet_custody_status_panel.dart';
import '../../../widgets/wallet_transaction_card.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/utils/wallet_reconnect_action.dart';
import 'package:art_kubus/utils/wallet_action_guard.dart';
import '../../../widgets/common/kubus_account_watch.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/kubus_flat_link.dart';
import '../../../widgets/common/kubus_problem_line.dart';
import '../../../widgets/common/wallet_holdings_empty.dart';
import '../../../widgets/common/kubus_sheet.dart';
import '../../../widgets/kubus_button.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../widgets/common/kubus_stock_icon.dart';

class TokenSwap extends StatefulWidget {
  const TokenSwap({super.key});

  @override
  State<TokenSwap> createState() => _TokenSwapState();
}

class _TokenSwapState extends State<TokenSwap> {
  final TextEditingController _fromController = TextEditingController();
  final TextEditingController _toController = TextEditingController();
  final FocusNode _fromFocusNode = FocusNode();

  String? _fromMint;
  String? _toMint;
  int _revision = 0;
  String? _quotedWallet;

  String? _label(String? mint) {
    final wallet = context.read<WalletProvider>();
    return wallet.transactionToken(mint)?.transferLabel(wallet.transferTokens);
  }

  String? get _fromTokenSymbol => _label(_fromMint);
  String? get _toTokenSymbol => _label(_toMint);

  bool _isSubmitting = false;
  (String?, String, String)? _unknownFor;

  /// Set while the page says that the earlier equal payment had arrived.
  Future<void> Function()? _acknowledgeArrived;
  (String, BigInt, String)? _arrivedPayment;
  (String?, String, String) _payer(WalletProvider wallet) => (
        wallet.currentWalletAddress,
        wallet.currentSolanaNetwork,
        AccountIdentity.accountKey,
      );
  bool _isFetchingQuote = false;
  SwapQuote? _quote;
  String? _amountError;
  String? _quoteError;
  double _slippagePercent = 0.5; // default 0.5%
  Timer? _quoteDebounce;

  void _accountChanged() {
    if (mounted && _unknownFor != null) setState(() => _unknownFor = null);
  }

  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(_accountChanged);
    if (AppConfig.isFeatureEnabled('tokenSwap')) {
      _fromController.addListener(_onAmountChanged);
    }
    // Wallet values sync when a wallet screen opens, not at app start.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Provider.of<WalletProvider>(context, listen: false)
          .ensureWalletData()
          .ignore();
    });
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_accountChanged);
    _quoteDebounce?.cancel();
    _fromController.dispose();
    _toController.dispose();
    _fromFocusNode.dispose();
    super.dispose();
  }

  List<Token> _availableTokens(WalletProvider provider) {
    final list = provider.transferTokens;
    list.sort((a, b) => b.balance.compareTo(a.balance));
    return list;
  }

  Future<void> _handleReadOnlyReconnect() async {
    final walletProvider = context.read<WalletProvider>();
    await WalletReconnectAction.handleReadOnlyReconnect(
      context: context,
      walletProvider: walletProvider,
      refreshBackendSession: true,
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_isSubmitting,
        child: AbsorbPointer(
          absorbing: _isSubmitting,
          child: ExcludeFocus(
              excluding: _isSubmitting, child: _buildPage(context)),
        ),
      );

  Widget _buildPage(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final swapEnabled = AppConfig.isFeatureEnabled('tokenSwap');
    final swapColor = KubusColorRoles.of(context).positiveAction;
    if (!swapEnabled) {
      return _buildDisabledState(l10n);
    }
    final walletProvider = context.watch<WalletProvider>();
    final authority = walletProvider.authority;
    if (!authority.canTransact) {
      final linkagePending = !authority.hasWalletIdentity &&
          WalletPresentationStateResolver.linkagePendingFor(walletProvider);
      return _buildAuthorityState(
        theme,
        swapColor,
        l10n,
        authority,
        linkagePending: linkagePending,
        isSignedIn: context.watch<ProfileProvider>().isSignedIn,
      );
    }
    final tokens = _availableTokens(walletProvider);
    final hasTokens = tokens.isNotEmpty;

    if (_fromMint == null && hasTokens) {
      _fromMint = tokens.first.contractAddress;
      _toMint = tokens.length > 1 ? tokens[1].contractAddress : _fromMint;
    }

    if (!hasTokens && _fromMint == null) {
      return _buildEmptyState(l10n, walletProvider);
    }
    return KubusPage(
      title: _pageWord(l10n.walletSwapTitle),
      place: KubusPlace.wallet,
      onBack: () => Navigator.of(context).pop(),
      slivers: <Widget>[
        if (walletProvider.holdingsReadFailed)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: KubusSpace.s21),
              child: WalletHoldingsProblem(walletProvider: walletProvider),
            ),
          ),
        SliverConstrainedCrossAxis(
          maxExtent: 640,
          sliver: SliverMainAxisGroup(
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: _buildSwapCard(walletProvider, tokens),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: KubusSpace.s21),
                  child: _buildQuoteDetails(),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: KubusSpace.s21),
                  child: _buildSlippageSelector(),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: KubusSpace.s8),
                  child: Text(
                    '${l10n.walletNetworkLabel}: ${walletProvider.currentSolanaNetwork}',
                    style: KubusFamilyType.of(context).small,
                  ),
                ),
              ),
              if (_unknownFor == _payer(walletProvider))
                SliverToBoxAdapter(
                  child: KubusProblemLine(_acknowledgeArrived != null
                      ? l10n.walletEarlierPaymentArrived
                      : l10n.walletSubmissionUnknown),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: KubusSpace.s21),
                  child: _buildSwapButton(walletProvider),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: KubusSpace.s34),
                  child: _buildSwapSidebar(walletProvider),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAuthorityState(
    ThemeData theme,
    Color swapColor,
    AppLocalizations l10n,
    WalletAuthoritySnapshot authority, {
    bool linkagePending = false,
    required bool isSignedIn,
  }) {
    final canRestore = authority.canRestoreFromEncryptedBackup;
    // Until linkage settles, neither "no wallet" nor "connect one" is shown.
    final title = linkagePending
        ? l10n.settingsBackupStatusChecking
        : switch (authority.state) {
            WalletAuthorityState.noWallet => isSignedIn
                ? l10n.walletHomeAccountShellTitle
                : l10n.walletHomeSignedOutTitle,
            WalletAuthorityState.walletReadOnly =>
              l10n.walletSessionStateWalletReadOnly,
            WalletAuthorityState.localSignerReady =>
              l10n.walletSessionStateLocalSignerReady,
            WalletAuthorityState.externalWalletReady =>
              l10n.walletSessionStateExternalWalletReady,
            WalletAuthorityState.encryptedBackupAvailableSignerMissing =>
              l10n.walletSessionStateEncryptedBackupAvailable,
            WalletAuthorityState.recoveryNeeded =>
              l10n.walletSessionStateRecoveryNeeded,
          };
    final body = linkagePending
        ? l10n.walletHomeLoadingLabel
        : switch (authority.state) {
            WalletAuthorityState.noWallet => isSignedIn
                ? l10n.walletActionAccountShellNeedsWalletToast
                : l10n.walletActionSignInRequiredToast,
            WalletAuthorityState.walletReadOnly =>
              l10n.walletActionReadOnlyReconnectToast,
            WalletAuthorityState.localSignerReady =>
              l10n.walletSecurityLocalSignerReadyValue,
            WalletAuthorityState.externalWalletReady =>
              l10n.walletSecuritySignerExternalReadyValue,
            WalletAuthorityState.encryptedBackupAvailableSignerMissing =>
              l10n.walletActionEncryptedBackupRestoreToast,
            WalletAuthorityState.recoveryNeeded =>
              l10n.walletActionRecoveryNeededToast,
          };

    return KubusPage(
      title: _pageWord(l10n.walletSwapTitle),
      place: KubusPlace.wallet,
      onBack: () => Navigator.of(context).pop(),
      slivers: <Widget>[
        SliverConstrainedCrossAxis(
          maxExtent: 640,
          sliver: SliverMainAxisGroup(
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: KubusFamilyType.of(context).section),
                    const SizedBox(height: KubusSpace.s13),
                    Text(body, style: KubusFamilyType.of(context).body),
                    const SizedBox(height: KubusSpace.s21),
                    WalletCustodyStatusPanel(
                      authority: authority,
                      hasOtherInkAction: true,
                      compact: true,
                      onRestoreSigner:
                          canRestore ? _handleReadOnlyReconnect : null,
                      onConnectExternalWallet: authority.hasWalletIdentity
                          ? () => WalletActionGuard.ensureSignerAccess(
                                context: context,
                                profileProvider:
                                    context.read<ProfileProvider>(),
                                walletProvider: context.read<WalletProvider>(),
                              )
                          : null,
                    ),
                    const SizedBox(height: KubusSpace.s21),
                    KubusButton(
                      form: true,
                      isFullWidth: true,
                      label: canRestore
                          ? l10n.commonReconnect
                          : !isSignedIn &&
                                  authority.state ==
                                      WalletAuthorityState.noWallet
                              ? l10n.commonContinue
                              : l10n.walletSecurityConnectExternalAction,
                      onPressed: () {
                        if (canRestore) {
                          _handleReadOnlyReconnect();
                          return;
                        }
                        WalletActionGuard.ensureSignerAccess(
                          context: context,
                          profileProvider: context.read<ProfileProvider>(),
                          walletProvider: context.read<WalletProvider>(),
                        );
                      },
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

  Widget _buildDisabledState(AppLocalizations l10n) {
    final type = KubusFamilyType.of(context);
    return KubusPage(
      title: _pageWord(l10n.walletSwapTitle),
      place: KubusPlace.wallet,
      onBack: () => Navigator.pop(context),
      slivers: <Widget>[
        SliverConstrainedCrossAxis(
          maxExtent: 640,
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.walletSwapTemporarilyDisabledTitle,
                  style: type.section,
                ),
                const SizedBox(height: KubusSpace.s13),
                Text(
                  l10n.walletSwapTemporarilyDisabledDescription,
                  style: type.body,
                ),
                const SizedBox(height: KubusSpace.s21),
                KubusFlatLink(
                  onPressed: () => Navigator.pop(context),
                  label: l10n.commonBack,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(
    AppLocalizations l10n,
    WalletProvider walletProvider,
  ) {
    final unread =
        walletProvider.holdingsArePending || walletProvider.holdingsDidNotLoad;
    return KubusPage(
      title: _pageWord(l10n.walletSwapTitle),
      place: KubusPlace.wallet,
      onBack: () => Navigator.of(context).pop(),
      slivers: <Widget>[
        SliverConstrainedCrossAxis(
          maxExtent: 640,
          sliver: SliverMainAxisGroup(
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (!unread) ...<Widget>[
                      Text(
                        l10n.walletSwapNoTokensTitle,
                        style: KubusFamilyType.of(context).section,
                      ),
                      const SizedBox(height: KubusSpace.s8),
                    ],
                    WalletHoldingsEmpty(
                      walletProvider: walletProvider,
                      emptyText: l10n.walletSwapNoTokensDescription,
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

  String _pageWord(String localizedTitle) {
    final words = localizedTitle.trim().split(RegExp(r'\s+'));
    final word = Localizations.localeOf(context).languageCode == 'en'
        ? words.last
        : words.first;
    return '${word[0].toUpperCase()}${word.substring(1)}';
  }

  Widget _buildSwapSidebar(WalletProvider walletProvider) {
    final l10n = AppLocalizations.of(context)!;
    final recentPairs = _recentSwapPairs(walletProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.walletSwapRecentPairsTitle,
          style: KubusFamilyType.of(context).section,
        ),
        const SizedBox(height: KubusSpace.s8),
        if (recentPairs.isEmpty)
          Text(
            l10n.walletSwapNoHistoryDescription,
            style: KubusFamilyType.of(context).body,
          )
        else
          for (final pair in recentPairs)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                KubusOptionRow(
                  label: '${pair.fromToken} → ${pair.toToken}',
                  onTap: () => _applyRecentPair(pair),
                ),
                Text(
                  l10n.walletSwapRecentPairSubtitle(
                    pair.amount,
                    _formatSidebarDate(pair.timestamp),
                  ),
                  style: KubusFamilyType.of(context).small,
                ),
              ],
            ),
        for (final transaction in walletProvider
            .getTransactionsByType(TransactionType.swap)
            .take(4)) ...<Widget>[
          const SizedBox(height: KubusSpace.s13),
          WalletTransactionCard(transaction: transaction, compact: true),
        ],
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
                    ? _handleReadOnlyReconnect
                    : null,
            onConnectExternalWallet: !walletProvider.canTransact
                ? () => WalletActionGuard.ensureSignerAccess(
                      context: context,
                      profileProvider: context.read<ProfileProvider>(),
                      walletProvider: walletProvider,
                    )
                : null,
          ),
        ],
      ],
    );
  }

  Widget _buildSwapCard(WalletProvider walletProvider, List<Token> tokens) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _buildTokenInput(
          label: l10n.walletSwapYouPayLabel,
          isFrom: true,
          walletProvider: walletProvider,
          tokens: tokens,
        ),
        KubusFlatLink(
          label: l10n.walletSwapSwitchTokensTooltip,
          icon: Icons.swap_vert,
          onPressed: tokens.length > 1 ? _swapDirection : null,
          padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
        ),
        const SizedBox(height: KubusSpace.s13),
        _buildTokenInput(
          label: l10n.walletSwapYouReceiveLabel,
          isFrom: false,
          walletProvider: walletProvider,
          tokens: tokens,
        ),
      ],
    );
  }

  Widget _buildTokenInput({
    required String label,
    required bool isFrom,
    required WalletProvider walletProvider,
    required List<Token> tokens,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final token = walletProvider.transactionToken(isFrom ? _fromMint : _toMint);
    final symbol = token?.transferLabel(tokens);
    final controller = isFrom ? _fromController : _toController;
    final balance = token?.balanceText ?? '–';

    final family = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(label, style: family.smallStrong),
            if (isFrom)
              KubusFlatLink(
                label: l10n.walletSwapMaxAction,
                onPressed: token == null ? null : () => _fillMax(token),
                padding: EdgeInsets.zero,
                alignment: AlignmentDirectional.centerEnd,
              ),
          ],
        ),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                focusNode: isFrom ? _fromFocusNode : null,
                controller: controller,
                enabled: !_isSubmitting,
                readOnly: !isFrom,
                showCursor: isFrom,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                style:
                    family.numeralLarge.copyWith(fontWeight: FontWeight.w300),
                decoration: InputDecoration(
                  hintText: l10n.walletSwapAmountPlaceholder,
                  hintStyle: family.numeralLarge.copyWith(
                    color: KubusFamilyColors.of(context).secondary,
                    fontWeight: FontWeight.w300,
                  ),
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(width: KubusSpace.s8),
            // One width for both pickers keeps the two fields equal.
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: KubusSpace.s89),
              child: KubusFlatLink(
                label: symbol ?? l10n.walletSwapSelectTokenAction,
                icon: Icons.expand_more,
                onPressed: () => _selectToken(isFrom: isFrom, tokens: tokens),
                padding: EdgeInsets.zero,
                alignment: AlignmentDirectional.centerEnd,
              ),
            ),
          ],
        ),
        Text(
          l10n.walletSwapBalanceLabel(balance),
          style: family.small,
        ),
        const SizedBox(height: KubusSpace.s21),
      ],
    );
  }

  Widget _buildQuoteDetails() {
    final l10n = AppLocalizations.of(context)!;
    if (_fromTokenSymbol == null || _toTokenSymbol == null) {
      return KubusProblemLine(l10n.walletTokenMissing);
    }
    if (_amountError != null) {
      return KubusProblemLine(_amountError!);
    }
    if (_quoteError != null) {
      return KubusProblemLine(_quoteError!);
    }
    if (_isFetchingQuote) {
      return Row(
        children: <Widget>[
          const InlineLoading(tileSize: 4),
          const SizedBox(width: KubusSpace.s13),
          Text(
            l10n.walletSwapSearchingRouteLabel,
            style: KubusFamilyType.of(context).body,
          ),
        ],
      );
    }
    if (_quote == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l10n.walletSwapEnterAmountTitle,
            style: KubusFamilyType.of(context).section,
          ),
          const SizedBox(height: KubusSpace.s8),
          Text(
            l10n.walletSwapEnterAmountDescription,
            style: KubusFamilyType.of(context).body,
          ),
        ],
      );
    }

    final minReceived = _quote!.minimumText;
    final output = _quote!.outputText;
    final priceImpact = (_quote!.priceImpactPct * 100).toStringAsFixed(2);
    final protocolFeePct = _formatAmount(_quote!.platformFeeBps / 100);
    final rate = _quote!.inputAmount <= 0
        ? 0.0
        : _quote!.outputAmount / _quote!.inputAmount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.walletSwapQuotePreviewTitle,
          style: KubusFamilyType.of(context).section,
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          '1 ${_fromTokenSymbol ?? ''} = ${_formatAmount(rate)} '
          '${_toTokenSymbol ?? ''}',
          style: KubusFamilyType.of(context).smallStrong,
        ),
        const SizedBox(height: KubusSpace.s8),
        _quoteMetric(
          l10n.walletSwapEstimatedOutputLabel,
          '$output ${_toTokenSymbol ?? ''}',
        ),
        const SizedBox(height: KubusSpace.s8),
        _quoteMetric(
          l10n.walletSwapMinReceivedLabel,
          '$minReceived ${_toTokenSymbol ?? ''}',
        ),
        const SizedBox(height: KubusSpace.s8),
        _quoteMetric(l10n.walletSwapPriceImpactLabel, '$priceImpact%'),
        const SizedBox(height: KubusSpace.s8),
        _quoteMetric(
          l10n.walletSwapProtocolFeeLabel,
          l10n.walletSwapProtocolFeeValue(protocolFeePct),
        ),
        if (_quote!.routePlan.isNotEmpty) ...<Widget>[
          const SizedBox(height: KubusSpace.s13),
          Text(
            _quote!.routePlan.map((step) {
              return step['label']?.toString() ??
                  l10n.walletSwapRouteFallbackLabel;
            }).join(' · '),
            style: KubusFamilyType.of(context).small,
          ),
        ],
      ],
    );
  }

  Widget _quoteMetric(String label, String value) {
    final family = KubusFamilyType.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: family.small)),
        const SizedBox(width: KubusSpace.s13),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: family.smallStrong,
          ),
        ),
      ],
    );
  }

  Widget _buildSlippageSelector() {
    final l10n = AppLocalizations.of(context)!;
    final family = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                l10n.walletSwapSlippageToleranceLabel,
                style: family.small,
              ),
            ),
            const SizedBox(width: KubusSpace.s13),
            Text(
              '${_slippagePercent.toStringAsFixed(2)}%',
              textAlign: TextAlign.end,
              style: family.smallStrong,
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(padding: EdgeInsets.zero),
          child: Slider(
            value: _slippagePercent,
            min: 0.1,
            max: 3.0,
            divisions: 29,
            activeColor: KubusFamilyColors.of(context).ink,
            inactiveColor: KubusFamilyColors.of(context).secondary,
            label: '${_slippagePercent.toStringAsFixed(2)}%',
            onChanged: (value) {
              setState(() => _slippagePercent = value);
              _requestQuote();
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSwapButton(WalletProvider walletProvider) {
    final l10n = AppLocalizations.of(context)!;
    final isDisabled = _isSubmitting ||
        _fromTokenSymbol == null ||
        _toTokenSymbol == null ||
        _fromMint == _toMint ||
        walletProvider.currentWalletAddress != _quotedWallet ||
        _quote == null;

    return KubusButton(
      key: const Key('wallet_swap_submit'),
      form: true,
      isFullWidth: true,
      isLoading: _isSubmitting,
      onPressed: isDisabled ? null : () => _handleSwap(walletProvider),
      label: _quote == null
          ? l10n.walletSwapEnterAmountCta
          : l10n.walletSwapSubmitLabel(
              _fromTokenSymbol ?? '',
              _toTokenSymbol ?? '',
            ),
    );
  }

  List<_RecentSwapPair> _recentSwapPairs(WalletProvider walletProvider) {
    if (!walletProvider.holdingsAreCurrent) return const [];
    final swaps = List<WalletTransaction>.from(
      walletProvider.getTransactionsByType(TransactionType.swap),
    )..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final seen = <String>{};
    final pairs = <_RecentSwapPair>[];

    for (final swap in swaps) {
      final toToken = (swap.swapToToken ?? '').trim();
      if (toToken.isEmpty) {
        continue;
      }
      final fromMint = swap.assetKind == WalletTransactionAssetKind.native
          ? 'native'
          : swap.tokenMint;
      final output = swap.assetChanges
          .where((change) =>
              !change.isFee &&
              change.direction == WalletTransactionDirection.incoming)
          .firstOrNull;
      final toMint = output?.assetKind == WalletTransactionAssetKind.native
          ? 'native'
          : output?.mint;
      final key = '${fromMint ?? swap.token}::${toMint ?? toToken}';
      if (!seen.add(key)) {
        continue;
      }
      pairs.add(
        _RecentSwapPair(
          fromMint: fromMint,
          toMint: toMint,
          fromToken: _label(fromMint) ?? swap.token,
          toToken: _label(toMint) ?? toToken,
          amount: swap.activityAmount,
          timestamp: swap.timestamp,
        ),
      );
      if (pairs.length >= 4) {
        break;
      }
    }

    return pairs;
  }

  void _applyRecentPair(_RecentSwapPair pair) {
    if (!AppConfig.isFeatureEnabled('tokenSwap')) {
      return;
    }
    if (_isSubmitting) return;
    setState(() {
      _fromMint = pair.fromMint ?? '';
      _toMint = pair.toMint ?? '';
    });
    _requestQuote();
  }

  String _formatSidebarDate(DateTime timestamp) {
    final localizations = MaterialLocalizations.of(context);
    return localizations.formatShortDate(timestamp.toLocal());
  }

  void _onAmountChanged() {
    if (!AppConfig.isFeatureEnabled('tokenSwap')) {
      return;
    }
    if (_isSubmitting) return;
    setState(_invalidateQuote);
    if (_fromController.text.trim().isEmpty) return;
    _quoteDebounce = Timer(const Duration(milliseconds: 350), _requestQuote);
  }

  void _invalidateQuote() {
    _revision++;
    _quoteDebounce?.cancel();
    _quote = null;
    _isFetchingQuote = false;
    _quoteError = null;
    _amountError = null;
    _toController.clear();
  }

  Future<void> _requestQuote() async {
    if (_isSubmitting || !AppConfig.isFeatureEnabled('tokenSwap')) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = context.read<WalletProvider>();
    setState(_invalidateQuote);
    final revision = _revision;
    final owner = walletProvider.currentWalletAddress;
    final amount = double.tryParse(_fromController.text.trim());
    if (amount == null || !amount.isFinite || amount <= 0) {
      setState(() {
        _amountError = l10n.walletSwapPositiveAmountError;
        _quote = null;
        _quoteError = null;
      });
      return;
    }

    final from = walletProvider.transactionToken(_fromMint);
    final to = walletProvider.transactionToken(_toMint);
    if (from == null || to == null) {
      setState(() => _amountError = l10n.walletTokenMissing);
      return;
    }
    final units = from.enteredUnits(_fromController.text);
    if (units == null || !units.isValidInt || units > from.balanceUnits) {
      setState(() => _amountError = units == null || !units.isValidInt
          ? l10n.walletAmountPrecision
          : l10n.sendTokenInsufficientBalanceError);
      return;
    }
    if (from.routeMint == to.routeMint) {
      setState(() => _amountError = l10n.walletSwapDifferentTokensError);
      return;
    }

    setState(() {
      _amountError = null;
      _quoteError = null;
      _isFetchingQuote = true;
    });

    try {
      final quote = await walletProvider.previewSwapQuote(
        fromToken: from.contractAddress,
        toToken: to.contractAddress,
        amount: amount,
        slippagePercent: _slippagePercent,
      );
      if (!mounted ||
          revision != _revision ||
          owner != walletProvider.currentWalletAddress) {
        return;
      }
      if (quote == null ||
          !quote.matchesTrade(
              from, to, units.toInt(), (_slippagePercent * 100).round())) {
        setState(() => _quoteError = l10n.walletSwapRouteUnavailableTitle);
        return;
      }

      setState(() {
        _quote = quote;
        _quotedWallet = owner;
        _toController.text = quote.outputText;
      });
    } catch (e) {
      if (!mounted || revision != _revision) return;
      setState(() => _quoteError = e is MissingWalletToken
          ? l10n.walletTokenMissing
          : l10n.walletSwapRouteUnavailableTitle);
    } finally {
      if (mounted && revision == _revision) {
        setState(() => _isFetchingQuote = false);
      }
    }
  }

  Future<void> _handleSwap(WalletProvider walletProvider) async {
    if (_isSubmitting || !AppConfig.isFeatureEnabled('tokenSwap')) return;
    final l10n = AppLocalizations.of(context)!;
    final from = walletProvider.transactionToken(_fromMint);
    final to = walletProvider.transactionToken(_toMint);
    final quote = _quote;
    final owner = walletProvider.currentWalletAddress;
    final payer = _payer(walletProvider);
    bool current() => payer == _payer(walletProvider);
    final units = from?.enteredUnits(_fromController.text);
    if (from == null ||
        to == null ||
        owner == null ||
        owner != _quotedWallet ||
        units == null ||
        units > from.balanceUnits ||
        quote == null ||
        !quote.matchesTrade(
            from, to, units.toInt(), (_slippagePercent * 100).round())) {
      await _requestQuote();
      return;
    }
    final amountText = from.displayUnits(units);
    final fromLabel = '$amountText ${_fromTokenSymbol!}';
    final toLabel = '≈${quote.outputText} ${_toTokenSymbol!}';
    var submitted = false;
    final payment = (from.contractAddress, units, to.contractAddress);
    // Only the very payment the page spoke of is sent again on purpose.
    final acknowledge = _unknownFor == payer && _arrivedPayment == payment
        ? _acknowledgeArrived
        : null;
    _acknowledgeArrived = null;
    setState(() {
      _isSubmitting = true;
      _unknownFor = null;
    });
    FocusScope.of(context).unfocus();
    try {
      await acknowledge?.call();
      if (!mounted) return;
      final result = await walletProvider.swapTokens(
        fromToken: from.contractAddress,
        toToken: to.contractAddress,
        fromAmount: double.parse(amountText),
        toAmount: quote.outputAmount,
        slippage: _slippagePercent / 100,
        quote: quote,
      );
      if (result == null) throw const MissingWalletToken();
      if (!mounted || !current()) return;
      submitted = true;
      final partial = result.feeFailed;
      final receipt = l10n.walletSwapSubmittedToastWithSignature(
        fromLabel,
        toLabel,
        result.primarySignature,
      );
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
            content: Text([
          if (partial) l10n.walletFeeIncomplete,
          receipt,
          l10n.walletAddressSemantic(owner),
        ].join('\n'))),
        tone: partial ? KubusSnackBarTone.warning : KubusSnackBarTone.success,
        persist: partial,
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!current()) return;
      if (!submitted &&
          (e is SolanaSubmissionUnknown || e is SolanaPaymentArrived)) {
        walletProvider.refreshAfterSubmission().ignore();
        if (!mounted) return;
        _fromController.clear();
        _invalidateQuote();
        _unknownFor = payer;
        _acknowledgeArrived = e is SolanaPaymentArrived ? e.acknowledge : null;
        _arrivedPayment = payment;
        return;
      }
      if (!mounted || submitted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            e is MissingWalletToken
                ? l10n.walletTokenMissing
                : l10n
                    .walletSwapFailedToast(l10n.walletTransactionStatusFailed),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted && !submitted) {
        if (!current()) {
          _fromController.clear();
          _invalidateQuote();
        }
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _selectToken(
      {required bool isFrom, required List<Token> tokens}) async {
    if (!AppConfig.isFeatureEnabled('tokenSwap')) {
      return;
    }
    final currentMint = isFrom ? _fromMint : _toMint;
    final otherMint = isFrom ? _toMint : _fromMint;

    final selected = await showAccountModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(KubusRadius.xl)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (context, controller) {
            return ListView.builder(
              controller: controller,
              itemCount: tokens.length,
              itemBuilder: (context, index) {
                final token = tokens[index];
                final isDisabled = (isFrom && token.balance <= 0) ||
                    token.contractAddress == otherMint;
                return ListTile(
                  enabled: !isDisabled,
                  title: Text(token.name,
                      style:
                          KubusTypography.inter(fontWeight: FontWeight.w600)),
                  subtitle: Text(AppLocalizations.of(context)!
                      .walletSwapTokenOptionSubtitle(
                    token.transferLabel(tokens),
                    token.balanceText,
                  )),
                  trailing: token.contractAddress == currentMint
                      ? KubusStockIcon(Icons.check,
                          color: Theme.of(context).colorScheme.primary)
                      : null,
                  onTap: () => Navigator.pop(context, token.contractAddress),
                );
              },
            );
          },
        );
      },
    );

    if (!mounted || _isSubmitting || selected == null) return;

    setState(() {
      if (isFrom) {
        _fromMint = selected;
        _fromController.selection =
            TextSelection.collapsed(offset: _fromController.text.length);
      } else {
        _toMint = selected;
      }
    });
    _requestQuote();
  }

  void _swapDirection() {
    if (!AppConfig.isFeatureEnabled('tokenSwap')) {
      return;
    }
    setState(() {
      final temp = _fromMint;
      _fromMint = _toMint;
      _toMint = temp;
    });
    _requestQuote();
  }

  void _fillMax(Token token) {
    if (!AppConfig.isFeatureEnabled('tokenSwap')) {
      return;
    }
    final balance = token.balance;
    if (_isSubmitting || balance <= 0 || token.balanceText == '–') return;
    _fromController.text = token.balanceText;
    _fromController.selection =
        TextSelection.collapsed(offset: _fromController.text.length);
    _requestQuote();
  }

  String _formatAmount(double value) =>
      value.toString().replaceFirst(RegExp(r'\.0$'), '');
}

class _RecentSwapPair {
  const _RecentSwapPair({
    required this.fromMint,
    required this.toMint,
    required this.fromToken,
    required this.toToken,
    required this.amount,
    required this.timestamp,
  });

  final String? fromMint;
  final String? toMint;
  final String fromToken;
  final String toToken;
  final String amount;
  final DateTime timestamp;
}
