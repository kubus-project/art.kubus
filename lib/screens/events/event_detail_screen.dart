import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/unavailable_entity_scaffold.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../config/config.dart';
import '../../models/exhibition.dart';
import '../../models/event.dart';
import '../../models/institution.dart';
import '../../models/public_venue_projection.dart';
import '../../models/promotion.dart';
import '../../providers/events_provider.dart';
import '../../providers/exhibitions_provider.dart';
import '../../providers/profile_provider.dart';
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
import '../../utils/kubus_date_format.dart';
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
import '../../widgets/common/programme_source_credit.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/collaboration_panel.dart';
import '../../widgets/promotion/promotion_builder_sheet.dart';
import '../../widgets/detail/detail_shell_components.dart';
import '../../widgets/detail/public_venue_map_action.dart';
import '../../widgets/detail/poap_detail_card.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../utils/design_tokens.dart';
import '../../providers/activation_prompt_provider.dart';

class EventDetailScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  @override
  bool get desktopBackOverCover => true;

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

class _EventDetailScreenState extends State<EventDetailScreen> {
  final _secondaryActionsKey = GlobalKey();
  final Map<String, Future<PublicVenueProjection?>> _venueProjectionFutures =
      {};

  /// Set once the event fetch has settled without an event. Only a 404 or 410
  /// is reported as removed; any other failure, and an empty result, is a
  /// retryable load failure (an outage must never read as "removed").
  UnavailableEntityReason? _unavailableReason;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final events = context.read<EventsProvider>();
      unawaited(events.recordEventView(widget.eventId, source: 'event_detail'));
      unawaited(TelemetryService().trackEventViewed(widget.eventId));
      ActivationPromptProvider.recordEntityViewFor(context);
      unawaited(_load());
    });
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

  Future<void> _load() async {
    final events = context.read<EventsProvider>();
    final exhibitions = context.read<ExhibitionsProvider>();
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
    if (mounted && _unavailableReason != reason) {
      setState(() => _unavailableReason = reason);
    }
    // The event's own POAP and linked exhibitions are independent sections;
    // their failures stay local and never block the page.
    try {
      await events.fetchEventPoap(widget.eventId, force: true);
    } catch (e) {
      debugPrint('EventDetailScreen: event POAP load failed: $e');
    }
    try {
      await events.loadEventExhibitions(widget.eventId, refresh: true);
      final loadedExhibitions = events.exhibitionsForEvent(widget.eventId);
      await Future.wait(
        loadedExhibitions.map(
          (exhibition) => exhibitions
              .fetchExhibitionPoap(exhibition.id, force: true)
              .catchError((_) => null),
        ),
      );
    } catch (e) {
      debugPrint('EventDetailScreen: linked exhibitions load failed: $e');
    }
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
    return canPublish && event.isPublished && event.id.trim().isNotEmpty;
  }

  Future<void> _openPromotionFlow(KubusEvent event) async {
    if (!_canPromoteEvent(event)) return;
    await showPromotionBuilderSheet(
      context: context,
      entityType: PromotionEntityType.event,
      entityId: event.id,
      entityLabel: event.title,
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
      if (mounted) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content:
                Text(AppLocalizations.of(context)!.commonActionFailedToast),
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
    if (current == null || current.claimed || events.isPoapClaiming) return;

    try {
      final status = await events.claimEventPoap(widget.eventId);
      if (!mounted) return;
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
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(e.userMessage)),
        tone: KubusSnackBarTone.error,
      );
    } catch (e) {
      debugPrint('EventDetailScreen: claim event POAP failed: $e');
      if (!mounted) return;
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
        isCanonicalPublicEntityEntry(context,
            type: 'event', id: widget.eventId);

    try {
      await exhibitionsProvider.loadExhibitions(mine: true, refresh: true);
    } catch (_) {
      // Provider reports its own errors; fall through to what we have.
    }
    if (!mounted) return;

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
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonSavedToast)),
        tone: KubusSnackBarTone.success,
      );
    } on BackendApiRequestException catch (e) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(e.userMessage)),
        tone: KubusSnackBarTone.error,
      );
    } catch (e) {
      debugPrint('EventDetailScreen: link exhibitions failed: $e');
      if (!mounted) return;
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
    try {
      await events.unlinkEventExhibition(widget.eventId, exhibition.id);
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonSavedToast)),
        tone: KubusSnackBarTone.success,
      );
    } catch (e) {
      debugPrint('EventDetailScreen: unlink exhibition failed: $e');
      if (!mounted) return;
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
    final isCanonicalPublicEntry = isCanonicalPublicEntityEntry(
      context,
      type: 'event',
      id: widget.eventId,
    );
    final isPublicEditorialEntry =
        isCanonicalPublicEntry || widget.programmePresentation;
    final isDesktopCanonicalPublicEntry =
        DesktopShellScope.of(context)?.isCanonicalPublicEntry ?? false;
    final hosted = DesktopPagePresentation.maybeOf(context) != null;
    final events = context.watch<EventsProvider>();
    final isSignedIn = context.watch<ProfileProvider>().isSignedIn;
    final savedItems = context.watch<SavedItemsProvider>();

    final loadedEvent = events.eventById(widget.eventId);
    final confirmedAbsent = events.isEventConfirmedAbsent(widget.eventId);
    final initialEvent =
        !confirmedAbsent && widget.initialEvent?.id == widget.eventId
            ? widget.initialEvent
            : null;
    final exactEvent = loadedEvent ?? initialEvent;
    if (confirmedAbsent ||
        (_unavailableReason == UnavailableEntityReason.notFound &&
            loadedEvent == null) ||
        (_unavailableReason != null &&
            exactEvent == null &&
            !events.isDetailLoading)) {
      return PublicEntityTakeoverOutcome(
        type: ShareEntityType.event,
        entityId: widget.eventId,
        outcome: confirmedAbsent ||
                (_unavailableReason == UnavailableEntityReason.notFound &&
                    loadedEvent == null)
            ? PublicEntityOutcome.notFound
            : PublicEntityOutcome.failed,
        child: UnavailableEntityScaffold(
          entityLabel: l10n.mapMarkerSubjectTypeEvent,
          reason: confirmedAbsent
              ? UnavailableEntityReason.notFound
              : _unavailableReason!,
          canonicalPublicEntry: isCanonicalPublicEntry,
          showAppBar: !hosted && !isDesktopCanonicalPublicEntry,
          onRetry: () {
            setState(() => _unavailableReason = null);
            unawaited(_load());
          },
        ),
      );
    }
    final event = exactEvent ??
        KubusEvent(id: widget.eventId, title: l10n.mapMarkerSubjectTypeEvent);

    final exhibitions = events.exhibitionsForEvent(widget.eventId);
    final exhibitionsProvider = context.watch<ExhibitionsProvider>();
    // A route preview can outlive an account change. Only the provider's
    // current record can supply permissions for this mounted screen.
    final canPromote = loadedEvent != null && _canPromoteEvent(loadedEvent);
    final canManage = loadedEvent != null && _canManageEvent(loadedEvent);
    final eventPoap = events.poapStatusFor(widget.eventId);

    final embedded = isDesktopCanonicalPublicEntry || hosted;
    final appBar =
        !embedded && (isCanonicalPublicEntry || !Navigator.canPop(context))
            ? AppBar(
                backgroundColor: colors.ground,
                title: KubusFamilyBrandText('art.kubus',
                    style: KubusTextStyles.screenTitle))
            : null;
    final content = IconButtonTheme(
      data: IconButtonThemeData(
          style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        foregroundColor: colors.ink,
        shape: const RoundedRectangleBorder(),
        visualDensity: VisualDensity.standard,
      )),
      child: LayoutBuilder(builder: (context, constraints) {
        final inset = KubusIslandScope.maybeOf(context)?.uprightInset ?? 0;
        final isWide =
            constraints.maxWidth - inset >= KubusIslandMetrics.uprightFrom;
        final hasValidCoordinates = event.lat != null &&
            event.lng != null &&
            event.lat!.isFinite &&
            event.lng!.isFinite &&
            event.lat! >= -90 &&
            event.lat! <= 90 &&
            event.lng! >= -180 &&
            event.lng! <= 180;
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
            ? () => MapNavigation.open(context,
                center: LatLng(event.lat!, event.lng!),
                zoom: 16,
                autoFollow: false)
            : null;
        final calendar =
            isPublicEditorialEntry && EventCalendarExport.build(event) != null;
        final type = KubusFamilyType.of(context);
        final more = PopupMenuButton<int>(
          key: !isWide ? _secondaryActionsKey : null,
          tooltip: l10n.commonMore,
          icon: const KubusIcon(KubusGlyph.more),
          color: colors.ground,
          elevation: 0,
          shape: RoundedRectangleBorder(side: BorderSide(color: colors.ink)),
          itemBuilder: (_) => [
            if (!isWide && calendar)
              PopupMenuItem(
                  value: 0,
                  child: Text(l10n.eventAddToCalendar, style: type.control)),
            PopupMenuItem(
                value: 1, child: Text(l10n.commonRefresh, style: type.control)),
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
        final actions =
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
                      foregroundColor: colors.ink),
                )),
          Semantics(
              label: l10n.subjectActionsSocialHeading,
              container: true,
              explicitChildNodes: true,
              child: Wrap(children: [
                Semantics(
                    toggled: saved,
                    child: IconButton(
                      tooltip: saved ? l10n.commonSavedToast : l10n.commonSave,
                      onPressed: () => unawaited(_toggleEventSaved(event)),
                      icon: KubusIcon(KubusGlyph.save,
                          color: saved ? colors.active : colors.ink),
                    )),
                IconButton(
                    tooltip: l10n.commonShare,
                    icon: const KubusIcon(KubusGlyph.share),
                    onPressed: () => ShareService().showShareSheet(context,
                        target: ShareTarget.event(
                            eventId: event.id, title: event.title),
                        sourceScreen: 'event_detail')),
                IconButton(
                    tooltip: l10n.eventDetailInvitesTooltip,
                    icon: const KubusIcon(KubusGlyph.mail),
                    onPressed: () => openInShell(
                          context,
                          page: const InvitesInboxScreen(embedded: true),
                          phonePage: const InvitesInboxScreen(),
                          title: l10n.eventDetailInvitesTooltip,
                        )),
              ])),
        ]);
        final details = _EventDetails(
          event: event,
          venueProjection: _venueProjectionForEvent(event),
          showPublicationStatus: canManage && !isCanonicalPublicEntry,
          editorial: isPublicEditorialEntry,
          mapAction: mapAction,
          actions: actions,
          more: isWide ? more : null,
        );

        final eventPoapCard = _EventPoapCard(
          poap: eventPoap,
          isLoading: events.isPoapLoading,
          isClaiming: events.isPoapClaiming,
          isSignedIn: isSignedIn,
          onClaim: _claimEventPoap,
        );

        final exhibitionPoapSection = _LinkedExhibitionPoapSection(
          exhibitions: exhibitions,
          exhibitionsProvider: exhibitionsProvider,
        );

        final linkedExhibitionsSection = _LinkedExhibitionsSection(
          exhibitions: exhibitions,
          canManage: canManage,
          isSyncing: events.isRelationSyncing,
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
                    accountId == loadedEvent.host?.id.trim().toLowerCase()) ||
                const {'owner', 'admin', 'publisher', 'editor'}
                    .contains(loadedEvent.myRole?.trim().toLowerCase()));
        final tools =
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (canPromote)
            Tooltip(
                message: l10n.eventDetailPromoteTooltip,
                child: TextButton.icon(
                    icon: const KubusIcon(KubusGlyph.chart),
                    label: Text(l10n.eventDetailPromoteLabel),
                    onPressed: () => _openPromotionFlow(event))),
          if (canEdit)
            Tooltip(
                message: l10n.eventCreatorShellEditTitle,
                child: TextButton.icon(
                    icon: const KubusIcon(KubusGlyph.edit),
                    label: Text(l10n.eventCreatorShellEditTitle),
                    onPressed: () =>
                        CreatorShellNavigation.openEventCreatorWorkspace(
                            context,
                            initialEvent: event))),
          if (loadedEvent != null)
            CollaborationPanel(
              entityType: 'events',
              entityId: widget.eventId,
              myRole: loadedEvent.myRole,
            ),
        ]);
        final host = event.host;
        final organizer = host == null
            ? null
            : Text(
                l10n.exhibitionDetailHostedBy(
                    host.displayName ?? host.username ?? l10n.commonUnknown),
                style: type.rowTitle);
        final body =
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          details,
          const SizedBox(height: KubusSpace.s34),
          if (isWide && organizer != null)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: organizer),
              const SizedBox(width: KubusSpace.s21),
              Expanded(child: linkedExhibitionsSection),
            ])
          else ...[
            if (organizer != null) ...[
              organizer,
              const SizedBox(height: KubusSpace.s34)
            ],
            linkedExhibitionsSection,
          ],
          const SizedBox(height: KubusSpace.s34),
          eventPoapCard,
          exhibitionPoapSection,
          tools,
        ]);
        return Stack(children: [
          KubusPage(
            title: event.title,
            place: KubusPlace.map,
            embedded: embedded,
            appBar: appBar,
            actions: isWide ? null : more,
            cover: _EventCover(
                event: event,
                availableHeight: constraints.maxHeight -
                    (appBar?.preferredSize.height ?? 0) -
                    MediaQuery.paddingOf(context).vertical),
            slivers: [SliverToBoxAdapter(child: body)],
          ),
          if (events.isDetailLoading)
            Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: InlineLoading(height: 4, color: colors.active)),
        ]);
      }),
    );
    return PublicEntityTakeoverReady(
      type: ShareEntityType.event,
      entityId: exactEvent?.id ?? widget.eventId,
      signalReady: exactEvent != null,
      child: content,
    );
  }
}

class _EventCover extends StatelessWidget {
  const _EventCover({required this.event, required this.availableHeight});
  final KubusEvent event;
  final double availableHeight;
  @override
  Widget build(BuildContext context) {
    final url = MediaUrlResolver.resolveDisplayUrl(event.coverUrl);
    final drawing = AspectRatio(
        aspectRatio: 2,
        child: ProgrammeCoverFallback(
            kind: ProgrammeCoverKind.event, recordId: event.id));
    return KeyedSubtree(
      key: const ValueKey<String>('public-event-cover'),
      child: url == null || url.isEmpty
          ? drawing
          : ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: availableHeight.clamp(80, double.infinity) * .9),
              child: KubusCachedImage(
                  imageUrl: url,
                  width: double.infinity,
                  fit: BoxFit.contain,
                  placeholderBuilder: (_) => drawing,
                  errorBuilder: (_, __, ___) => drawing),
            ),
    );
  }
}

class _EventDetails extends StatelessWidget {
  const _EventDetails(
      {required this.event,
      required this.venueProjection,
      required this.showPublicationStatus,
      required this.editorial,
      required this.mapAction,
      required this.actions,
      required this.more});
  final KubusEvent event;
  final Future<PublicVenueProjection?>? venueProjection;
  final bool showPublicationStatus;
  final bool editorial;
  final VoidCallback? mapAction;
  final Widget actions;
  final Widget? more;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final scheduleZone = event.scheduleLocation;
    final dateLocale = Localizations.localeOf(context).toLanguageTag();
    final hasZonedTime = scheduleZone != null &&
        ((event.startsAtHasTime && event.startSchedule != null) ||
            (event.endsAtHasTime && event.endSchedule != null));
    final material = MaterialLocalizations.of(context);
    final use24Hours = MediaQuery.alwaysUse24HourFormatOf(context);
    final dateRangeParts = [
      for (final schedule in [event.startSchedule, event.endSchedule].nonNulls)
        if (schedule.isInstant && scheduleZone != null)
          _formatScheduleDate(schedule.forDisplay(scheduleZone), material,
              use24Hours, dateLocale)
        else
          _fmtDate(schedule.forDisplay(scheduleZone), dateLocale),
    ].join(' • ');
    final dateRange = hasZonedTime
        ? dateRangeParts
        : KubusDateFormat.range(
              event.startSchedule?.forDisplay(scheduleZone),
              event.endSchedule?.forDisplay(scheduleZone),
              locale: dateLocale,
            ) ??
            '';
    final venue = event.venue;
    final venueInstitutionId = event.hasVerifiedVenue
        ? event.locationProvenance?.institutionId ?? venue?.id
        : venue?.id;
    final institutionId = venueInstitutionId != null &&
            InstitutionNavigation.looksLikeInstitutionRecordId(
                venueInstitutionId)
        ? venueInstitutionId
        : null;
    final location = [
      venue?.name ?? event.locationName?.trim(),
      venue?.city ?? event.city?.trim(),
      venue?.country ?? event.country?.trim(),
    ].whereType<String>().where((part) => part.isNotEmpty).join(', ');
    final venueSources = event.hasVerifiedVenue
        ? event.locationProvenance!.dataSources
        : const <InstitutionDataSource>[];
    final placeName = venue?.name ?? event.locationName?.trim() ?? '';
    final placeAddress = [
      venue?.city ?? event.city?.trim(),
      venue?.country ?? event.country?.trim()
    ].whereType<String>().where((part) => part.isNotEmpty).join(', ');

    final scheduleLabel = l10n.eventScheduleStatus(event.scheduleStatus ?? '');
    final hasStatus =
        showPublicationStatus && (event.status ?? '').trim().isNotEmpty;
    final description = event.description?.trim() ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: KubusSpace.s8,
                children: [
              const KubusKindSquare(kind: KubusEntityKind.event),
              Text(l10n.mapMarkerSubjectTypeEvent, style: type.smallStrong),
              if (scheduleLabel.isNotEmpty)
                Text(scheduleLabel, style: type.smallStrong),
              if (hasStatus)
                Text(_labelForStatus(l10n, event.status), style: type.small),
            ])),
        if (more != null) more!,
      ]),
      const SizedBox(height: KubusSpace.s8),
      Semantics(
          key: const ValueKey<String>('public-event-title-heading'),
          container: true,
          header: true,
          label: event.title,
          child: ExcludeSemantics(
              child: Text(event.title,
                  key: const ValueKey<String>('public-event-title'),
                  softWrap: true,
                  style: type.objectTitle))),
      if (dateRange.isNotEmpty) ...[
        const SizedBox(height: KubusSpace.s21),
        if (editorial)
          _PublicEventSchedule(event: event)
        else
          Text(dateRange, style: type.lede),
        if (hasZonedTime)
          Text(l10n.eventDetailScheduleTimeZone(scheduleZone.name),
              style: type.small),
      ],
      const SizedBox(height: KubusSpace.s21),
      actions,
      if (description.isNotEmpty) ...[
        const SizedBox(height: KubusSpace.s21),
        ExpandableDetailText(text: description, style: type.body),
      ],
      if (location.isNotEmpty ||
          mapAction != null ||
          institutionId != null) ...[
        const SizedBox(height: KubusSpace.s34),
        _PublicEventPlaceRow(
            name: placeName.isEmpty ? location : placeName,
            address: placeAddress,
            verified: event.hasVerifiedVenue,
            mapAction: mapAction,
            institutionId: institutionId,
            projection: venueProjection,
            itemId: event.id),
      ],
      ProgrammeSourceCredit(credit: event.sourceAttribution),
      for (final source in venueSources)
        if (source.attributionLine.isNotEmpty)
          _EventVenueCredit(source: source),
    ]);
  }

  static String _formatScheduleDate(
    DateTime local,
    MaterialLocalizations localizations,
    bool use24Hours,
    String locale,
  ) {
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: use24Hours,
    );
    return '${KubusDateFormat.range(local, local, locale: locale)} · $time';
  }

  static String _fmtDate(DateTime d, String locale) =>
      KubusDateFormat.range(d, d, locale: locale)!;

  static String _labelForStatus(AppLocalizations l10n, String? raw) {
    final value = (raw ?? '').trim().toLowerCase();
    if (value.isEmpty) return l10n.commonUnknown;
    if (value == 'published') return l10n.commonPublished;
    if (value == 'draft') return l10n.commonDraft;
    return value;
  }
}

class _PublicEventSchedule extends StatelessWidget {
  const _PublicEventSchedule({required this.event});

  final KubusEvent event;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final zone = event.scheduleLocation;
    final start = event.startSchedule?.forDisplay(zone);
    final end = event.endSchedule?.forDisplay(zone);
    final date = start ?? end;
    if (date == null) return const SizedBox.shrink();
    final now = zone == null ? DateTime.now() : tz.TZDateTime.now(zone);
    final showYear =
        date.year != now.year || (end != null && end.year != date.year);

    final timeFormat = DateFormat.Hm(locale);
    final timeRange = [
      if (start != null && event.startsAtHasTime) timeFormat.format(start),
      if (end != null && event.endsAtHasTime) timeFormat.format(end),
    ].join(' – ');
    final endDayDiffers = start != null &&
        end != null &&
        (start.year != end.year ||
            start.month != end.month ||
            start.day != end.day);
    final type = KubusFamilyType.of(context);
    final wide = KubusGrid.of(context).isDesktop;

    return Row(
      key: const ValueKey<String>('public-event-schedule'),
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: wide ? KubusSpace.s144 : KubusSpace.s89,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                DateFormat.E(locale).format(date),
                key: const ValueKey<String>('public-event-weekday'),
                style: type.small,
              ),
              Text(
                DateFormat.d(locale).format(date),
                key: const ValueKey<String>('public-event-day-number'),
                style: wide
                    ? type.objectTitle.copyWith(fontSize: 80)
                    : type.numeralLarge,
              ),
              Text(
                DateFormat.MMMM(locale).format(date),
                key: const ValueKey<String>('public-event-month'),
                style: type.small,
              ),
              if (showYear)
                Text(
                  DateFormat.y(locale).format(date),
                  style: type.small,
                ),
            ],
          ),
        ),
        const SizedBox(width: DetailSpacing.lg),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (timeRange.isNotEmpty)
                  Text(
                    timeRange,
                    key: const ValueKey<String>('public-event-time-range'),
                    style: type.subheading,
                  ),
                if (endDayDiffers)
                  Text(
                    (showYear
                            ? DateFormat.yMMMd(locale)
                            : DateFormat.MMMd(locale))
                        .format(end),
                    style: type.small,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PublicEventPlaceRow extends StatelessWidget {
  const _PublicEventPlaceRow({
    required this.name,
    required this.address,
    required this.verified,
    this.institutionId,
    this.projection,
    required this.itemId,
    this.mapAction,
  });

  final String name;
  final String address;
  final bool verified;
  final String? institutionId;
  final Future<PublicVenueProjection?>? projection;
  final String itemId;
  final VoidCallback? mapAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final mapTap = mapAction;
    return Row(
      key: const ValueKey<String>('public-event-place'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                verified ? l10n.eventDetailVerifiedVenue(name) : name,
                softWrap: true,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: scheme.onSurface,
                      fontFamily: 'Sofia Sans',
                      fontWeight: FontWeight.w700,
                    ),
              ),
              if (address.isNotEmpty)
                Text(
                  address,
                  softWrap: true,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              if (institutionId != null)
                TextButton.icon(
                  key: const ValueKey<String>('event-open-institution'),
                  onPressed: () => InstitutionNavigation.open(
                    context,
                    institutionId: institutionId!,
                    title: name,
                    recordOnly: true,
                  ),
                  icon: const KubusIcon(KubusGlyph.institution, size: 20),
                  label: Text(AppLocalizations.of(context)!.commonInstitution),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    alignment: Alignment.centerLeft,
                    minimumSize: const Size(44, 44),
                  ),
                ),
              if (institutionId != null && projection != null)
                PublicVenueMapAction(
                  institutionId: institutionId!,
                  itemId: itemId,
                  itemType: 'event',
                  label: l10n.commonOpenOnMap,
                  projection: projection!,
                ),
            ],
          ),
        ),
        if (mapTap != null) ...[
          const SizedBox(width: DetailSpacing.sm),
          Tooltip(
              message: l10n.commonOpenOnMap,
              excludeFromSemantics: true,
              child: FilledButton(
                key: const ValueKey<String>('event-open-map'),
                onPressed: mapTap,
                style: FilledButton.styleFrom(
                  backgroundColor: KubusFamilyColors.of(context).ink,
                  foregroundColor: KubusFamilyColors.of(context).ground,
                  shape: const RoundedRectangleBorder(),
                  minimumSize: const Size(64, 48),
                ),
                child: KubusIcon(KubusGlyph.map,
                    semanticLabel: l10n.commonOpenOnMap),
              )),
        ],
      ],
    );
  }
}

class _EventVenueCredit extends StatelessWidget {
  const _EventVenueCredit({required this.source});

  final InstitutionDataSource source;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
          Text(
            source.attributionLine,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Wrap(
            spacing: KubusSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (source.licenseUrl != null)
                _EventExternalLink(
                  label: source.license ?? l10n.eventDetailVenueDataLicence,
                  uri: Uri.parse(source.licenseUrl!),
                )
              else if (source.license != null)
                Text(source.license!),
              if (source.isOpenStreetMap && source.copyrightUrl != null)
                _EventExternalLink(
                  label: l10n.institutionDetailDataSourceCopyrightLink,
                  uri: Uri.parse(source.copyrightUrl!),
                ),
              if (suppliedExport != null)
                _EventExternalLink(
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

class _EventExternalLink extends StatelessWidget {
  const _EventExternalLink({required this.label, required this.uri});

  final String label;
  final Uri uri;

  @override
  Widget build(BuildContext context) => Semantics(
        link: true,
        label: AppLocalizations.of(context)!
            .institutionDetailDataSourceLinkSemantics(label),
        child: TextButton(
          onPressed: () =>
              unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.xxs),
            minimumSize: const Size(0, 44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(label),
        ),
      );
}

/// The event's own POAP badge — visible whenever it is configured, even when
/// no exhibition POAPs exist.
class _EventPoapCard extends StatelessWidget {
  const _EventPoapCard({
    required this.poap,
    required this.isLoading,
    required this.isClaiming,
    required this.isSignedIn,
    required this.onClaim,
  });

  final EventPoapStatus? poap;
  final bool isLoading;
  final bool isClaiming;
  final bool isSignedIn;
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (poap == null) {
      if (!isLoading) return const SizedBox.shrink();
      return const Center(child: InlineLoading(tileSize: 4));
    }
    final status = poap!;

    String eligibilityLabel() {
      if (status.claimed) return l10n.exhibitionDetailPoapEligibilityClaimed;
      if (status.canClaim) return l10n.exhibitionDetailPoapEligibilityVerified;
      switch ((status.eligibilityReason ?? '').trim().toLowerCase()) {
        case 'sign_in_required':
          return l10n.exhibitionDetailPoapEligibilitySignedOut;
        case 'event_not_published':
          return l10n.eventDetailPoapEligibilityNotPublished;
        case 'scan_proof_required':
          return l10n.eventDetailPoapScanProofRequired;
        case 'marker_link_required':
          return l10n.exhibitionDetailPoapEligibilityMarkerLinkRequired;
        case 'marker_attendance_required':
          return l10n.exhibitionDetailPoapEligibilityAttendanceRequired;
        default:
          return l10n.exhibitionDetailPoapEligibilityVisitRequired;
      }
    }

    String? eligibilityHint() {
      if (status.claimed) return null;
      if (status.canClaim) {
        return l10n.exhibitionDetailPoapEligibilityClaimReadyHint;
      }
      switch ((status.eligibilityReason ?? '').trim().toLowerCase()) {
        case 'sign_in_required':
          return l10n.exhibitionDetailPoapSignedOutHint;
        case 'event_not_published':
          return l10n.eventDetailPoapEligibilityNotPublishedHint;
        case 'scan_proof_required':
          return l10n.eventDetailPoapScanProofRequiredHint;
        case 'marker_link_required':
          return l10n.exhibitionDetailPoapEligibilityMarkerLinkHint;
        case 'marker_attendance_required':
          return l10n.eventDetailPoapCheckInFirstHint;
        default:
          return l10n.eventDetailPoapCheckInFirstHint;
      }
    }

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

    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
              header: true,
              child: Text(l10n.eventDetailPoapTitle,
                  style: KubusFamilyType.of(context).subheading)),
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
            eligibilityLabel: eligibilityLabel(),
            eligibilityHint: eligibilityHint(),
            signedOutHint:
                isSignedIn ? null : l10n.exhibitionDetailPoapSignedOutHint,
            contextItems: contextItems,
            isClaimed: status.claimed,
            canClaim: !status.claimed && status.canClaim && isSignedIn,
            isClaiming: isClaiming,
            onClaim: onClaim,
            claimActionLabel: l10n.exhibitionDetailPoapClaimAction,
            claimingActionLabel: l10n.exhibitionDetailPoapClaimingAction,
          ),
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
    required this.onOpen,
    required this.onLink,
    required this.onCreate,
    required this.onUnlink,
  });

  final List<Exhibition> exhibitions;
  final bool canManage;
  final bool isSyncing;
  final ValueChanged<Exhibition> onOpen;
  final VoidCallback onLink;
  final VoidCallback onCreate;
  final ValueChanged<Exhibition> onUnlink;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                    header: true,
                    child: Text(l10n.eventDetailLinkedExhibitionsTitle,
                        style: KubusFamilyType.of(context).subheading)),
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
          if (exhibitions.isEmpty)
            Text(
              l10n.eventDetailLinkedExhibitionsEmpty,
              style: KubusFamilyType.of(context).small,
            )
          else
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
                          color: KubusFamilyColors.of(context).ink, width: 2))),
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

    String? dateRange;
    if (exhibition.startsAt != null || exhibition.endsAt != null) {
      final start = exhibition.startsAt != null
          ? KubusDateFormat.range(
              exhibition.startsAt!.toLocal(),
              exhibition.startsAt!.toLocal(),
              locale: l10n.localeName,
            )!
          : null;
      final end = exhibition.endsAt != null
          ? KubusDateFormat.range(
              exhibition.endsAt!.toLocal(),
              exhibition.endsAt!.toLocal(),
              locale: l10n.localeName,
            )!
          : null;
      dateRange = [start, end].whereType<String>().join(' → ');
      if (dateRange.trim().isEmpty) dateRange = null;
    }

    final statusLabel =
        (exhibition.status ?? '').trim().toLowerCase() == 'published'
            ? l10n.commonPublished
            : ((exhibition.status ?? '').trim().toLowerCase() == 'draft'
                ? l10n.commonDraft
                : null);

    final type = KubusFamilyType.of(context);
    final drawing = ProgrammeCoverFallback(
        kind: ProgrammeCoverKind.exhibition, recordId: exhibition.id);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
          child: Semantics(
        button: true,
        hint: l10n.eventDetailOpenExhibitionCta,
        child: InkWell(
            onTap: onOpen,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox.square(
                  dimension: 77,
                  child: coverUrl == null || coverUrl.isEmpty
                      ? drawing
                      : KubusCachedImage(
                          imageUrl: coverUrl,
                          fit: BoxFit.contain,
                          placeholderBuilder: (_) => drawing,
                          errorBuilder: (_, __, ___) => drawing)),
              const SizedBox(width: KubusSpace.s13),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    if (dateRange != null) Text(dateRange, style: type.small),
                    if (statusLabel != null)
                      Text(statusLabel, style: type.small),
                    Text(exhibition.title, style: type.rowTitle),
                  ])),
            ])),
      )),
      if (canManage)
        IconButton(
            tooltip: l10n.eventDetailUnlinkExhibition,
            onPressed: onUnlink,
            icon: const KubusIcon(KubusGlyph.minus)),
    ]);
  }
}

/// Aggregated POAPs of linked exhibitions (claims happen on the exhibition
/// pages); kept distinct from the event's own first-class POAP above.
class _LinkedExhibitionPoapSection extends StatelessWidget {
  const _LinkedExhibitionPoapSection({
    required this.exhibitions,
    required this.exhibitionsProvider,
  });

  final List<Exhibition> exhibitions;
  final ExhibitionsProvider exhibitionsProvider;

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

    String poapEligibilityLabel(ExhibitionPoapStatus poap) {
      if (poap.claimed) return l10n.exhibitionDetailPoapEligibilityClaimed;
      if (poap.canClaim) return l10n.exhibitionDetailPoapEligibilityVerified;
      switch ((poap.eligibilityReason ?? '').trim().toLowerCase()) {
        case 'sign_in_required':
          return l10n.exhibitionDetailPoapEligibilitySignedOut;
        case 'exhibition_not_published':
          return l10n.exhibitionDetailPoapEligibilityNotPublished;
        case 'marker_link_required':
          return l10n.exhibitionDetailPoapEligibilityMarkerLinkRequired;
        case 'marker_attendance_required':
          return l10n.exhibitionDetailPoapEligibilityAttendanceRequired;
        default:
          return l10n.exhibitionDetailPoapEligibilityVisitRequired;
      }
    }

    String? poapEligibilityHint(ExhibitionPoapStatus poap) {
      if (poap.claimed) return null;
      if (poap.canClaim) {
        return l10n.eventDetailPoapAggregationHint;
      }
      switch ((poap.eligibilityReason ?? '').trim().toLowerCase()) {
        case 'sign_in_required':
          return l10n.exhibitionDetailPoapSignedOutHint;
        case 'exhibition_not_published':
          return l10n.exhibitionDetailPoapEligibilityNotPublishedHint;
        case 'marker_link_required':
          return l10n.exhibitionDetailPoapEligibilityMarkerLinkHint;
        case 'marker_attendance_required':
          return l10n.exhibitionDetailPoapEligibilityAttendanceHint;
        default:
          return l10n.eventDetailPoapAggregationHint;
      }
    }

    final cards = <Widget>[];
    for (final exhibition in exhibitions) {
      final poap = exhibitionsProvider.poapStatusFor(exhibition.id);
      if (poap?.poap == null) continue;

      final descriptionParts = <String>[
        if ((poap!.poap.title).trim().isNotEmpty) poap.poap.title.trim(),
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
          eligibilityLabel: poapEligibilityLabel(poap),
          eligibilityHint: poapEligibilityHint(poap),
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

    if (cards.isEmpty) {
      return const SizedBox.shrink();
    }

    cards.removeLast();

    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
              header: true,
              child: Text(l10n.exhibitionDetailPoapTitle,
                  style: KubusFamilyType.of(context).subheading)),
          const SizedBox(height: DetailSpacing.sm),
          Text(
            l10n.eventDetailPoapAggregationHint,
            style: KubusFamilyType.of(context).small,
          ),
          const SizedBox(height: DetailSpacing.lg),
          ...cards,
        ],
      ),
    );
  }
}
