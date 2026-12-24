import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../widgets/inline_loading.dart';
import '../../widgets/unavailable_entity_scaffold.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/config.dart';
import '../../models/exhibition.dart';
import '../../models/event.dart';
import '../../models/institution.dart';
import '../../models/public_venue_projection.dart';
import '../../models/promotion.dart';
import '../../providers/events_provider.dart';
import '../../providers/exhibitions_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/promotion_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/public_entity_load_outcome.dart';
import '../../services/telemetry/telemetry_service.dart';
import '../../screens/collab/invites_inbox_screen.dart';
import '../../services/backend_api_service.dart'
    show BackendApiRequestException, BackendApiService;
import '../../services/share/share_service.dart';
import '../../services/event_calendar_export.dart';
import '../../services/share/share_types.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_entity_semantics.dart';
import '../../utils/map_coordinate_rules.dart';
import '../../utils/programme_schedule.dart';
import '../../utils/programme_clock.dart';
import '../../utils/poap_eligibility.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_kind_square.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/map_navigation.dart';
import '../../utils/institution_navigation.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/programme_cover_fallback.dart';
import '../../widgets/common/programme_cover.dart';
import '../../widgets/common/programme_detail_head.dart';
import '../../widgets/common/programme_action_row.dart';
import '../../widgets/common/programme_place_row.dart';
import '../../widgets/common/programme_load_failure.dart';
import '../../widgets/common/programme_host_line.dart';
import '../../widgets/common/programme_source_credit.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/collaboration_panel.dart';
import '../../widgets/promotion/promotion_builder_sheet.dart';
import '../../widgets/detail/account_reload.dart';
import '../../widgets/detail/detail_shell_components.dart';
import '../../widgets/detail/public_venue_map_action.dart';
import '../../widgets/detail/poap_detail_card.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../widgets/profile/family_page_measure.dart';
import '../../utils/design_tokens.dart';
import '../../providers/activation_prompt_provider.dart';

Uri? _publicRegistrationUri(KubusEvent event) {
  final raw = event.registrationUrl?.trim();
  if (raw == null || raw.isEmpty) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null ||
      uri.scheme.toLowerCase() != 'https' ||
      uri.host.trim().isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

class EventDetailScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  @override
  bool get ownsDesktopBack => true;

  @override
  KubusPlace get desktopPlace => KubusPlace.map;

  final String eventId;
  final KubusEvent? initialEvent;
  final bool programmePresentation;

  const EventDetailScreen({
    super.key,
    required this.eventId,
    this.initialEvent,
    this.programmePresentation = false,
  });

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen>
    with AccountReload<EventDetailScreen> {
  final _secondaryActionsKey = GlobalKey();
  final Map<String, Future<PublicVenueProjection?>> _venueProjectionFutures =
      {};

  /// Set once the event fetch has settled without an event. Only a 404 or 410
  /// is reported as removed; any other failure, and an empty result, is a
  /// retryable load failure (an outage must never read as "removed").
  UnavailableEntityReason? _unavailableReason;

  /// The route's preview belongs to the account that opened the page.
  bool _previewStale = false;
  bool _eventPoapFailed = false;
  bool _linkedExhibitionsFailed = false;
  bool _linkedExhibitionPoapsFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final events = context.read<EventsProvider>();
      final promotions = context.read<PromotionProvider?>();
      if (AppConfig.web3Enabled && promotions != null) {
        unawaited(promotions.loadConfig(force: true));
      }
      unawaited(events.recordEventView(widget.eventId, source: 'event_detail'));
      unawaited(TelemetryService().trackEventViewed(widget.eventId));
      ActivationPromptProvider.recordEntityViewFor(context);
      unawaited(_load());
    });
  }

  @override
  void reloadForAccount() {
    setState(() {
      _previewStale = true;
      _unavailableReason = null;
    });
    unawaited(_load(keepPlace: true));
  }

  Future<PublicVenueProjection?>? _venueProjectionForEvent(KubusEvent event) {
    final id = event.hasVerifiedVenue
        ? event.locationProvenance?.institutionId ?? event.venue?.id
        : event.venue?.id;
    if (id == null || !InstitutionNavigation.looksLikeInstitutionRecordId(id)) {
      return null;
    }
    return _venueProjectionFutures.putIfAbsent(
      id,
      () => BackendApiService().getPublicVenueProjection(id),
    );
  }

  /// Counts the loads; only the newest one, for the account that started it,
  /// may still report anything.
  int _loadGeneration = 0;

  /// [keepPlace] is the reload for another account; every other load is the
  /// first one or the reader's own, and returns to no earlier place.
  Future<void> _load({bool keepPlace = false}) async {
    if (!keepPlace) dropPlace();
    final events = context.read<EventsProvider>();
    final exhibitions = context.read<ExhibitionsProvider>();
    final profile = context.read<ProfileProvider>();
    final account = profile.currentUser?.accountId;
    final generation = ++_loadGeneration;
    bool superseded() => !mounted || generation != _loadGeneration;
    bool current() =>
        !superseded() && profile.currentUser?.accountId == account;
    if (mounted) {
      setState(() {
        _eventPoapFailed = false;
        _linkedExhibitionsFailed = false;
        _linkedExhibitionPoapsFailed = false;
      });
    }
    UnavailableEntityReason? reason;
    try {
      final event = await events.fetchEvent(widget.eventId, force: true);
      if (event == null) reason = UnavailableEntityReason.loadFailed;
    } catch (error) {
      // Provider handles errors. Only the API's own 404/410 says the entity is
      // gone; the public read reports it as `Request failed: 404`, not always
      // as a BackendApiRequestException.
      reason = isEntityNotFoundError(error)
          ? UnavailableEntityReason.notFound
          : UnavailableEntityReason.loadFailed;
    }
    if (superseded()) return;
    if (current() && _unavailableReason != reason) {
      setState(() => _unavailableReason = reason);
    }
    if (current()) reason == null ? restorePlace() : dropPlace();
    // The event's own POAP and linked exhibitions are independent sections;
    // their failures stay local and never block the page.
    try {
      await events.fetchEventPoap(widget.eventId, force: true);
    } catch (e) {
      debugPrint('EventDetailScreen: event POAP load failed: $e');
      if (current()) setState(() => _eventPoapFailed = true);
    }
    if (superseded()) return;
    try {
      await events.loadEventExhibitions(widget.eventId, refresh: true);
      if (superseded()) return;
      final loadedExhibitions = events.exhibitionsForEvent(widget.eventId);
      try {
        await Future.wait(
          loadedExhibitions.map(
            (exhibition) =>
                exhibitions.fetchExhibitionPoap(exhibition.id, force: true),
          ),
        );
      } catch (e) {
        debugPrint('EventDetailScreen: linked exhibition POAP load failed: $e');
        if (current()) setState(() => _linkedExhibitionPoapsFailed = true);
      }
    } catch (e) {
      debugPrint('EventDetailScreen: linked exhibitions load failed: $e');
      if (current()) setState(() => _linkedExhibitionsFailed = true);
    }
    if (current() && reason == null) restorePlace(last: true);
  }

  bool _canManageEvent(KubusEvent event) {
    final role = (event.myRole ?? '').trim().toLowerCase();
    return role == 'owner' ||
        role == 'admin' ||
        role == 'publisher' ||
        role == 'editor' ||
        role == 'curator';
  }

  bool _canPromoteEvent(KubusEvent event) {
    final role = (event.myRole ?? '').trim().toLowerCase();
    final canPublish =
        role == 'owner' || role == 'admin' || role == 'publisher';
    // Paid promotion is bought outside the store's billing: web only.
    return AppConfig.web3Enabled &&
        context.read<PromotionProvider?>()?.isOpen == true &&
        canPublish &&
        event.isPublished &&
        event.id.trim().isNotEmpty;
  }

  Future<void> _openPromotionFlow(KubusEvent event) async {
    if (!mounted || !_canPromoteEvent(event)) return;
    final asked = accountChanges;
    await showPromotionBuilderSheet(
      onRouteOpened: (route) => closeWithAccount(route, since: asked),
      context: context,
      entityType: PromotionEntityType.event,
      entityId: event.id,
      entityLabel: event.title,
    );
  }

  Future<void> _openRegistration(Uri uri) async {
    bool opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (error) {
      debugPrint('EventDetailScreen: registration link failed: $error');
    }
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context)!.commonActionFailedToast),
      ),
      tone: KubusSnackBarTone.error,
    );
  }

  Future<void> _toggleEventSaved(KubusEvent event) async {
    final l10n = AppLocalizations.of(context)!;
    final returnRoute =
        context.read<PublicEntityTakeoverProvider>().returnRouteFor(
                  ShareEntityType.event,
                  event.id,
                ) ??
            Uri.base.path;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonSave.toLowerCase(),
      returnRoute: returnRoute,
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.event,
      targetId: event.id,
      targetLabel: event.title,
      sourceScreen: 'event_detail',
    );
    if (!authenticated || !mounted) return;
    await context.read<SavedItemsProvider>().toggleEventSaved(event.id);
  }

  Future<void> _addEventToCalendar(KubusEvent event) async {
    final content = EventCalendarExport.build(event);
    if (content == null) return;
    final anchor = _secondaryActionsKey.currentContext?.findRenderObject();
    final shareOrigin = anchor is RenderBox && anchor.hasSize
        ? anchor.localToGlobal(Offset.zero) & anchor.size
        : null;
    // What comes back belongs to the account that asked.
    final asked = accountChanges;
    bool left() => !mounted || asked != accountChanges;
    try {
      await SharePlus.instance.share(
        ShareParams(
          title: AppLocalizations.of(context)!.eventAddToCalendar,
          files: [
            XFile.fromData(
              utf8.encode(content),
              mimeType: 'text/calendar; charset=utf-8',
              name: 'event.ics',
            ),
          ],
          fileNameOverrides: const ['event.ics'],
          downloadFallbackEnabled: true,
          sharePositionOrigin: shareOrigin,
        ),
      );
    } catch (error) {
      debugPrint('EventDetailScreen: calendar export failed: $error');
      if (mounted && !left()) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.commonActionFailedToast,
            ),
          ),
        );
      }
    }
  }

  Future<void> _claimEventPoap() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final events = context.read<EventsProvider>();
    final current = events.poapStatusFor(widget.eventId);
    if (!AppConfig.web3Enabled ||
        current == null ||
        current.claimed ||
        events.isPoapClaiming) {
      return;
    }

    // What comes back belongs to the account that asked.
    final asked = accountChanges;
    bool left() => !mounted || asked != accountChanges;
    try {
      final status = await events.claimEventPoap(widget.eventId);
      if (left()) return;
      if (status == null) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.eventDetailPoapClaimFailedToast)),
          tone: KubusSnackBarTone.warning,
        );
        return;
      }
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.eventDetailPoapClaimSuccessToast)),
        tone: KubusSnackBarTone.success,
      );
    } on BackendApiRequestException catch (e) {
      if (left()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(e.userMessage)),
        tone: KubusSnackBarTone.error,
      );
    } catch (e) {
      debugPrint('EventDetailScreen: claim event POAP failed: $e');
      if (left()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.eventDetailPoapClaimFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  void _openExhibition(Exhibition exhibition) {
    unawaited(
      CreatorShellNavigation.openExhibitionDetailWorkspace(
        context,
        exhibitionId: exhibition.id,
        initialExhibition: exhibition,
        titleOverride: exhibition.title,
      ),
    );
  }

  Future<void> _showLinkExhibitionsDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final events = context.read<EventsProvider>();
    final exhibitionsProvider = context.read<ExhibitionsProvider>();
    final isPublicEditorialEntry = widget.programmePresentation ||
        isCanonicalPublicEntityView(context, type: 'event', id: widget.eventId);

    final asked = accountChanges;
    bool left() => !mounted || asked != accountChanges;
    try {
      await exhibitionsProvider.loadExhibitions(mine: true, refresh: true);
    } catch (_) {
      // Provider reports its own errors; fall through to what we have.
    }
    if (!mounted || left()) return;

    final alreadyLinked =
        events.exhibitionsForEvent(widget.eventId).map((e) => e.id).toSet();
    final candidates = exhibitionsProvider.myExhibitions
        .where((e) => !alreadyLinked.contains(e.id))
        .toList();

    if (candidates.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.eventCreatorNoExhibitionsToLink)),
      );
      return;
    }

    final selectedIds = <String>{};
    final confirmed = await showKubusDialog<bool>(
      context: context,
      useBackdropFilterOverride: !isPublicEditorialEntry,
      builder: (dialogContext) {
        closeWithAccount(ModalRoute.of(dialogContext), since: asked);
        return StatefulBuilder(
          builder: (context, setLocalState) {
            return KubusAlertDialog(
              opaque: isPublicEditorialEntry,
              title: Text(
                l10n.selectExhibitionsDialogTitle,
                style: KubusTypography.inter(fontWeight: FontWeight.w700),
              ),
              content: SizedBox(
                width: 520,
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: candidates.length,
                  itemBuilder: (context, index) {
                    final exhibition = candidates[index];
                    final checked = selectedIds.contains(exhibition.id);
                    return CheckboxListTile(
                      value: checked,
                      onChanged: (v) {
                        setLocalState(() {
                          if (v == true) {
                            selectedIds.add(exhibition.id);
                          } else {
                            selectedIds.remove(exhibition.id);
                          }
                        });
                      },
                      title: Text(
                        exhibition.title,
                        style: KubusTypography.inter(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(
                    l10n.commonCancel,
                    style: KubusTypography.inter(),
                  ),
                ),
                FilledButton(
                  onPressed: selectedIds.isEmpty
                      ? null
                      : () => Navigator.of(dialogContext).pop(true),
                  child: Text(
                    l10n.commonLink,
                    style: KubusTypography.inter(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || selectedIds.isEmpty) return;

    try {
      await events.linkEventExhibitions(widget.eventId, selectedIds.toList());
      if (left()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonSavedToast)),
        tone: KubusSnackBarTone.success,
      );
    } on BackendApiRequestException catch (e) {
      if (left()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(e.userMessage)),
        tone: KubusSnackBarTone.error,
      );
    } catch (e) {
      debugPrint('EventDetailScreen: link exhibitions failed: $e');
      if (left()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  Future<void> _unlinkExhibition(Exhibition exhibition) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final events = context.read<EventsProvider>();
    // What comes back belongs to the account that asked.
    final asked = accountChanges;
    bool left() => !mounted || asked != accountChanges;
    try {
      await events.unlinkEventExhibition(widget.eventId, exhibition.id);
      if (left()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonSavedToast)),
        tone: KubusSnackBarTone.success,
      );
    } catch (e) {
      debugPrint('EventDetailScreen: unlink exhibition failed: $e');
      if (left()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  Future<void> _createExhibitionForEvent() async {
    await CreatorShellNavigation.openExhibitionCreatorWorkspace(
      context,
      eventId: widget.eventId,
    );
    if (!mounted) return;
    unawaited(
      context
          .read<EventsProvider>()
          .loadEventExhibitions(widget.eventId, refresh: true)
          .catchError((_) => const <Exhibition>[]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final isPublicEntityView = isCanonicalPublicEntityView(
      context,
      type: 'event',
      id: widget.eventId,
    );
    final isPublicEditorialEntry =
        isPublicEntityView || widget.programmePresentation;
    final hosted = DesktopPagePresentation.maybeOf(context) != null;
    final events = context.watch<EventsProvider>();
    final isSignedIn = context.watch<ProfileProvider>().isSignedIn;
    final promotionsOpen = context.watch<PromotionProvider?>()?.isOpen ?? false;
    final savedItems = context.watch<SavedItemsProvider>();

    final loadedEvent = events.eventById(widget.eventId);
    final confirmedAbsent = events.isEventConfirmedAbsent(widget.eventId);
    final initialEvent = !confirmedAbsent &&
            !_previewStale &&
            widget.initialEvent?.id == widget.eventId
        ? widget.initialEvent
        : null;
    final exactEvent = loadedEvent ?? initialEvent;
    if (confirmedAbsent ||
        (_unavailableReason == UnavailableEntityReason.notFound &&
            loadedEvent == null) ||
        (_unavailableReason != null &&
            exactEvent == null &&
            !events.isDetailLoading)) {
      final unavailable = UnavailableEntityScaffold(
        entityLabel: l10n.mapMarkerSubjectTypeEvent,
        reason: confirmedAbsent
            ? UnavailableEntityReason.notFound
            : _unavailableReason!,
        publicEntityView: isPublicEntityView,
        showAppBar: !hosted && !isPublicEntityView,
        onRetry: () {
          setState(() => _unavailableReason = null);
          unawaited(_load());
        },
      );
      final unavailablePage = hosted || isPublicEntityView
          ? KubusPage(
              title: l10n.mapMarkerSubjectTypeEvent,
              place: KubusPlace.map,
              embedded: hosted,
              onBack: DesktopPagePresentation.maybeOf(context)?.onBack,
              slivers: [
                SliverFillRemaining(hasScrollBody: false, child: unavailable),
              ],
            )
          : unavailable;
      return PublicEntityTakeoverOutcome(
        type: ShareEntityType.event,
        entityId: widget.eventId,
        outcome: confirmedAbsent ||
                (_unavailableReason == UnavailableEntityReason.notFound &&
                    loadedEvent == null)
            ? PublicEntityOutcome.notFound
            : PublicEntityOutcome.failed,
        child: FamilyPageMeasure(child: unavailablePage),
      );
    }
    final event = exactEvent ??
        KubusEvent(id: widget.eventId, title: l10n.mapMarkerSubjectTypeEvent);

    final exhibitions = events.exhibitionsForEvent(widget.eventId);
    final exhibitionsProvider = context.watch<ExhibitionsProvider>();
    // A route preview can outlive an account change. Only the provider's
    // current record can supply permissions for this mounted screen.
    final canPromote =
        promotionsOpen && loadedEvent != null && _canPromoteEvent(loadedEvent);
    final canManage = loadedEvent != null && _canManageEvent(loadedEvent);
    final eventPoap = events.poapStatusFor(widget.eventId);

    final embedded = hosted;
    final content = IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(48),
          foregroundColor: colors.ink,
          shape: const RoundedRectangleBorder(),
          visualDensity: VisualDensity.standard,
        ),
      ),
      child: ProgrammeCoverPhotoGate(
        imageUrl: MediaUrlResolver.resolveDisplayUrl(event.coverUrl),
        builder: (context, photo) => LayoutBuilder(
          builder: (context, constraints) {
            final grid = KubusGrid.forWidth(constraints.maxWidth);
            final isWide = grid.isDesktop;
            // No photograph, one still loading and one that failed all open on the
            // drawing.
            final drawn = photo.size == null;
            // Beside a drawing More stands in the head; over a photograph it floats
            // on it.
            final moreInHead = isWide || drawn && !grid.isPhone;
            final hasValidCoordinates = isUsableMapCoordinate(
              event.lat,
              event.lng,
            );
            final rawInstitutionId = event.hasVerifiedVenue
                ? event.locationProvenance?.institutionId ?? event.venue?.id
                : event.venue?.id;
            final linkedInstitutionId = rawInstitutionId != null &&
                    InstitutionNavigation.looksLikeInstitutionRecordId(
                      rawInstitutionId,
                    )
                ? rawInstitutionId
                : null;
            final mapAction = event.hasVerifiedVenue &&
                    hasValidCoordinates &&
                    linkedInstitutionId == null
                ? () => MapNavigation.open(
                      context,
                      center: LatLng(event.lat!, event.lng!),
                      zoom: 16,
                      autoFollow: false,
                    )
                : null;
            final calendar = isPublicEditorialEntry &&
                !ProgrammeScheduleProjection.eventHasEnded(event) &&
                !const {
                  'cancelled',
                  'canceled',
                  'ended',
                }.contains(event.scheduleStatus?.trim().toLowerCase()) &&
                EventCalendarExport.build(event) != null;
            final scheduleStatus =
                (event.scheduleStatus ?? '').trim().toLowerCase();
            final registrationUri =
                !ProgrammeScheduleProjection.eventHasEnded(event) &&
                        !const {'cancelled', 'canceled', 'ended'}
                            .contains(scheduleStatus)
                    ? _publicRegistrationUri(event)
                    : null;
            final type = KubusFamilyType.of(context);
            final more = PopupMenuButton<int>(
              key: !isWide ? _secondaryActionsKey : null,
              tooltip: l10n.commonMore,
              icon: const KubusIcon(KubusGlyph.more),
              color: colors.ground,
              elevation: 0,
              shape: RoundedRectangleBorder(
                side: BorderSide(color: colors.ink),
              ),
              itemBuilder: (_) => [
                if (!isWide && calendar)
                  PopupMenuItem(
                    value: 0,
                    child: Text(l10n.eventAddToCalendar, style: type.control),
                  ),
                PopupMenuItem(
                  value: 1,
                  child: Text(l10n.commonRefresh, style: type.control),
                ),
              ],
              onSelected: (action) {
                if (action == 0) {
                  unawaited(_addEventToCalendar(event));
                } else {
                  unawaited(_load());
                }
              },
            );
            final saved = savedItems.isEventSaved(event.id);
            final actions = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (registrationUri != null) ...[
                  Semantics(
                    button: true,
                    hint: registrationUri.host,
                    child: SizedBox(
                      width: isWide ? 220 : double.infinity,
                      child: KubusButton(
                        onPressed: () =>
                            unawaited(_openRegistration(registrationUri)),
                        label: l10n.eventDetailRegister,
                        isFullWidth: !isWide,
                        form: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: KubusSpace.s8),
                  Text(
                    l10n.eventDetailRegisterOpens(registrationUri.host),
                    style: type.small,
                  ),
                  if (isWide && calendar)
                    const SizedBox(height: KubusSpace.s13),
                ],
                if (isWide && calendar)
                  Tooltip(
                    key: _secondaryActionsKey,
                    message: l10n.eventAddToCalendar,
                    excludeFromSemantics: true,
                    child: OutlinedButton.icon(
                      onPressed: () => unawaited(_addEventToCalendar(event)),
                      icon: const KubusIcon(KubusGlyph.event, size: 20),
                      label: Text(l10n.eventAddToCalendar),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(220, 55),
                        shape: const RoundedRectangleBorder(),
                        side: BorderSide(color: colors.ink, width: 2),
                        textStyle: type.control,
                        foregroundColor: colors.ink,
                      ),
                    ),
                  ),
                if (registrationUri != null && isWide && calendar)
                  const SizedBox(height: KubusSpace.s13),
                if (registrationUri != null && !(isWide && calendar))
                  const SizedBox(height: KubusSpace.s21),
                ProgrammeActionRow(
                  label: l10n.subjectActionsSocialHeading,
                  leadingGlyph: KubusGlyph.save,
                  children: [
                    Semantics(
                      toggled: saved,
                      child: IconButton(
                        tooltip:
                            saved ? l10n.commonSavedToast : l10n.commonSave,
                        style: IconButton.styleFrom(
                          alignment: AlignmentDirectional.centerStart,
                          padding: EdgeInsets.zero,
                        ),
                        // Nothing to keep or send before the record
                        // or its preview is here.
                        onPressed: exactEvent == null
                            ? null
                            : () => unawaited(_toggleEventSaved(event)),
                        icon: KubusIcon(
                          KubusGlyph.save,
                          size: 24,
                          color: saved ? colors.active : colors.ink,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.commonShare,
                      icon: const KubusIcon(KubusGlyph.share, size: 24),
                      onPressed: exactEvent == null
                          ? null
                          : () => ShareService().showShareSheet(
                                context,
                                target: ShareTarget.event(
                                  eventId: event.id,
                                  title: event.title,
                                ),
                                sourceScreen: 'event_detail',
                              ),
                    ),
                    IconButton(
                      tooltip: l10n.eventDetailInvitesTooltip,
                      icon: const KubusIcon(KubusGlyph.mail, size: 24),
                      onPressed: () => openInShell(
                        context,
                        page: const InvitesInboxScreen(embedded: true),
                        phonePage: const InvitesInboxScreen(),
                        title: l10n.eventDetailInvitesTooltip,
                      ),
                    ),
                  ],
                ),
              ],
            );
            final details = _EventDetails(
              event: event,
              venueProjection: _venueProjectionForEvent(event),
              showPublicationStatus: canManage && !isPublicEntityView,
              mapAction: mapAction,
              actions: actions,
              actionsStartWithIcons:
                  !(registrationUri != null || isWide && calendar),
              more: moreInHead ? more : null,
            );

            final eventPoapCard = _EventPoapCard(
              poap: eventPoap,
              isLoading: events.isPoapLoading,
              hasFailed: _eventPoapFailed,
              isClaiming: events.isPoapClaiming,
              isSignedIn: isSignedIn,
              onClaim: _claimEventPoap,
              onRetry: () => unawaited(_load()),
            );

            final exhibitionPoapSection = _LinkedExhibitionPoapSection(
              exhibitions: exhibitions,
              exhibitionsProvider: exhibitionsProvider,
              isSignedIn: isSignedIn,
              isLoading: exhibitionsProvider.isPoapLoading,
              // The event's own badge line, with its Retry, already says
              // it and loads both again.
              hasFailed: _linkedExhibitionPoapsFailed &&
                  !(_eventPoapFailed && (eventPoap != null || isSignedIn)),
              onRetry: () => unawaited(_load()),
            );

            final linkedExhibitionsSection = _LinkedExhibitionsSection(
              exhibitions: exhibitions,
              canManage: canManage,
              isSyncing: events.isRelationSyncing,
              hasFailed: _linkedExhibitionsFailed,
              relatedPoapSection: exhibitionPoapSection,
              onRetry: () => unawaited(_load()),
              onOpen: _openExhibition,
              onLink: _showLinkExhibitionsDialog,
              onCreate: _createExhibitionForEvent,
              onUnlink: _unlinkExhibition,
            );

            final accountId = context
                .watch<ProfileProvider>()
                .currentUser
                ?.accountId
                ?.trim()
                .toLowerCase();
            final canEdit = loadedEvent != null &&
                ((accountId != null &&
                        accountId.isNotEmpty &&
                        accountId ==
                            loadedEvent.host?.id.trim().toLowerCase()) ||
                    const {
                      'owner',
                      'admin',
                      'publisher',
                      'editor',
                    }.contains(loadedEvent.myRole?.trim().toLowerCase()));
            final tools = <Widget>[
              if (canPromote)
                Tooltip(
                  message: l10n.eventDetailPromoteTooltip,
                  child: TextButton.icon(
                    style: _onTextEdge,
                    icon: const KubusIcon(KubusGlyph.chart),
                    label: Text(l10n.eventDetailPromoteLabel),
                    onPressed: () => _openPromotionFlow(event),
                  ),
                ),
              if (canEdit)
                Tooltip(
                  message: l10n.eventCreatorShellEditTitle,
                  child: TextButton.icon(
                    style: _onTextEdge,
                    icon: const KubusIcon(KubusGlyph.edit),
                    label: Text(l10n.eventCreatorShellEditTitle),
                    onPressed: () =>
                        CreatorShellNavigation.openEventCreatorWorkspace(
                      context,
                      initialEvent: event,
                    ),
                  ),
                ),
              // The panel applies its own gates; a visitor has no session.
              if (loadedEvent != null && isSignedIn)
                CollaborationPanel(
                  entityType: 'events',
                  entityId: widget.eventId,
                  myRole: loadedEvent.myRole,
                  onOwnedRouteOpened: closeWithAccount,
                ),
            ];
            final host = event.host;
            final body = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                details,
                if (host != null) _sectionAbove(ProgrammeHostLine(host: host)),
                eventPoapCard,
                if (exhibitions.isNotEmpty ||
                    canManage ||
                    _linkedExhibitionsFailed)
                  linkedExhibitionsSection
                else
                  exhibitionPoapSection,
                if (tools.isNotEmpty)
                  _sectionAbove(
                    Column(
                      key: const ValueKey<String>('programme-event-tools'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: tools,
                    ),
                  ),
                _EventSources(event: event),
              ],
            );
            return Stack(
              children: [
                KubusPage(
                  title: event.title,
                  place: KubusPlace.map,
                  embedded: embedded,
                  onBack: DesktopPagePresentation.maybeOf(context)?.onBack,
                  actions: moreInHead ? null : more,
                  coverBeside: drawn,
                  cover: _EventCover(
                    photo: photo,
                    event: event,
                    grid: grid,
                    availableHeight: constraints.maxHeight -
                        MediaQuery.paddingOf(context).vertical,
                  ),
                  slivers: [SliverToBoxAdapter(child: body)],
                ),
                if (events.isDetailLoading)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: InlineLoading(height: 4, color: colors.active),
                  ),
              ],
            );
          },
        ),
      ),
    );
    return PublicEntityTakeoverReady(
      type: ShareEntityType.event,
      entityId: exactEvent?.id ?? widget.eventId,
      signalReady: exactEvent != null,
      child: FamilyPageMeasure(child: keepPlace(content)),
    );
  }
}

/// A text button whose icon starts where the page's text starts.
final ButtonStyle _onTextEdge = TextButton.styleFrom(
  padding: EdgeInsets.zero,
  minimumSize: const Size(48, 48),
  alignment: AlignmentDirectional.centerStart,
);

/// Sections never touch the one above; an absent one takes no room.
Widget _sectionAbove(Widget child) => Padding(
      padding: const EdgeInsets.only(top: KubusSpace.s34),
      child: child,
    );

class _EventCover extends StatelessWidget {
  const _EventCover({
    required this.event,
    required this.grid,
    required this.availableHeight,
    required this.photo,
  });
  final KubusEvent event;
  final KubusGrid grid;
  final double availableHeight;
  final ProgrammeCoverPhoto photo;
  @override
  Widget build(BuildContext context) {
    final url = MediaUrlResolver.resolveDisplayUrl(event.coverUrl);
    final drawing = ProgrammeCoverFallback(
      kind: ProgrammeCoverKind.event,
      recordId: event.id,
    );
    return ProgrammeCoverOpening(
      pictureKey: const ValueKey<String>('public-event-cover'),
      grid: grid,
      drawing: drawing,
      drawingAspectRatio: 2,
      drawingBleedsOnPhone: true,
      photographBuilder: photo.size == null
          ? null
          : (onImageSize) => ProgrammePhotoImage(
                imageUrl: url!,
                onImageSize: onImageSize,
                fallback: drawing,
              ),
      photoIdentity: url,
      knownAspectRatio:
          photo.size == null ? null : photo.size!.width / photo.size!.height,
      drawingCaption: photo.retry == null
          ? null
          : ProgrammeLoadFailure(
              message: AppLocalizations.of(context)!.workPhotoFailed,
              onRetry: photo.retry!,
            ),
      availableHeight: availableHeight.clamp(80, double.infinity) * .9,
    );
  }
}

class _EventDetails extends StatelessWidget {
  const _EventDetails({
    required this.event,
    required this.venueProjection,
    required this.showPublicationStatus,
    required this.mapAction,
    required this.actions,
    required this.actionsStartWithIcons,
    required this.more,
  });
  final KubusEvent event;
  final Future<PublicVenueProjection?>? venueProjection;
  final bool showPublicationStatus;
  final VoidCallback? mapAction;
  final Widget actions;
  final bool actionsStartWithIcons;
  final Widget? more;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final material = MaterialLocalizations.of(context);
    final use24Hours = programmeUses24HourClock(
      isBrowser: kIsWeb,
      devicePreference: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final schedule = ProgrammeScheduleProjection.forEvent(
      event,
      locale: l10n.localeName,
      now: DateTime.now(),
      use24HourFormat: use24Hours,
      formatTime: (value, {required use24HourFormat}) =>
          material.formatTimeOfDay(
        TimeOfDay.fromDateTime(value),
        alwaysUse24HourFormat: use24HourFormat,
      ),
      words: ProgrammeRangeWords.of(l10n),
      formatZone: l10n.eventDetailScheduleTimeZone,
    );
    final venue = event.venue;
    final venueInstitutionId = event.hasVerifiedVenue
        ? event.locationProvenance?.institutionId ?? venue?.id
        : venue?.id;
    final institutionId = venueInstitutionId != null &&
            InstitutionNavigation.looksLikeInstitutionRecordId(
              venueInstitutionId,
            )
        ? venueInstitutionId
        : null;
    final placeName = venue?.name ?? event.locationName?.trim() ?? '';
    final placeAddress = venue?.city ?? event.city?.trim() ?? '';

    final scheduleStatus = (event.scheduleStatus ?? '').trim().toLowerCase();
    final scheduleLabel = switch (scheduleStatus) {
      'postponed' => l10n.eventScheduleStatus('postponed'),
      'cancelled' || 'canceled' => l10n.eventScheduleStatus('cancelled'),
      'ended' => l10n.programmeEnded,
      _ when schedule.isEnded => l10n.programmeEnded,
      _ => '',
    };
    final hasPlace = placeName.isNotEmpty ||
        placeAddress.isNotEmpty ||
        mapAction != null ||
        institutionId != null;
    final hasStatus =
        showPublicationStatus && (event.status ?? '').trim().isNotEmpty;
    final description = event.description?.trim() ?? '';
    final price = _entryPrice(event, l10n);
    final capacity = event.capacity != null && event.capacity! > 0
        ? l10n.eventDetailCapacity(event.capacity!)
        : null;
    final entryFacts = <String>[
      if (price != null) price,
      if (capacity != null) capacity,
    ];
    final kind = _eventKindLabel(l10n, event.eventType);
    const typeStatusSeparator = '\u00b7';
    final kindWithStatus = scheduleLabel.isEmpty
        ? kind
        : '$kind $typeStatusSeparator $scheduleLabel';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: KubusSpace.s8,
                children: [
                  const KubusKindSquare(kind: KubusEntityKind.event),
                  if (event.eventType?.trim().isEmpty ?? true)
                    Text(
                      scheduleLabel.isEmpty
                          ? l10n.mapMarkerSubjectTypeEvent
                          : '${l10n.mapMarkerSubjectTypeEvent} · $scheduleLabel',
                      style: type.smallStrong,
                    ),
                  if (event.eventType?.trim().isNotEmpty == true)
                    KeyedSubtree(
                      key: const ValueKey<String>('public-event-kind'),
                      child: Text(
                        kindWithStatus,
                        style: type.smallStrong,
                      ),
                    ),
                  if (hasStatus)
                    Text(
                      _labelForStatus(l10n, event.status),
                      style: type.small.copyWith(fontSize: 15, height: 21 / 15),
                    ),
                ],
              ),
            ),
            if (more != null) more!,
          ],
        ),
        const SizedBox(height: KubusSpace.s8),
        ProgrammeRecordName(
          event.title,
          desktop: KubusGrid.of(context).isDesktop,
          semanticsKey: const ValueKey<String>('public-event-title-heading'),
          textKey: const ValueKey<String>('public-event-title'),
        ),
        if (schedule.shape != ProgrammeScheduleShape.none) ...[
          const SizedBox(height: KubusSpace.s21),
          KeyedSubtree(
            key: const ValueKey<String>('public-event-schedule'),
            child: ProgrammeScheduleHead(
              projection: schedule,
              desktop: KubusGrid.of(context).isDesktop,
            ),
          ),
        ],
        if (hasPlace) ...[
          const SizedBox(height: KubusSpace.s21),
          _PublicEventPlaceRow(
            name: placeName.isEmpty ? placeAddress : placeName,
            address: placeName.isEmpty ? '' : placeAddress,
            mapAction: mapAction,
            institutionId: institutionId,
            projection: venueProjection,
            itemId: event.id,
          ),
        ],
        if (entryFacts.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s21),
          KeyedSubtree(
            key: const ValueKey<String>('event-entry-facts'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var index = 0; index < entryFacts.length; index++) ...[
                  if (index > 0) const SizedBox(height: KubusSpace.s8),
                  Text(entryFacts[index], style: type.body),
                ],
              ],
            ),
          ),
          const SizedBox(height: KubusSpace.s21),
        ] else
          // Under the place row both targets are 48 px, so 8 reads as 34.
          SizedBox(
            height: hasPlace && actionsStartWithIcons
                ? KubusSpace.s8
                : KubusSpace.s21,
          ),
        KeyedSubtree(
          key: const ValueKey<String>('programme-actions'),
          child: actions,
        ),
        if (description.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s21),
          ExpandableDetailText(text: description, style: type.body),
        ],
      ],
    );
  }

  static String _labelForStatus(AppLocalizations l10n, String? raw) {
    final value = (raw ?? '').trim().toLowerCase();
    if (value.isEmpty) return l10n.commonUnknown;
    if (value == 'published') return l10n.commonPublished;
    if (value == 'draft') return l10n.commonDraft;
    return value;
  }

  static String _eventKindLabel(AppLocalizations l10n, String? raw) =>
      switch (raw?.trim().toLowerCase()) {
        'workshop' => l10n.eventCreatorEventTypeWorkshop,
        'talk' => l10n.eventCreatorEventTypeTalk,
        'performance' => l10n.eventCreatorEventTypePerformance,
        'conference' => l10n.eventCreatorEventTypeConference,
        'gallery_opening' => l10n.eventCreatorEventTypeGalleryOpening,
        'auction' => l10n.eventCreatorEventTypeAuction,
        _ => l10n.mapMarkerSubjectTypeEvent,
      };

  static String? _entryPrice(KubusEvent event, AppLocalizations l10n) {
    if (event.isFree == true) return l10n.eventCreatorFreeEntry;
    final amount = event.priceAmount;
    if (amount == null || !amount.isFinite || amount < 0) return null;
    if (amount == 0) return l10n.eventCreatorFreeEntry;
    final currency = (event.priceCurrency ?? 'EUR').trim().toUpperCase();
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currency)) return null;
    final formatted = NumberFormat.simpleCurrency(
      locale: l10n.localeName,
      name: currency,
      decimalDigits: amount.truncateToDouble() == amount ? 0 : 2,
    ).format(amount);
    return l10n.eventDetailEntryPrice(formatted);
  }
}

class _PublicEventPlaceRow extends StatelessWidget {
  const _PublicEventPlaceRow({
    required this.name,
    required this.address,
    this.institutionId,
    this.projection,
    required this.itemId,
    this.mapAction,
  });

  final String name;
  final String address;
  final String? institutionId;
  final Future<PublicVenueProjection?>? projection;
  final String itemId;
  final VoidCallback? mapAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mapTap = mapAction;
    final normalizedName = name.trim();
    final normalizedAddress = address.trim();
    final place = [
      normalizedName,
      if (normalizedAddress.isNotEmpty &&
          !normalizedName.toLowerCase().contains(
                normalizedAddress.toLowerCase(),
              ))
        normalizedAddress,
    ].where((part) => part.isNotEmpty).join(', ');
    final label =
        place.isEmpty && institutionId != null ? l10n.commonInstitution : place;
    final mapButton = mapTap == null
        ? institutionId != null && projection != null
            ? PublicVenueMapAction(
                institutionId: institutionId!,
                itemId: itemId,
                itemType: 'event',
                label: l10n.commonOpenOnMap,
                projection: projection!,
              )
            : null
        : TextButton.icon(
            key: const ValueKey<String>('event-open-map'),
            onPressed: mapTap,
            icon: const KubusIcon(KubusGlyph.map, size: 20),
            label: Text(l10n.commonOpenOnMap),
            style: TextButton.styleFrom(
              alignment: AlignmentDirectional.topStart,
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 48),
              textStyle: KubusFamilyType.of(
                context,
              ).small.copyWith(fontSize: 15, height: 21 / 15, letterSpacing: 0),
              foregroundColor: KubusFamilyColors.of(context).active,
            ),
          );
    return ProgrammePlaceRow(
      key: const ValueKey<String>('public-event-place'),
      name: label,
      opensVenue: institutionId != null,
      venueKey: const ValueKey<String>('event-open-venue'),
      onOpenVenue: institutionId == null
          ? null
          : () => InstitutionNavigation.open(
                context,
                institutionId: institutionId!,
                title: name.isEmpty ? label : name,
                recordOnly: true,
              ),
      mapAction: mapButton,
      mapActionWidth: ProgrammePlaceRow.recommendedMapActionWidth(
        context,
        l10n.commonOpenOnMap,
      ),
    );
  }
}

class _EventSources extends StatelessWidget {
  const _EventSources({required this.event});

  final KubusEvent event;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final venueName = event.venue?.name ?? event.locationName?.trim() ?? '';
    final venueSources = event.hasVerifiedVenue
        ? event.locationProvenance!.dataSources
        : const <InstitutionDataSource>[];
    if (!ProgrammeSourceCredit.hasContent(event.sourceAttribution) &&
        venueSources.every(
          (source) =>
              source.attributionLine.isEmpty &&
              source.license == null &&
              source.licenseUrl == null &&
              source.copyrightUrl == null &&
              source.exportUrl == null,
        ) &&
        (!event.hasVerifiedVenue || venueName.isEmpty)) {
      return const SizedBox.shrink();
    }
    final sourceStyle = KubusFamilyType.of(
      context,
    ).small.copyWith(fontSize: 15, height: 21 / 15, letterSpacing: 0);
    return _sectionAbove(
      Column(
        key: const ValueKey<String>('programme-event-sources'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (event.hasVerifiedVenue && venueName.isNotEmpty)
            Text(l10n.eventDetailVerifiedVenue(venueName), style: sourceStyle),
          ProgrammeSourceCredit(credit: event.sourceAttribution),
          for (final source in venueSources)
            if (source.attributionLine.isNotEmpty ||
                source.license != null ||
                source.licenseUrl != null ||
                source.copyrightUrl != null ||
                source.exportUrl != null)
              _EventVenueCredit(source: source),
        ],
      ),
    );
  }
}

class _EventVenueCredit extends StatelessWidget {
  const _EventVenueCredit({required this.source});

  final InstitutionDataSource source;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final sourceStyle = type.small.copyWith(
      fontSize: 15,
      height: 21 / 15,
      letterSpacing: 0,
    );
    final exportUri = source.exportUri(AppConfig.baseApiUrl);
    final suppliedExport =
        source.exportUrl == InstitutionDataSource.openStreetMapExportPath ||
                source.exportUrl == exportUri?.toString()
            ? exportUri
            : null;
    return Padding(
      padding: const EdgeInsets.only(top: DetailSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (source.attributionLine.isNotEmpty)
            Text(source.attributionLine, style: sourceStyle),
          Wrap(
            spacing: KubusSpace.s21,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (source.licenseUrl != null)
                ProgrammeCreditEntry(
                  label: source.license ?? l10n.eventDetailVenueDataLicence,
                  uri: Uri.parse(source.licenseUrl!),
                )
              else if (source.license != null)
                ProgrammeCreditEntry(label: source.license!),
              if (source.isOpenStreetMap && source.copyrightUrl != null)
                ProgrammeCreditEntry(
                  label: l10n.institutionDetailDataSourceCopyrightLink,
                  uri: Uri.parse(source.copyrightUrl!),
                ),
              if (suppliedExport != null)
                ProgrammeCreditEntry(
                  label: l10n.institutionDetailDataSourceExportLink,
                  uri: suppliedExport,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The event's own POAP badge — visible whenever it is configured, even when
/// no exhibition POAPs exist.
class _EventPoapCard extends StatelessWidget {
  const _EventPoapCard({
    required this.poap,
    required this.isLoading,
    required this.hasFailed,
    required this.isClaiming,
    required this.isSignedIn,
    required this.onClaim,
    required this.onRetry,
  });

  final EventPoapStatus? poap;
  final bool isLoading;
  final bool hasFailed;
  final bool isClaiming;
  final bool isSignedIn;
  final VoidCallback onClaim;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (poap == null) {
      if (hasFailed) {
        // A visitor is not told about a badge that may never have existed.
        if (!isSignedIn) return const SizedBox.shrink();
        return _sectionAbove(
          ProgrammeLoadFailure(
            message: l10n.programmeBadgeLoadFailed,
            onRetry: onRetry,
          ),
        );
      }
      if (!isLoading) return const SizedBox.shrink();
      return _sectionAbove(const Center(child: InlineLoading(tileSize: 4)));
    }
    final status = poap!;
    final eligibility = PoapEligibility.decide(
      context: PoapEligibilityContext.eventPage,
      claimed: status.claimed,
      canClaim: status.canClaim,
      reason: status.eligibilityReason,
      isSignedIn: isSignedIn,
    );

    final contextItems = <DetailContextItem>[];
    if (status.linkedMarkerCount > 0) {
      contextItems.add(
        DetailContextItem(
          icon: Icons.route_outlined,
          value: status.linkedMarkerCount.toString(),
          label: l10n.exhibitionDetailPoapLinkedMarkersLabel,
        ),
      );
    }
    if (status.latestAttendanceAt != null) {
      contextItems.add(
        DetailContextItem(
          icon: Icons.schedule_outlined,
          value: MaterialLocalizations.of(
            context,
          ).formatMediumDate(status.latestAttendanceAt!.toLocal()),
          label: l10n.exhibitionDetailPoapLatestCheckInLabel,
        ),
      );
    }

    return _sectionAbove(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.eventDetailPoapTitle,
              style: KubusFamilyType.of(context).subheading,
            ),
          ),
          const SizedBox(height: DetailSpacing.md),
          PoapDetailCard(
            title: status.poap.title.trim().isNotEmpty
                ? status.poap.title
                : l10n.eventDetailPoapTitle,
            description: status.poap.description?.trim().isNotEmpty == true
                ? status.poap.description!.trim()
                : l10n.eventDetailPoapDescription,
            code: status.poap.code,
            iconUrl: status.poap.iconUrl,
            rarityLabel: status.poap.rarity,
            rewardLabel: AppConfig.web3Enabled && status.poap.rewardKub8 > 0
                ? '+${status.poap.rewardKub8} KUB8'
                : null,
            stateLabel: status.claimed
                ? l10n.exhibitionDetailPoapClaimedStatus
                : l10n.exhibitionDetailPoapNotClaimedStatus,
            eligibilityLabel: eligibility.label.localized(l10n),
            eligibilityHint: eligibility.hint?.localized(l10n),
            signedOutHint: null,
            contextItems: contextItems,
            isClaimed: status.claimed,
            canClaim: eligibility.canClaim,
            isClaiming: isClaiming,
            onClaim: onClaim,
            claimActionLabel: l10n.exhibitionDetailPoapClaimAction,
            claimingActionLabel: l10n.exhibitionDetailPoapClaimingAction,
          ),
          if (hasFailed) ...[
            const SizedBox(height: KubusSpace.s8),
            ProgrammeLoadFailure(
              message: l10n.programmeBadgeLoadFailed,
              onRetry: onRetry,
            ),
          ],
        ],
      ),
    );
  }
}

class _LinkedExhibitionsSection extends StatelessWidget {
  const _LinkedExhibitionsSection({
    required this.exhibitions,
    required this.canManage,
    required this.isSyncing,
    required this.hasFailed,
    required this.relatedPoapSection,
    required this.onRetry,
    required this.onOpen,
    required this.onLink,
    required this.onCreate,
    required this.onUnlink,
  });

  final List<Exhibition> exhibitions;
  final bool canManage;
  final bool isSyncing;
  final bool hasFailed;
  final Widget relatedPoapSection;
  final VoidCallback onRetry;
  final ValueChanged<Exhibition> onOpen;
  final VoidCallback onLink;
  final VoidCallback onCreate;
  final ValueChanged<Exhibition> onUnlink;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (exhibitions.isEmpty && !canManage && !hasFailed) {
      return const SizedBox.shrink();
    }

    return _sectionAbove(
      Column(
        key: const ValueKey<String>('programme-linked-exhibitions'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.eventDetailLinkedExhibitionsTitle,
                    style: KubusFamilyType.of(context).subheading,
                  ),
                ),
              ),
              if (isSyncing)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: InlineLoading(tileSize: 4),
                ),
            ],
          ),
          const SizedBox(height: DetailSpacing.lg),
          if (exhibitions.isEmpty && hasFailed)
            ProgrammeLoadFailure(
              message: l10n.programmeLinkedExhibitionsLoadFailed,
              onRetry: onRetry,
            )
          else if (exhibitions.isEmpty && canManage)
            Text(
              l10n.eventDetailLinkedExhibitionsEmpty,
              style: KubusFamilyType.of(
                context,
              ).small.copyWith(fontSize: 15, height: 21 / 15),
            )
          else if (exhibitions.isNotEmpty) ...[
            ...exhibitions.expand((exhibition) sync* {
              yield _LinkedExhibitionCard(
                exhibition: exhibition,
                canManage: canManage,
                onOpen: () => onOpen(exhibition),
                onUnlink: () => onUnlink(exhibition),
              );
              if (exhibition != exhibitions.last) {
                yield const SizedBox(height: DetailSpacing.lg);
              }
            }),
            if (hasFailed) ...[
              const SizedBox(height: KubusSpace.s8),
              ProgrammeLoadFailure(
                message: l10n.programmeLinkedExhibitionsLoadFailed,
                onRetry: onRetry,
              ),
            ],
          ],
          if (canManage) ...[
            const SizedBox(height: DetailSpacing.lg),
            OutlinedButtonTheme(
              data: OutlinedButtonThemeData(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  shape: const RoundedRectangleBorder(),
                  textStyle: KubusFamilyType.of(context).control,
                  foregroundColor: KubusFamilyColors.of(context).ink,
                  side: BorderSide(
                    color: KubusFamilyColors.of(context).ink,
                    width: 2,
                  ),
                ),
              ),
              child: Wrap(
                spacing: KubusSpace.s13,
                runSpacing: KubusSpace.s13,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey<String>('event-link-exhibitions'),
                    onPressed: onLink,
                    icon: const KubusIcon(KubusGlyph.link, size: 20),
                    label: Text(l10n.eventDetailLinkExhibition),
                  ),
                  OutlinedButton.icon(
                    onPressed: onCreate,
                    icon: const KubusIcon(KubusGlyph.add, size: 20),
                    label: Text(l10n.eventDetailCreateExhibition),
                  ),
                ],
              ),
            ),
          ],
          relatedPoapSection,
        ],
      ),
    );
  }
}

class _LinkedExhibitionCard extends StatelessWidget {
  const _LinkedExhibitionCard({
    required this.exhibition,
    required this.canManage,
    required this.onOpen,
    required this.onUnlink,
  });

  final Exhibition exhibition;
  final bool canManage;
  final VoidCallback onOpen;
  final VoidCallback onUnlink;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final coverUrl = MediaUrlResolver.resolveDisplayUrl(exhibition.coverUrl);

    // One day is written once; a lone endpoint says which one it is.
    String? day(DateTime? wall) =>
        wall == null ? null : DateFormat.yMMMd(l10n.localeName).format(wall);
    final first = day(exhibition.startWall);
    final last = day(exhibition.endWall);
    final dateRange = first != null && last != null
        ? first == last
            ? first
            : '$first \u2013 $last'
        : first != null
            ? l10n.programmeFromDay(first).replaceFirst(' \u00b7', '')
            : last != null
                ? l10n.programmeUntilDay(last).replaceFirst(' \u00b7', '')
                : null;

    final statusLabel =
        (exhibition.status ?? '').trim().toLowerCase() == 'published'
            ? l10n.commonPublished
            : ((exhibition.status ?? '').trim().toLowerCase() == 'draft'
                ? l10n.commonDraft
                : null);

    final type = KubusFamilyType.of(context);
    final metaStyle = type.small.copyWith(
      fontSize: 15,
      height: 21 / 15,
      letterSpacing: 0,
    );
    final drawing = ProgrammeCoverFallback(
      kind: ProgrammeCoverKind.exhibition,
      recordId: exhibition.id,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Semantics(
            button: true,
            hint: l10n.eventDetailOpenExhibitionCta,
            child: InkWell(
              onTap: onOpen,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox.square(
                    dimension: 77,
                    child: coverUrl == null || coverUrl.isEmpty
                        ? drawing
                        : KubusCachedImage(
                            imageUrl: coverUrl,
                            fit: BoxFit.contain,
                            placeholderBuilder: (_) => drawing,
                            errorBuilder: (_, __, ___) => drawing,
                          ),
                  ),
                  const SizedBox(width: KubusSpace.s13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(exhibition.title, style: type.rowTitle),
                        if (dateRange != null ||
                            canManage && statusLabel != null)
                          Text(
                            [
                              if (dateRange != null) dateRange,
                              if (canManage && statusLabel != null) statusLabel,
                            ].join(' \u00b7 '),
                            style: metaStyle,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (canManage)
          IconButton(
            tooltip: l10n.eventDetailUnlinkExhibition,
            onPressed: onUnlink,
            icon: const KubusIcon(KubusGlyph.minus),
          ),
      ],
    );
  }
}

/// Aggregated POAPs of linked exhibitions (claims happen on the exhibition
/// pages); kept distinct from the event's own first-class POAP above.
class _LinkedExhibitionPoapSection extends StatelessWidget {
  const _LinkedExhibitionPoapSection({
    required this.exhibitions,
    required this.exhibitionsProvider,
    required this.isSignedIn,
    required this.isLoading,
    required this.hasFailed,
    required this.onRetry,
  });

  final List<Exhibition> exhibitions;
  final ExhibitionsProvider exhibitionsProvider;
  final bool isSignedIn;
  final bool isLoading;
  final bool hasFailed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    List<DetailContextItem> contextItemsFor(ExhibitionPoapStatus poap) {
      final items = <DetailContextItem>[];
      if (poap.proofType?.trim().isNotEmpty == true) {
        items.add(
          DetailContextItem(
            icon: Icons.verified_outlined,
            value: l10n.exhibitionDetailPoapProofTypeMarkerAttendance,
          ),
        );
      }
      if (poap.linkedMarkerCount > 0) {
        items.add(
          DetailContextItem(
            icon: Icons.route_outlined,
            value: poap.linkedMarkerCount.toString(),
            label: l10n.exhibitionDetailPoapLinkedMarkersLabel,
          ),
        );
      }
      if (poap.latestAttendanceAt != null) {
        items.add(
          DetailContextItem(
            icon: Icons.schedule_outlined,
            value: MaterialLocalizations.of(
              context,
            ).formatMediumDate(poap.latestAttendanceAt!.toLocal()),
            label: l10n.exhibitionDetailPoapLatestCheckInLabel,
          ),
        );
      }
      return items;
    }

    final hasUnclaimedBadge = exhibitions.any((exhibition) {
      final poap = exhibitionsProvider.poapStatusFor(exhibition.id);
      return poap != null && poap.hasConfiguredBadge && !poap.claimed;
    });

    final cards = <Widget>[];
    for (final exhibition in exhibitions) {
      final poap = exhibitionsProvider.poapStatusFor(exhibition.id);
      if (poap == null || !poap.hasConfiguredBadge) continue;

      final eligibility = PoapEligibility.decide(
        context: PoapEligibilityContext.linkedExhibitionOnEventPage,
        claimed: poap.claimed,
        canClaim: poap.canClaim,
        reason: poap.eligibilityReason,
        isSignedIn: isSignedIn,
      );

      final descriptionParts = <String>[
        if ((poap.poap.title).trim().isNotEmpty) poap.poap.title.trim(),
        if ((poap.poap.description ?? '').trim().isNotEmpty)
          poap.poap.description!.trim(),
      ];

      cards.add(
        PoapDetailCard(
          title: exhibition.title,
          description: descriptionParts.join(' • '),
          code: poap.poap.code,
          iconUrl: poap.poap.iconUrl,
          rarityLabel: poap.poap.rarity,
          rewardLabel: AppConfig.web3Enabled && poap.poap.rewardKub8 > 0
              ? '+${poap.poap.rewardKub8} KUB8'
              : null,
          stateLabel: poap.claimed
              ? l10n.exhibitionDetailPoapClaimedStatus
              : l10n.exhibitionDetailPoapNotClaimedStatus,
          eligibilityLabel: eligibility.label.localized(l10n),
          eligibilityHint:
              eligibility.hint == PoapEligibilityCopy.aggregationHint
                  ? null
                  : eligibility.hint?.localized(l10n),
          signedOutHint: null,
          contextItems: contextItemsFor(poap),
          isClaimed: poap.claimed,
          canClaim: false,
          isClaiming: false,
          onClaim: null,
          claimActionLabel: l10n.exhibitionDetailPoapClaimAction,
          claimingActionLabel: l10n.exhibitionDetailPoapClaimingAction,
        ),
      );
      cards.add(const SizedBox(height: DetailSpacing.md));
    }

    if (cards.isEmpty && !isLoading && (!hasFailed || !isSignedIn)) {
      return const SizedBox.shrink();
    }

    if (cards.isEmpty && isLoading && !hasFailed) {
      return _sectionAbove(const Center(child: InlineLoading(tileSize: 4)));
    }

    if (cards.isNotEmpty) cards.removeLast();

    return _sectionAbove(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.exhibitionDetailPoapTitle,
              style: KubusFamilyType.of(context).subheading,
            ),
          ),
          if (hasUnclaimedBadge) ...[
            const SizedBox(height: DetailSpacing.sm),
            Text(
              l10n.eventDetailPoapAggregationHint,
              style: KubusFamilyType.of(
                context,
              ).small.copyWith(fontSize: 15, height: 21 / 15),
            ),
          ],
          const SizedBox(height: DetailSpacing.lg),
          ...cards,
          if (hasFailed)
            ProgrammeLoadFailure(
              message: l10n.programmeBadgeLoadFailed,
              onRetry: onRetry,
            ),
        ],
      ),
    );
  }
}
