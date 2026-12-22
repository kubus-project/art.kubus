import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../config/config.dart';
import '../../../models/institution.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/public_entity_takeover_provider.dart';
import '../../../providers/institution_provider.dart';
import '../../../providers/profile_package_controller.dart';
import '../../../services/backend_api_service.dart';
import '../../../services/account_cache_store.dart';
import '../../../services/account_identity.dart';
import '../../../services/contextual_auth_gate.dart';
import '../../../services/share/share_types.dart';
import '../../../services/telemetry/telemetry_service.dart';
import '../../desktop/desktop_shell_scope.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/institution_navigation.dart';
import '../../../utils/media_url_resolver.dart';
import '../../../utils/map_coordinate_rules.dart';
import '../../../utils/map_navigation.dart';
import '../../../utils/user_profile_navigation.dart';
import '../../../widgets/avatar_widget.dart';
import '../../../widgets/institution/institution_logo_mark.dart';
import '../../../widgets/institution/institution_save_button.dart';
import '../../../widgets/institution/institution_follow_button.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/detail/profile_relationship_actions.dart';
import '../../../widgets/detail/public_link_blocks.dart';
import '../../../widgets/kubus_snackbar.dart';
import '../../../widgets/profile/profile_identity_hero.dart';
import '../../../widgets/empty_state_card.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/public_entity_takeover_ready.dart';
import '../../../widgets/navigation/kubus_phone_detail_frame.dart';
import '../../../widgets/navigation/kubus_place.dart';
import 'institution_claim_sheet.dart';
import 'institution_exhibitions.dart';
import 'institution_programme.dart';
import '../../../providers/activation_prompt_provider.dart';

/// Minimum touch target of the photo-credit affordance.
const double _creditButtonSize = 44;

/// Reading width for the text column. The cover stays full width.
const double _readingWidth = 720;

class InstitutionDetailScreen extends StatefulWidget with DesktopPageHead {
  const InstitutionDetailScreen({
    super.key,
    required this.institutionId,
    this.embedded = false,
  });

  final String institutionId;
  final bool embedded;

  @override
  State<InstitutionDetailScreen> createState() =>
      _InstitutionDetailScreenState();
}

class _InstitutionDetailScreenState extends State<InstitutionDetailScreen> {
  final BackendApiService _api = BackendApiService();

  Institution? _institution;
  bool _loading = true;
  String? _error;

  /// Follow state of the explicitly verified account. Null until the status
  /// answers; it is only ever read for a verified link with an account UUID.
  bool? _accountIsFollowing;
  bool _accountFollowInFlight = false;
  bool _accountFollowPending = false;

  /// Reads left to confirm a follow that was sent but whose state could not be
  /// read back. Reloading the page starts again.
  static const List<Duration> _followConfirmDelays = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 8),
    Duration(seconds: 30),
  ];
  Timer? _followConfirmRetry;
  VoidCallback? _stopAccountFollowWatch;
  int _accountFollowRevision = 0;
  AccountCacheScope? _accountFollowViewer = AccountCacheScope.capture();

  /// True while the signed-in account has an undecided claim request on this
  /// profile; the claim action is then replaced by a status notice.
  bool _claimOpen = false;

  /// Whether the backend accepts claim requests right now; null until the
  /// probe answers. The claim action is only offered on a definite yes, so a
  /// switched-off feature never shows a button that leads to a dead end.
  bool? _claimsAvailable;

  /// Bumped when this screen learns the claim state itself (a request was
  /// just sent). A claim list that was requested earlier must not overwrite it.
  int _claimEpoch = 0;

  /// Anchors the image credits footer; the photo-credit buttons scroll to it.
  final GlobalKey _creditsFooterKey = GlobalKey();

  /// Small info button over an image: a translucent circle inside a 44 dp hit
  /// area that scrolls to the image credits.
  Widget _buildCreditButton(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final label = l10n.institutionDetailPhotoCreditsAction;
    return IconButton(
      tooltip: label,
      onPressed: _scrollToCredits,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(
        width: _creditButtonSize,
        height: _creditButtonSize,
      ),
      icon: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheme.scrim.withValues(alpha: 0.5),
        ),
        child: const SizedBox.square(
          dimension: 28,
          child: KubusIcon(KubusGlyph.info, size: 16, color: Colors.white),
        ),
      ),
    );
  }

  void _scrollToCredits() {
    final targetContext = _creditsFooterKey.currentContext;
    if (targetContext == null) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(targetContext);
    unawaited(
      Scrollable.ensureVisible(
        targetContext,
        alignment: 1.0,
        duration:
            reduceMotion ? Duration.zero : const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(_clearAccountFollowForIdentityChange);
    AccountIdentity.addSessionStartListener(
      _refreshAccountFollowForCurrentSession,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadInstitution();
      unawaited(
        TelemetryService().trackInstitutionViewed(widget.institutionId),
      );
      if (!mounted) return;
      ActivationPromptProvider.recordEntityViewFor(context);
    });
  }

  @override
  void dispose() {
    _stopAccountFollowWatch?.call();
    _followConfirmRetry?.cancel();
    AccountIdentity.removeListener(_clearAccountFollowForIdentityChange);
    AccountIdentity.removeSessionStartListener(
      _refreshAccountFollowForCurrentSession,
    );
    super.dispose();
  }

  void _clearAccountFollowForIdentityChange() {
    if (!mounted) return;
    _stopAccountFollowWatch?.call();
    _stopAccountFollowWatch = null;
    _followConfirmRetry?.cancel();
    _accountFollowRevision++;
    // A pending switch can be superseded before the cache generation changes.
    // The returning viewer then needs a fresh read of their cleared status.
    if (_api.hasPendingAccountSwitch) _accountFollowViewer = null;
    if (_accountIsFollowing != null ||
        _accountFollowInFlight ||
        _accountFollowPending) {
      setState(() {
        _accountIsFollowing = null;
        _accountFollowInFlight = false;
        _accountFollowPending = false;
      });
    }
    scheduleMicrotask(_refreshAccountFollowForCurrentSession);
  }

  void _refreshAccountFollowForCurrentSession() {
    if (!mounted) {
      return;
    }
    final scope = AccountCacheScope.capture();
    if (scope.account.isEmpty || _api.hasPendingAccountSwitch) return;
    // A plain invalidation with no switch must leave the relation cleared.
    if (_accountFollowViewer?.isCurrent == true) return;
    _accountFollowViewer = scope;
    final accountUserId = _institution?.verifiedAccountProfile?.userId;
    if (accountUserId != null) {
      _watchAccountFollow(accountUserId);
      unawaited(_refreshAccountFollowState(accountUserId));
    }
  }

  Future<void> _loadInstitution() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final provider = context.read<InstitutionProvider>();
      Institution? institution = provider.getInstitutionById(
        widget.institutionId,
      );
      if (institution == null) {
        await provider.refreshData();
        if (!mounted) return;
        institution ??= provider.getInstitutionById(widget.institutionId);
      }

      if (institution == null) {
        final rawInstitution = await _api.getInstitution(widget.institutionId);
        if (!mounted) return;
        // A null is the API's own 404 (contract 7.5). A record the server
        // returned that this build cannot read throws here, so it settles as a
        // failed load with Retry, never as a missing institution.
        if (rawInstitution != null) {
          institution = Institution.fromJson(rawInstitution);
        }
      }

      if (!mounted) return;
      final linkedUserId = institution?.verifiedAccountProfile?.userId;
      if (linkedUserId != _institution?.verifiedAccountProfile?.userId) {
        _stopAccountFollowWatch?.call();
        _stopAccountFollowWatch = null;
        _followConfirmRetry?.cancel();
        _accountFollowRevision++;
        _accountIsFollowing = null;
        _accountFollowInFlight = false;
        _accountFollowPending = false;
      }
      setState(() {
        _institution = institution;
        _loading = false;
      });
      if (linkedUserId != null) {
        _watchAccountFollow(linkedUserId);
        unawaited(_refreshAccountFollowState(linkedUserId));
      }
      if (institution != null) {
        unawaited(_refreshClaimAvailability(institution));
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  /// Learns whether claim requests are open, then (for a signed-in account)
  /// whether this account already has one. Only imported, unclaimed listings
  /// can be claimed, so nothing is asked for any other profile.
  Future<void> _refreshClaimAvailability(Institution institution) async {
    // Each load starts without claim state, so an earlier read (possibly for
    // another account) cannot keep the claim action hidden or shown.
    if (mounted) {
      setState(() {
        _claimsAvailable = null;
        _claimOpen = false;
      });
    }
    if (!institution.isImportedUnclaimed) return;
    final available = await _api.institutionClaimsAvailable();
    if (!mounted) return;
    setState(() => _claimsAvailable = available);
    if (available == true) await _refreshOwnClaimState(institution);
  }

  /// Whether the signed-in account already asked to claim [institution].
  /// Signed-out visitors and any failure leave the claim action available.
  Future<void> _refreshOwnClaimState(Institution institution) async {
    if (!institution.isImportedUnclaimed) return;
    // Credential fact gating a network read; not identity display.
    if ((_api.getAuthToken() ?? '').trim().isEmpty) return;
    final epoch = _claimEpoch;
    // The read belongs to the account that was signed in when it started. A
    // sign-out or switch while it is in flight makes the answer another
    // account's, so it is dropped.
    final sessionEpoch = _api.authSessionEpoch;
    try {
      final claims = await _api.getMyInstitutionClaims();
      // A request sent while this read was in flight is newer than the read.
      if (!mounted ||
          epoch != _claimEpoch ||
          sessionEpoch != _api.authSessionEpoch) {
        return;
      }
      final id = institution.id.toLowerCase();
      final open = claims.any(
        (claim) => claim.isOpen && claim.institutionId == id,
      );
      if (open != _claimOpen) setState(() => _claimOpen = open);
    } catch (_) {
      // The claim action stays available; the backend refuses a duplicate.
    }
  }

  Future<void> _startClaim(Institution institution) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.institutionClaimAuthAction,
      returnRoute: '/main',
      targetLabel: institution.name,
      sourceScreen: 'institution_detail',
    );
    if (!authenticated || !mounted) return;

    final result = await showInstitutionClaimSheet(
      context,
      institution: institution,
    );
    if (!mounted || result == null) return;
    setState(() {
      _claimEpoch++;
      _claimOpen = true;
    });
    messenger.showKubusSnackBar(
      SnackBar(
        content: Text(
          result == InstitutionClaimSheetResult.submitted
              ? l10n.institutionClaimSubmittedToast
              : l10n.institutionClaimAlreadyOpenToast,
        ),
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildClaimButton(AppLocalizations l10n, Institution institution) {
    void claim() => unawaited(_startClaim(institution));
    // The wrapper replaces the button's own semantics (a longer, clearer label),
    // so it must carry the tap action itself or assistive technology would
    // announce a button it cannot activate.
    return Semantics(
      container: true,
      button: true,
      enabled: true,
      focusable: true,
      label: l10n.institutionClaimButtonSemantics,
      onTap: claim,
      excludeSemantics: true,
      child: FilledButton.icon(
        key: const ValueKey('institution-claim-button'),
        onPressed: claim,
        icon: const KubusIcon(KubusGlyph.verified),
        label: Text(
          l10n.institutionClaimButton,
          style: KubusFamilyType.of(context)
              .control
              .copyWith(color: Theme.of(context).colorScheme.onPrimary),
        ),
      ),
    );
  }

  /// Website, booking, licence and source links only (not directions).
  void _openExternal(Uri uri) {
    unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
  }

  void _openInstitutionOnMap(Institution institution) {
    final position = LatLng(institution.latitude, institution.longitude);
    if (!isValidMapCoordinate(position)) return;
    MapNavigation.open(
      context,
      center: position,
      zoom: 16,
      initialSubjectId: institution.id,
      initialSubjectType: 'institution',
      initialTargetLabel: institution.name,
    );
  }

  void _watchAccountFollow(String accountUserId) {
    _stopAccountFollowWatch?.call();
    _followConfirmRetry?.cancel();
    _stopAccountFollowWatch = ProfilePackageController.watchAccountFollowQueue(
      accountUserId: accountUserId,
      scope: AccountCacheScope.capture(),
      onChange: (queued) {
        if (!mounted || _accountFollowInFlight) return;
        if (queued) {
          _followConfirmRetry?.cancel();
          if (_accountFollowPending) _accountFollowRevision++;
          setState(() => _accountFollowPending = true);
        } else if (_accountFollowPending) {
          unawaited(_refreshAccountFollowState(accountUserId, drained: true));
        }
      },
    );
  }

  Future<void> _refreshAccountFollowState(
    String accountUserId, {
    bool drained = false,
    int attempt = 0,
  }) async {
    _followConfirmRetry?.cancel();
    final scope = AccountCacheScope.capture();
    final revision = ++_accountFollowRevision;
    final following = await ProfilePackageController.fetchAccountFollowState(
      accountUserId,
    );
    if (!mounted ||
        !scope.isCurrent ||
        revision != _accountFollowRevision ||
        _accountFollowInFlight) {
      return;
    }
    setState(() {
      if (following != null) {
        _accountIsFollowing = following;
        // A queued follow that is gone from the queue was sent; only the
        // server's own answer may unlock the button again.
        if (drained) _accountFollowPending = false;
      }
    });
    if (drained && following == null && attempt < _followConfirmDelays.length) {
      _followConfirmRetry = Timer(_followConfirmDelays[attempt], () {
        if (!mounted || !scope.isCurrent || !_accountFollowPending) return;
        unawaited(
          _refreshAccountFollowState(
            accountUserId,
            drained: true,
            attempt: attempt + 1,
          ),
        );
      });
    }
  }

  /// Follow / unfollow the verified account by its users.id, through the same
  /// account-id endpoints and reconciliation the user profile uses. A signed-out
  /// visitor gets the account gate and a follow intent keyed by the account id;
  /// the executor replays that intent through the account-id route.
  Future<void> _toggleAccountFollow({
    required String accountUserId,
    required String accountName,
  }) async {
    if (_accountFollowInFlight || _accountFollowPending) return;
    final actionRevision = ++_accountFollowRevision;
    final scope = AccountCacheScope.capture();
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final theme = Theme.of(context);
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonFollow.toLowerCase(),
      returnRoute: '/main',
      actionType: PendingActionType.follow,
      targetType: PendingActionTargetType.user,
      targetId: accountUserId,
      targetLabel: accountName,
      sourceScreen: 'institution_detail',
    );
    if (!authenticated ||
        !mounted ||
        !scope.isCurrent ||
        actionRevision != _accountFollowRevision ||
        _accountFollowPending) {
      return;
    }

    final requestedIsFollowing = !(_accountIsFollowing ?? false);
    setState(() => _accountFollowInFlight = true);
    bool? confirmed;
    var pending = false;
    try {
      final mutation = await ProfilePackageController.setAccountFollowState(
        accountUserId: accountUserId,
        shouldFollow: requestedIsFollowing,
        scope: scope,
      );
      pending = mutation.pending;
      confirmed = mutation.pending ? null : mutation.isFollowing;
    } catch (error) {
      if (!mounted ||
          !scope.isCurrent ||
          actionRevision != _accountFollowRevision) {
        return;
      }
      debugPrint('InstitutionDetailScreen: account follow failed: $error');
      confirmed = null;
    }
    if (!mounted ||
        !scope.isCurrent ||
        actionRevision != _accountFollowRevision) {
      return;
    }
    _accountFollowRevision++;
    setState(() {
      _accountFollowInFlight = false;
      _accountFollowPending = pending;
      if (confirmed != null) _accountIsFollowing = confirmed;
    });
    if (pending) {
      // Re-read even if the outbox drained before the request returned.
      _watchAccountFollow(accountUserId);
      return;
    }
    if (confirmed == requestedIsFollowing) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            requestedIsFollowing
                ? l10n.userProfileNowFollowingToast(accountName)
                : l10n.userProfileUnfollowedToast(accountName),
          ),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.userProfileFollowUpdateFailedToast),
          duration: const Duration(seconds: 3),
          backgroundColor: theme.colorScheme.error,
        ),
      );
    }
  }

  /// Opens a conversation with the verified account's own wallet, through the
  /// same wallet-addressed flow and gate the user profile uses. The wallet is
  /// the only target: an account id or the venue id is never sent.
  Future<void> _messageAccount({
    required String wallet,
    required String accountName,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      requirements: ProtectedActionRequirements.participant,
      actionLabel: l10n.userProfileMessageButtonLabel.toLowerCase(),
      returnRoute: '/main',
      targetLabel: accountName,
      sourceScreen: 'institution_detail',
    );
    if (!authenticated || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final chatAuth = Provider.of<ProfileProvider>(
      context,
      listen: false,
    ).isSignedIn;
    try {
      final conv = await ProfilePackageController.openConversation(
        context: context,
        targetId: wallet,
        displayName: accountName,
      );
      if (!mounted) return;
      if (conv == null) return;
      final conversation = conv.conversation;
      if (conversation == null) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(
              chatAuth
                  ? l10n.userProfileConversationOpenFailedToast
                  : l10n.userProfileMessageLoginRequiredToast,
            ),
          ),
        );
        return;
      }
    } catch (error) {
      debugPrint('InstitutionDetailScreen: account message failed: $error');
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.userProfileConversationOpenGenericErrorToast),
        ),
      );
    }
  }

  /// Only plain public http(s) links are offered; credentials are refused.
  static Uri? _websiteUri(String raw) {
    final website = Uri.tryParse(raw.trim());
    if (website == null) return null;
    final isWeb = website.scheme == 'http' || website.scheme == 'https';
    if (!isWeb || website.host.isEmpty || website.userInfo.isNotEmpty) {
      return null;
    }
    return website;
  }

  static String _kindLabel(AppLocalizations l10n, InstitutionKind kind) {
    return switch (kind) {
      InstitutionKind.museum => l10n.institutionDetailKindMuseum,
      InstitutionKind.gallery => l10n.institutionDetailKindGallery,
      InstitutionKind.artsCentre => l10n.institutionDetailKindArtsCentre,
      InstitutionKind.exhibitionSpace =>
        l10n.institutionDetailKindExhibitionSpace,
      InstitutionKind.culturalCentre =>
        l10n.institutionDetailKindCulturalCentre,
      InstitutionKind.other => l10n.institutionDetailKindOther,
    };
  }

  /// Licence text for a credit: the CC name, the public domain mark, or a
  /// generic "Licence" link when the licence URL is not a known CC URL.
  static String? _licenceLabel(
    AppLocalizations l10n,
    InstitutionImageAttribution attribution,
  ) {
    final name = attribution.licenseName;
    if (name != null) return name;
    if (attribution.isPublicDomain) return l10n.institutionDetailPublicDomain;
    return attribution.licenseUrl == null
        ? null
        : l10n.institutionDetailLicenceFallback;
  }

  static String? _admissionLabel(
    AppLocalizations l10n,
    InstitutionVisitorAccess access,
  ) {
    final known = access.admission;
    if (known != null) {
      return switch (known) {
        InstitutionAdmission.free => l10n.institutionDetailAdmissionFree,
        InstitutionAdmission.paid => l10n.institutionDetailAdmissionPaid,
        InstitutionAdmission.mixed => l10n.institutionDetailAdmissionMixed,
      };
    }
    return access.admissionText;
  }

  /// `Cover photo: <author> · <licence> · Source` (or Logo), with the licence and source as
  /// tappable links. Missing parts are left out rather than shown empty.
  Widget _buildImageCredit(
    BuildContext context,
    InstitutionImageAttribution attribution, {
    required bool cover,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final textStyle = KubusTypography.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final credit = attribution.displayCredit;
    final licenceUrl = attribution.licenseUrl;
    final licenceLabel = _licenceLabel(l10n, attribution);
    final sourceUrl = attribution.sourceUrl;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
            switch ((cover, credit)) {
              (true, null) => l10n.institutionDetailCoverPhotoLabel,
              (false, null) => l10n.institutionDetailLogoLabel,
              (true, final String author) =>
                l10n.institutionDetailCoverPhotoCredit(
                  author,
                ),
              (false, final String author) =>
                l10n.institutionDetailLogoCredit(author),
            },
            style: textStyle),
        if (licenceUrl != null && licenceLabel != null) ...[
          Text(' · ', style: textStyle),
          _CreditLink(
            label: licenceLabel,
            semanticsLabel: l10n.institutionDetailLicenceLinkSemantics(
              licenceLabel,
            ),
            onPressed: () => _openExternal(Uri.parse(licenceUrl)),
          ),
        ],
        if (sourceUrl != null) ...[
          Text(' · ', style: textStyle),
          _CreditLink(
            // A Commons file page is named by its file title; other sources
            // keep the generic label.
            label: attribution.commonsFileTitle ??
                l10n.institutionDetailSourceLink,
            semanticsLabel: l10n.institutionDetailSourceLinkSemantics,
            onPressed: () => _openExternal(Uri.parse(sourceUrl)),
          ),
        ],
        // Creators of works shown in the photo (e.g. the architect).
        for (final work in attribution.depictedWorks) ...[
          Text(' · ', style: textStyle),
          Text(
            work.isArchitecture
                ? l10n.institutionDetailDepictedArchitecture(work.author)
                : l10n.institutionDetailDepictedArtwork(work.author),
            style: textStyle,
          ),
        ],
      ],
    );
  }

  Widget _buildCreditsFooter(
    BuildContext context,
    List<({bool cover, InstitutionImageAttribution attribution})> credits,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return KeyedSubtree(
      key: _creditsFooterKey,
      child: Container(
        key: const ValueKey('institution-image-credits'),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(
          KubusSpacing.lg,
          KubusSpacing.md,
          KubusSpacing.lg,
          KubusSpacing.lg,
        ),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: scheme.outline.withValues(alpha: 0.18)),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.institutionDetailCreditsTitle,
              style: KubusTextStyles.navMetaLabel.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.64),
              ),
            ),
            const SizedBox(height: KubusSpacing.xs),
            for (final credit in credits)
              Padding(
                padding: const EdgeInsets.only(bottom: KubusSpacing.xxs),
                child: _buildImageCredit(
                  context,
                  credit.attribution,
                  cover: credit.cover,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Credit and open-data offer for facts taken from OpenStreetMap (ODbL):
  /// `Data © OpenStreetMap contributors (ODbL)`, the licence, the OSM copyright
  /// page and the download of the OSM-derived institution data.
  Widget _buildDataSourcesFooter(
    BuildContext context,
    InstitutionDataSource source,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final textStyle = KubusTypography.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final licenceUrl = source.effectiveLicenseUrl;
    final copyrightUrl = source.copyrightUrl;
    final exportUri = source.exportUri(AppConfig.baseApiUrl);
    if (source.isOpenStreetMap && (licenceUrl == null || exportUri == null)) {
      return const SizedBox.shrink();
    }
    final objectUrl =
        source.sourceUrls.isEmpty ? null : source.sourceUrls.first;
    final links = <({String label, String semantics, Uri uri})>[
      if (licenceUrl != null)
        (
          label: l10n.institutionDetailDataSourceLicenceLink,
          semantics: l10n.institutionDetailDataSourceLinkSemantics(
            l10n.institutionDetailDataSourceLicenceLink,
          ),
          uri: Uri.parse(licenceUrl),
        ),
      if (copyrightUrl != null)
        (
          label: l10n.institutionDetailDataSourceCopyrightLink,
          semantics: l10n.institutionDetailDataSourceLinkSemantics(
            l10n.institutionDetailDataSourceCopyrightLink,
          ),
          uri: Uri.parse(copyrightUrl),
        ),
      if (objectUrl != null)
        (
          label: l10n.institutionDetailDataSourceObjectLink,
          semantics: l10n.institutionDetailDataSourceLinkSemantics(
            l10n.institutionDetailDataSourceObjectLink,
          ),
          uri: Uri.parse(objectUrl),
        ),
      if (exportUri != null)
        (
          label: l10n.institutionDetailDataSourceExportLink,
          semantics: l10n.institutionDetailDataSourceLinkSemantics(
            l10n.institutionDetailDataSourceExportLink,
          ),
          uri: exportUri,
        ),
    ];
    return Container(
      key: const ValueKey('institution-data-sources'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        KubusSpacing.lg,
        KubusSpacing.md,
        KubusSpacing.lg,
        KubusSpacing.lg,
      ),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: scheme.outline.withValues(alpha: 0.18)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.institutionDetailDataSourcesTitle,
            style: KubusTextStyles.navMetaLabel.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.64),
            ),
          ),
          const SizedBox(height: KubusSpacing.xs),
          Text(
            source.isOpenStreetMap
                ? l10n.institutionDetailDataSourceOsm
                : source.attributionLine,
            key: const ValueKey('institution-data-source-line'),
            style: textStyle,
          ),
          if (links.isNotEmpty)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (var i = 0; i < links.length; i++) ...[
                  if (i > 0) Text(' · ', style: textStyle),
                  _CreditLink(
                    label: links[i].label,
                    semanticsLabel: links[i].semantics,
                    onPressed: () => _openExternal(links[i].uri),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildVenue(BuildContext context, Institution institution) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final imported = institution.isImportedUnclaimed;
    final claimsAvailable = _claimsAvailable == true;
    final showClaim = imported && claimsAvailable && !_claimOpen;
    final claimButton = showClaim ? _buildClaimButton(l10n, institution) : null;

    final coverUrl = MediaUrlResolver.resolveDisplayUrl(
      MediaUrlResolver.firstSafeRef(<String?>[institution.coverImageUrl]),
    );
    final logoUrl = MediaUrlResolver.resolveDisplayUrl(
      MediaUrlResolver.firstSafeRef(<String?>[institution.logoUrl]),
    );
    final avatarUrl = MediaUrlResolver.resolveDisplayUrl(
      MediaUrlResolver.firstSafeRef(<String?>[institution.avatarUrl]),
    );
    final showLogo =
        logoUrl != null && logoUrl != coverUrl && logoUrl != avatarUrl;

    // Credits are shown only for images that are actually on screen.
    // Each credit names the role of its image, so the reader knows which photo it covers.
    final credits = <({bool cover, InstitutionImageAttribution attribution})>[
      if (coverUrl != null && institution.coverAttribution != null)
        (cover: true, attribution: institution.coverAttribution!),
      if (showLogo && institution.logoAttribution != null)
        (cover: false, attribution: institution.logoAttribution!),
    ].where((entry) => !entry.attribution.isEmpty).toList(growable: false);

    final name = institution.name.trim();
    final kind = institution.institutionKind;
    final website = _websiteUri(institution.website);
    final address = institution.address.trim();
    final description = institution.description.trim();
    final hasMap = isValidMapCoordinate(
      LatLng(institution.latitude, institution.longitude),
    );
    final stats = institution.stats;
    final account = institution.verifiedAccountProfile;
    final accountUserId = account?.userId;
    final viewerIsAccount = account != null &&
        (UserProfileNavigation.isCurrentUser(context, account.profileId) ||
            UserProfileNavigation.isCurrentUser(context, accountUserId));
    // Follow needs the account's users.id; Message needs the account's own
    // wallet and an allowed preference. Each action is offered only when its
    // target exists, and neither is ever derived from a venue or member id.
    final followUserId = viewerIsAccount ? null : accountUserId;
    final messageWallet =
        viewerIsAccount || account == null || !account.canMessage
            ? null
            : account.walletAddress;
    final accountName = account?.displayName ?? name;
    final relationshipActions = followUserId != null || messageWallet != null
        ? ProfileRelationshipActions(
            isFollowing: _accountIsFollowing ?? false,
            isFollowLoading: _accountFollowInFlight,
            isFollowPending: _accountFollowPending,
            onFollow: followUserId == null
                ? () {}
                : () => unawaited(
                      _toggleAccountFollow(
                        accountUserId: followUserId,
                        accountName: accountName,
                      ),
                    ),
            onMessage: messageWallet == null
                ? () {}
                : () => unawaited(
                      _messageAccount(
                        wallet: messageWallet,
                        accountName: accountName,
                      ),
                    ),
            followLabel: l10n.userProfileFollowButton,
            followingLabel: l10n.userProfileFollowingButton,
            messageLabel: l10n.userProfileMessageButtonLabel,
            showFollow: followUserId != null,
            showMessage: messageWallet != null,
          )
        : null;
    final locale = Localizations.localeOf(context).languageCode;
    final institutionRoute = '/${locale == 'sl' ? 'sl' : 'en'}/'
        '${locale == 'sl' ? 'institucije' : 'institutions'}/'
        '${Uri.encodeComponent(institution.id)}';
    final accountActions = Wrap(
      spacing: KubusSpacing.sm,
      runSpacing: KubusSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (relationshipActions != null)
          SizedBox(
            width: ProfileIdentityHero.actionsColumnWidth,
            child: relationshipActions,
          ),
        InstitutionSaveButton(
          institutionId: institution.id,
          title: name,
          subtitle: address,
          imageUrl: institution.thumbnailRef,
          returnRoute: PublicEntityTakeoverProvider.returnRouteOr(
            context,
            ShareEntityType.institution,
            institution.id,
            institutionRoute,
          ),
          sourceScreen: 'institution_detail',
        ),
        if (AppConfig.enableFollowing &&
            AppConfig.enableInstitutions &&
            AppConfig.enableEvents &&
            institution.id == widget.institutionId.trim() &&
            InstitutionNavigation.looksLikeInstitutionRecordId(institution.id))
          InstitutionFollowButton(
            institutionId: institution.id,
            returnRoute: institutionRoute,
          ),
      ],
    );
    final hasStats = stats.artworkViews > 0 || stats.totalVisitors > 0;

    final type = KubusFamilyType.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: KubusSpacing.sm,
          runSpacing: KubusSpacing.sm,
          children: [
            if (kind != null)
              Text(_kindLabel(l10n, kind), style: type.smallStrong),
            for (final discipline in institution.disciplines)
              Text(
                discipline.labelFor(
                  Localizations.localeOf(context).languageCode,
                ),
                style: type.small,
              ),
            if (institution.isVerified)
              Text(l10n.institutionDetailVerifiedChip, style: type.smallStrong),
          ],
        ),
        if (account != null) ...[
          const SizedBox(height: KubusSpacing.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('institution-linked-account-profile'),
              // The profile route resolves a public profile id directly.
              onPressed: () => unawaited(
                UserProfileNavigation.open(context, userId: account.profileId),
              ),
              icon: const KubusIcon(KubusGlyph.profile),
              label: Text(l10n.institutionDetailAccountProfileAction),
            ),
          ),
        ],
        if (showLogo) ...[
          const SizedBox(height: KubusSpacing.md),
          InstitutionLogoMark(
            imageUrl: logoUrl,
            size: 84,
            semanticLabel: l10n.institutionDetailLogoSemanticLabel(name),
          ),
        ],
        if (description.isNotEmpty) ...[
          const SizedBox(height: KubusSpacing.lg),
          Text(
            description,
            style: type.body,
          ),
        ],
        if (address.isNotEmpty) ...[
          const SizedBox(height: KubusSpacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KubusIcon(KubusGlyph.map, size: 18, color: scheme.primary),
              const SizedBox(width: KubusSpacing.xs),
              Expanded(
                child: Text(
                  address,
                  style: KubusTextStyles.detailBody.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (hasMap)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('institution-open-on-map'),
              onPressed: () => _openInstitutionOnMap(institution),
              icon: const KubusIcon(KubusGlyph.map),
              label: Text(l10n.commonOpenOnMap),
            ),
          ),
        if (website != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('institution-website-link'),
              onPressed: () => _openExternal(website),
              icon: const KubusIcon(KubusGlyph.external),
              label: Text(website.host),
            ),
          ),
        if (hasStats) ...[
          const SizedBox(height: KubusSpacing.lg),
          Wrap(
            spacing: KubusSpacing.md,
            runSpacing: KubusSpacing.md,
            children: [
              _StatTile(
                label: l10n.institutionDetailStatArtworkViews,
                value: stats.artworkViews.toString(),
              ),
              _StatTile(
                label: l10n.institutionDetailStatVisitors,
                value: stats.totalVisitors.toString(),
              ),
            ],
          ),
        ],
      ],
    );

    final hero = ProfileIdentityHero(
      venueLayout: true,
      coverOverlay: credits.any((c) => c.cover)
          ? Positioned(
              key: const ValueKey('institution-cover-credit-button'),
              right: KubusSpacing.sm,
              top: relationshipActions != null ? KubusSpacing.sm : null,
              bottom: relationshipActions == null ? KubusSpacing.sm : null,
              child: SizedBox.square(
                dimension: _creditButtonSize,
                child: _buildCreditButton(context),
              ),
            )
          : null,
      details: imported
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _VenueNotice(
                  title: l10n.institutionImportedNoticeTitle,
                  message: l10n.institutionImportedNoticeMessage,
                ),
                if (_claimOpen) ...[
                  const SizedBox(height: KubusSpacing.sm),
                  _VenueNotice(
                    title: l10n.institutionClaimPendingTitle,
                    message: l10n.institutionClaimPendingMessage,
                  ),
                ] else if (_claimsAvailable == false) ...[
                  const SizedBox(height: KubusSpacing.sm),
                  _VenueNotice(
                    title: l10n.institutionClaimClosedTitle,
                    message: l10n.institutionClaimClosedMessage,
                  ),
                ] else if (claimButton != null) ...[
                  const SizedBox(height: KubusSpacing.sm),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: claimButton,
                  ),
                ],
              ],
            )
          : null,
      nameStyle: type.subheading,
      displayName: name,
      // Only a verified link carries a handle. ProfileHandle drops blank,
      // wallet-shaped and placeholder usernames, so none is ever invented.
      handle: account?.username,
      actions: accountActions,
      isArtist: false,
      isInstitution: true,
      isVerified: institution.isVerified,
      coverImageUrl: coverUrl,
      coverSubjectId: institution.id,
      coverSemanticLabel: l10n.institutionDetailCoverSemanticLabel(name),
      avatarRadius: 42,
      avatar: AvatarWidget(
        key: const ValueKey('institution-profile-image'),
        subjectId: institution.id,
        isInstitution: true,
        wallet: '',
        displayName: name,
        avatarUrl: avatarUrl,
        radius: 42,
        fetchMissingAvatar: false,
        enableProfileNavigation: false,
        showStatusIndicator: false,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hero,
        const SizedBox(height: KubusSpacing.lg),
        if (AppConfig.isFeatureEnabled('exhibitions') &&
            institution.id == widget.institutionId.trim() &&
            InstitutionNavigation.looksLikeInstitutionRecordId(
              institution.id,
            ))
          InstitutionExhibitions(institutionId: institution.id),
        if (AppConfig.enableEvents &&
            InstitutionNavigation.looksLikeInstitutionRecordId(
              widget.institutionId,
            ))
          InstitutionProgramme(
            key: ValueKey(widget.institutionId),
            institutionId: widget.institutionId.trim(),
          ),
        Align(
          alignment: AlignmentDirectional.topStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _readingWidth),
            child: content,
          ),
        ),
        if (credits.isNotEmpty) _buildCreditsFooter(context, credits),
        if (institution.openStreetMapSource != null)
          _buildDataSourcesFooter(
            context,
            institution.openStreetMapSource!,
          ),
      ],
    );
  }

  Widget _buildVisitSection(
    BuildContext context,
    InstitutionVisitorAccess access,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final hours = access.openingHoursText;
    final admission = _admissionLabel(l10n, access);
    final accessibility = access.accessibilityNote;
    final booking =
        access.bookingUrl == null ? null : Uri.tryParse(access.bookingUrl!);
    final source = Uri.tryParse(access.sourceUrl);

    return Padding(
      key: const ValueKey('institution-visit-section'),
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.institutionDetailVisitTitle,
            style: KubusFamilyType.of(context).heading,
          ),
          const SizedBox(height: KubusSpacing.md),
          if (hours != null)
            _InfoRow(label: l10n.institutionDetailOpeningHours, value: hours),
          if (admission != null)
            _InfoRow(label: l10n.institutionDetailAdmission, value: admission),
          if (accessibility != null)
            _InfoRow(
              label: l10n.institutionDetailAccessibility,
              value: accessibility,
            ),
          Wrap(
            spacing: KubusSpacing.sm,
            runSpacing: KubusSpacing.xs,
            children: [
              if (booking != null)
                TextButton.icon(
                  key: const ValueKey('institution-booking-link'),
                  onPressed: () => _openExternal(booking),
                  icon: const KubusIcon(KubusGlyph.event),
                  label: Text(l10n.institutionDetailBookingLink),
                ),
              if (source != null)
                TextButton.icon(
                  key: const ValueKey('institution-visitor-source-link'),
                  onPressed: () => _openExternal(source),
                  icon: const KubusIcon(KubusGlyph.external),
                  label: Text(l10n.institutionDetailVisitorSourceLink),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => GalleryHostScope(
        type: GalleryHostType.institution,
        hostId: _institution?.id,
        builder: _buildWithGallery,
      );

  /// A venue record that has no answer signals the takeover (contract 7.5). Accounts-backed institutions have no
  /// public page and never signal.
  Widget _takeoverOutcome(Widget child, PublicEntityOutcome outcome) {
    if (!InstitutionNavigation.looksLikeInstitutionRecordId(
      widget.institutionId,
    )) {
      return child;
    }
    return PublicEntityTakeoverOutcome(
      type: ShareEntityType.institution,
      entityId: widget.institutionId.trim(),
      outcome: outcome,
      child: child,
    );
  }

  Widget _buildWithGallery(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final institution = _institution;
    final name = institution?.name.trim() ?? '';
    // The takeover's link blocks for this record (contract 3.2 and 7.7). Empty for an account-backed institution.
    final publicLinkSections =
        InstitutionNavigation.looksLikeInstitutionRecordId(widget.institutionId)
            ? publicInstitutionLinkSections(
                links: publicLinksForEntity(
                  context,
                  type: 'institution',
                  id: widget.institutionId.trim(),
                ),
                l10n: l10n,
              )
            : const <PublicLinkSection>[];

    final listing = _loading
        ? const Center(child: InlineLoading(expand: false))
        : institution == null
            ? _takeoverOutcome(
                EmptyStateCard(
                  icon: Icons.apartment_outlined,
                  title: _error == null
                      ? l10n.institutionDetailNotFoundTitle
                      : l10n.institutionDetailLoadErrorTitle,
                  description: _error == null
                      ? l10n.institutionDetailNotFoundDescription
                      : l10n.institutionDetailLoadErrorDescription,
                  showAction: true,
                  actionLabel: l10n.commonRetry,
                  onAction: _loadInstitution,
                ),
                _error == null
                    ? PublicEntityOutcome.notFound
                    : PublicEntityOutcome.failed,
              )
            : ListView(
                padding: const EdgeInsets.all(KubusSpacing.lg),
                children: [
                  _buildVenue(context, institution),
                  for (final section in orderedGallerySections(context, {
                    if (institution.visitorAccess != null)
                      'visit': _buildVisitSection(
                        context,
                        institution.visitorAccess!,
                      ),
                    'artworks': const GalleryPanel(
                        fallback: SizedBox.shrink(), hideWhenEmpty: true),
                  }))
                    section,
                  if (publicLinkSections.isNotEmpty) ...[
                    PublicLinkBlocks(
                      sections: publicLinkSections,
                      onOpen: (item) {
                        unawaited(openPublicLinkItem(context, item));
                      },
                    ),
                    const SizedBox(height: KubusSpacing.lg),
                  ],
                ],
              );

    // A venue record id names a public /institutions/{id} page: the loaded
    // record tells the web takeover it is ready, and every state holds the
    // page's URL. Any other id (an account-backed institution) has no such
    // page, so it never claims one.
    final body =
        InstitutionNavigation.looksLikeInstitutionRecordId(widget.institutionId)
            ? PublicEntityTakeoverReady(
                type: ShareEntityType.institution,
                entityId: widget.institutionId.trim(),
                signalReady: !_loading && institution != null,
                child: listing,
              )
            : listing;

    if (widget.embedded || DesktopPagePresentation.maybeOf(context) != null) {
      return body;
    }

    final isCanonicalPublicEntry =
        InstitutionNavigation.looksLikeInstitutionRecordId(
                widget.institutionId) &&
            isCanonicalPublicEntityEntry(
              context,
              type: 'institution',
              id: widget.institutionId,
            );

    return KubusPhoneDetailFrame(
      place: KubusPlace.map,
      showIsland: !isCanonicalPublicEntry,
      child: Scaffold(
        appBar: AppBar(
          title: isCanonicalPublicEntry || name.isEmpty
              ? Text(
                  name.isEmpty ? l10n.institutionDetailFallbackTitle : name,
                  style: KubusTextStyles.mobileAppBarTitle,
                )
              : null,
        ),
        body: body,
      ),
    );
  }
}

/// A tappable credit link. The semantics label names the destination; the
/// visible text stays short so the credit line still fits a phone width.
class _CreditLink extends StatelessWidget {
  const _CreditLink({
    required this.label,
    required this.semanticsLabel,
    required this.onPressed,
  });

  final String label;
  final String semanticsLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      link: true,
      label: semanticsLabel,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.xxs),
          minimumSize: const Size(0, 44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          label,
          style: KubusTypography.textTheme.bodySmall?.copyWith(
            color: scheme.primary,
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: KubusTextStyles.navMetaLabel.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.64),
            ),
          ),
          const SizedBox(height: KubusSpacing.xxs),
          Text(
            value,
            style: KubusTextStyles.detailBody.copyWith(color: scheme.onSurface),
          ),
        ],
      ),
    );
  }
}

class _VenueNotice extends StatelessWidget {
  const _VenueNotice({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _readingWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: type.smallStrong),
            Text(message, style: type.small),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Wrap(
      spacing: KubusSpace.s8,
      children: [
        Text(value, style: type.smallStrong),
        Text(label, style: type.small),
      ],
    );
  }
}
