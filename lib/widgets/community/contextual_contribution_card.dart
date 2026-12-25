import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../models/account_verification.dart';
import '../../models/user_persona.dart';
import '../../providers/account_verification_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../screens/desktop/desktop_shell.dart';
import '../../screens/map_markers/marker_editor_screen.dart';
import '../../screens/web3/artist/artist_studio.dart';
import '../../screens/web3/institution/institution_hub.dart';
import '../../services/contextual_auth_gate.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_action_tile.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_flat_tap.dart';
import '../inline_loading.dart';

enum ContributionCardAction { join, document, artwork, exhibition, application }

/// What the contribution card offers. Authority is the server-confirmed
/// standing of the signed-in ACCOUNT (artist verification, institution
/// membership): never a persona, a wallet or a wallet-keyed review. Roles are
/// additive, so an approved artist who also belongs to an institution is
/// offered the artwork action first.
ContributionCardAction? resolveContributionCardAction({
  required bool signedIn,
  required ArtistVerificationStatus artistStatus,
  required InstitutionAccessStatus institutionAccess,
  required bool hasWallet,
  required UserPersona? persona,
  required bool streetArtEnabled,
  required bool exhibitionsEnabled,
}) {
  if (!signedIn) {
    return ContributionCardAction.join;
  }
  if (artistStatus == ArtistVerificationStatus.approved) {
    return ContributionCardAction.artwork;
  }
  if (exhibitionsEnabled &&
      institutionAccess == InstitutionAccessStatus.member) {
    return ContributionCardAction.exhibition;
  }
  if (artistStatus == ArtistVerificationStatus.pending ||
      institutionAccess == InstitutionAccessStatus.requestPending) {
    return ContributionCardAction.application;
  }
  // A persona is a preference, never publishing authority. Documenting street
  // art is the one action here that still needs a linked wallet.
  if (persona == UserPersona.lover &&
      streetArtEnabled &&
      hasWallet &&
      AppConfig.markerWritesEnabled) {
    return ContributionCardAction.document;
  }
  return null;
}

/// One contextual contribution entry. Unavailable 0.9 account-only publishing
/// is deliberately not advertised as a current capability.
class ContextualContributionCard extends StatefulWidget {
  const ContextualContributionCard({
    super.key,
    required this.returnRoute,
    bool flat = false,
    this.desktopFeed = false,
  }) : flat = flat || desktopFeed;
  final String returnRoute;

  /// The Feed's flat entry: the same words and the same action as a plain
  /// line with a link, no tile, border, radius or gradient.
  final bool flat;
  final bool desktopFeed;
  @override
  State<ContextualContributionCard> createState() =>
      _ContextualContributionCardState();
}

class _ContextualContributionCardState
    extends State<ContextualContributionCard> {
  bool _busy = false;
  bool _resumeContribution = false;
  bool _readReturnArguments = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_readReturnArguments) {
      _readReturnArguments = true;
      final arguments = ModalRoute.of(context)?.settings.arguments;
      _resumeContribution =
          arguments is Map && arguments['resumeContribution'] == 'true';
    }
  }

  ContributionCardAction? _action(BuildContext context) {
    final profile = context.read<ProfileProvider>();
    final verification = context.read<AccountVerificationProvider>();
    return resolveContributionCardAction(
      signedIn: profile.isSignedIn,
      artistStatus: verification.artistStatus,
      institutionAccess: verification.institutionAccess,
      hasWallet: (context.read<WalletProvider>().currentWalletAddress ?? '')
          .trim()
          .isNotEmpty,
      persona: profile.userPersona,
      streetArtEnabled: AppConfig.isFeatureEnabled('streetArtMarkers'),
      exhibitionsEnabled: AppConfig.isFeatureEnabled('exhibitions'),
    );
  }

  String _label(AppLocalizations l10n, ContributionCardAction action) =>
      switch (action) {
        ContributionCardAction.join => l10n.contributionJoin,
        ContributionCardAction.document => l10n.contributionDocument,
        ContributionCardAction.artwork => l10n.contributionArtwork,
        ContributionCardAction.exhibition => l10n.contributionExhibition,
        ContributionCardAction.application => l10n.contributionApplication,
      };

  Future<void> _activate() async {
    if (_busy) return;
    final action = _action(context);
    if (action == null) return;
    setState(() => _busy = true);
    var journeyStarted = false;
    try {
      final allowed = await const ContextualAuthGate().ensureAuthenticated(
        context,
        actionLabel: _label(AppLocalizations.of(context)!, action),
        returnRoute: widget.returnRoute,
        onAuthJourneyStarted: () => journeyStarted = true,
        returnArguments: action == ContributionCardAction.join
            ? const <String, String>{'resumeContribution': 'true'}
            : const <String, String>{},
        requirements: action == ContributionCardAction.document ||
                action == ContributionCardAction.join
            ? ProtectedActionRequirements.participant
            : ProtectedActionRequirements.creator,
      );
      if (!mounted) return;
      if (!allowed) {
        // The existing journey can pop back to this same route rather than
        // recreate it with completion arguments. Resume only a completed Join
        // attempt, and re-run the gate before opening any contribution form.
        _resumeContribution = action == ContributionCardAction.join &&
            journeyStarted &&
            _action(context) != null &&
            _action(context) != ContributionCardAction.join;
        return;
      }
      // Recheck after the asynchronous gate; no stale role or wallet authority.
      final current = _action(context);
      switch (current) {
        case ContributionCardAction.artwork:
          await CreatorShellNavigation.openArtworkCreatorWorkspace(context);
        case ContributionCardAction.exhibition:
          await CreatorShellNavigation.openExhibitionCreatorWorkspace(context);
        case ContributionCardAction.document:
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const MarkerEditorScreen(marker: null, isNew: true),
          ));
        case ContributionCardAction.application:
          // Open the surface whose request is waiting; an artist application
          // wins when both are, since it is the more common one.
          final verification = context.read<AccountVerificationProvider>();
          final shell = DesktopShellScope.of(context);
          final Widget screen =
              verification.artistStatus != ArtistVerificationStatus.pending &&
                      verification.institutionAccess ==
                          InstitutionAccessStatus.requestPending
                  ? InstitutionHub(embedded: shell != null)
                  : ArtistStudio(embedded: shell != null);
          if (shell != null) {
            shell.pushScreen(screen);
          } else {
            await Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => screen));
          }
        case ContributionCardAction.join:
        case null:
          break;
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ProfileProvider>();
    context.watch<AccountVerificationProvider>();
    final action = _action(context);
    if (_resumeContribution &&
        action != null &&
        action != ContributionCardAction.join &&
        ModalRoute.of(context)?.isCurrent == true) {
      _resumeContribution = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _activate();
      });
    }
    if (action == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final desktopType = widget.desktopFeed ? KubusFamilyType.of(context) : null;
    return Padding(
      padding: EdgeInsets.only(
        bottom: widget.flat && !widget.desktopFeed
            ? KubusSpace.s21
            : KubusSpacing.md,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // The flat entry is the Feed's first row, so it reads at the Feed's
        // sizes (contract 4.2: no text below 15 px) in the colour roles.
        // Its two lines are one node of their own, read before its link.
        Semantics(
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.contributionHeadline,
                  style: widget.flat
                      ? KubusTextStyles.flatListHead.copyWith(
                          color: roles.foreground,
                        )
                      : Theme.of(context).textTheme.titleMedium),
              SizedBox(
                  height: widget.desktopFeed ? KubusSpace.s8 : KubusSpacing.xs),
              Text(l10n.contributionBody,
                  style: desktopType?.body
                          .copyWith(color: roles.foregroundMuted) ??
                      (widget.flat
                          ? KubusTypography.content(
                              fontSize: 15,
                              height: 1.45,
                              color: roles.foregroundMuted,
                            )
                          : Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: roles.foregroundMuted))),
            ],
          ),
        ),
        SizedBox(height: widget.desktopFeed ? KubusSpace.s8 : KubusSpacing.sm),
        if (widget.flat)
          _FlatContributionLink(
            desktop: widget.desktopFeed,
            label: _label(l10n, action),
            loading: _busy,
            onTap: _activate,
          )
        else
          KubusActionTile(
              title: _label(l10n, action),
              icon: Icons.add,
              accent: roles.active,
              layout: KubusActionTileLayout.compact,
              loading: _busy,
              onTap: _activate),
      ]),
    );
  }
}

/// The contribution action as a plain link: an active-colour plus and label,
/// underlined, with a 48 px tap height.
class _FlatContributionLink extends StatelessWidget {
  const _FlatContributionLink({
    required this.desktop,
    required this.label,
    required this.loading,
    required this.onTap,
  });

  final bool desktop;
  final String label;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    return KubusFlatTap(
      inkKey: const ValueKey<String>('contribution_flat_link'),
      onTap: onTap,
      semanticLabel: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading)
              // The family's loading tiles, square (contract 12).
              InlineLoading.square(
                key: const ValueKey<String>('contribution_flat_loading'),
                color: roles.active,
              )
            else if (!desktop)
              Icon(Icons.add, size: 20, color: roles.active),
            if (!desktop || loading) const SizedBox(width: KubusSpacing.sm),
            Flexible(
              // "Join art.kubus": kubus bold italic, "art." regular, as
              // the family brand rule sets every visible brand name.
              child: Text.rich(
                KubusFamilyBrandText.span(
                  // Keep the plus on the same baseline and underline as the
                  // desktop label, even when the invitation wraps.
                  desktop && !loading ? '+\u00a0$label' : label,
                  style: KubusTypography.content(
                    fontSize: desktop ? 17 : 15,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: roles.active,
                  ).copyWith(
                    decoration: TextDecoration.underline,
                    decorationColor: roles.active,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
