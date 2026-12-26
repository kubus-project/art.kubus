import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../../widgets/inline_loading.dart';
import 'package:flutter/services.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import '../../../config/config.dart';
import '../../../config/api_keys.dart';
import '../../../utils/design_tokens.dart';
import '../../../providers/wallet_provider.dart';
import '../../../providers/navigation_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/collectibles_provider.dart';
import '../../../features/web3/wallet_edition_inventory.dart';
import 'wallet_backup_protection_screen.dart';
import '../../../models/wallet.dart';
import 'nft_gallery.dart';
import 'token_swap.dart';
import 'send_token_screen.dart';
import 'receive_token_screen.dart';
import '../../settings_screen.dart';
import '../../../widgets/empty_state_card.dart';
import '../../../widgets/dashboard/kubus_dashboard_chrome.dart';
import '../../../widgets/kubus_button.dart';
import '../../../widgets/common/keyboard_inset_padding.dart';
import '../../../widgets/wallet_custody_status_panel.dart';
import '../../../widgets/wallet_transaction_card.dart';
import '../../../widgets/attestation_badge_panel.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../utils/wallet_presentation_state.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/wallet/kubus_token_identity.dart';
import '../../../widgets/wallet/kubus_wallet_shell.dart';
import '../../../widgets/wallet/wallet_action_controller.dart';
import '../../../widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/utils/wallet_reconnect_action.dart';
import '../../../widgets/common/kubus_account_watch.dart';
import '../../../widgets/common/kubus_cube.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_square_title.dart';
import '../../../widgets/profile/profile_opening_geometry.dart';
import '../../../widgets/home/home_parts.dart';

class WalletHome extends StatefulWidget {
  const WalletHome({super.key});

  @override
  State<WalletHome> createState() => _WalletHomeState();
}

class _WalletHomeState extends State<WalletHome> {
  String? _activityScopeKey;
  List<WalletTransaction>? _lastReadTransactions;

  @override
  void initState() {
    super.initState();
    // Track this screen visit for quick actions
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<NavigationProvider>(
        context,
        listen: false,
      ).trackScreenVisit('wallet');
      // Wallet values sync when a wallet screen opens, not at app start.
      Provider.of<WalletProvider>(context, listen: false)
          .ensureWalletData()
          .ignore();
    });
  }

  Future<void> _handleReadOnlyReconnect(WalletProvider walletProvider) async {
    await WalletReconnectAction.handleReadOnlyReconnect(
      context: context,
      walletProvider: walletProvider,
      refreshBackendSession: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<WalletProvider, CollectiblesProvider>(
      builder: (context, walletProvider, collectiblesProvider, child) {
        final l10n = AppLocalizations.of(context)!;
        final isDesktop = KubusGrid.of(context).isDesktop;
        final wallet = walletProvider.wallet;
        final walletAddress = walletProvider.currentWalletAddress;
        final tokens = walletProvider.tokens;
        final isLoading = walletProvider.isLoading;
        final isReadOnlySession = walletProvider.isReadOnlySession;
        final canTransact = walletProvider.canTransact;
        final authority = walletProvider.authority;
        final presentationState = WalletPresentationStateResolver.resolve(
          authority,
          isSignedIn: context.watch<ProfileProvider>().isSignedIn,
          sessionPhase: walletProvider.sessionPhase,
          accountLinkPhase: walletProvider.accountLinkPhase,
        );
        final isAccountLinkFailed =
            presentationState == WalletPresentationState.accountLinkFailed;
        final normalizedWalletAddress = walletAddress?.trim() ?? '';
        final editionCount = normalizedWalletAddress.isEmpty
            ? null
            : WalletEditionInventory.resolve(
                collectiblesProvider: collectiblesProvider,
                walletAddress: normalizedWalletAddress,
              ).length;
        final recentTransactions = _activityTransactions(
          walletProvider,
          context.read<ProfileProvider>().accountKey,
          normalizedWalletAddress,
        );

        final linkagePending = presentationState ==
                WalletPresentationState.unknown ||
            presentationState == WalletPresentationState.restoring ||
            presentationState == WalletPresentationState.accountLinkInProgress;
        // Once the address is known the page stands; only its figures are still
        // being read.
        if (isDesktop && linkagePending && normalizedWalletAddress.isEmpty) {
          return _buildDesktopWalletLoading(l10n: l10n);
        }

        if (!isDesktop && (isLoading || linkagePending)) {
          return Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              // The rail of the desktop shell has the one Back (R65).
              automaticallyImplyLeading:
                  !KubusIslandScope.railHasBackOf(context),
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              title: Text(
                l10n.walletHomeTitle,
                style: KubusTextStyles.mobileAppBarTitle.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  InlineLoading(
                    width: 64,
                    height: 64,
                    tileSize: 5,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    presentationState ==
                            WalletPresentationState.accountLinkInProgress
                        ? l10n.walletSetupPhaseLinking
                        : l10n.walletHomeLoadingLabel,
                    style: TextStyle(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.7),
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        // Show empty state when there is no wallet identity on this device.
        if (isAccountLinkFailed ||
            !WalletPresentationStateResolver.hasWalletIdentity(authority)) {
          final isAccountShellOnly =
              presentationState == WalletPresentationState.accountShellOnly;
          if (isDesktop) {
            return _buildDesktopWalletEmpty(
              title: l10n.walletHomeTitle,
              message: isAccountLinkFailed
                  ? l10n.walletSetupGenericLinkError
                  : isAccountShellOnly
                      ? l10n.walletHomeAccountShellDescription
                      : l10n.walletHomeSignedOutDescription,
              actionLabel: l10n.authConnectWalletButton,
              onAction: () {
                if (isAccountLinkFailed || !walletProvider.hasWalletIdentity) {
                  Navigator.pushReplacementNamed(context, '/connect-wallet');
                }
              },
            );
          }
          return Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              // The rail of the desktop shell has the one Back (R65).
              automaticallyImplyLeading:
                  !KubusIslandScope.railHasBackOf(context),
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              title: Text(
                l10n.walletHomeTitle,
                style: KubusTextStyles.mobileAppBarTitle.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              actions: [
                _buildWalletMoreMenu(walletProvider, normalizedWalletAddress),
              ],
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 24.0,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: EmptyStateCard(
                    icon: Icons.account_balance_wallet_outlined,
                    title: isAccountLinkFailed
                        ? l10n.walletSetupPhaseFailed
                        : isAccountShellOnly
                            ? l10n.walletHomeAccountShellTitle
                            : l10n.walletHomeSignedOutTitle,
                    description: isAccountLinkFailed
                        ? l10n.walletSetupGenericLinkError
                        : isAccountShellOnly
                            ? l10n.walletHomeAccountShellDescription
                            : l10n.walletHomeSignedOutDescription,
                    showAction: true,
                    actionLabel: l10n.authConnectWalletButton,
                    onAction: () {
                      final walletProvider = Provider.of<WalletProvider>(
                        context,
                        listen: false,
                      );
                      if (isAccountLinkFailed ||
                          !walletProvider.hasWalletIdentity) {
                        Navigator.pushReplacementNamed(
                          context,
                          '/connect-wallet',
                        );
                      } else {
                        ScaffoldMessenger.of(context).showKubusSnackBar(
                          SnackBar(
                            content: Text(l10n.walletHomeAlreadyConnectedToast),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ),
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxWidth < 720;
            final roles = KubusColorRoles.of(context);
            final swapEnabled = AppConfig.isFeatureEnabled('tokenSwap');

            if (isDesktop) {
              return _buildDesktopWalletPage(
                wallet: wallet,
                walletAddress: walletAddress,
                walletProvider: walletProvider,
                authority: authority,
                tokens: tokens,
                editionCount: editionCount,
                transactions: recentTransactions,
                roles: roles,
                swapEnabled: swapEnabled,
              );
            }

            return Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(
                // The rail of the desktop shell has the one Back (R65).
                automaticallyImplyLeading:
                    !KubusIslandScope.railHasBackOf(context),
                backgroundColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                title: Text(
                  l10n.walletHomeTitle,
                  style: KubusTextStyles.mobileAppBarTitle.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                actions: [
                  _buildWalletMoreMenu(walletProvider, normalizedWalletAddress),
                ],
              ),
              // Hierarchy: identity/status, balances, actions, transactions,
              // then technical controls. No vanity counters, no glow.
              body: KubusWalletResponsiveShell(
                wideBreakpoint: 1120,
                mainChildren: <Widget>[
                  _buildWalletIdentityPanel(
                    wallet: wallet,
                    walletAddress: walletAddress,
                    walletProvider: walletProvider,
                    isReadOnlySession: isReadOnlySession,
                  ),
                  const SizedBox(height: KubusSpacing.lg),
                  _buildBalancesCard(
                    wallet: wallet,
                    isCompact: isCompact,
                  ),
                  const SizedBox(height: KubusSpacing.lg),
                  _buildTokensCard(tokens: tokens),
                  const SizedBox(height: KubusSpacing.lg),
                  KubusWalletSectionCard(
                    framed: false,
                    title: l10n.walletActionsTitle,
                    subtitle: l10n.walletHomeQuickActionsSubtitle,
                    child: _buildQuickActionsGrid(
                      walletProvider: walletProvider,
                      authority: authority,
                      canTransact: canTransact,
                      roles: roles,
                      swapEnabled: swapEnabled,
                    ),
                  ),
                  const SizedBox(height: KubusSpacing.lg),
                  _buildRecentTransactionsCard(isSmallScreen: isCompact),
                  const SizedBox(height: KubusSpacing.lg),
                  _buildSecurityZone(
                    walletProvider: walletProvider,
                    roles: roles,
                  ),
                  const SizedBox(height: KubusSpacing.lg),
                  AttestationBadgePanel(
                    title: l10n.walletBadgesVerificationTitle,
                    subtitle: l10n.walletBadgesVerificationSubtitle,
                  ),
                ],
                sideChildren: <Widget>[
                  WalletCustodyStatusPanel(authority: authority, compact: true),
                ],
              ),
            );
          },
        );
      },
    );
  }

  List<WalletTransaction> _activityTransactions(
    WalletProvider walletProvider,
    String? accountKey,
    String walletAddress,
  ) {
    final scopeKey = '${accountKey ?? 'signed-out'}:$walletAddress';
    if (_activityScopeKey != scopeKey) {
      _activityScopeKey = scopeKey;
      _lastReadTransactions = null;
    }

    final current = walletProvider.getRecentTransactions(limit: 50);
    if (current.isNotEmpty ||
        (!walletProvider.isLoading && walletProvider.lastError == null)) {
      _lastReadTransactions = List<WalletTransaction>.unmodifiable(current);
    }
    return _lastReadTransactions ?? current;
  }

  Widget _buildWalletMoreMenu(
    WalletProvider walletProvider,
    String walletAddress,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return MenuAnchor(
      builder: (context, controller, child) => HomeSquare(
        KubusGlyph.more,
        l10n.commonMore,
        () => controller.isOpen ? controller.close() : controller.open(),
      ),
      menuChildren: <Widget>[
        MenuItemButton(
          onPressed: () => unawaited(walletProvider.refreshData()),
          child: Text(l10n.commonRefresh),
        ),
        MenuItemButton(
          onPressed: _showWalletSettings,
          child: Text(l10n.settingsTitle),
        ),
        MenuItemButton(
          onPressed: () => Navigator.of(context).pushNamed('/connect-wallet'),
          child: Text(l10n.walletHomeConnectAnotherAction),
        ),
        MenuItemButton(
          onPressed: () => Navigator.of(context).pushNamed('/import-wallet'),
          child: Text(l10n.walletHomeImportWalletAction),
        ),
        if (walletAddress.isNotEmpty)
          MenuItemButton(
            onPressed: _openReceiveScreen,
            child: Text(l10n.walletHomeReceiveAction),
          ),
        MenuItemButton(
          onPressed: () =>
              Navigator.of(context).pushNamed('/wallet/availability-node'),
          child: Text(l10n.availabilityNodeNavTitle),
        ),
        MenuItemButton(
          onPressed: walletProvider.toggleBalanceVisibility,
          child: Text(
            walletProvider.isBalanceVisible
                ? l10n.walletHomeHideBalancesAction
                : l10n.walletHomeShowBalancesAction,
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopWalletLoading({required AppLocalizations l10n}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final geometry =
            ProfileOpeningGeometry.desktop(width: constraints.maxWidth);
        final offset = (constraints.maxWidth - geometry.pageWidth) / 2;
        final scale = geometry.scale;
        return Scaffold(
          backgroundColor: Colors.transparent,
          body: Stack(
            children: <Widget>[
              Positioned(
                left: offset + geometry.plateLeft,
                top: 34 * scale,
                child: SizedBox(
                  key: const Key('wallet_home_title'),
                  child: KubusSquareTitle(title: l10n.walletHomeTitle),
                ),
              ),
              Positioned(
                right: offset + 40 * scale,
                top: 34 * scale,
                child: _buildWalletMoreMenu(
                  Provider.of<WalletProvider>(context, listen: false),
                  '',
                ),
              ),
              Positioned(
                left: offset + geometry.contentLeft,
                top: 144 * scale,
                width: geometry.personLeft - geometry.contentLeft,
                child: HomeMessage(l10n.commonLoading),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDesktopWalletEmpty({
    required String title,
    required String message,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return LayoutBuilder(
      builder: (context, constraints) {
        final geometry =
            ProfileOpeningGeometry.desktop(width: constraints.maxWidth);
        final offset = (constraints.maxWidth - geometry.pageWidth) / 2;
        final scale = geometry.scale;
        final walletProvider = Provider.of<WalletProvider>(context);
        return Scaffold(
          backgroundColor: Colors.transparent,
          body: SingleChildScrollView(
            child: SizedBox(
              width: constraints.maxWidth,
              height: 900 * scale,
              child: Stack(
                children: <Widget>[
                  Positioned(
                    left: offset + geometry.plateLeft,
                    top: 34 * scale,
                    child: SizedBox(
                      key: const Key('wallet_home_title'),
                      child: KubusSquareTitle(title: title),
                    ),
                  ),
                  Positioned(
                    right: offset + 40 * scale,
                    top: 34 * scale,
                    child: _buildWalletMoreMenu(walletProvider, ''),
                  ),
                  Positioned(
                    left: offset + geometry.contentLeft,
                    top: 144 * scale,
                    child: KubusCube(
                      item: KubusCubeItem.empty(
                        id: 'wallet-empty',
                        label: l10n.walletHomeTitle,
                        semanticLabel: l10n.walletHomeTitle,
                        onPressed: onAction,
                      ),
                      width: 437 * scale,
                    ),
                  ),
                  Positioned(
                    left: offset + geometry.personLeft,
                    top: 144 * scale,
                    width:
                        geometry.pageWidth - 40 * scale - geometry.personLeft,
                    child: HomeMessage(
                      message,
                      action: HomeLink(actionLabel, onAction, ink: true),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDesktopWalletPage({
    required Wallet? wallet,
    required String? walletAddress,
    required WalletProvider walletProvider,
    required WalletAuthoritySnapshot authority,
    required List<Token> tokens,
    required int? editionCount,
    required List<WalletTransaction> transactions,
    required KubusColorRoles roles,
    required bool swapEnabled,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final address = (wallet?.address ?? walletAddress ?? '').trim();
    final network = walletProvider.currentSolanaNetwork.trim();
    final isTestNetwork = network.toLowerCase().contains('devnet') ||
        network.toLowerCase().contains('testnet');

    return LayoutBuilder(
      builder: (context, constraints) {
        final geometry =
            ProfileOpeningGeometry.desktop(width: constraints.maxWidth);
        final offset = (constraints.maxWidth - geometry.pageWidth) / 2;
        final scale = geometry.scale;
        final mainWidth = math.max(
          0.0,
          geometry.personLeft - geometry.contentLeft - 21 * scale,
        );
        final sideWidth = math.max(
          0.0,
          geometry.pageWidth - 40 * scale - geometry.personLeft,
        );
        // A balance that has not been read is not zero.
        final kub8Balance = !walletProvider.isBalanceVisible
            ? '••••'
            : tokens.isEmpty
                ? '–'
                : _getKub8Balance().toStringAsFixed(2);
        final solBalance = !walletProvider.isBalanceVisible
            ? '••••'
            : tokens.isEmpty
                ? '–'
                : _getSolBalance().toStringAsFixed(3);
        final editionAmount =
            walletProvider.isBalanceVisible ? editionCount?.toString() : '••••';
        final items = <KubusCubeItem>[
          KubusCubeItem.place(
            id: 'send',
            label: l10n.walletHomeSendAction,
            glyph: KubusGlyph.send,
            onPressed: () =>
                _openSendScreen(walletProvider, authority.canTransact),
          ),
          KubusCubeItem.place(
            id: 'receive',
            label: l10n.walletHomeReceiveAction,
            glyph: KubusGlyph.download,
            onPressed: _openReceiveScreen,
          ),
          if (swapEnabled)
            KubusCubeItem.place(
              id: 'swap',
              label: l10n.walletHomeSwapAction,
              glyph: KubusGlyph.swap,
              onPressed: () =>
                  _openSwapScreen(walletProvider, authority.canTransact),
            ),
          KubusCubeItem.place(
            id: 'editions',
            label: l10n.walletHomeEditionsAction,
            glyph: KubusGlyph.shop,
            onPressed: _openNftGallery,
          ),
        ];
        final belowDrawing = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildWalletIdentityPanel(
              wallet: wallet,
              walletAddress: address,
              walletProvider: walletProvider,
              isReadOnlySession: walletProvider.isReadOnlySession,
              includeTitle: false,
              framed: false,
            ),
            const SizedBox(height: KubusSpace.s55),
            _buildTokensCard(tokens: tokens, framed: false),
            const SizedBox(height: KubusSpace.s55),
            WalletCustodyStatusPanel(
              authority: authority,
              compact: true,
              onRestoreSigner: () => _handleReadOnlyReconnect(walletProvider),
              onConnectExternalWallet: () =>
                  Navigator.of(context).pushNamed('/connect-wallet'),
            ),
            const SizedBox(height: KubusSpace.s55),
            AttestationBadgePanel(
              title: l10n.walletBadgesVerificationTitle,
              subtitle: l10n.walletBadgesVerificationSubtitle,
            ),
          ],
        );

        return Scaffold(
          backgroundColor: Colors.transparent,
          body: SingleChildScrollView(
            child: SizedBox(
              width: constraints.maxWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(
                    height: 835 * scale,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        Positioned(
                          left: offset + geometry.plateLeft,
                          top: 34 * scale,
                          child: SizedBox(
                            key: const Key('wallet_home_title'),
                            child: KubusSquareTitle(
                              title: l10n.walletHomeTitle,
                            ),
                          ),
                        ),
                        Positioned(
                          right: offset + 40 * scale,
                          top: 34 * scale,
                          child: _buildWalletMoreMenu(
                            walletProvider,
                            address,
                          ),
                        ),
                        if (isTestNetwork)
                          Positioned(
                            right: offset + 40 * scale + 48 + KubusSpace.s13,
                            top: 34 * scale,
                            child: Text(
                              l10n.walletHomeTestNetworkLabel,
                              style: KubusFamilyType.of(context).small,
                            ),
                          ),
                        Positioned(
                          left: offset + geometry.contentLeft,
                          top: 72 * scale,
                          width: mainWidth,
                          child: _buildDesktopBalanceSummary(
                            kub8Balance: kub8Balance,
                            solBalance: solBalance,
                            editionAmount: editionAmount,
                            mainWidth: mainWidth,
                            scale: scale,
                            roles: roles,
                          ),
                        ),
                        Positioned(
                          left: offset + geometry.contentLeft,
                          top: 430 * scale,
                          width: mainWidth,
                          child: SizedBox(
                            key: const Key('wallet_home_action_stair'),
                            child: KubusCubeStair(
                              items: items,
                              slant: KubusSlant.falling,
                              columnWidth: 114 * scale,
                              step: 122 * scale,
                            ),
                          ),
                        ),
                        Positioned(
                          left: offset + geometry.personLeft,
                          top: 82 * scale,
                          width: sideWidth,
                          child: _buildSafetyColumn(
                            authority: authority,
                            walletProvider: walletProvider,
                            roles: roles,
                            scale: scale,
                          ),
                        ),
                        Positioned(
                          left: offset + geometry.personLeft,
                          top: 430 * scale,
                          width: sideWidth,
                          child: _buildLatelyColumn(
                            walletProvider: walletProvider,
                            transactions: transactions,
                            roles: roles,
                            scale: scale,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      offset + geometry.contentLeft,
                      0,
                      constraints.maxWidth -
                          offset -
                          geometry.pageWidth +
                          40 * scale,
                      0,
                    ),
                    child: belowDrawing,
                  ),
                  SizedBox(height: 55 * scale),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDesktopBalanceSummary({
    required String kub8Balance,
    required String solBalance,
    required String? editionAmount,
    required double mainWidth,
    required double scale,
    required KubusColorRoles roles,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final labelStyle = type.body.copyWith(
      color: roles.foreground,
      fontSize: math.max(15.0, 21 * scale).toDouble(),
      fontWeight: FontWeight.w400,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'KUB8',
          key: const Key('wallet_home_kub8_label'),
          style: labelStyle,
        ),
        SizedBox(height: 8 * scale),
        _buildDesktopBalanceNumeral(kub8Balance, mainWidth, scale, roles),
        SizedBox(height: 21 * scale),
        _buildRule(roles),
        _buildDesktopAmountRow(
          title: 'SOL',
          amount: solBalance,
          scale: scale,
          roles: roles,
        ),
        _buildRule(roles),
        _buildDesktopAmountRow(
          title: l10n.walletHomeDigitalEditionsLabel,
          amount: editionAmount,
          scale: scale,
          roles: roles,
        ),
      ],
    );
  }

  Widget _buildDesktopBalanceNumeral(
    String value,
    double width,
    double scale,
    KubusColorRoles roles,
  ) {
    final type = KubusFamilyType.of(context);
    TextStyle styleFor(double size) => type.numeral.copyWith(
          color: roles.foreground,
          fontSize: size,
          height: 1,
          fontWeight: FontWeight.w200,
          letterSpacing: -0.03 * size,
        );
    final candidates = <double>[
      144 * scale,
      120 * scale,
      96 * scale,
      72 * scale,
      48 * scale,
      32,
    ];
    var selected = candidates.last;
    final scaler = MediaQuery.textScalerOf(context);
    for (final size in candidates) {
      final painter = TextPainter(
        text: TextSpan(text: value, style: styleFor(size)),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final fits = painter.width <= width;
      painter.dispose();
      if (fits) {
        selected = size;
        break;
      }
    }
    return Semantics(
      label: AppLocalizations.of(context)!
          .walletBalanceAmountSemantic('KUB8', value, 'KUB8'),
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            value,
            key: const Key('wallet_home_kub8_balance'),
            maxLines: 1,
            softWrap: false,
            style: styleFor(selected),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopAmountRow({
    required String title,
    required String? amount,
    required double scale,
    required KubusColorRoles roles,
  }) {
    final type = KubusFamilyType.of(context);
    final style = type.body.copyWith(
      color: roles.foreground,
      fontWeight: FontWeight.w500,
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 13 * scale),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(child: Text(title, style: style)),
          if (amount != null)
            Text(
              amount,
              textAlign: TextAlign.end,
              style: style,
            ),
        ],
      ),
    );
  }

  Widget _buildRule(KubusColorRoles roles) => Container(
        height: 2,
        color: roles.rule,
      );

  Widget _buildSafetyColumn({
    required WalletAuthoritySnapshot authority,
    required WalletProvider walletProvider,
    required KubusColorRoles roles,
    required double scale,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final signingValue = authority.canTransact
        ? authority.signerSource == WalletSignerSource.external
            ? l10n.walletSecuritySignerExternalReadyValue
            : l10n.walletSecuritySignerLocalReadyValue
        : authority.canRestoreFromEncryptedBackup
            ? l10n.walletSecuritySignerRestoreAvailableValue
            : authority.recoveryNeeded
                ? l10n.walletSessionStateRecoveryNeeded
                : authority.hasWalletIdentity
                    ? l10n.walletSessionSignerMissing
                    : l10n.walletSecurityUnknown;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          key: const Key('wallet_home_safety_heading'),
          child: HomeHeading(l10n.walletHomeSafetyHeading),
        ),
        SizedBox(height: 13 * scale),
        if (authority.recoveryNeeded) ...<Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              KubusIcon(
                KubusGlyph.warning,
                key: const Key('wallet_home_recovery_warning'),
                color: roles.warningAction,
              ),
              const SizedBox(width: KubusSpace.s13),
              Expanded(
                child: Text(
                  l10n.walletSessionStateRecoveryNeeded,
                  style: type.body.copyWith(color: roles.foreground),
                ),
              ),
              HomeLink(
                l10n.walletHomeSecureWalletAction,
                _openBackupProtection,
                start: true,
              ),
            ],
          ),
          SizedBox(height: 13 * scale),
        ],
        _buildSafetyRow(
          id: 'sign',
          title: l10n.walletHomeSafetySignLabel,
          value: signingValue,
          done: authority.canTransact,
          onPressed: authority.canTransact
              ? null
              : authority.recoveryNeeded
                  ? _openBackupProtection
                  : () => _handleReadOnlyReconnect(walletProvider),
          roles: roles,
          scale: scale,
        ),
        _buildSafetyRow(
          id: 'backup',
          title: l10n.walletHomeSafetyBackupLabel,
          value: authority.hasEncryptedBackup
              ? l10n.walletSecurityAvailable
              : authority.encryptedBackupStatusKnown
                  ? l10n.walletSecurityUnavailable
                  : l10n.walletSecurityUnknown,
          done: authority.hasEncryptedBackup,
          onPressed:
              authority.hasEncryptedBackup ? null : _openBackupProtection,
          roles: roles,
          scale: scale,
        ),
        _buildSafetyRow(
          id: 'passkey',
          title: l10n.walletSecurityPasskeyLabel,
          value: authority.hasPasskeyProtection
              ? l10n.walletSecurityConfigured
              : authority.encryptedBackupStatusKnown
                  ? l10n.walletSecurityNotConfigured
                  : l10n.walletSecurityUnknown,
          done: authority.hasPasskeyProtection,
          onPressed:
              authority.hasPasskeyProtection ? null : _openBackupProtection,
          roles: roles,
          scale: scale,
        ),
      ],
    );
  }

  Widget _buildSafetyRow({
    required String id,
    required String title,
    required String value,
    required bool done,
    required VoidCallback? onPressed,
    required KubusColorRoles roles,
    required double scale,
  }) {
    final type = KubusFamilyType.of(context);
    final entry = HomeEntry(
      title,
      onPressed ?? _inertRowPress,
      id: 'wallet_home_safety_$id',
      trailing: value,
      inert: onPressed == null,
    );
    return Column(
      children: <Widget>[
        HomeRow(
          entry,
          height: math.max(55 * scale, 44.0).toDouble(),
          trailingControl: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: type.smallStrong.copyWith(color: roles.foreground),
                ),
              ),
              if (done) ...<Widget>[
                const SizedBox(width: KubusSpace.s8),
                KubusIcon(
                  KubusGlyph.check,
                  key: Key('wallet_home_security_${id}_check'),
                ),
              ] else if (onPressed != null) ...<Widget>[
                const SizedBox(width: KubusSpace.s8),
                const KubusIcon(KubusGlyph.chevron, quarterTurns: 3),
              ],
            ],
          ),
        ),
        _buildRule(roles),
      ],
    );
  }

  void _inertRowPress() {}

  Widget _buildLatelyColumn({
    required WalletProvider walletProvider,
    required List<WalletTransaction> transactions,
    required KubusColorRoles roles,
    required double scale,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final hasError = walletProvider.lastError != null;
    final isLoading = walletProvider.isLoading;
    final latest = transactions.take(2).toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          key: const Key('wallet_home_lately_heading'),
          child: HomeHeading(l10n.walletHomeLatelyHeading),
        ),
        SizedBox(height: 8 * scale),
        _buildRule(roles),
        if (hasError)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 13 * scale),
            child: HomeMessage(
              l10n.commonDidNotLoad,
              retry: () => unawaited(walletProvider.refreshData()),
            ),
          ),
        if (latest.isNotEmpty)
          for (final transaction in latest)
            _buildLatelyTransactionRow(transaction, roles: roles)
        else if (isLoading)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 13 * scale),
            child: HomeMessage(l10n.commonLoading),
          )
        else if (!hasError)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 13 * scale),
            child: HomeMessage(l10n.settingsNoTransactionsDescription),
          )
        else
          const SizedBox.shrink(),
        HomeLink(
          l10n.walletHomeAllActivity,
          _showTransactionHistorySheet,
          start: true,
        ),
      ],
    );
  }

  Widget _buildLatelyTransactionRow(
    WalletTransaction transaction, {
    required KubusColorRoles roles,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final title = switch (transaction.type) {
      TransactionType.send => l10n.walletHomeSendAction,
      TransactionType.receive => l10n.walletHomeReceiveAction,
      TransactionType.swap => l10n.walletHomeTxSwapLabel,
      TransactionType.stake => l10n.walletHomeTxStakeLabel,
      TransactionType.unstake => l10n.walletHomeTxUnstakeLabel,
      TransactionType.governanceVote => l10n.walletHomeTxGovernanceVoteLabel,
    };
    final age = DateTime.now().difference(transaction.timestamp).inMinutes;
    final time = age >= 1440
        ? l10n.walletHomeTimeAgoDays(age ~/ 1440)
        : age >= 60
            ? l10n.walletHomeTimeAgoHours(age ~/ 60)
            : l10n.walletHomeTimeAgoMinutes(age < 0 ? 0 : age);
    final amount = transaction.token.trim().isEmpty
        ? transaction.formattedAmount
        : '${transaction.formattedAmount} ${transaction.token.trim()}';
    final type = KubusFamilyType.of(context);
    // What happened and when stand on the left, the amount on the right
    // (wallet-d).
    return Column(
      children: <Widget>[
        MergeSemantics(
          child: Padding(
            key: ValueKey<String>('entry:${transaction.id}'),
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(title, style: type.rowTitle),
                      Text(time, style: type.small),
                    ],
                  ),
                ),
                const SizedBox(width: KubusSpace.s13),
                Text(
                  amount,
                  textAlign: TextAlign.end,
                  style: type.body.copyWith(
                    color: roles.foreground,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _buildRule(roles),
      ],
    );
  }

  Widget _buildTokenAvatar(Token token) {
    final theme = Theme.of(context);
    final fallback = KubusTokenAvatar(
      symbol: token.symbol,
      mint: token.contractAddress,
      imageUrl: token.logoUrl,
    );

    // KUB8 and SOL have canonical marks; KUB8's metadata image is handled
    // (with the bundled-logo fallback) by the avatar itself. Everything else
    // may carry its own logo.
    //
    // The mint decides this, not the symbol. Any SPL token can name itself
    // KUB8, and one that does must show its own logo rather than be handed
    // ours: deciding on the symbol meant an airdropped impostor was rendered
    // with the house mark throughout the wallet list.
    final hasCanonicalMark =
        KubusTokenIdentity.isCanonicalKub8(token.contractAddress) ||
            KubusTokenIdentity.isCanonicalSol(token.contractAddress);
    if (hasCanonicalMark || !_isValidLogoUrl(token.logoUrl)) {
      return fallback;
    }

    return Container(
      width: KubusSizes.tokenAvatarMd,
      height: KubusSizes.tokenAvatarMd,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(KubusRadius.md),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.2),
        ),
        color: theme.colorScheme.surfaceContainerHighest,
      ),
      child: Image.network(
        token.logoUrl!,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => fallback,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          final expectedBytes = loadingProgress.expectedTotalBytes;
          final progress = expectedBytes == null
              ? null
              : loadingProgress.cumulativeBytesLoaded / expectedBytes;
          return Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: InlineLoading(
                tileSize: 4,
                progress: progress,
                color: theme.colorScheme.primary,
              ),
            ),
          );
        },
      ),
    );
  }

  bool _isValidLogoUrl(String? url) {
    if (url == null || url.trim().isEmpty) {
      return false;
    }
    final uri = Uri.tryParse(url);
    if (uri == null) {
      return false;
    }
    return uri.hasScheme && (uri.scheme == 'https' || uri.scheme == 'http');
  }

  // Helper methods to get specific token balances
  double _getKub8Balance() {
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    // KUB8 is identified by its canonical mint. A token that merely calls itself "KUB8" is a
    // different token and must never be counted here.
    return walletProvider.getTokenByMint(ApiKeys.kub8MintAddress)?.balance ??
        0.0;
  }

  double _getSolBalance() {
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final solTokens = walletProvider.tokens.where(
      (token) => token.symbol.toUpperCase() == 'SOL',
    );
    return solTokens.isNotEmpty ? solTokens.first.balance : 0.0;
  }

  String _shortenAddress(String address) {
    if (address.length <= 10) return address;
    return '${address.substring(0, 6)}...${address.substring(address.length - 4)}';
  }

  Widget _buildRecentTransactions({bool isSmallScreen = false}) {
    final l10n = AppLocalizations.of(context)!;
    // Use provider data for transactions
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final recentTransactions = walletProvider.getRecentTransactions(limit: 5);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (recentTransactions.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: EmptyStateCard(
              icon: Icons.history,
              title: l10n.settingsNoTransactionsTitle,
              description: l10n.settingsNoTransactionsDescription,
              showAction: true,
              actionLabel: l10n.settingsTransactionHistoryDialogTitle,
              onAction: _showTransactionHistorySheet,
            ),
          )
        else
          ...recentTransactions.map(
            (transaction) => WalletTransactionCard(
              transaction: transaction,
              compact: isSmallScreen,
              margin: EdgeInsets.only(bottom: isSmallScreen ? 8 : 12),
            ),
          ),
      ],
    );
  }

  /// Identity and connection status: the address as a machine value (Space
  /// Mono, truncated, full value spoken, copy action), the network, and
  /// whether this session can sign.
  Widget _buildWalletIdentityPanel({
    required Wallet? wallet,
    required String? walletAddress,
    required WalletProvider walletProvider,
    required bool isReadOnlySession,
    bool includeTitle = true,
    bool framed = true,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final address = (wallet?.address ?? walletAddress ?? '').trim();
    final network = walletProvider.currentSolanaNetwork.trim();

    return KubusWalletSectionCard(
      framed: framed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (includeTitle) ...<Widget>[
            KubusNotionLabel(l10n.walletHomeTitle),
            const SizedBox(height: KubusSpacing.sm),
          ],
          if (address.isNotEmpty)
            Row(
              children: <Widget>[
                Expanded(
                  child: Semantics(
                    label: l10n.walletAddressSemantic(address),
                    excludeSemantics: true,
                    child: Text(
                      _shortenAddress(address),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KubusTypography.machine(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: roles.foreground,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.walletCopyAddressTooltip,
                  icon: const Icon(Icons.copy_rounded, size: 20),
                  onPressed: () => _copyAddress(address),
                ),
              ],
            ),
          if (network.isNotEmpty) ...<Widget>[
            const SizedBox(height: KubusSpacing.xs),
            Text(
              '${l10n.walletNetworkLabel.toUpperCase()} · $network',
              style: KubusTextStyles.machineValue.copyWith(
                color: roles.foregroundMuted,
              ),
            ),
          ],
          const SizedBox(height: KubusSpacing.sm),
          KubusStatusText(
            label: isReadOnlySession
                ? l10n.walletReadOnlyStatus
                : l10n.walletSecuritySignerLocalReadyValue,
            tone: isReadOnlySession
                ? KubusStatusTone.warning
                : KubusStatusTone.positive,
          ),
          if (isReadOnlySession) ...<Widget>[
            const SizedBox(height: KubusSpacing.xs),
            Text(
              l10n.walletReconnectManualRequiredToast,
              style: KubusTextStyles.detailCaption.copyWith(
                color: roles.foregroundMuted,
              ),
            ),
            const SizedBox(height: KubusSpacing.sm),
            KubusButton(
              onPressed: () => _handleReadOnlyReconnect(walletProvider),
              label: l10n.commonReconnect,
              icon: Icons.link,
              variant: KubusButtonVariant.secondary,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _copyAddress(String address) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: address));
    if (!mounted) return;
    messenger.showKubusSnackBar(
      SnackBar(
        content: Text(l10n.walletHomeAddressCopiedToast),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// Real on-chain balances only: KUB8 by canonical mint, SOL, then every
  /// token the wallet holds. A fiat figure appears only when a real price
  /// source backs it (`hasFiatValuation`).
  Widget _buildBalancesCard({
    required Wallet? wallet,
    required bool isCompact,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final visible = walletProvider.isBalanceVisible;
    final kub8 = visible ? _getKub8Balance().toStringAsFixed(2) : '••••';
    final sol = visible ? _getSolBalance().toStringAsFixed(3) : '••••';

    final kub8Token = walletProvider.getTokenByMint(ApiKeys.kub8MintAddress);

    Widget amount(String label, String value, String unit,
        {bool lead = false}) {
      final figure = Semantics(
        label: l10n.walletBalanceAmountSemantic(label, value, unit),
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: KubusTextStyles.detailCaption.copyWith(
                color: roles.foregroundMuted,
              ),
            ),
            const SizedBox(height: KubusSpacing.xxs),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: KubusSpacing.xs,
              children: <Widget>[
                // KUB8 leads at hero size; SOL steps down. A balance is
                // never broken or ellipsised: a long one scales down.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    softWrap: false,
                    style: (lead
                            ? KubusTextStyles.heroMetric
                            : KubusTextStyles.statValue.copyWith(
                                fontSize: KubusChromeMetrics.statValue * 0.75,
                              ))
                        .copyWith(color: roles.foreground),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: KubusSpacing.xxs),
                  child: Text(
                    unit,
                    style: KubusTextStyles.machineValue.copyWith(
                      color: roles.foregroundMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
      if (!lead) return figure;
      // The leading KUB8 balance wears the canonical mark (metadata image
      // first, bundled kubus logo otherwise).
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          KubusTokenAvatar(
            symbol: KubusTokenIdentity.kub8Symbol,
            mint: ApiKeys.kub8MintAddress,
            imageUrl: kub8Token?.logoUrl,
            size: KubusTokenAvatarSize.lg,
          ),
          const SizedBox(width: KubusSpacing.sm + KubusSpacing.xs),
          Flexible(child: figure),
        ],
      );
    }

    return KubusWalletSectionCard(
      // The asset hero: wallet amber with the wallet symbol.
      accent: roles.statAmber,
      glyph: Icons.account_balance_wallet_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Same notion label as the desktop hero: names the figure, adds no
          // second sentence.
          KubusNotionLabel(l10n.walletHomeTotalBalanceLabel),
          const SizedBox(height: KubusSpacing.md),
          Wrap(
            spacing: KubusSpacing.xl,
            runSpacing: KubusSpacing.md,
            children: <Widget>[
              amount(l10n.walletKub8BalanceLabel, kub8, 'KUB8', lead: true),
              amount(l10n.walletSolBalanceLabel, sol, 'SOL'),
            ],
          ),
          if (walletProvider.hasFiatValuation && visible) ...<Widget>[
            const SizedBox(height: KubusSpacing.sm),
            Text(
              l10n.walletHomeApproxTotalValue(
                '\$${wallet?.totalValue.toStringAsFixed(2) ?? '0.00'}',
              ),
              style: KubusTextStyles.detailCaption.copyWith(
                color: roles.foregroundMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The wallet's holdings, every token including KUB8 and SOL. It is its
  /// own section, not part of the balance hero: the hero summarises the
  /// principal balances, this lists what the wallet holds.
  Widget _buildTokensCard({
    required List<Token> tokens,
    bool framed = true,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    return KubusWalletSectionCard(
      key: const ValueKey<String>('wallet_tokens_section'),
      title: l10n.walletHomeYourTokensTitle,
      subtitle: l10n.walletHomeYourTokensSubtitle,
      framed: framed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (tokens.isEmpty) ...<Widget>[
            // Plain text inside the section: no card inside the card.
            Text(
              l10n.walletHomeNoTokensTitle,
              style: KubusTextStyles.detailCardTitle.copyWith(
                color: roles.foreground,
              ),
            ),
            const SizedBox(height: KubusSpacing.xxs),
            Text(
              l10n.walletHomeNoTokensDescription,
              style: KubusTextStyles.detailCaption.copyWith(
                color: roles.foregroundMuted,
              ),
            ),
          ] else
            for (final token in tokens) _buildTokenRow(token, walletProvider),
        ],
      ),
    );
  }

  Widget _buildTokenRow(Token token, WalletProvider walletProvider) {
    final roles = KubusColorRoles.of(context);
    final l10n = AppLocalizations.of(context)!;
    final balance = walletProvider.isBalanceVisible
        ? token.balance.toStringAsFixed(4)
        : '••••';
    final symbol = token.symbol.toUpperCase();
    return Semantics(
      container: true,
      label: l10n.walletBalanceAmountSemantic(token.name, balance, symbol),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: roles.rule)),
        ),
        child: Row(
          children: <Widget>[
            _buildTokenAvatar(token),
            const SizedBox(width: KubusSpacing.md),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    token.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KubusTextStyles.detailCardTitle.copyWith(
                      color: roles.foreground,
                    ),
                  ),
                  const SizedBox(height: KubusSpacing.xxs),
                  Text(
                    symbol,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KubusTextStyles.machineValue.copyWith(
                      color: roles.foregroundMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: KubusSpacing.md),
            // A balance is never ellipsised: the column takes the number's
            // width (up to 55 % of the row) and a number wider than that
            // scales down. The token name gives way first.
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.55,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      balance,
                      maxLines: 1,
                      softWrap: false,
                      style: KubusTextStyles.detailCardTitle.copyWith(
                        color: roles.foreground,
                      ),
                    ),
                  ),
                  // A per-token fiat figure only when a real price source
                  // backs it; the balance above is always real.
                  if (walletProvider.hasFiatValuation &&
                      walletProvider.isBalanceVisible) ...<Widget>[
                    const SizedBox(height: KubusSpacing.xxs),
                    Text(
                      '\$${token.value.toStringAsFixed(2)}',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: KubusTextStyles.detailCaption.copyWith(
                        color: roles.foregroundMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionsGrid({
    required WalletProvider walletProvider,
    required WalletAuthoritySnapshot authority,
    required bool canTransact,
    required KubusColorRoles roles,
    required bool swapEnabled,
  }) {
    final l10n = AppLocalizations.of(context)!;

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = swapEnabled ? 4 : 3;
        final actionWidth = constraints.maxWidth >= 920
            ? (constraints.maxWidth - (KubusSpacing.md * (columns - 1))) /
                columns
            : constraints.maxWidth >= 560
                ? (constraints.maxWidth - KubusSpacing.md) / 2
                : constraints.maxWidth;

        final configs = WalletActionController.buildPrimaryActions(
          l10n: l10n,
          roles: roles,
          authority: authority,
          isSignedIn: Provider.of<ProfileProvider>(context).isSignedIn,
          onSend: () => _openSendScreen(walletProvider, canTransact),
          onReceive: _openReceiveScreen,
          onSwap: () => _openSwapScreen(walletProvider, canTransact),
          onSecureWallet: _openBackupProtection,
          onRestoreSigner: () => _handleReadOnlyReconnect(walletProvider),
          onConnectExternalWallet: () =>
              Navigator.of(context).pushNamed('/connect-wallet'),
          onCreateLocalWallet: () =>
              Navigator.of(context).pushNamed('/connect-wallet'),
          onImportWallet: () =>
              Navigator.of(context).pushNamed('/import-wallet'),
          onNfts: _openNftGallery,
          includeNfts: true,
          swapEnabled: swapEnabled,
        );

        final actions = <Widget>[
          ...configs.map(
            (config) => SizedBox(
              width: actionWidth,
              child: KubusWalletActionCard.fromConfig(
                key: Key('wallet_home_action_${config.type.name}'),
                config: config,
                minHeight: 88,
              ),
            ),
          ),
          SizedBox(
            width: actionWidth,
            child: KubusWalletActionCard(
              title: l10n.availabilityNodeNavTitle,
              subtitle: l10n.availabilityNodeNavSubtitle,
              icon: Icons.dns_outlined,
              color: roles.foregroundMuted,
              minHeight: 88,
              onTap: () =>
                  Navigator.of(context).pushNamed('/wallet/availability-node'),
            ),
          ),
        ];

        return Wrap(
          spacing: KubusSpacing.md,
          runSpacing: KubusSpacing.md,
          children: actions,
        );
      },
    );
  }

  Widget _buildRecentTransactionsCard({bool isSmallScreen = false}) {
    final l10n = AppLocalizations.of(context)!;
    return KubusWalletSectionCard(
      title: l10n.walletHomeRecentTransactionsTitle,
      subtitle: l10n.walletHomeRecentTransactionsSubtitle,
      headerTrailing: TextButton(
        onPressed: _showTransactionHistorySheet,
        child: Text(
          l10n.commonViewAll,
          style: KubusTextStyles.detailButton.copyWith(
            color: KubusColorRoles.of(context).foreground,
          ),
        ),
      ),
      child: _buildRecentTransactions(isSmallScreen: isSmallScreen),
    );
  }

  Widget _buildSecurityZone({
    required WalletProvider walletProvider,
    required KubusColorRoles roles,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final authority = walletProvider.authority;
    final needsAttention = authority.recoveryNeeded ||
        !authority.hasEncryptedBackup ||
        walletProvider.isReadOnlySession;
    final accent = needsAttention ? roles.warningAction : roles.positiveAction;

    return KubusWalletSectionCard(
      title: l10n.walletHomeSecurityTitle,
      subtitle: l10n.walletHomeSecuritySubtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: KubusSpacing.sm,
            runSpacing: KubusSpacing.sm,
            children: <Widget>[
              KubusWalletMetaPill(
                label: authority.canTransact
                    ? l10n.walletSecuritySignerLocalReadyValue
                    : authority.canRestoreFromEncryptedBackup
                        ? l10n.walletSecuritySignerRestoreAvailableValue
                        : l10n.walletSecuritySignerMissingValue,
                icon: Icons.draw_outlined,
                tintColor:
                    authority.canTransact ? roles.positiveAction : accent,
                emphasized: needsAttention,
              ),
              KubusWalletMetaPill(
                label: authority.hasEncryptedBackup
                    ? l10n.walletSecurityAvailable
                    : authority.encryptedBackupStatusKnown
                        ? l10n.walletSecurityUnavailable
                        : l10n.walletSecurityUnknown,
                icon: Icons.cloud_done_outlined,
                tintColor: authority.hasEncryptedBackup
                    ? roles.positiveAction
                    : accent,
                emphasized: !authority.hasEncryptedBackup,
              ),
              KubusWalletMetaPill(
                label: authority.hasPasskeyProtection
                    ? l10n.walletSecurityConfigured
                    : authority.encryptedBackupStatusKnown
                        ? l10n.walletSecurityNotConfigured
                        : l10n.walletSecurityUnknown,
                icon: Icons.fingerprint,
                tintColor: authority.hasPasskeyProtection
                    ? roles.statBlue
                    : authority.encryptedBackupStatusKnown
                        ? roles.statAmber
                        : roles.foregroundMuted,
              ),
            ],
          ),
          const SizedBox(height: KubusSpacing.md),
          Text(
            l10n.walletSecurityBackendBackupClarifier,
            style: KubusTextStyles.detailBody.copyWith(
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.72),
            ),
          ),
        ],
      ),
    );
  }

  void _openBackupProtection() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const WalletBackupProtectionScreen(),
      ),
    );
  }

  void _openReceiveScreen() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (context) => const ReceiveTokenScreen()));
  }

  void _openNftGallery() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (context) => const NFTGallery()));
  }

  void _openSendScreen(WalletProvider walletProvider, bool canTransact) {
    if (!canTransact) {
      _handleReadOnlyReconnect(walletProvider);
      return;
    }
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (context) => const SendTokenScreen()));
  }

  void _openSwapScreen(WalletProvider walletProvider, bool canTransact) {
    if (!canTransact) {
      _handleReadOnlyReconnect(walletProvider);
      return;
    }
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (context) => const TokenSwap()));
  }

  void _showWalletSettings() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (context) => const SettingsScreen()));
  }

  void _showTransactionHistorySheet() {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final transactions = walletProvider.getRecentTransactions(limit: 200);

    showAccountModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KubusRadius.xl),
        ),
      ),
      builder: (context) {
        return SafeArea(
          child: KeyboardInsetPadding(
            extraBottom: 16,
            child: Padding(
              padding: const EdgeInsets.all(KubusSpacing.md),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.75,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.settingsTransactionHistoryDialogTitle,
                            style: KubusTextStyles.sheetTitle.copyWith(
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: Icon(
                            Icons.close,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                          tooltip: l10n.commonClose,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (transactions.isEmpty)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: KubusSpacing.sm,
                          ),
                          child: EmptyStateCard(
                            icon: Icons.receipt_long,
                            title: l10n.settingsNoTransactionsTitle,
                            description: l10n.settingsNoTransactionsDescription,
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: ListView.builder(
                          itemCount: transactions.length,
                          itemBuilder: (context, index) {
                            final tx = transactions[index];
                            return WalletTransactionCard(
                              transaction: tx,
                              margin: const EdgeInsets.only(
                                bottom: KubusSpacing.sm,
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
