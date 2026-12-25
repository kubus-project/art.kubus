import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../config/config.dart';
import '../../../models/institution.dart';
import '../../../models/pending_action_intent.dart';
import '../../../providers/pending_action_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/public_entity_takeover_provider.dart';
import '../../../providers/institution_provider.dart';
import '../../../providers/profile_package_controller.dart';
import '../../../services/backend_api_service.dart';
import '../../../services/account_cache_store.dart';
import '../../../services/account_identity.dart';
import '../../../services/contextual_auth_gate.dart';
import '../../../core/app_route_observer.dart';
import '../../../services/share/share_service.dart';
import '../../../services/share/share_deep_link_parser.dart';
import '../../../services/share/share_types.dart';
import '../../../services/telemetry/telemetry_service.dart';
import '../../desktop/desktop_shell_scope.dart';
import '../../../utils/institution_navigation.dart';
import '../../../utils/media_url_resolver.dart';
import '../../../utils/map_coordinate_rules.dart';
import '../../../utils/map_navigation.dart';
import '../../../utils/profile_handle.dart';
import '../../../utils/user_profile_navigation.dart';
import '../../../widgets/avatar_widget.dart';
import '../../../widgets/common/kubus_arrival.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/institution/institution_logo_mark.dart';
import '../../../widgets/institution/institution_save_button.dart';
import '../../../widgets/institution/institution_follow_button.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/detail/public_link_blocks.dart';
import '../../../widgets/kubus_snackbar.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_square_button.dart';
import '../../../widgets/common/kubus_square_title.dart';
import '../../../widgets/public_entity_takeover_ready.dart';
import '../../../widgets/navigation/kubus_phone_detail_frame.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../widgets/navigation/kubus_family_header.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/common/programme_cover.dart';
import '../../../widgets/common/programme_load_failure.dart';
import '../../../widgets/institution/venue_opening.dart';
import '../../../widgets/profile/family_page_measure.dart';
import '../../../widgets/profile/profile_gone_body.dart';
import '../../../widgets/states/kubus_product_states.dart';
import 'institution_claim_sheet.dart';
import 'institution_programme.dart';
import '../../../providers/activation_prompt_provider.dart';

/// The widest a line of reading runs.
const double _readingWidth = 669;

class InstitutionDetailScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const InstitutionDetailScreen({
    super.key,
    required this.institutionId,
    this.embedded = false,
  });

  final String institutionId;
  final bool embedded;

  /// The page reads the rail's Back and draws none inside the desktop shell.
  @override
  bool get ownsDesktopBack => true;

  @override
  KubusPlace get desktopPlace => KubusPlace.map;

  @override
  State<InstitutionDetailScreen> createState() =>
      _InstitutionDetailScreenState();
}

class _InstitutionDetailScreenState extends State<InstitutionDetailScreen>
    with RouteAware {
  final BackendApiService _api = BackendApiService();

  Institution? _institution;
  bool _loading = true;
  Object? _error;

  /// Bumped by every load, so an answer for an earlier id is dropped.
  int _loadRevision = 0;
  PageRoute<dynamic>? _subscribedRoute;
  PendingActionProvider? _pendingActionProvider;
  int _lastHandledPendingActionRevision = 0;
  bool _openClaimResumeInFlight = false;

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    try {
      final pendingActions = context.read<PendingActionProvider>();
      if (!identical(_pendingActionProvider, pendingActions)) {
        _pendingActionProvider = pendingActions;
        _lastHandledPendingActionRevision = pendingActions.settledRevision;
      }
    } catch (_) {}
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && _subscribedRoute != route) {
      if (_subscribedRoute != null) appRouteObserver.unsubscribe(this);
      _subscribedRoute = route;
      appRouteObserver.subscribe(this, route);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_resumeOpenInstitutionClaim());
    });
  }

  @override
  void didPopNext() {
    unawaited(_resumeSettledInstitutionClaim());
    unawaited(_resumeOpenInstitutionClaim());
  }

  Future<void> _resumeSettledInstitutionClaim() async {
    final pendingActions = _pendingActionProvider;
    if (!mounted || pendingActions == null) return;
    final revision = pendingActions.settledRevision;
    if (revision <= _lastHandledPendingActionRevision) return;
    _lastHandledPendingActionRevision = revision;
    final intent = pendingActions.lastSettled;
    if (intent?.actionType.opensFormAfterConfirmation == true) {
      await _resumeOpenInstitutionClaim();
      return;
    }
    if (intent?.actionType != PendingActionType.claimInstitution ||
        intent?.targetType != PendingActionTargetType.institution ||
        intent?.targetId != widget.institutionId) {
      return;
    }
    final institution = _institution;
    if (institution != null) await _startClaim(institution);
  }

  Future<void> _resumeOpenInstitutionClaim() async {
    if (_openClaimResumeInFlight || !mounted || _loading) return;
    final institution = _institution;
    if (institution == null || institution.id != widget.institutionId) return;
    final route = ModalRoute.of(context);
    if ((route != null && !route.isCurrent) ||
        !TickerMode.valuesOf(context).enabled) {
      return;
    }
    final pendingActions = _pendingActionProvider;
    if (pendingActions == null) return;

    _openClaimResumeInFlight = true;
    try {
      final intent = pendingActions.pending ?? await pendingActions.restore();
      if (!mounted ||
          intent?.actionType != PendingActionType.claimInstitution ||
          intent?.targetType != PendingActionTargetType.institution ||
          intent?.targetId != widget.institutionId ||
          intent?.status != PendingActionStatus.done) {
        return;
      }
      final taken = await pendingActions.takeOpenEntry(
        actionType: PendingActionType.claimInstitution,
        targetType: PendingActionTargetType.institution,
        targetId: widget.institutionId,
      );
      // The entry is spent now: whoever took it opens the form, even when the
      // page was covered in the moment the stored copy was being removed.
      if (!mounted || taken == null) return;
      await _startClaim(institution);
    } finally {
      _openClaimResumeInFlight = false;
    }
  }

  @override
  void didUpdateWidget(covariant InstitutionDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.institutionId == widget.institutionId) return;
    // Another venue: nothing learnt about the last one may stay on screen.
    _stopAccountFollowWatch?.call();
    _stopAccountFollowWatch = null;
    _followConfirmRetry?.cancel();
    _accountFollowRevision++;
    _claimEpoch++;
    _institution = null;
    _loading = true;
    _error = null;
    _accountIsFollowing = null;
    _accountFollowInFlight = false;
    _accountFollowPending = false;
    _claimsAvailable = null;
    _claimOpen = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadInstitution();
      unawaited(
        TelemetryService().trackInstitutionViewed(widget.institutionId),
      );
    });
  }

  @override
  void dispose() {
    if (_subscribedRoute != null) appRouteObserver.unsubscribe(this);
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
    // A claim request belongs to the account that made it.
    final claimKnown = _claimOpen || _claimsAvailable != null;
    if (_accountIsFollowing != null ||
        _accountFollowInFlight ||
        _accountFollowPending ||
        claimKnown) {
      setState(() {
        _accountIsFollowing = null;
        _accountFollowInFlight = false;
        _accountFollowPending = false;
        _claimOpen = false;
      });
    }
    scheduleMicrotask(_refreshAccountFollowForCurrentSession);
    final institution = _institution;
    if (institution != null && claimKnown) {
      scheduleMicrotask(() {
        if (mounted) unawaited(_refreshClaimAvailability(institution));
      });
    }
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
    final revision = ++_loadRevision;
    final id = widget.institutionId;
    bool stale() => !mounted || revision != _loadRevision;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final provider = context.read<InstitutionProvider>();
      Institution? institution = provider.getInstitutionById(id);
      if (institution == null) {
        await provider.refreshData();
        if (stale()) return;
        institution ??= provider.getInstitutionById(id);
      }

      if (institution == null) {
        final rawInstitution = await _api.getInstitution(id);
        if (stale()) return;
        // A null is the API's own 404 (contract 7.5). A record the server
        // returned that this build cannot read throws here, so it settles as a
        // failed load with Retry, never as a missing institution.
        if (rawInstitution != null) {
          institution = Institution.fromJson(rawInstitution);
        }
      }

      if (stale()) return;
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
      if (institution != null) {
        unawaited(_resumeOpenInstitutionClaim());
      }
      if (linkedUserId != null) {
        _watchAccountFollow(linkedUserId);
        unawaited(_refreshAccountFollowState(linkedUserId));
      }
      if (institution != null) {
        unawaited(_refreshClaimAvailability(institution));
      }
    } catch (error) {
      if (stale()) return;
      setState(() {
        _error = error;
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
    final asked = widget.institutionId;
    final available = await _api.institutionClaimsAvailable();
    // The page may show another venue by now; its state is not this one's.
    if (!mounted || widget.institutionId != asked) return;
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
      returnRoute: const ShareDeepLinkCodec().canonicalPathFor(
        ShareEntityType.institution,
        institution.id,
      ),
      actionType: PendingActionType.claimInstitution,
      targetType: PendingActionTargetType.institution,
      targetId: institution.id,
      targetLabel: institution.name,
      sourceScreen: 'institution_detail',
    );
    if (!authenticated || !mounted) return;

    // The answer belongs to the account that asked and to the venue it asked
    // about; a token renewal keeps both.
    final claimant = AccountCacheScope.capture();
    final asked = widget.institutionId;
    final result = await showInstitutionClaimSheet(
      context,
      institution: institution,
    );
    if (!mounted ||
        result == null ||
        !claimant.isCurrent ||
        widget.institutionId != asked) {
      return;
    }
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
      child: KubusSquareButton(
        key: const ValueKey('institution-claim-button'),
        icon: KubusGlyph.verified,
        onPressed: claim,
        label: l10n.institutionClaimButton,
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

  Widget _buildCreditsFooter(
    BuildContext context,
    List<InstitutionImageAttribution> logoCredits, {
    required bool coverCredited,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      key: ValueKey(coverCredited
          ? 'institution-logo-credits'
          : 'institution-image-credits'),
      padding: const EdgeInsets.only(top: KubusSpace.s34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.institutionDetailCreditsTitle,
            style: KubusFamilyType.of(context).smallStrong,
          ),
          for (final attribution in logoCredits)
            VenueImageCredit(
              attribution: attribution,
              cover: false,
              onOpen: _openExternal,
            ),
        ],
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
    final textStyle = venueCreditStyle(context);
    final licenceUrl = source.effectiveLicenseUrl;
    final copyrightUrl = source.copyrightUrl;
    final exportUri = source.exportUri(AppConfig.baseApiUrl);
    if (source.isOpenStreetMap && (licenceUrl == null || exportUri == null)) {
      return const SizedBox.shrink();
    }
    final objectUrl =
        source.sourceUrls.isEmpty ? null : source.sourceUrls.first;
    final line = source.isOpenStreetMap
        ? l10n.institutionDetailDataSourceOsm
        : source.attributionLine;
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
    if (line.trim().isEmpty && links.isEmpty) return const SizedBox.shrink();
    return Padding(
      key: const ValueKey('institution-data-sources'),
      padding: const EdgeInsets.only(top: KubusSpace.s34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.institutionDetailDataSourcesTitle,
            style: KubusFamilyType.of(context).smallStrong,
          ),
          Text(
            line,
            key: const ValueKey('institution-data-source-line'),
            style: textStyle,
          ),
          if (links.isNotEmpty)
            VenueCreditLine(
              parts: [
                for (final link in links)
                  (
                    text: link.label,
                    child: VenueLink(
                      label: link.label,
                      semanticsLabel: link.semantics,
                      onPressed: () => _openExternal(link.uri),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// The loaded record: the opening, then the head, then what the venue has.
  Widget _buildPage(
    BuildContext context,
    Institution institution,
    List<PublicLinkSection> publicLinkSections,
  ) {
    final coverUrl = MediaUrlResolver.resolveDisplayUrl(
      MediaUrlResolver.firstSafeRef(<String?>[institution.coverImageUrl]),
    );
    final hosted = DesktopPagePresentation.maybeOf(context);
    return FamilyPageMeasure(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final grid = KubusGrid.forWidth(constraints.maxWidth);
          return ProgrammeCoverPhotoGate(
            imageUrl: coverUrl,
            builder: (context, photo) {
              // No photograph, one still loading and one that failed all open
              // on the drawing. Beside a drawing and on the desktop Share
              // stands in the head; on the phone it floats on the opening.
              final drawn = photo.size == null;
              final shareInHead = grid.isDesktop || drawn && !grid.isPhone;
              final share = _buildShare(context, institution);
              final l10n = AppLocalizations.of(context)!;
              final name = institution.name.trim();
              final credit = institution.coverAttribution;
              return KubusPage(
                title: name,
                place: KubusPlace.map,
                embedded: widget.embedded || hosted != null,
                onBack: hosted?.onBack,
                actions: shareInHead ? null : share,
                coverBeside: drawn,
                cover: VenueCover(
                  recordId: institution.id,
                  coverUrl: coverUrl,
                  photo: photo,
                  grid: grid,
                  availableHeight: (constraints.maxHeight -
                              MediaQuery.paddingOf(context).vertical)
                          .clamp(80, double.infinity) *
                      .9,
                  semanticLabel: l10n.institutionDetailCoverSemanticLabel(name),
                  // Only with the photograph it credits: not while it loads,
                  // not after it failed.
                  credit: photo.size == null || credit == null || credit.isEmpty
                      ? null
                      : KeyedSubtree(
                          key: const ValueKey('institution-image-credits'),
                          child: VenueImageCredit(
                            attribution: credit,
                            cover: true,
                            onOpen: _openExternal,
                          ),
                        ),
                ),
                slivers: [
                  SliverToBoxAdapter(
                    child: ContentRise(
                      // Inside the page, so that the grid is the page's.
                      child: Builder(
                        builder: (context) => _buildBody(
                          context,
                          institution,
                          coverUrl: coverUrl,
                          coverShown: photo.size != null,
                          share: shareInHead ? share : null,
                          desktop: grid.isDesktop,
                          publicLinkSections: publicLinkSections,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildShare(BuildContext context, Institution institution) {
    final l10n = AppLocalizations.of(context)!;
    final ink = KubusFamilyColors.of(context).ink;
    return IconButton(
      key: const ValueKey('institution-share'),
      tooltip: l10n.commonShare,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        foregroundColor: ink,
        shape: const RoundedRectangleBorder(),
      ),
      onPressed: () => ShareService().showShareSheet(
        context,
        target: ShareTarget.institution(
          institutionId: institution.id,
          title: institution.name.trim(),
        ),
        sourceScreen: 'institution_detail',
      ),
      icon: KubusIcon(KubusGlyph.share, size: 24, color: ink),
    );
  }

  Widget _buildBody(
    BuildContext context,
    Institution institution, {
    required String? coverUrl,
    required bool coverShown,
    required Widget? share,
    required bool desktop,
    required List<PublicLinkSection> publicLinkSections,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final imported = institution.isImportedUnclaimed;
    final showClaim = imported && _claimsAvailable == true && !_claimOpen;

    final logoUrl = MediaUrlResolver.resolveDisplayUrl(
      MediaUrlResolver.firstSafeRef(<String?>[institution.logoUrl]),
    );
    final avatarUrl = MediaUrlResolver.resolveDisplayUrl(
      MediaUrlResolver.firstSafeRef(<String?>[institution.avatarUrl]),
    );
    final showLogo =
        logoUrl != null && logoUrl != coverUrl && logoUrl != avatarUrl;
    final coverCredit = institution.coverAttribution;
    final logoCredit = institution.logoAttribution;

    final name = institution.name.trim();
    final kind = institution.institutionKind;
    final address = institution.address.trim();
    final description = institution.description.trim();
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
    final locale = Localizations.localeOf(context).languageCode;
    final institutionRoute = '/${locale == 'sl' ? 'sl' : 'en'}/'
        '${locale == 'sl' ? 'institucije' : 'institutions'}/'
        '${Uri.encodeComponent(institution.id)}';
    final canFollowVenue = AppConfig.enableFollowing &&
        AppConfig.enableInstitutions &&
        AppConfig.enableEvents &&
        institution.id == widget.institutionId.trim() &&
        InstitutionNavigation.looksLikeInstitutionRecordId(institution.id);

    final logo = showLogo
        ? InstitutionLogoMark(
            plain: true,
            imageUrl: logoUrl,
            size: 55,
            semanticLabel: l10n.institutionDetailLogoSemanticLabel(name),
          )
        : null;
    final portrait = avatarUrl == null
        ? null
        : AvatarWidget(
            key: const ValueKey('institution-profile-image'),
            subjectId: institution.id,
            isInstitution: true,
            wallet: '',
            displayName: name,
            avatarUrl: avatarUrl,
            radius: 27.5,
            fetchMissingAvatar: false,
            enableProfileNavigation: false,
            showStatusIndicator: false,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ArrivalTarget(
          child: VenueIdentity(
            name: name,
            kind: kind == null ? null : _kindLabel(l10n, kind),
            disciplines: [
              for (final discipline in institution.disciplines)
                discipline.labelFor(locale),
            ],
            verified: institution.isVerified,
            desktop: desktop,
            portrait: portrait,
            logo: logo,
            trailing: share,
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        VenueActions(
          desktop: desktop,
          follow: canFollowVenue
              ? InstitutionFollowButton(
                  institutionId: institution.id,
                  returnRoute: institutionRoute,
                )
              : null,
          save: InstitutionSaveButton(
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
        ),
        if (imported) ...[
          const SizedBox(height: KubusSpace.s21),
          Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _readingWidth),
              child: VenueRuled(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    VenueNotice(
                      title: l10n.institutionImportedNoticeTitle,
                      message: l10n.institutionImportedNoticeMessage,
                    ),
                    if (_claimOpen) ...[
                      const SizedBox(height: KubusSpace.s13),
                      VenueNotice(
                        title: l10n.institutionClaimPendingTitle,
                        message: l10n.institutionClaimPendingMessage,
                      ),
                    ] else if (_claimsAvailable == false) ...[
                      const SizedBox(height: KubusSpace.s13),
                      VenueNotice(
                        title: l10n.institutionClaimClosedTitle,
                        message: l10n.institutionClaimClosedMessage,
                      ),
                    ] else if (showClaim) ...[
                      const SizedBox(height: KubusSpace.s13),
                      _buildClaimButton(l10n, institution),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
        if (description.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s34),
          Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _readingWidth),
              child: Text(description, style: type.body),
            ),
          ),
        ],
        if (account != null) ...[
          const SizedBox(height: KubusSpace.s34),
          Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _readingWidth),
              child: VenueAccountBand(
                name: accountName,
                // Only a verified link carries a handle; none is invented.
                handle: ProfileHandle.normalize(account.username),
                // The profile route resolves a public profile id directly.
                onProfile: () => unawaited(
                  UserProfileNavigation.open(context,
                      userId: account.profileId),
                ),
                onFollow: followUserId == null
                    ? null
                    : () => unawaited(
                          _toggleAccountFollow(
                            accountUserId: followUserId,
                            accountName: accountName,
                          ),
                        ),
                onMessage: messageWallet == null
                    ? null
                    : () => unawaited(
                          _messageAccount(
                            wallet: messageWallet,
                            accountName: accountName,
                          ),
                        ),
                following: _accountIsFollowing ?? false,
                followBusy: _accountFollowInFlight,
                followPending: _accountFollowPending,
              ),
            ),
          ),
        ],
        ..._buildSections(context, institution),
        if (publicLinkSections.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: KubusSpace.s34),
            child: PublicLinkBlocks(
              sections: publicLinkSections,
              onOpen: (item) => unawaited(openPublicLinkItem(context, item)),
            ),
          ),
        if (showLogo && logoCredit != null && !logoCredit.isEmpty)
          _buildCreditsFooter(
            context,
            [logoCredit],
            coverCredited:
                coverShown && coverCredit != null && !coverCredit.isEmpty,
          ),
        if (institution.openStreetMapSource != null)
          _buildDataSourcesFooter(
            context,
            institution.openStreetMapSource!,
          ),
      ],
    );
  }

  /// Visit, programme and works, in the manager's order. The programme stands
  /// after the visit; the address stays where the visit is hidden or empty.
  List<Widget> _buildSections(BuildContext context, Institution institution) {
    final access = institution.visitorAccess;
    final visit = access == null
        ? null
        : _buildVisitSection(context, institution, access);
    const works = KeyedSubtree(
      key: ValueKey('venue-works'),
      child: GalleryPanel(
          fallback: SizedBox.shrink(), hideWhenEmpty: true, worksWall: true),
    );
    final record = institution.id == widget.institutionId.trim() &&
        InstitutionNavigation.looksLikeInstitutionRecordId(institution.id);
    final shows = record && AppConfig.isFeatureEnabled('exhibitions');
    final events = AppConfig.enableEvents &&
        InstitutionNavigation.looksLikeInstitutionRecordId(
          widget.institutionId,
        );
    final ordered = orderedGallerySections(context, {
      if (visit != null) 'visit': visit,
      'artworks': works,
    }).toList();
    final visitAt = visit == null ? -1 : ordered.indexOf(visit);
    if (shows || events) {
      ordered.insert(
        visitAt + 1,
        VenueProgramme(
          key: ValueKey(widget.institutionId),
          institutionId: widget.institutionId.trim(),
          shows: shows,
          events: events,
        ),
      );
    }
    final place = visitAt >= 0 ? null : _buildPlace(context, institution);
    return [
      if (place != null)
        Padding(
          padding: const EdgeInsets.only(top: KubusSpace.s34),
          child: place,
        ),
      ...ordered,
    ];
  }

  /// Address, the way there, the website and the figures; null when the record
  /// has none of them.
  Widget? _buildPlace(BuildContext context, Institution institution) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final address = institution.address.trim();
    final website = _websiteUri(institution.website);
    final hasMap = isValidMapCoordinate(
      LatLng(institution.latitude, institution.longitude),
    );
    final stats = institution.stats;
    final figures = [
      if (stats.artworkViews > 0)
        (l10n.institutionDetailStatArtworkViews, stats.artworkViews),
      if (stats.totalVisitors > 0)
        (l10n.institutionDetailStatVisitors, stats.totalVisitors),
    ];
    if (address.isEmpty && !hasMap && website == null && figures.isEmpty) {
      return null;
    }
    // The second link and the second number start on the same grid column.
    final grid = KubusGrid.of(context);
    Widget cell(Widget child) => ConstrainedBox(
          constraints: BoxConstraints(minWidth: grid.span(2)),
          child: child,
        );
    final links = [
      if (hasMap)
        _TextLink(
          key: const ValueKey('institution-open-on-map'),
          label: l10n.commonOpenOnMap,
          onPressed: () => _openInstitutionOnMap(institution),
        ),
      if (website != null)
        _TextLink(
          key: const ValueKey('institution-website-link'),
          label: website.host,
          onPressed: () => _openExternal(website),
        ),
    ];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _readingWidth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (address.isNotEmpty)
            Text(address,
                key: const ValueKey('institution-address'),
                style: type.rowTitle),
          if (links.isNotEmpty)
            Wrap(
              spacing: grid.gap,
              children: [for (final link in links) cell(link)],
            ),
          if (figures.isNotEmpty) ...[
            // 34 under the words, part of which is the link's own room.
            SizedBox(
                height: links.isEmpty
                    ? KubusSpace.s34
                    : KubusSpace.s34 - _linkBelow),
            Wrap(
              spacing: grid.gap,
              runSpacing: KubusSpace.s21,
              children: [
                for (final figure in figures)
                  cell(Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                          NumberFormat.decimalPattern(l10n.localeName)
                              .format(figure.$2),
                          style: type.numeral),
                      Text(figure.$1, style: type.small),
                    ],
                  )),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// "Visit." falls, with the facts and their links in the column over its low
  /// end. Under the word stands only the address block.
  Widget _buildVisitSection(
    BuildContext context,
    Institution institution,
    InstitutionVisitorAccess access,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final grid = KubusGrid.of(context);
    final hours = access.openingHoursText;
    final admission = _admissionLabel(l10n, access);
    final accessibility = access.accessibilityNote;
    final booking =
        access.bookingUrl == null ? null : Uri.tryParse(access.bookingUrl!);
    final source = Uri.tryParse(access.sourceUrl);
    // Large text and very narrow pages leave half the width too little.
    final stacked =
        MediaQuery.textScalerOf(context).scale(1) >= 1.5 || grid.width < 340;
    final values = [
      if (hours != null) (l10n.institutionDetailOpeningHours, hours),
      if (admission != null) (l10n.institutionDetailAdmission, admission),
      if (accessibility != null)
        (l10n.institutionDetailAccessibility, accessibility),
    ];
    // The facts' column starts on a line of the grid: column 3 of the phone,
    // column 5 of the tablet, column 9 of the desktop.
    final columnWidth = grid.span(grid.isDesktop ? 4 : 2);
    // A hair under two columns, so that both always fit the row.
    final factWidth = grid.isDesktop && !stacked ? grid.span(2) - .001 : null;
    final links = <(String, String, Uri)>[
      if (source != null)
        (
          'institution-visitor-source-link',
          l10n.institutionDetailVisitorSourceLink,
          source
        ),
      if (booking != null)
        (
          'institution-booking-link',
          l10n.institutionDetailBookingLink,
          booking
        ),
    ];
    final column = values.isEmpty && links.isEmpty
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (values.isNotEmpty)
                Wrap(
                  spacing: grid.gap,
                  runSpacing: KubusSpace.s13,
                  children: [
                    for (final value in values)
                      SizedBox(
                        width: factWidth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(value.$1, style: type.smallStrong),
                            Text(value.$2, style: type.body),
                          ],
                        ),
                      ),
                  ],
                ),
              for (var i = 0; i < links.length; i++)
                _TextLink(
                  key: ValueKey(links[i].$1),
                  label: links[i].$2,
                  follows: i > 0,
                  onPressed: () => _openExternal(links[i].$3),
                ),
            ],
          );
    final place = _buildPlace(context, institution);
    return Padding(
      key: const ValueKey('institution-visit-section'),
      padding: const EdgeInsets.only(top: KubusSpace.s55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KubusSquareTitle(
            title: l10n.institutionDetailVisitTitle,
            slant: KubusSlant.falling,
            headingLevel: 2,
            // Beside the facts the word keeps to the two columns they leave,
            // so it stands level with their top.
            maxWidth: grid.isPhone && !stacked && column != null
                ? grid.span(2)
                : null,
            overLowEnd: stacked || column == null
                ? null
                : SizedBox(width: columnWidth, child: column),
          ),
          if (stacked && column != null)
            Align(alignment: AlignmentDirectional.topStart, child: column),
          if (place != null) ...[
            if (stacked && column != null)
              const SizedBox(height: KubusSpace.s34),
            Align(alignment: AlignmentDirectional.topStart, child: place),
          ],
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

    final Widget listing;
    if (_loading) {
      listing = _buildStateFrame(context, const _VenueLoading());
    } else if (institution == null) {
      listing = _takeoverOutcome(
        _error == null
            ? _buildGoneFrame(context, const ProfileGoneBody())
            : _buildStateFrame(context, _buildLoadFailure(context)),
        _error == null
            ? PublicEntityOutcome.notFound
            : PublicEntityOutcome.failed,
      );
    } else {
      listing = _buildPage(context, institution, publicLinkSections);
    }

    // A venue record id names a public /institutions/{id} page: the loaded
    // record tells the web takeover it is ready, and every state holds the
    // page's URL. Any other id (an account-backed institution) has no such
    // page, so it never claims one.
    return InstitutionNavigation.looksLikeInstitutionRecordId(
            widget.institutionId)
        ? PublicEntityTakeoverReady(
            type: ShareEntityType.institution,
            entityId: widget.institutionId.trim(),
            signalReady: !_loading && institution != null,
            child: listing,
          )
        : listing;
  }

  /// A failed read says so once, with Retry.
  Widget _buildLoadFailure(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      liveRegion: true,
      child: ProgrammeLoadFailure(
        message: classifyKubusFailure(_error) == KubusFailureKind.offline
            ? l10n.stateOfflineTitle
            : l10n.stateReadFailedTitle,
        onRetry: _loadInstitution,
      ),
    );
  }

  /// Loading and failed keep the record page's frame: its drawing, its Back and
  /// its place in the menu. [child] stands where the name will stand.
  Widget _buildStateFrame(BuildContext context, Widget child) {
    final l10n = AppLocalizations.of(context)!;
    final hosted = DesktopPagePresentation.maybeOf(context);
    return FamilyPageMeasure(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final grid = KubusGrid.forWidth(constraints.maxWidth);
          final title = l10n.mapMarkerSubjectTypeInstitution;
          return KubusPage(
            title: title,
            place: KubusPlace.map,
            embedded: widget.embedded || hosted != null,
            onBack: hosted?.onBack,
            coverBeside: true,
            cover: VenueCover(
              recordId: widget.institutionId.trim(),
              coverUrl: null,
              photo: const ProgrammeCoverPhoto(),
              grid: grid,
              availableHeight: constraints.maxHeight,
              semanticLabel: title,
            ),
            slivers: [
              SliverToBoxAdapter(
                child: Builder(
                  builder: (context) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The room of the kind line: beside a drawing it is as
                      // high as Share, which stands in it.
                      if (grid.isPhone)
                        Text('', style: KubusFamilyType.of(context).smallStrong)
                      else
                        const SizedBox(height: 48),
                      const SizedBox(height: KubusSpace.s8),
                      child,
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// A missing venue has its own composition, with one Back: the rail's where
  /// there is a rail.
  Widget _buildGoneFrame(BuildContext context, Widget child) {
    final hosted = DesktopPagePresentation.maybeOf(context);
    final embedded = widget.embedded || hosted != null;
    final rail = KubusIslandScope.maybeOf(context)?.uprightInset ?? 0;
    final onBack = hosted?.onBack;
    final back =
        rail == 0 && (onBack != null || !embedded && Navigator.canPop(context));
    final gutter = KubusGrid.of(context).gutter;
    final page = Scaffold(
      backgroundColor: KubusFamilyColors.of(context).ground,
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.only(left: rail),
          child: Stack(
            children: [
              Positioned.fill(child: child),
              if (back)
                PositionedDirectional(
                  start: gutter,
                  top: gutter,
                  child: KubusBackSquare(
                    size: const Size(48, 48),
                    onPressed: onBack ??
                        () => unawaited(Navigator.of(context).maybePop()),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (embedded) return page;
    // The frame is see-through where it keeps room for the island.
    return ColoredBox(
      color: KubusFamilyColors.of(context).ground,
      child: KubusPhoneDetailFrame(place: KubusPlace.map, child: page),
    );
  }
}

/// A link among the visit's facts and under the address: a 44 px target whose
/// words start where the page's text starts.
///
/// The words stand [_linkAbove] under the target's top, so a target that
/// follows a line of text reads 13 px under it. Under another link [follows]
/// raises them, so that the words of the two are 13 px apart while the targets
/// only touch.
class _TextLink extends StatelessWidget {
  const _TextLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.follows = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool follows;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          padding: follows
              ? const EdgeInsets.only(top: KubusSpace.s13 - _linkBelow)
              : const EdgeInsets.only(top: _linkAbove, bottom: _linkBelow),
          minimumSize: const Size(44, 44),
          alignment: AlignmentDirectional.topStart,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          textStyle: venueCreditStyle(context)
              .copyWith(decoration: TextDecoration.underline),
          foregroundColor: KubusFamilyColors.of(context).active,
        ),
        child: Text(label),
      );
}

/// The room over and under a link's one line of 21 in its 44 px.
const double _linkAbove = KubusSpace.s13;
const double _linkBelow = 44 - 21 - _linkAbove;

/// The loading tiles where the name will stand, said once.
class _VenueLoading extends StatelessWidget {
  const _VenueLoading();

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        label: AppLocalizations.of(context)!.commonLoading,
        child: const ExcludeSemantics(
          child: InlineLoading(
            width: 34,
            height: 34,
            tileSize: 6,
            borderRadius: BorderRadius.zero,
          ),
        ),
      );
}
