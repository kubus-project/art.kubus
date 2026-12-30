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
import '../../../models/art_marker.dart';
import '../../../models/pending_action_intent.dart';
import '../../../providers/pending_action_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/public_entity_takeover_provider.dart';
import '../../../providers/institution_provider.dart';
import '../../../providers/profile_package_controller.dart';
import '../../../providers/saved_items_provider.dart';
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
import '../../../utils/kubus_entity_semantics.dart';
import '../../../utils/institution_navigation.dart';
import '../../../utils/media_url_resolver.dart';
import '../../../utils/map_coordinate_rules.dart';
import '../../../utils/map_navigation.dart';
import '../../../utils/profile_handle.dart';
import '../../../utils/institution_saved_action.dart';
import '../../../utils/user_profile_navigation.dart';
import '../../../widgets/avatar_widget.dart';
import '../../../widgets/kubus_button.dart';
import '../../../widgets/detail/record_columns.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/institution/institution_logo_mark.dart';
import '../../../widgets/institution/institution_follow_button.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/detail/public_link_blocks.dart';
import '../../../widgets/detail/expandable_detail_text.dart';
import '../../../widgets/kubus_snackbar.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_kind_square.dart';
import '../../../widgets/common/kubus_square_button.dart';
import '../../../widgets/common/kubus_square_title.dart';
import '../../../widgets/public_entity_takeover_ready.dart';
import '../../../widgets/report_record.dart';
import '../../../widgets/navigation/kubus_phone_detail_frame.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../widgets/navigation/kubus_family_header.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/institution/venue_opening.dart';
import '../../../widgets/profile/family_page_measure.dart';
import '../../../widgets/detail/record_opening.dart';
import '../../../widgets/map/map_record_drawing.dart';
import '../../../widgets/unavailable_entity_scaffold.dart';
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
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final name = institution.name.trim();
    final share = _buildShare(context, institution);
    final venueActions = _buildVenueActions(context, institution);
    final isSaved =
        context.watch<SavedItemsProvider>().isInstitutionSaved(institution.id);
    final website = _websiteUri(institution.website);
    final hasMap = isValidMapCoordinate(
      LatLng(institution.latitude, institution.longitude),
    );
    final openingAction = _buildOpeningAction(
      context,
      institution,
      hasMap: hasMap,
      website: website,
    );
    final avatarUrl = MediaUrlResolver.resolveDisplayUrl(
      MediaUrlResolver.firstSafeRef(<String?>[institution.avatarUrl]),
    );
    final logoUrl = MediaUrlResolver.resolveDisplayUrl(
      MediaUrlResolver.firstSafeRef(<String?>[institution.logoUrl]),
    );
    final showLogo =
        logoUrl != null && logoUrl != coverUrl && logoUrl != avatarUrl;
    final logo = showLogo
        ? InstitutionLogoMark(
            plain: true,
            imageUrl: logoUrl,
            size: 55,
            semanticLabel: l10n.institutionDetailLogoSemanticLabel(name),
          )
        : null;
    final square = LayoutBuilder(
      builder: (context, constraints) => avatarUrl == null
          ? MapRecordDrawing(
              type: ArtMarkerType.institution,
              recordId: institution.id,
            )
          : AvatarWidget(
              key: const ValueKey<String>('institution-profile-image'),
              subjectId: institution.id,
              isInstitution: true,
              wallet: '',
              displayName: name,
              avatarUrl: avatarUrl,
              radius: constraints.maxWidth / 2,
              fetchMissingAvatar: false,
              enableProfileNavigation: false,
              showStatusIndicator: false,
            ),
    );
    final kind = institution.institutionKind;
    final kindText = kind == null ? '' : _kindLabel(l10n, kind);
    final disciplines = [
      for (final discipline in institution.disciplines)
        discipline.labelFor(Localizations.localeOf(context).languageCode),
    ];
    final access = institution.visitorAccess;
    final address = institution.address.trim();
    final hours = access?.openingHoursText;
    final visitorFacts = <RecordFact>[
      if (hours != null && hours.trim().isNotEmpty)
        RecordFact(
          label: l10n.institutionDetailOpeningHours,
          value: Text(hours.trim()),
        ),
      if (access != null)
        if (_admissionLabel(l10n, access) case final String admission
            when admission.trim().isNotEmpty)
          RecordFact(
            label: l10n.institutionDetailAdmission,
            value: Text(admission.trim()),
          ),
      if (access?.accessibilityNote case final String accessibility
          when accessibility.trim().isNotEmpty)
        RecordFact(
          label: l10n.institutionDetailAccessibility,
          value: Text(accessibility.trim()),
        ),
    ];
    final phoneVisitorFacts = <RecordFact>[
      if (access != null)
        if (_admissionLabel(l10n, access) case final String admission
            when admission.trim().isNotEmpty)
          RecordFact(
            label: l10n.institutionDetailAdmission,
            value: Text(admission.trim()),
          ),
      if (access?.accessibilityNote case final String accessibility
          when accessibility.trim().isNotEmpty)
        RecordFact(
          label: l10n.institutionDetailAccessibility,
          value: Text(accessibility.trim()),
        ),
    ];
    final phoneVisitorFactTable = phoneVisitorFacts.isEmpty
        ? null
        : RecordFactTable(facts: phoneVisitorFacts);
    final phoneMap = hasMap
        ? _TextLink(
            key: const ValueKey<String>('institution-open-on-map'),
            label: l10n.commonOpenOnMap,
            onPressed: () => _openInstitutionOnMap(institution),
          )
        : null;
    final phonePlace = RecordOpeningPhonePlace(
      label: address,
      mapAction: phoneMap,
    );
    Widget lineUnderName(bool photoOnShow) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (logo != null) logo,
            if (address.isNotEmpty && !photoOnShow)
              Text(
                address,
                key: const ValueKey<String>('institution-address'),
                style: type.body,
              ),
            if (disciplines.isNotEmpty)
              Wrap(
                spacing: KubusSpace.s13,
                runSpacing: KubusSpace.s8,
                children: [
                  for (final value in disciplines)
                    Text(value, style: type.small)
                ],
              ),
            if (institution.verifiedAccountProfile case final account?)
              if (ProfileHandle.normalize(account.username)
                  case final String handle)
                TextButton(
                  key: const ValueKey<String>('institution-verified-handle'),
                  onPressed: () => unawaited(
                    UserProfileNavigation.open(context,
                        userId: account.profileId),
                  ),
                  style: TextButton.styleFrom(
                    alignment: AlignmentDirectional.centerStart,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(44, 44),
                    textStyle: type.small
                        .copyWith(decoration: TextDecoration.underline),
                    foregroundColor: KubusFamilyColors.of(context).active,
                  ),
                  child: Text(handle),
                ),
          ],
        );
    // On the phone only Back and More stand on the picture, so Share is the
    // first entry of More.
    PopupMenuButton<int> moreMenu({required bool withShare}) =>
        PopupMenuButton<int>(
          key: const ValueKey<String>('institution-more'),
          tooltip: l10n.commonMore,
          icon: const KubusIcon(KubusGlyph.more),
          itemBuilder: (_) => [
            if (withShare)
              PopupMenuItem<int>(
                key: const ValueKey<String>('institution-share'),
                value: 0,
                child: Text(l10n.commonShare, style: type.control),
              ),
            PopupMenuItem<int>(
              value: 2,
              child: Text(
                isSaved
                    ? l10n.institutionRemoveSavedActionTooltip
                    : l10n.institutionSaveActionTooltip,
                style: type.control,
              ),
            ),
            PopupMenuItem<int>(
              value: 1,
              child: Text(l10n.commonRefresh, style: type.control),
            ),
            PopupMenuItem<int>(
              key: const ValueKey<String>('institution-report'),
              value: 3,
              child: Text(l10n.reportContentTitle, style: type.control),
            ),
          ],
          onSelected: (action) {
            if (action == 0) {
              _shareInstitution(institution);
            } else if (action == 3) {
              unawaited(reportRecord(
                context,
                type: ShareEntityType.institution,
                id: institution.id,
                title: name,
              ));
            } else if (action == 1) {
              unawaited(_loadInstitution());
            } else if (action == 2) {
              venueActions.saveAction();
            }
          },
        );
    final credit = institution.coverAttribution;
    final opening = RecordOpening(
      picture: coverUrl == null
          ? null
          : RecordOpeningPicture(
              url: coverUrl,
              semanticLabel: l10n.institutionDetailCoverSemanticLabel(name),
            ),
      square: KeyedSubtree(
        key: const ValueKey<String>('venue-cover-drawing'),
        child: square,
      ),
      kindLine: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: KubusSpace.s8,
        children: [
          const KubusKindSquare(kind: KubusEntityKind.institution),
          if (kindText.isNotEmpty) Text(kindText, style: type.smallStrong),
          if (institution.isVerified)
            Text(l10n.institutionDetailVerifiedChip, style: type.small),
        ],
      ),
      name: name,
      nameTextKey: const ValueKey<String>('venue-name'),
      actions: [if (openingAction != null) openingAction],
      lineUnderName: lineUnderName(false),
      lineUnderNameForPhoto: lineUnderName,
      description: institution.description.trim().isEmpty
          ? null
          : ExpandableDetailText(
              text: institution.description.trim(),
              style: type.lede,
            ),
      facts: visitorFacts.isEmpty
          ? const <Widget>[]
          : <Widget>[RecordFactTable(facts: visitorFacts)],
      phoneFacts: [if (phoneVisitorFactTable != null) phoneVisitorFactTable],
      phoneBareFacts: [
        if (visitorFacts.isNotEmpty) RecordFactTable(facts: visitorFacts),
        if (phoneMap != null) phoneMap,
      ],
      phoneTextBesideSquare: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hours != null)
            Text(
              hours,
              style: type.body.copyWith(
                fontWeight: FontWeight.w700,
                color: KubusFamilyColors.of(context).ink,
              ),
            ),
          phonePlace,
        ],
      ),
      headTools: [share, moreMenu(withShare: false)],
      phoneHeadTools: [moreMenu(withShare: true)],
      pictureCaption: credit == null || credit.isEmpty
          ? null
          : KeyedSubtree(
              key: const ValueKey<String>('institution-image-credits'),
              child: VenueImageCredit(
                attribution: credit,
                cover: true,
                onOpen: _openExternal,
              ),
            ),
    );
    return FamilyPageMeasure(
      child: RecordColumns(
        child: KubusPage(
          title: name,
          place: KubusPlace.map,
          embedded: widget.embedded || hosted != null,
          onBack: hosted?.onBack,
          coverFullWidth: true,
          cover: opening,
          coverHasPhoto: coverUrl != null,
          slivers: [
            const SliverToBoxAdapter(child: SizedBox(height: KubusSpace.s21)),
            SliverToBoxAdapter(
              child: ContentRise(
                child: Builder(
                  builder: (context) => _buildBody(
                    context,
                    institution,
                    coverUrl: coverUrl,
                    coverShown: false,
                    publicLinkSections: publicLinkSections,
                    venueFollow: venueActions.follow,
                  ),
                ),
              ),
            ),
          ],
        ),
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
      onPressed: () => _shareInstitution(institution),
      icon: KubusIcon(KubusGlyph.share, size: 24, color: ink),
    );
  }

  void _shareInstitution(Institution institution) =>
      ShareService().showShareSheet(
        context,
        target: ShareTarget.institution(
          institutionId: institution.id,
          title: institution.name.trim(),
        ),
        sourceScreen: 'institution_detail',
      );

  ({Widget? follow, VoidCallback saveAction}) _buildVenueActions(
    BuildContext context,
    Institution institution,
  ) {
    final name = institution.name.trim();
    final address = institution.address.trim();
    final locale = Localizations.localeOf(context).languageCode;
    final institutionRoute = '/${locale == 'sl' ? 'sl' : 'en'}/'
        '${locale == 'sl' ? 'institucije' : 'institutions'}/'
        '${Uri.encodeComponent(institution.id)}';
    final canFollowVenue = AppConfig.enableFollowing &&
        AppConfig.enableInstitutions &&
        AppConfig.enableEvents &&
        institution.id == widget.institutionId.trim() &&
        InstitutionNavigation.looksLikeInstitutionRecordId(institution.id);
    final follow = canFollowVenue
        ? InstitutionFollowButton(
            institutionId: institution.id,
            returnRoute: institutionRoute,
          )
        : null;
    void saveAction() => unawaited(toggleInstitutionSavedWithAuth(
          context,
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
        ));
    return (
      follow: follow,
      saveAction: saveAction,
    );
  }

  Widget? _buildOpeningAction(
    BuildContext context,
    Institution institution, {
    required bool hasMap,
    required Uri? website,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final directions = hasMap
        ? KubusButton(
            key: const ValueKey<String>('institution-directions-action'),
            onPressed: () => _openInstitutionOnMap(institution),
            label: l10n.commonGetDirections,
            glyph: KubusGlyph.directions,
            isFullWidth: true,
            form: true,
            horizontalPadding: KubusSpace.s8,
          )
        : null;
    final websiteAction = website == null
        ? null
        : KubusButton(
            key: const ValueKey<String>('institution-website-action'),
            onPressed: () => _openExternal(website),
            label: l10n.profileEditSocialWebsiteLabel,
            glyph: KubusGlyph.link,
            variant: KubusButtonVariant.secondary,
            isFullWidth: true,
            form: true,
            horizontalPadding: KubusSpace.s8,
          );
    if (directions == null && websiteAction == null) return null;
    if (directions == null) {
      return RecordOpeningActionPair(
        first: websiteAction!,
        firstLabel: l10n.profileEditSocialWebsiteLabel,
      );
    }
    return RecordOpeningActionPair(
      first: directions,
      firstLabel: l10n.commonGetDirections,
      second: websiteAction,
      secondLabel:
          websiteAction == null ? null : l10n.profileEditSocialWebsiteLabel,
    );
  }

  Widget _buildBody(
    BuildContext context,
    Institution institution, {
    required String? coverUrl,
    required bool coverShown,
    required List<PublicLinkSection> publicLinkSections,
    required Widget? venueFollow,
  }) {
    final l10n = AppLocalizations.of(context)!;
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
    final account = institution.verifiedAccountProfile;
    final accountUserId = account?.userId;
    final viewerIsAccount = account != null &&
        (UserProfileNavigation.isCurrentUser(context, account.profileId) ||
            UserProfileNavigation.isCurrentUser(context, accountUserId));
    final followUserId = viewerIsAccount ? null : accountUserId;
    final messageWallet =
        viewerIsAccount || account == null || !account.canMessage
            ? null
            : account.walletAddress;
    final accountName = account?.displayName ?? name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (venueFollow != null)
          RecordContent(
            child: Padding(
              padding: const EdgeInsets.only(top: KubusSpace.s21),
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: venueFollow,
              ),
            ),
          ),
        if (imported) ...[
          const SizedBox(height: KubusSpace.s21),
          RecordContent(
              child: Align(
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
          )),
        ],
        ..._buildSections(context, institution),
        if (_buildStats(context, institution) case final Widget stats)
          RecordContent(
            child: Padding(
              padding: const EdgeInsets.only(top: KubusSpace.s34),
              child: stats,
            ),
          ),
        if (account != null) ...[
          const SizedBox(height: KubusSpace.s34),
          RecordContent(
              child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _readingWidth),
              child: VenueAccountBand(
                name: accountName,
                handle: null,
                onProfile: () => unawaited(
                  UserProfileNavigation.open(context,
                      userId: account.profileId),
                ),
                // The handle under the name is the way to the account; an
                // account without one keeps the link here.
                showProfileLink:
                    ProfileHandle.normalize(account.username) == null,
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
          )),
        ],
        if (publicLinkSections.isNotEmpty)
          RecordContent(
            child: Padding(
              padding: const EdgeInsets.only(top: KubusSpace.s34),
              child: PublicLinkBlocks(
                sections: publicLinkSections,
                onOpen: (item) => unawaited(openPublicLinkItem(context, item)),
              ),
            ),
          ),
        if (showLogo && logoCredit != null && !logoCredit.isEmpty)
          RecordContent(
            child: _buildCreditsFooter(
              context,
              [logoCredit],
              coverCredited:
                  coverShown && coverCredit != null && !coverCredit.isEmpty,
            ),
          ),
        if (institution.openStreetMapSource != null)
          RecordContent(
            child: _buildDataSourcesFooter(
                context, institution.openStreetMapSource!),
          ),
      ],
    );
  }

  List<Widget> _buildSections(BuildContext context, Institution institution) {
    final access = institution.visitorAccess;
    final visit = access == null ? null : _buildVisitSection(context, access);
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
    final worksAt = ordered.indexOf(works);
    if (worksAt > 0) {
      ordered.removeAt(worksAt);
      ordered.insert(0, works);
    }
    if (shows || events) {
      ordered.insert(
        worksAt == -1 ? 0 : 1,
        VenueProgramme(
          key: ValueKey(widget.institutionId),
          institutionId: widget.institutionId.trim(),
          shows: shows,
          events: events,
        ),
      );
    }
    return ordered;
  }

  Widget? _buildStats(BuildContext context, Institution institution) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final stats = institution.stats;
    final figures = [
      if (stats.artworkViews > 0)
        (l10n.institutionDetailStatArtworkViews, stats.artworkViews),
      if (stats.totalVisitors > 0)
        (l10n.institutionDetailStatVisitors, stats.totalVisitors),
    ];
    if (figures.isEmpty) return null;
    final grid = KubusGrid.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _readingWidth),
      child: Wrap(
        spacing: grid.gap,
        runSpacing: KubusSpace.s21,
        children: [
          for (final figure in figures)
            SizedBox(
              width: grid.span(2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    NumberFormat.decimalPattern(l10n.localeName)
                        .format(figure.$2),
                    style: type.numeral,
                  ),
                  Text(figure.$1, style: type.small),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget? _buildVisitSection(
    BuildContext context,
    InstitutionVisitorAccess access,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final booking =
        access.bookingUrl == null ? null : Uri.tryParse(access.bookingUrl!);
    final source = Uri.tryParse(access.sourceUrl);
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
    if (links.isEmpty) return null;
    return Padding(
      key: const ValueKey('institution-visit-section'),
      padding: const EdgeInsets.only(top: KubusSpace.s55),
      child: RecordChapter(
        head: KubusSquareTitle(
          title: l10n.institutionDetailVisitTitle,
          slant: KubusSlant.falling,
          headingLevel: 2,
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < links.length; index++)
              _TextLink(
                key: ValueKey(links[index].$1),
                label: links[index].$2,
                follows: index > 0,
                onPressed: () => _openExternal(links[index].$3),
              ),
          ],
        ),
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
            ? _buildGoneFrame(
                context,
                UnavailableEntityScaffold(
                  reason: UnavailableEntityReason.notFound,
                  onRetry: _loadInstitution,
                  embedded: true,
                ),
              )
            : _buildStateFrame(
                context,
                UnavailableEntityScaffold(
                  reason: UnavailableEntityReason.loadFailed,
                  onRetry: _loadInstitution,
                  embedded: true,
                  scrolls: false,
                ),
                unavailable: true,
              ),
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

  /// Loading and failed keep the record page's opening and menu position.
  Widget _buildStateFrame(
    BuildContext context,
    Widget child, {
    bool unavailable = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final hosted = DesktopPagePresentation.maybeOf(context);
    return FamilyPageMeasure(
      child: RecordColumns(
        child: KubusPage(
          title: l10n.mapMarkerSubjectTypeInstitution,
          place: KubusPlace.map,
          embedded: widget.embedded || hosted != null,
          onBack: hosted?.onBack,
          coverFullWidth: true,
          coverHasPhoto: false,
          showTitle: !unavailable,
          cover: unavailable
              ? null
              : RecordOpening(
                  square: MapRecordDrawing(
                    type: ArtMarkerType.institution,
                    recordId: widget.institutionId.trim(),
                  ),
                  kindLine: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: KubusSpace.s8,
                    children: [
                      const KubusKindSquare(kind: KubusEntityKind.institution),
                      Text(
                        l10n.mapMarkerSubjectTypeInstitution,
                        style: KubusFamilyType.of(context).smallStrong,
                      ),
                    ],
                  ),
                  name: l10n.mapMarkerSubjectTypeInstitution,
                  nameTextKey:
                      const ValueKey<String>('institution-state-title'),
                  lineUnderName: child,
                ),
          slivers: unavailable
              ? <Widget>[SliverToBoxAdapter(child: child)]
              : const <Widget>[],
        ),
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
    final grid = KubusGrid.of(context);
    final gutter = grid.gutter;
    final outside = KubusGrid.outside(MediaQuery.sizeOf(context).width);
    final page = Scaffold(
      backgroundColor: KubusFamilyColors.of(context).ground,
      body: SafeArea(
        bottom: false,
        child: Padding(
          // On twelve columns the rail stands in the first one, as on the
          // loaded page; the columns are the window's, not the slot's.
          padding: EdgeInsets.only(left: grid.isDesktop ? 0 : rail),
          child: Stack(
            children: [
              Positioned.fill(child: RecordColumns(child: child)),
              if (back)
                PositionedDirectional(
                  start: outside + gutter,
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
