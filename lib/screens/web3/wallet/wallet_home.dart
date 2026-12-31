import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../../widgets/common/kubus_copy.dart';
import '../../../widgets/inline_loading.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import '../../../config/config.dart';
import '../../../config/api_keys.dart';
import '../../../core/place_navigation.dart';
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
import '../../../widgets/wallet_custody_status_panel.dart';
import '../../../widgets/wallet_transaction_card.dart';
import '../../../widgets/attestation_badge_panel.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../utils/solana_network_label.dart';
import '../../../utils/token_amount_display.dart';
import '../../../utils/wallet_presentation_state.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/wallet/kubus_token_identity.dart';
import '../../../widgets/wallet/reads_wallet_editions.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../desktop/desktop_settings_screen.dart';
import '../../desktop/desktop_shell_scope.dart';
import '../../desktop/web3/desktop_connect_wallet_screen.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/utils/wallet_reconnect_action.dart';
import '../../../widgets/common/kubus_cube.dart';
import '../../../widgets/common/kubus_tap_area.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_ink_numeral.dart';
import '../../../widgets/common/kubus_sheet.dart';
import '../../../widgets/common/kubus_square_title.dart';
import '../../../widgets/common/subject_options_sheet.dart';
import '../../../widgets/common/kubus_whole_words.dart';
import '../../../widgets/profile/profile_opening_geometry.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/common/kubus_ground.dart';

class WalletHome extends StatefulWidget {
  const WalletHome({super.key});

  @override
  State<WalletHome> createState() => _WalletHomeState();
}

class _WalletHomeState extends State<WalletHome>
    with ReadsWalletEditions<WalletHome> {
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

  Future<void> _refresh(WalletProvider walletProvider) =>
      Future.wait(<Future<void>>[
        walletProvider.refreshData(),
        readEditionsAgain(),
      ]);

  Future<void> _leaveWallet() async {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    final handled = await navigator.maybePop();
    if (!handled && mounted) await openShellTab(context, 0);
  }

  Widget? _standaloneDesktopBack(AppLocalizations l10n) {
    if (DesktopShellScope.of(context) != null) return null;
    return HomeSquare(KubusGlyph.back, l10n.commonBack, _leaveWallet);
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
        final walletAddress = walletProvider.currentWalletAddress;
        final tokens = walletProvider.holdingsAreCurrent
            ? walletProvider.tokens
            : const <Token>[];
        final isLoading = walletProvider.isLoading;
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
        final knownEditions = normalizedWalletAddress.isEmpty
            ? 0
            : WalletEditionInventory.resolve(
                collectiblesProvider: collectiblesProvider,
                walletAddress: normalizedWalletAddress,
              ).length;
        // Editions that have not been read are not zero editions.
        final editionCount = normalizedWalletAddress.isEmpty
            ? null
            : knownEditions == 0 &&
                    !collectiblesProvider
                        .hasReadCollectiblesOf(normalizedWalletAddress)
                ? '–'
                : '$knownEditions';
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
          return _belowClock(_buildDesktopWalletLoading(l10n: l10n));
        }

        if (!isDesktop &&
            normalizedWalletAddress.isEmpty &&
            (isLoading || linkagePending)) {
          final type = KubusFamilyType.of(context);
          return _buildPhoneWalletPage(
            walletProvider: walletProvider,
            walletAddress: '',
            isTestNetwork: false,
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    InlineLoading(
                      width: 34,
                      height: 34,
                      tileSize: 5,
                      color: KubusFamilyColors.of(context).ink,
                    ),
                    const SizedBox(height: KubusSpace.s13),
                    Text(
                      presentationState ==
                              WalletPresentationState.accountLinkInProgress
                          ? l10n.walletSetupPhaseLinking
                          : l10n.walletHomeLoadingLabel,
                      style: type.lede,
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        // Show empty state when there is no wallet identity on this device.
        if (isAccountLinkFailed ||
            !WalletPresentationStateResolver.hasWalletIdentity(authority)) {
          final isAccountShellOnly =
              presentationState == WalletPresentationState.accountShellOnly;
          if (isDesktop) {
            return _belowClock(_buildDesktopWalletEmpty(
              title: l10n.walletHomeTitle,
              message: isAccountLinkFailed
                  ? l10n.walletSetupGenericLinkError
                  : isAccountShellOnly
                      ? l10n.walletHomeAccountShellDescription
                      : l10n.walletHomeSignedOutDescription,
              actionLabel: l10n.authConnectWalletButton,
              onAction: () {
                if (isAccountLinkFailed || !walletProvider.hasWalletIdentity) {
                  openConnectWallet(context);
                }
              },
            ));
          }
          return _buildPhoneWalletPage(
            walletProvider: walletProvider,
            walletAddress: normalizedWalletAddress,
            isTestNetwork: false,
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      isAccountLinkFailed
                          ? l10n.walletSetupGenericLinkError
                          : isAccountShellOnly
                              ? l10n.walletHomeAccountShellDescription
                              : l10n.walletHomeSignedOutDescription,
                      style: KubusFamilyType.of(context).lede,
                    ),
                    const SizedBox(height: KubusSpace.s13),
                    HomeLink(
                      l10n.authConnectWalletButton,
                      () {
                        final walletProvider = Provider.of<WalletProvider>(
                          context,
                          listen: false,
                        );
                        if (isAccountLinkFailed ||
                            !walletProvider.hasWalletIdentity) {
                          openConnectWallet(context);
                        } else {
                          ScaffoldMessenger.of(context).showKubusSnackBar(
                            SnackBar(
                              content:
                                  Text(l10n.walletHomeAlreadyConnectedToast),
                            ),
                          );
                        }
                      },
                      ink: true,
                      start: true,
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final roles = KubusColorRoles.of(context);
            final swapEnabled = AppConfig.isFeatureEnabled('tokenSwap');

            if (isDesktop) {
              return _belowClock(_buildDesktopWalletPage(
                walletAddress: walletAddress,
                walletProvider: walletProvider,
                authority: authority,
                tokens: tokens,
                editionCount: editionCount,
                transactions: recentTransactions,
                roles: roles,
                swapEnabled: swapEnabled,
              ));
            }

            return _buildPhoneWalletContent(
              walletAddress: walletAddress,
              walletProvider: walletProvider,
              authority: authority,
              tokens: tokens,
              editionCount: editionCount,
              transactions: recentTransactions,
              roles: roles,
              swapEnabled: swapEnabled,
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

    if (!walletProvider.holdingsAreCurrent) return const [];
    final current = walletProvider.getRecentTransactions(limit: 50);
    if (current.isNotEmpty ||
        (!walletProvider.isLoading &&
            !walletProvider.holdingsReadFailed &&
            walletProvider.lastError == null)) {
      _lastReadTransactions = List<WalletTransaction>.unmodifiable(current);
    }
    return _lastReadTransactions ?? current;
  }

  Widget _buildWalletMoreMenu(
    WalletProvider walletProvider,
    String walletAddress,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return HomeSquare(
      KubusGlyph.more,
      l10n.commonMore,
      () => unawaited(_openMore(walletProvider, walletAddress)),
    );
  }

  Future<void> _openMore(WalletProvider walletProvider, String walletAddress) {
    final l10n = AppLocalizations.of(context)!;
    SubjectOptionsAction option(String id, String label, VoidCallback act) =>
        SubjectOptionsAction(
          id: 'wallet-$id',
          label: label,
          onSelected: () {
            if (mounted) act();
          },
        );
    final hasWallet = walletAddress.isNotEmpty;
    return showSubjectOptionsSheet(
      context: context,
      title: l10n.walletHomeTitle,
      actions: <SubjectOptionsAction>[
        if (hasWallet)
          option(
            'balances',
            walletProvider.isBalanceVisible
                ? l10n.walletHomeHideBalancesAction
                : l10n.walletHomeShowBalancesAction,
            walletProvider.toggleBalanceVisibility,
          ),
        option('refresh', l10n.commonRefresh,
            () => unawaited(_refresh(walletProvider))),
        if (hasWallet)
          option('receive', l10n.walletHomeReceiveAction, _openReceiveScreen),
        // The page's own button connects the first one.
        if (hasWallet)
          option('connect', l10n.walletHomeConnectAnotherAction,
              () => openConnectWallet(context)),
        option('import', l10n.walletHomeImportWalletAction,
            () => openConnectWallet(context, import: true)),
        option(
          'node',
          l10n.availabilityNodeNavTitle,
          () => Navigator.of(context).pushNamed('/wallet/availability-node'),
        ),
        option('settings', l10n.settingsTitle, _showWalletSettings),
      ],
    );
  }

  Widget _buildPhoneWalletPage({
    required WalletProvider walletProvider,
    required String walletAddress,
    required bool isTestNetwork,
    required List<Widget> slivers,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return KubusPage(
      title: l10n.walletHomeTitle,
      place: KubusPlace.wallet,
      onBack: _leaveWallet,
      actions: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          _buildWalletMoreMenu(walletProvider, walletAddress),
          if (isTestNetwork)
            // Ends with the page's column, as the marks of More do.
            Padding(
              padding: const EdgeInsetsDirectional.only(end: KubusSpace.s13),
              child: Text(
                l10n.walletHomeTestNetworkLabel,
                style: KubusFamilyType.of(context).small,
              ),
            ),
        ],
      ),
      onRefresh: () => _refresh(walletProvider),
      slivers: slivers,
    );
  }

  Widget _buildPhoneWalletContent({
    required String? walletAddress,
    required WalletProvider walletProvider,
    required WalletAuthoritySnapshot authority,
    required List<Token> tokens,
    required String? editionCount,
    required List<WalletTransaction> transactions,
    required KubusColorRoles roles,
    required bool swapEnabled,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final address = walletAddress?.trim() ?? '';
    final network = walletProvider.currentSolanaNetwork.trim();
    final isTestNetwork = isSolanaTestNetwork(network);
    final items = _walletActionItems(
      l10n,
      walletProvider,
      authority,
      swapEnabled,
    );

    return _buildPhoneWalletPage(
      walletProvider: walletProvider,
      walletAddress: address,
      isTestNetwork: isTestNetwork,
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final balanceVisible = walletProvider.isBalanceVisible;
              final kub8Balance = !balanceVisible
                  ? '••••'
                  : tokens.isEmpty
                      ? '–'
                      : _getKub8Balance();
              final solBalance = !balanceVisible
                  ? '••••'
                  : tokens.isEmpty
                      ? '–'
                      : _getSolBalance();
              final editionAmount = balanceVisible ? editionCount : '••••';

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (authority.recoveryNeeded) ...<Widget>[
                    _buildWalletRecoveryNotice(roles),
                    const SizedBox(height: KubusSpace.s34),
                  ],
                  // Send, Receive and Editions are on the first screen, above
                  // the island; the other holdings follow them.
                  _buildWalletBalanceSummary(
                    kub8Balance: kub8Balance,
                    solBalance: solBalance,
                    editionAmount: editionAmount,
                    mainWidth: width,
                    scale: 1,
                    roles: roles,
                    numeralSizes: const <double>[89, 72, 55, 44, 34],
                    amountStartGap: KubusSpace.s21,
                    ruleHeight: 1,
                    between: _buildPhoneActionStair(items),
                  ),
                  const SizedBox(height: KubusSpace.s55),
                  _buildSafetyColumn(
                    authority: authority,
                    walletProvider: walletProvider,
                    roles: roles,
                    scale: 1,
                    showRecoveryNotice: false,
                  ),
                  const SizedBox(height: KubusSpace.s55),
                  _buildLatelyColumn(
                    walletProvider: walletProvider,
                    transactions: transactions,
                    roles: roles,
                    scale: 1,
                  ),
                  const SizedBox(height: KubusSpace.s55),
                  ..._buildBelow(
                    walletAddress: address,
                    walletProvider: walletProvider,
                    authority: authority,
                    tokens: tokens,
                    roles: roles,
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  List<KubusCubeItem> _walletActionItems(
    AppLocalizations l10n,
    WalletProvider walletProvider,
    WalletAuthoritySnapshot authority,
    bool swapEnabled,
  ) =>
      <KubusCubeItem>[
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

  Widget _buildPhoneActionStair(List<KubusCubeItem> items) {
    final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
    if (scale > 1.3) {
      return Column(
        key: const Key('wallet_home_action_rows'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final item in items)
            HomeLink(
              key: Key('wallet_home_action_row_${item.id}'),
              item.label,
              item.onPressed ?? _inertRowPress,
              icon: item.glyph,
              start: true,
            ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final steps = KubusStairSteps.fit(
          grid: KubusGrid.of(context),
          width: constraints.maxWidth,
          count: items.length,
          columnWidth: 48 * math.sqrt(3),
          step: 88,
        );
        final edge = KubusCube.edgeFor(steps.column);
        final labelStyle =
            KubusCube.labelStyle(KubusFamilyColors.of(context).ink);
        final textScaler = MediaQuery.textScalerOf(context);
        var height = 0.0;
        for (final (index, item) in items.indexed) {
          final label = TextPainter(
            text: TextSpan(text: item.label, style: labelStyle),
            textDirection: Directionality.of(context),
            textScaler: textScaler,
            maxLines: 2,
          )..layout(maxWidth: steps.column + 2 * KubusCube.labelOverhang);
          height = math.max(
            height,
            steps.rise * index + 2 * edge + KubusSpace.s13 + label.height,
          );
          label.dispose();
        }

        return SizedBox(
          key: const Key('wallet_home_action_stair'),
          width: constraints.maxWidth,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              for (final (index, item) in items.indexed)
                Positioned(
                  // The label may be wider than its cube; the cube stands on
                  // the step.
                  left: steps.x(index) - KubusCube.labelOverhang,
                  top: steps.rise * index,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      KubusCube(
                        item: KubusCubeItem.place(
                          id: item.id,
                          label: item.label,
                          semanticLabel: item.semanticLabel,
                          glyph: item.glyph!,
                          onPressed: item.onPressed ?? _inertRowPress,
                          isNew: item.isNew,
                          current: item.current,
                          showLabel: false,
                          drop: item.drop,
                          onDropped: item.onDropped,
                          labelReach: item.labelReach,
                        ),
                        width: steps.column,
                        slant: KubusSlant.falling,
                      ),
                      // The words open the same page as their cube.
                      ExcludeSemantics(
                        child: KubusTapArea(
                          onTap: item.onPressed,
                          behavior: HitTestBehavior.opaque,
                          child: Container(
                            width: steps.column + 2 * KubusCube.labelOverhang,
                            padding: const EdgeInsets.only(top: KubusSpace.s13),
                            child: Text(
                              item.label,
                              style: labelStyle,
                              textAlign: TextAlign.center,
                              textScaler: textScaler,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWalletRecoveryNotice(KubusColorRoles roles) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    // On one line while both fit; else the action starts its own.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: KubusSpace.s13,
      children: <Widget>[
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            KubusIcon(
              KubusGlyph.warning,
              key: const Key('wallet_home_recovery_warning'),
              color: roles.warningAction,
            ),
            const SizedBox(width: KubusSpace.s13),
            Flexible(
              child: Text(
                l10n.walletSessionStateRecoveryNeeded,
                style: type.body.copyWith(color: roles.foreground),
              ),
            ),
          ],
        ),
        HomeLink(
          l10n.walletHomeSecureWalletAction,
          _openBackupProtection,
          start: true,
        ),
      ],
    );
  }

  /// What the drawing leaves for further down: every token, the facts about
  /// this wallet, and its badges.
  List<Widget> _buildBelow({
    required String walletAddress,
    required WalletProvider walletProvider,
    required WalletAuthoritySnapshot authority,
    required List<Token> tokens,
    required KubusColorRoles roles,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final network = walletProvider.currentSolanaNetwork.trim();
    final readOnly = walletProvider.isReadOnlySession;
    return <Widget>[
      // Balances that did not load are said once, under "Lately", with Retry.
      if (!walletProvider.holdingsDidNotLoad) ...<Widget>[
        _buildTokensSection(tokens, walletProvider, roles),
        const SizedBox(height: KubusSpace.s55),
      ],
      HomeHeading(l10n.commonDetails),
      const SizedBox(height: KubusSpace.s8),
      _buildRule(roles, height: 1),
      if (walletAddress.isNotEmpty)
        WalletStatusRow(
          label: l10n.walletSecurityWalletAddressLabel,
          value: _shortenAddress(walletAddress),
          spoken: l10n.walletAddressSemantic(walletAddress),
          ruled: true,
          trailing: IconButton(
            tooltip: l10n.walletCopyAddressTooltip,
            alignment: AlignmentDirectional.centerEnd,
            padding: EdgeInsets.zero,
            onPressed: _copyAddress,
            icon: const KubusIcon(KubusGlyph.copy),
          ),
        ),
      if (network.isNotEmpty)
        WalletStatusRow(
          label: l10n.walletNetworkLabel,
          // The same words the head of the page says.
          value: solanaNetworkLabel(l10n, network),
          ruled: true,
        ),
      WalletCustodyStatusPanel(
        authority: authority,
        summary: true,
        hasOtherInkAction: true,
        // Reconnect, above, restores it as well.
        onRestoreSigner:
            readOnly ? null : () => _handleReadOnlyReconnect(walletProvider),
        onConnectExternalWallet: () =>
            openConnectWallet(context, external: true),
        notice: readOnly
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(l10n.walletReadOnlyStatus, style: type.rowTitle),
                  const SizedBox(height: KubusSpace.s8),
                  Text(
                    l10n.walletReconnectManualRequiredToast,
                    style: type.body,
                  ),
                  HomeLink(
                    l10n.commonReconnect,
                    () => _handleReadOnlyReconnect(walletProvider),
                    start: true,
                  ),
                ],
              )
            : null,
      ),
      const SizedBox(height: KubusSpace.s55),
      AttestationBadgePanel(
        title: l10n.walletBadgesVerificationTitle,
        subtitle: l10n.walletBadgesVerificationSubtitle,
      ),
    ];
  }

  /// The wide pages are drawn from the window's top edge. Where a tablet has
  /// its clock there, they start and scroll away below it.
  Widget _belowClock(Widget page) => KubusGround(
        child: SafeArea(left: false, right: false, bottom: false, child: page),
      );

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
              if (_standaloneDesktopBack(l10n) case final back?)
                Positioned(left: 28, top: 22, child: back),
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
                  if (_standaloneDesktopBack(l10n) case final back?)
                    Positioned(left: 28, top: 22, child: back),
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
    required String? walletAddress,
    required WalletProvider walletProvider,
    required WalletAuthoritySnapshot authority,
    required List<Token> tokens,
    required String? editionCount,
    required List<WalletTransaction> transactions,
    required KubusColorRoles roles,
    required bool swapEnabled,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final address = walletAddress?.trim() ?? '';
    final network = walletProvider.currentSolanaNetwork.trim();
    final isTestNetwork = isSolanaTestNetwork(network);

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
                : _getKub8Balance();
        final solBalance = !walletProvider.isBalanceVisible
            ? '••••'
            : tokens.isEmpty
                ? '–'
                : _getSolBalance();
        final editionAmount =
            walletProvider.isBalanceVisible ? editionCount : '••••';
        final items =
            _walletActionItems(l10n, walletProvider, authority, swapEnabled);
        // A long word reaches past the content's edge: the balance then
        // starts after it instead of under it.
        final word = KubusSquareTitle.rampOf(
          context,
          l10n.walletHomeTitle,
          slant: KubusSlant.rising,
          room: double.infinity,
        );
        final headInset = math.max(
          0.0,
          geometry.plateLeft +
              (word?.width ?? 0) +
              KubusSpace.s21 -
              geometry.contentLeft,
        );
        // Two rows of the same two columns, at the drawing's heights; with
        // large text a row grows and the next one follows it.
        Widget row(double top, Widget main, Widget side, {double? sideTop}) =>
            Padding(
              padding: EdgeInsets.only(
                left: offset + geometry.contentLeft,
                bottom: KubusSpace.s21 * scale,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Padding(
                    padding: EdgeInsets.only(top: top),
                    child: SizedBox(width: mainWidth, child: main),
                  ),
                  SizedBox(
                    width:
                        geometry.personLeft - geometry.contentLeft - mainWidth,
                  ),
                  Padding(
                    padding: EdgeInsets.only(top: sideTop ?? top),
                    child: SizedBox(width: sideWidth, child: side),
                  ),
                ],
              ),
            );
        final columns = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: 430 * scale),
              child: row(
                72 * scale,
                _buildWalletBalanceSummary(
                  kub8Balance: kub8Balance,
                  solBalance: solBalance,
                  editionAmount: editionAmount,
                  mainWidth: mainWidth,
                  scale: scale,
                  roles: roles,
                  headInset: headInset,
                ),
                _buildSafetyColumn(
                  authority: authority,
                  walletProvider: walletProvider,
                  roles: roles,
                  scale: scale,
                ),
                sideTop: 82 * scale,
              ),
            ),
            row(
              0,
              SizedBox(
                key: const Key('wallet_home_action_stair'),
                child: KubusCubeStair(
                  items: items,
                  slant: KubusSlant.falling,
                  columnWidth: 114 * scale,
                  step: 122 * scale,
                ),
              ),
              _buildLatelyColumn(
                walletProvider: walletProvider,
                transactions: transactions,
                roles: roles,
                scale: scale,
              ),
            ),
          ],
        );
        final belowDrawing = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ..._buildBelow(
              walletAddress: address,
              walletProvider: walletProvider,
              authority: authority,
              tokens: tokens,
              roles: roles,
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
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: 835 * scale),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        columns,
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
                        if (_standaloneDesktopBack(l10n) case final back?)
                          Positioned(left: 28, top: 22, child: back),
                        if (isTestNetwork)
                          Positioned(
                            right: offset + 40 * scale + 48 + KubusSpace.s13,
                            top: 34 * scale,
                            // On the middle of the square beside it; large
                            // text needs that room over the lines below.
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                  minHeight: MediaQuery.textScalerOf(context)
                                              .scale(1) >
                                          1.3
                                      ? 0
                                      : 48),
                              child: Align(
                                widthFactor: 1,
                                heightFactor: 1,
                                child: Text(
                                  l10n.walletHomeTestNetworkLabel,
                                  style: KubusFamilyType.of(context).small,
                                ),
                              ),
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

  Widget _buildWalletBalanceSummary({
    required String kub8Balance,
    required String solBalance,
    required String? editionAmount,
    required double mainWidth,
    required double scale,
    required KubusColorRoles roles,
    List<double>? numeralSizes,
    double? amountStartGap,
    double ruleHeight = 2,
    double headInset = 0,
    Widget? between,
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
        Padding(
          padding: EdgeInsetsDirectional.only(start: headInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'KUB8',
                key: const Key('wallet_home_kub8_label'),
                style: labelStyle,
              ),
              SizedBox(height: 8 * scale),
              _buildWalletBalanceNumeral(
                kub8Balance,
                math.max(0, mainWidth - headInset),
                scale,
                roles,
                candidates: numeralSizes,
              ),
            ],
          ),
        ),
        SizedBox(height: amountStartGap ?? 21 * scale),
        if (between != null) ...<Widget>[
          between,
          const SizedBox(height: KubusSpace.s34),
        ],
        _buildRule(roles, height: ruleHeight),
        _buildDesktopAmountRow(
          title: 'SOL',
          amount: solBalance,
          scale: scale,
          roles: roles,
        ),
        _buildRule(roles, height: ruleHeight),
        _buildDesktopAmountRow(
          title: l10n.walletHomeDigitalEditionsLabel,
          amount: editionAmount,
          scale: scale,
          roles: roles,
        ),
      ],
    );
  }

  Widget _buildWalletBalanceNumeral(
    String value,
    double width,
    double scale,
    KubusColorRoles roles, {
    List<double>? candidates,
  }) {
    final type = KubusFamilyType.of(context);
    TextStyle styleFor(double size) => type.numeral.copyWith(
          color: roles.foreground,
          fontSize: size,
          height: 1,
          fontWeight: FontWeight.w200,
          letterSpacing: -0.03 * size,
        );
    final sizes = candidates ??
        <double>[
          144 * scale,
          120 * scale,
          96 * scale,
          72 * scale,
          48 * scale,
          32,
        ];
    var selected = sizes.last;
    final scaler = MediaQuery.textScalerOf(context);
    for (final size in sizes) {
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
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      label: l10n.walletBalanceAmountSemantic(
          l10n.walletKub8BalanceLabel, value, 'KUB8'),
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: KubusInkNumeral(
            value,
            key: const Key('wallet_home_kub8_balance'),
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

  Widget _buildRule(KubusColorRoles roles, {double height = 2}) => Container(
        height: height,
        color: roles.rule,
      );

  Widget _buildSafetyColumn({
    required WalletAuthoritySnapshot authority,
    required WalletProvider walletProvider,
    required KubusColorRoles roles,
    required double scale,
    bool showRecoveryNotice = true,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final signingValue = authority.canTransact
        ? authority.signerSource == WalletSignerSource.external
            ? l10n.walletSecuritySignerExternalReadyValue
            : l10n.walletHomeSafetySignYes
        : authority.canRestoreFromEncryptedBackup
            ? l10n.walletSecuritySignerRestoreAvailableValue
            // The warning above already says what is needed.
            : authority.recoveryNeeded
                ? l10n.walletHomeSafetySignNotYet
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
        if (authority.recoveryNeeded && showRecoveryNotice) ...<Widget>[
          _buildWalletRecoveryNotice(roles),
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
          onPressed: _openBackupProtection,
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
    // With large text the value stands under its name, whole.
    final under = kubusLargeText(context);
    final entry = HomeEntry(
      title,
      onPressed ?? _inertRowPress,
      id: 'wallet_home_safety_$id',
      detail: under ? value : null,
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
              if (!under) ...<Widget>[
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: type.smallStrong.copyWith(color: roles.foreground),
                  ),
                ),
                const SizedBox(width: KubusSpace.s8),
              ],
              if (done)
                KubusIcon(
                  KubusGlyph.check,
                  key: Key('wallet_home_security_${id}_check'),
                )
              else if (onPressed != null)
                const KubusIcon(KubusGlyph.chevron, size: 16, quarterTurns: 3),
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
    final hasError =
        walletProvider.holdingsReadFailed || walletProvider.lastError != null;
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
              retry: () => unawaited(_refresh(walletProvider)),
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
    final status = switch (transaction.status) {
      TransactionStatus.failed => (
          l10n.walletTransactionStatusFailed,
          roles.negativeAction
        ),
      TransactionStatus.pending => (
          l10n.walletTransactionStatusPending,
          roles.warningAction
        ),
      TransactionStatus.submitted => (
          l10n.walletTransactionStatusSubmitted,
          roles.statBlue
        ),
      _ => null,
    };
    final age = DateTime.now().difference(transaction.timestamp).inMinutes;
    final time = age >= 1440
        ? l10n.walletHomeTimeAgoDays(age ~/ 1440)
        : age >= 60
            ? l10n.walletHomeTimeAgoHours(age ~/ 60)
            : l10n.walletHomeTimeAgoMinutes(age < 0 ? 0 : age);
    final amount = transaction.token.trim().isEmpty ||
            (transaction.type == TransactionType.swap &&
                transaction.swapToToken != null &&
                transaction.swapToAmount != null)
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
                      Text(
                        walletTransactionTitle(l10n, transaction),
                        style: type.rowTitle,
                      ),
                      if (status != null)
                        Text(status.$1,
                            style: type.small.copyWith(color: status.$2)),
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

  String _balanceText(Token? token, {int places = 4}) => token == null
      ? '0'
      : formatTokenAmount(
          token.balance,
          decimals: token.decimals,
          places: places,
        );

  String _getKub8Balance() {
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    // KUB8 is identified by its canonical mint. A token that merely calls itself "KUB8" is a
    // different token and must never be counted here.
    return _balanceText(
      walletProvider.getTokenByMint(ApiKeys.kub8MintAddress),
      places: 2,
    );
  }

  String _getSolBalance() {
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final solTokens = walletProvider.tokens.where(
      (token) => KubusTokenIdentity.isCanonicalSol(token.contractAddress),
    );
    return _balanceText(solTokens.isEmpty ? null : solTokens.first);
  }

  String _shortenAddress(String address) {
    if (address.length <= 10) return address;
    return '${address.substring(0, 6)}...${address.substring(address.length - 4)}';
  }

  Future<void> _copyAddress() async {
    final address = context.read<WalletProvider>().currentWalletAddress?.trim();
    if (address == null || address.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (!await copyOrShow(context, address)) return;
    if (!mounted) return;
    messenger.showKubusSnackBar(SnackBar(
      content: Text(l10n.walletHomeAddressCopiedToast),
      duration: const Duration(seconds: 2),
    ));
  }

  /// The wallet's holdings, every token including KUB8 and SOL. It is its
  /// own section, not part of the balance hero: the hero summarises the
  /// principal balances, this lists what the wallet holds.
  Widget _buildTokensSection(
    List<Token> tokens,
    WalletProvider walletProvider,
    KubusColorRoles roles,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final loading = !walletProvider.holdingsAreCurrent ||
        (tokens.isEmpty && walletProvider.holdingsArePending);
    return Column(
      key: const ValueKey<String>('wallet_tokens_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        HomeHeading(l10n.walletHomeYourTokensTitle),
        const SizedBox(height: KubusSpace.s8),
        _buildRule(roles, height: 1),
        if (loading || tokens.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
            child: HomeMessage(
              loading ? l10n.commonLoading : l10n.walletHomeNoTokensDescription,
            ),
          )
        else
          for (final token in tokens)
            _buildTokenRow(token, walletProvider, roles),
      ],
    );
  }

  Widget _buildTokenRow(
    Token token,
    WalletProvider walletProvider,
    KubusColorRoles roles,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final mint = token.contractAddress.trim();
    // Any token can call itself KUB8. The address decides, so a token that is
    // not one of the two known ones shows its own.
    final known = KubusTokenIdentity.isCanonicalKub8(mint) ||
        KubusTokenIdentity.isCanonicalSol(mint);
    final balance =
        walletProvider.isBalanceVisible ? _balanceText(token) : '••••';
    final symbol = token.symbol.toUpperCase();
    final small = known ? symbol : '$symbol · ${_shortenAddress(mint)}';
    return Semantics(
      container: true,
      label: '${l10n.walletBalanceAmountSemantic(token.name, balance, symbol)}'
          '${known ? '' : ', $mint'}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: roles.rule)),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    token.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.body.copyWith(color: roles.foreground),
                  ),
                  Text(
                    small,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.small,
                  ),
                ],
              ),
            ),
            const SizedBox(width: KubusSpace.s13),
            // A balance is never ellipsised: a number wider than its share
            // scales down, and the token's name gives way first.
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
                      style: type.body.copyWith(
                        color: roles.foreground,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                  // A figure in money only when a real price source backs it;
                  // the balance above is always real.
                  if (walletProvider.hasFiatValuation &&
                      walletProvider.isBalanceVisible)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '\$${token.value.toStringAsFixed(2)}',
                        maxLines: 1,
                        softWrap: false,
                        style: type.small,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openBackupProtection() {
    unawaited(openWalletBackupProtection(context));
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
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.pushScreen(const DesktopSettingsScreen(embeddedInShell: true));
      return;
    }
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (context) => const SettingsScreen()));
  }

  void _showTransactionHistorySheet() {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    if (!walletProvider.holdingsAreCurrent) return;

    showKubusSheet<void>(
      context: context,
      title: l10n.settingsTransactionHistoryDialogTitle,
      builder: (_) => ListenableBuilder(
        listenable: walletProvider,
        builder: (context, _) {
          final transactions = walletProvider.holdingsAreCurrent
              ? walletProvider.getRecentTransactions(limit: 200)
              : const <WalletTransaction>[];
          final failed = walletProvider.holdingsReadFailed ||
              walletProvider.lastError != null;
          if (transactions.isEmpty) {
            // A list that could not be read is not an empty one.
            if (walletProvider.isLoading) {
              return HomeMessage(l10n.commonLoading);
            }
            if (failed) {
              return HomeMessage(
                l10n.commonDidNotLoad,
                retry: () => unawaited(_refresh(walletProvider)),
              );
            }
            return HomeMessage(l10n.settingsNoTransactionsDescription);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final transaction in transactions)
                WalletTransactionCard(
                  transaction: transaction,
                  margin: EdgeInsets.zero,
                ),
            ],
          );
        },
      ),
    );
  }
}
