import 'dart:async';
import 'dart:math' as math;
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../../config/config.dart';
import '../../core/public_entry_navigation.dart';
import '../../features/map/controller/map_target_coordinator.dart';
import '../../features/map/shared/map_marker_overlay_presentation.dart';
import '../../features/map/shared/map_marker_selection_resolver.dart';
import '../../features/map/shared/map_screen_shared_helpers.dart';
import '../../features/map/shared/marker_signer_ready.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../models/event.dart';
import '../../models/exhibition.dart';
import '../../models/pending_action_intent.dart';
import '../../providers/events_provider.dart';
import '../../providers/exhibitions_provider.dart';
import '../../providers/pending_action_provider.dart';
import '../../providers/presence_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/map_data_controller.dart';
import '../../services/share/share_types.dart';
import '../../utils/institution_navigation.dart';
import '../../utils/map_coordinate_rules.dart';
import '../../utils/presence_marker_visit.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../widgets/map/dialogs/street_art_claims_dialog.dart';
import '../../widgets/map/marker_model.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import '../../widgets/search/kubus_search_result.dart';
import 'map_screen_base.dart';

/// Selecting and opening a marker, on either map.
mixin MapScreenTargets<T extends MapScreenWidget>
    on State<T>, MapScreenBase<T> {
  /// Restores the marker that was selected before a layout swap, once the
  /// style is ready and markers have loaded. It goes through the screen's own
  /// marker-tap path, so there is still exactly one selection owner.
  @override
  void restorePendingSelection() {
    final marker = pendingRestoreMarker;
    if (marker == null || !styleInitialized || !mounted) return;
    pendingRestoreMarker = null;
    ArtMarker? loaded;
    for (final candidate in artMarkers) {
      if (candidate.id == marker.id) {
        loaded = candidate;
        break;
      }
    }
    if (loaded == null) {
      loaded = marker;
      setState(
        () => artMarkers = List<ArtMarker>.from(artMarkers)..add(marker),
      );
      applyVisibleMarkers();
    }
    handleMarkerTap(loaded);
  }

  void handleMapIdentityChanged() {
    // Saved and found works differ between accounts, and so does the count.
    settledNearbyCount = null;
    scheduleNearbyCountSnapshot();
    final owner = refusedMapEntryAccountKey;
    if (owner != null && owner != AccountIdentity.accountKey) {
      forgetRefusedMapEntry();
    }
  }

  void rememberRefusedMapEntry(PendingActionIntent intent) {
    refusedMapEntryIntent = intent;
    refusedMapEntryAccountKey = AccountIdentity.accountKey;
  }

  void forgetRefusedMapEntry() {
    final intent = refusedMapEntryIntent;
    refusedMapEntryIntent = null;
    refusedMapEntryAccountKey = null;
    if (intent != null) {
      unawaited(pendingActionProvider?.discardOpenEntry(intent) ??
          Future<void>.value());
    }
  }

  Future<bool> _takeResumedMapEntry(
    PendingActionProvider pendingActions,
    PendingActionIntent intent,
    bool Function() sameAccount,
  ) async {
    if (!mounted || !sameAccount()) {
      await pendingActions.discardOpenEntry(intent);
      return false;
    }
    // Covered for a moment: the request stays and is resumed with the map.
    final route = ModalRoute.of(context);
    if (screenLeft || (route != null && !route.isCurrent)) {
      return false;
    }
    final taken = await pendingActions.takeOpenEntry(
      actionType: intent.actionType,
      targetType: PendingActionTargetType.marker,
      targetId: intent.targetId,
      expectedIntent: intent,
    );
    // The entry is spent now: whoever took it opens the form, even when the
    // page was covered in the moment the stored copy was being removed.
    if (taken == null || !mounted || !sameAccount()) return false;
    if (refusedMapEntryIntent?.identityKey == intent.identityKey) {
      refusedMapEntryIntent = null;
      refusedMapEntryAccountKey = null;
    }
    return true;
  }

  @override
  Future<void> resumeSettledPendingAction() async {
    final pendingActions = pendingActionProvider;
    if (!mounted || !isRouteVisible || pendingActions == null) return;
    final revision = pendingActions.settledRevision;
    if (revision <= lastHandledPendingActionRevision) return;
    lastHandledPendingActionRevision = revision;
    final intent = pendingActions.lastSettled;
    if (intent == null) return;
    if (intent.actionType.opensFormAfterConfirmation) {
      await resumeOpenMapEntry();
    }
  }

  // The form does not wait for the map's own drawing: on a device where the map
  // never draws, the person would be promised a form that never opens.
  @override
  Future<void> resumeOpenMapEntry({bool retry = false}) async {
    handleMapIdentityChanged();
    if (!AppConfig.web3Enabled ||
        openMapEntryResumeInFlight ||
        !mounted ||
        screenLeft) {
      return;
    }
    final sameAccount = kubusSameAccount(context);
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    final pendingActions = pendingActionProvider;
    if (pendingActions == null) return;

    openMapEntryResumeInFlight = true;
    try {
      final intent = pendingActions.pending ?? await pendingActions.restore();
      if (!mounted) return;
      final currentUserId =
          (context.read<ProfileProvider>().currentUser?.accountId ?? '').trim();
      final capturedByUserId = (intent?.capturedByUserId ?? '').trim();
      if (intent != null &&
          currentUserId.isNotEmpty &&
          capturedByUserId.isNotEmpty &&
          capturedByUserId != currentUserId) {
        await pendingActions.discardOpenEntry(intent);
        return;
      }
      if (capturedByUserId.isNotEmpty && currentUserId.isEmpty) return;
      if (!mounted ||
          !sameAccount() ||
          intent == null ||
          intent.status != PendingActionStatus.done ||
          intent.targetType != PendingActionTargetType.marker ||
          !intent.actionType.opensFormAfterConfirmation) {
        return;
      }
      // A refused signature is asked for again only by the person's Retry,
      // never because the map was refreshed meanwhile.
      if (!retry && refusedMapEntryIntent?.identityKey == intent.identityKey) {
        return;
      }

      ArtMarker? marker;
      final markerId = (intent.markerId ?? intent.targetId).trim();
      if (intent.actionType == PendingActionType.claimMarker) {
        if (markerId.isEmpty || markerId != intent.targetId) return;
        for (final candidate in artMarkers) {
          if (candidate.id == markerId) {
            marker = candidate;
            break;
          }
        }
        marker ??= await MapDataController().getArtMarkerById(markerId);
        if (!mounted || marker == null) return;
      } else if (intent.actionType != PendingActionType.addMarker) {
        return;
      }

      if (intent.actionType == PendingActionType.addMarker) {
        await startMarkerCreationFlow(
          position: _pendingMarkerPositionFromIntent(intent),
          resumedIntent: intent,
          takeResumedIntent: () =>
              _takeResumedMapEntry(pendingActions, intent, sameAccount),
        );
      } else if (marker != null) {
        await openStreetArtClaimsDialog(
          marker,
          resumedIntent: intent,
          takeResumedIntent: () =>
              _takeResumedMapEntry(pendingActions, intent, sameAccount),
        );
      }
    } finally {
      openMapEntryResumeInFlight = false;
    }
  }

  LatLng? _pendingMarkerPositionFromIntent(PendingActionIntent intent) {
    final latitude = double.tryParse(intent.returnArguments['lat'] ?? '');
    final longitude = double.tryParse(intent.returnArguments['lng'] ?? '');
    if (latitude == null || longitude == null) return null;
    final position = LatLng(latitude, longitude);
    return isValidMapCoordinate(position) ? position : null;
  }

  Future<bool> openMarkerById(String markerId) async {
    final id = markerId.trim();
    if (id.isEmpty) return false;
    perf.recordFetch('marker:get');
    final result = await mapTargetCoordinator.submit(
      MapTargetIntent(exactMarkerId: id, minZoom: math.max(cameraZoom, 16)),
    );
    return result == MapTargetResult.overlayOpened;
  }

  Future<bool> openMarkerBySelection({
    String? exactMarkerId,
    String? artworkId,
    String? subjectId,
    String? subjectType,
    String? preferredLabel,
    LatLng? preferredPosition,
  }) async {
    final target = MapTargetIntent(
      exactMarkerId: exactMarkerId,
      artworkId: artworkId,
      subjectId: subjectId,
      subjectType: subjectType,
      preferredLabel: preferredLabel,
      preferredPosition: preferredPosition ?? widget.initialCenter,
      minZoom: math.max(cameraZoom, 16),
    );
    if (!target.hasIdentity) return false;
    final result = await mapTargetCoordinator.submit(target);
    return result == MapTargetResult.overlayOpened;
  }

  void showMapTargetFallback(MapTargetIntent intent, MapTargetResult result) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = AppLocalizations.of(context);
    if (messenger == null || l10n == null) return;
    final message = switch (result) {
      MapTargetResult.coordinatesOnly => l10n.mapTargetMarkerUnavailableToast,
      MapTargetResult.transientFailure => l10n.entityUnavailableBody,
      _ => l10n.mapTargetNotFoundToast,
    };
    messenger.showKubusSnackBar(
      SnackBar(content: Text(message)),
      overMap: true,
    );
  }

  void signalMarkerTakeoverOutcome(
      String markerId, PublicEntityOutcome outcome) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final takeover = context.read<PublicEntityTakeoverProvider>();
        unawaited(switch (outcome) {
          PublicEntityOutcome.notFound => takeover.markEntityResolvedNotFound(
              ShareEntityType.marker,
              markerId,
            ),
          PublicEntityOutcome.failed => takeover.markEntityFailed(
              ShareEntityType.marker,
              markerId,
            ),
        });
      } catch (_) {
        // A missing takeover owner leaves this route on the unresolved fallback.
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void syncPublicMarkerUrlClaim(String? selectedMarkerId) {
    final navigation = PublicEntryNavigation.instance;
    final nextId = selectedMarkerId?.trim();
    final locale = Localizations.maybeLocaleOf(context)?.languageCode == 'sl'
        ? 'sl'
        : 'en';
    if (!kIsWeb || nextId == null || nextId.isEmpty) {
      final previousId = publicMarkerUrlClaimId;
      final hadClaim = publicMarkerUrlClaim != null;
      navigation.release(publicMarkerUrlClaim);
      publicMarkerUrlClaim = null;
      publicMarkerUrlClaimId = null;
      publicMarkerUrlLanguage = null;
      if (previousId != null) {
        navigation.abandonEntry(ShareEntityType.marker, previousId);
      }
      if (hadClaim || previousId != null) navigation.visibilityChanged();
      return;
    }
    if (publicMarkerUrlClaimId == nextId && publicMarkerUrlLanguage == locale) {
      return;
    }

    final previousId = publicMarkerUrlClaimId;
    navigation.release(publicMarkerUrlClaim);
    if (previousId != null && previousId != nextId) {
      navigation.abandonEntry(ShareEntityType.marker, previousId);
    }
    publicMarkerUrlClaim = navigation.claim(
      context,
      type: ShareEntityType.marker,
      entityId: nextId,
      localizedPath: (languageCode) =>
          PublicEntityTakeoverProvider.localizedCanonicalPath(
        ShareEntityType.marker,
        nextId,
        languageCode,
      ),
      isShowing: () =>
          mounted &&
          mapTabShown &&
          isRouteVisible &&
          kubusMapController.selectedMarkerId == nextId,
    );
    publicMarkerUrlClaimId = nextId;
    publicMarkerUrlLanguage = locale;
    navigation.visibilityChanged();
  }

  void maybeRecordPresenceVisitForMarker(ArtMarker marker) {
    if (!AppConfig.isFeatureEnabled('presence')) return;
    if (!AppConfig.isFeatureEnabled('presenceLastVisitedLocation')) return;
    final visit = presenceVisitFromMarker(marker);
    if (visit == null) return;

    if (!shouldRecordPresenceVisitForMarker(
      marker: marker,
      userLocation: userLocation,
      radiusMeters: kPresenceMarkerVisitRadiusMeters,
    )) {
      return;
    }

    try {
      context.read<PresenceProvider>().recordVisit(
            type: visit.type,
            id: visit.id,
          );
    } catch (_) {
      // A marker tap can outlive the presence provider in this route.
    }
  }

  /// Selects a marker as a tap would. For tests.
  @visibleForTesting
  void debugSelectMarkerForTest(ArtMarker marker) => handleMarkerTap(marker);

  @visibleForTesting
  void debugSelectMarkerStackForTest(List<ArtMarker> markers) {
    if (markers.isEmpty) return;
    handleMarkerTap(markers.first, stackedMarkers: markers);
  }

  @visibleForTesting
  void debugDeleteMarkerForTest(String markerId) =>
      handleMarkerDeleted(markerId);

  bool _canOpenStreetArtClaims(ArtMarker marker) {
    return KubusMarkerOverlayHelpers.canOpenStreetArtClaims(marker);
  }

  Future<void> openStreetArtClaimsDialog(
    ArtMarker marker, {
    PendingActionIntent? resumedIntent,
    Future<bool> Function()? takeResumedIntent,
  }) async {
    if (!_canOpenStreetArtClaims(marker)) return;

    final accountStillCurrent = kubusAccountHeld(context);
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      requirements: ProtectedActionRequirements.markerWriter,
      context,
      actionLabel: l10n.mapMarkerClaimButton.toLowerCase(),
      returnRoute: '/map',
      actionType: PendingActionType.claimMarker,
      targetType: PendingActionTargetType.marker,
      targetId: marker.id,
      markerId: marker.id,
      targetLabel: marker.name,
      sourceScreen: claimSourceScreen,
    );
    if (!authenticated || !mounted || !accountStillCurrent()) {
      if (resumedIntent != null &&
          (!mounted || !accountStillCurrent() || claimLeftWithRoute)) {
        unawaited(pendingActionProvider?.discardOpenEntry(resumedIntent) ??
            Future<void>.value());
      }
      return;
    }
    // Another page came over the map meanwhile: the wallet is not asked over
    // it. The entry waits and is taken up when the map is seen again.
    if (resumedIntent != null && screenLeft) return;
    final signerReady = await ensureMarkerSignerReady(
      context,
      isAccountCurrent: accountStillCurrent,
      onRetry: resumedIntent == null
          ? null
          : () => unawaited(resumeOpenMapEntry(retry: true)),
    );
    if (!signerReady) {
      if (resumedIntent != null) {
        if (!mounted || !accountStillCurrent() || screenLeft) {
          unawaited(pendingActionProvider?.discardOpenEntry(resumedIntent) ??
              Future<void>.value());
        } else {
          rememberRefusedMapEntry(resumedIntent);
        }
      }
      return;
    }
    if (!mounted || !accountStillCurrent()) {
      if (resumedIntent != null) {
        unawaited(pendingActionProvider?.discardOpenEntry(resumedIntent) ??
            Future<void>.value());
      }
      return;
    }
    if (resumedIntent != null &&
        (takeResumedIntent == null || !await takeResumedIntent())) {
      return;
    }
    if (!mounted) return;

    await StreetArtClaimsDialog.show(
      context: context,
      marker: marker,
      isMarkerOwner: KubusMarkerOverlayHelpers.markerOwnedByCurrentUser(
        marker: marker,
        profile: context.read<ProfileProvider>(),
      ),
      canUseDaoReviewActions: false,
    );
  }

  Future<void> handleMarkerPrimaryAction(
    ArtMarker marker, {
    Artwork? artwork,
    ExhibitionSummaryDto? exhibition,
    Exhibition? hydratedExhibition,
    KubusEvent? event,
  }) async {
    final requestId = ++markerOpenRequestId;
    noteMarkerOpen();
    if (kDebugMode) {
      debugPrint('[marker.tap] start id=${marker.id} type=${marker.type.name}');
    }

    try {
      if (!isCurrentMarkerOpenRequest(marker, requestId)) return;
      await _openMarkerPrimaryTarget(
        marker,
        artwork: artwork,
        exhibition: exhibition,
        hydratedExhibition: hydratedExhibition,
        event: event,
        requestId: requestId,
      );
      if (!isCurrentMarkerOpenRequest(marker, requestId)) return;
      if (kDebugMode) {
        debugPrint('[marker.tap] opened id=${marker.id}');
      }
    } on ProviderNotFoundException catch (error, stack) {
      if (kDebugMode) {
        debugPrint('[marker.tap] ProviderNotFound id=${marker.id}: $error');
        debugPrintStack(stackTrace: stack);
      }
      if (isCurrentMarkerOpenRequest(marker, requestId)) {
        _showMarkerOpenError();
      }
    } catch (error, stack) {
      if (kDebugMode) {
        debugPrint('[marker.tap] failed id=${marker.id}: $error');
        debugPrintStack(stackTrace: stack);
      }
      if (isCurrentMarkerOpenRequest(marker, requestId)) {
        _showMarkerOpenError();
      }
    }
  }

  void _showMarkerOpenError() {
    if (!mounted) return;
    final message = AppLocalizations.of(context)!.commonActionFailedToast;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(content: Text(message)),
      tone: KubusSnackBarTone.error,
      overMap: true,
    );
  }

  Future<void> _openMarkerPrimaryTarget(
    ArtMarker marker, {
    Artwork? artwork,
    ExhibitionSummaryDto? exhibition,
    Exhibition? hydratedExhibition,
    KubusEvent? event,
    required int requestId,
  }) async {
    if (!isCurrentMarkerOpenRequest(marker, requestId)) return;
    final resolvedEvent = event ??
        KubusMarkerOverlayHelpers.resolveLinkedEvent(
          marker: marker,
          events: context.read<EventsProvider>().events,
        );
    final presentation = resolveMarkerOverlayPresentation(
      marker: marker,
      locale: Localizations.localeOf(context).toLanguageTag(),
      artwork: artwork,
      event: resolvedEvent,
      exhibition: hydratedExhibition,
    );
    switch (presentation.primaryTarget) {
      case MapMarkerOverlayPrimaryTarget.exhibition:
        await _openExhibitionFromMarker(
          marker,
          exhibition,
          artwork,
          initialExhibition: hydratedExhibition,
          requestId: requestId,
        );
        return;
      case MapMarkerOverlayPrimaryTarget.event:
        await openEventFromMarker(marker, resolvedEvent, requestId: requestId);
        return;
      case MapMarkerOverlayPrimaryTarget.institution:
        await _openInstitutionFromMarker(
          marker,
          presentation.linkedSubject.id,
          requestId: requestId,
        );
        return;
      case MapMarkerOverlayPrimaryTarget.artwork:
        await openMarkerDetail(marker, artwork, requestId: requestId);
        return;
      case MapMarkerOverlayPrimaryTarget.markerInfo:
        await openMarkerInfoDetail(
          marker,
          artwork: artwork,
          event: resolvedEvent,
          exhibition: hydratedExhibition,
          requestId: requestId,
        );
        return;
    }
  }

  Future<void> _openInstitutionFromMarker(
    ArtMarker marker,
    String? linkedInstitutionId, {
    required int requestId,
  }) async {
    final institutionId =
        (linkedInstitutionId ?? marker.subjectId ?? '').trim();
    final profileTargetId = InstitutionNavigation.resolveProfileTargetId(
      institutionId: institutionId,
      data: marker.metadata,
    );
    if (institutionId.isEmpty && profileTargetId == null) {
      await openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    if (!isCurrentMarkerOpenRequest(marker, requestId)) return;
    Future<void> openInstitution() => InstitutionNavigation.open(
          context,
          institutionId: institutionId,
          profileTargetId: profileTargetId,
          data: marker.metadata,
          title: marker.subjectTitle?.trim().isNotEmpty == true
              ? marker.subjectTitle!.trim()
              : marker.name,
        );
    if (profileTargetId == null) {
      await openMarkerWithArrival(marker, openInstitution);
    } else {
      await openInstitution();
    }
  }

  Future<void> _openExhibitionFromMarker(
    ArtMarker marker,
    ExhibitionSummaryDto? exhibition,
    Artwork? artwork, {
    Exhibition? initialExhibition,
    required int requestId,
  }) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final exhibitionsProvider = context.read<ExhibitionsProvider>();

    final resolved = exhibition ?? marker.resolvedExhibitionSummary;
    final isExhibitionMarker = marker.isExhibitionMarker;

    if (resolved == null || resolved.id.isEmpty) {
      if (isExhibitionMarker) {
        await openMarkerInfoDetail(marker, requestId: requestId);
        return;
      }
      await openMarkerDetail(marker, artwork, requestId: requestId);
      return;
    }

    if (!AppConfig.isFeatureEnabled('exhibitions')) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mapExhibitionsUnavailableToast)),
        tone: KubusSnackBarTone.warning,
        overMap: true,
      );
      setState(() {});
      return;
    }

    if (BackendApiService().exhibitionsApiAvailable == false &&
        !isExhibitionMarker) {
      await openMarkerDetail(marker, artwork, requestId: requestId);
      return;
    }

    Object? fetchError;
    final fetched = initialExhibition ??
        await (() async {
          try {
            return await exhibitionsProvider.fetchExhibition(resolved.id);
          } catch (e) {
            fetchError = e;
            return null;
          }
        })();

    if (!isCurrentMarkerOpenRequest(marker, requestId)) return;

    if (fetched == null) {
      final serviceUnavailable = fetchError is BackendApiRequestException &&
          ((fetchError as BackendApiRequestException).statusCode == 503 ||
              (fetchError as BackendApiRequestException).statusCode == 502 ||
              (fetchError as BackendApiRequestException).statusCode == 522 ||
              (fetchError as BackendApiRequestException).statusCode == 523 ||
              (fetchError as BackendApiRequestException).statusCode == 524 ||
              (fetchError as BackendApiRequestException).statusCode == 530);
      if (serviceUnavailable) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.mapExhibitionsUnavailableToast)),
          tone: KubusSnackBarTone.warning,
          overMap: true,
        );
        setState(() {});
      }
      // Missing/404 exhibition: keep the user on the shared marker-detail
      // surface instead of the obsolete popup.
      await openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    await presentExhibitionFromMarker(navigator, marker, resolved.id, fetched);
  }

  Rect? markerArrivalOrigin() {
    final anchor = selectedMarkerAnchorNotifier.value;
    final mapContext = mapViewKey.currentContext;
    final renderObject = mapContext?.findRenderObject();
    if (anchor == null || renderObject is! RenderBox || !renderObject.hasSize) {
      return null;
    }
    final pin = renderObject.localToGlobal(anchor);
    return Rect.fromLTWH(pin.dx - 28, pin.dy - 56, 56, 56);
  }

  Widget? markerArrivalDrawing(ArtMarker marker) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final sheet = MarkerModelSheet.cached(dark);
    if (sheet == null) return null;
    return sheet.drawing(MarkerModel.forMarker(marker).image(selected: true));
  }

  ArtMarker? findLoadedMarkerForSearchResult(KubusSearchResult result) {
    return resolveBestMarkerCandidate(
      artMarkers,
      exactMarkerId: result.markerId,
      artworkId: result.artworkId,
      subjectId: result.subjectId,
      subjectType: result.subjectType,
      preferredLabel: result.label,
      preferredPosition: result.position,
    );
  }
}
