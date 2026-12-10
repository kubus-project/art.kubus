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
import '../../utils/app_color_utils.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/map_navigation.dart';
import '../../utils/institution_navigation.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/programme_cover_fallback.dart';
import '../../widgets/common/programme_source_credit.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../utils/kubus_color_roles.dart';
import '../../widgets/collaboration_panel.dart';
import '../../widgets/promotion/promotion_builder_sheet.dart';
import '../../widgets/common/kubus_reading_surface.dart';
import '../../widgets/detail/detail_shell_components.dart';
import '../../widgets/detail/public_venue_map_action.dart';
import '../../widgets/detail/subject_action_group.dart';
import '../../widgets/detail/poap_detail_card.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../utils/design_tokens.dart';
import '../../providers/activation_prompt_provider.dart';

class EventDetailScreen extends StatefulWidget {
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
    final scheme = Theme.of(context).colorScheme;
    final isCanonicalPublicEntry = isCanonicalPublicEntityEntry(
      context,
      type: 'event',
      id: widget.eventId,
    );
    final isPublicEditorialEntry =
        isCanonicalPublicEntry || widget.programmePresentation;
    final isDesktopCanonicalPublicEntry =
        DesktopShellScope.of(context)?.isCanonicalPublicEntry ?? false;
    // Hosted in a desktop sub-screen, the shell header owns the one title and
    // Back, so no second bar is drawn above the event.
    final hostedInDesktopSubScreen =
        context.findAncestorWidgetOfExactType<DesktopSubScreen>() != null;
    final roles = KubusColorRoles.of(context);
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
          showAppBar: !isDesktopCanonicalPublicEntry,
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
    final canPromote = _canPromoteEvent(event);
    final canManage = _canManageEvent(event);
    final eventPoap = events.poapStatusFor(widget.eventId);

    final eventScaffold = Scaffold(
      backgroundColor:
          isPublicEditorialEntry ? roles.surface : Colors.transparent,
      appBar: isDesktopCanonicalPublicEntry || hostedInDesktopSubScreen
          ? null
          : AppBar(
              backgroundColor:
                  isPublicEditorialEntry ? roles.surface : Colors.transparent,
              elevation: 0,
              // The brand bar keeps Back; the event title is the one title,
              // in the body (as on the artwork and profile detail screens).
              title: KubusFamilyBrandText(
                'art.kubus',
                style: KubusTextStyles.screenTitle,
              ),
              actions: const [],
            ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Padding(
            padding: const EdgeInsets.all(DetailSpacing.lg),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 900;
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
                    ? DetailSecondaryAction(
                        icon: Icons.map_outlined,
                        label: l10n.commonOpenOnMap,
                        onTap: () {
                          MapNavigation.open(
                            context,
                            center: LatLng(event.lat!, event.lng!),
                            zoom: 16,
                            autoFollow: false,
                          );
                        },
                        tooltip: l10n.commonOpenOnMap,
                      )
                    : null;
                final publicEntryActions = isPublicEditorialEntry
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SubjectActionGroup(
                            label: l10n.subjectActionsSocialHeading,
                            actions: [
                              SubjectAction(
                                icon: savedItems.isEventSaved(event.id)
                                    ? Icons.bookmark
                                    : Icons.bookmark_border,
                                label: l10n.commonSave,
                                selectedLabel: l10n.commonSavedToast,
                                isSelected: savedItems.isEventSaved(event.id),
                                onPressed: () =>
                                    unawaited(_toggleEventSaved(event)),
                              ),
                              SubjectAction(
                                icon: Icons.share_outlined,
                                label: l10n.commonShare,
                                onPressed: () {
                                  ShareService().showShareSheet(
                                    context,
                                    target: ShareTarget.event(
                                      eventId: widget.eventId,
                                      title: event.title,
                                    ),
                                    sourceScreen: 'event_detail',
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      )
                    : null;
                final calendarAction = isPublicEditorialEntry &&
                        EventCalendarExport.build(event) != null
                    ? DetailSecondaryAction(
                        icon: Icons.calendar_month_outlined,
                        label: l10n.eventAddToCalendar,
                        tooltip: l10n.eventAddToCalendar,
                        onTap: () => unawaited(_addEventToCalendar(event)),
                      )
                    : null;
                final secondaryActions = DetailSecondaryActionCluster(
                  key: _secondaryActionsKey,
                  maxVisible: !isWide && calendarAction != null ? 2 : 5,
                  actions: [
                    if (isWide && calendarAction != null) calendarAction,
                    if (mapAction != null && !isPublicEditorialEntry) mapAction,
                    if (canPromote)
                      DetailSecondaryAction(
                        icon: Icons.campaign_outlined,
                        label: l10n.eventDetailPromoteLabel,
                        onTap: () => _openPromotionFlow(event),
                        tooltip: l10n.eventDetailPromoteTooltip,
                      ),
                    if (!isPublicEditorialEntry)
                      DetailSecondaryAction(
                        icon: Icons.share_outlined,
                        label: l10n.commonShare,
                        onTap: () {
                          ShareService().showShareSheet(
                            context,
                            target: ShareTarget.event(
                              eventId: widget.eventId,
                              title: event.title,
                            ),
                            sourceScreen: 'event_detail',
                          );
                        },
                        tooltip: l10n.commonShare,
                      ),
                    DetailSecondaryAction(
                      icon: Icons.inbox_outlined,
                      label: l10n.eventDetailInvitesLabel,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const InvitesInboxScreen(),
                          ),
                        );
                      },
                      tooltip: l10n.eventDetailInvitesTooltip,
                    ),
                    DetailSecondaryAction(
                      icon: Icons.refresh,
                      label: l10n.commonRefresh,
                      onTap: _load,
                      tooltip: l10n.commonRefresh,
                    ),
                    if (!isWide && calendarAction != null) calendarAction,
                  ],
                );
                final details = _EventDetailsCard(
                  event: event,
                  venueProjection: _venueProjectionForEvent(event),
                  exhibitionsCount: exhibitions.length,
                  showPublicationStatus: canManage && !isCanonicalPublicEntry,
                  publicEntry: isPublicEditorialEntry,
                  publicDesktopLayout: isPublicEditorialEntry && isWide,
                  mapAction: isPublicEditorialEntry ? mapAction : null,
                  afterOverview: publicEntryActions,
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

                final collab = CollaborationPanel(
                  entityType: 'events',
                  entityId: widget.eventId,
                  myRole: event.myRole,
                );

                final mainChildren = <Widget>[
                  if (isPublicEditorialEntry) details,
                  if (!isPublicEditorialEntry) ...[
                    secondaryActions,
                    const SizedBox(height: DetailSpacing.cardGap),
                    details,
                  ],
                  if (isPublicEditorialEntry) ...[
                    const SizedBox(height: DetailSpacing.cardGap),
                    secondaryActions,
                  ],
                  const SizedBox(height: DetailSpacing.cardGap),
                  eventPoapCard,
                  const SizedBox(height: DetailSpacing.cardGap),
                  linkedExhibitionsSection,
                  const SizedBox(height: DetailSpacing.cardGap),
                  exhibitionPoapSection,
                ];

                if (isWide && !isPublicEditorialEntry) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 8,
                        child: ListView(
                          children: [
                            ...mainChildren,
                            if (events.isDetailLoading)
                              Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: InlineLoading(
                                  height: 4,
                                  borderRadius: BorderRadius.circular(2),
                                  color: scheme.primary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: DetailSpacing.xl),
                      Expanded(
                        flex: 3,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 380),
                          child: collab,
                        ),
                      ),
                    ],
                  );
                }

                return ListView(
                  children: [
                    ...mainChildren,
                    const SizedBox(height: DetailSpacing.cardGap),
                    collab,
                    if (events.isDetailLoading)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: InlineLoading(
                          height: 4,
                          borderRadius: BorderRadius.circular(2),
                          color: scheme.primary,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    final content = KubusProductBackground(child: eventScaffold);
    return PublicEntityTakeoverReady(
      type: ShareEntityType.event,
      entityId: exactEvent?.id ?? widget.eventId,
      signalReady: exactEvent != null,
      child: content,
    );
  }
}

class _EventDetailsCard extends StatelessWidget {
  const _EventDetailsCard({
    required this.event,
    this.venueProjection,
    required this.exhibitionsCount,
    required this.showPublicationStatus,
    this.publicEntry = false,
    this.publicDesktopLayout = false,
    this.mapAction,
    this.afterOverview,
  });

  final KubusEvent event;
  final Future<PublicVenueProjection?>? venueProjection;
  final int exhibitionsCount;
  final bool showPublicationStatus;
  final bool publicEntry;
  final bool publicDesktopLayout;
  final DetailSecondaryAction? mapAction;
  final Widget? afterOverview;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final roles = KubusColorRoles.of(context);
    final coverUrl = MediaUrlResolver.resolveDisplayUrl(event.coverUrl);

    final scheduleZone = event.scheduleLocation;
    final hasZonedTime = scheduleZone != null &&
        ((event.startsAtHasTime && event.startSchedule != null) ||
            (event.endsAtHasTime && event.endSchedule != null));
    final material = MaterialLocalizations.of(context);
    final use24Hours = MediaQuery.alwaysUse24HourFormatOf(context);
    final dateRange = [
      for (final schedule in [event.startSchedule, event.endSchedule].nonNulls)
        if (schedule.isInstant && scheduleZone != null)
          _formatScheduleDate(
              schedule.forDisplay(scheduleZone), material, use24Hours)
        else
          _fmtDate(schedule.forDisplay(scheduleZone)),
    ].join(' • ');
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
    final hostLabel = event.host == null
        ? null
        : l10n.exhibitionDetailHostedBy(
            event.host!.displayName ??
                event.host!.username ??
                l10n.commonUnknown,
          );
    final placeName = venue?.name ?? event.locationName?.trim() ?? '';
    final placeAddress = [
      venue?.city ?? event.city?.trim(),
      venue?.country ?? event.country?.trim()
    ].whereType<String>().where((part) => part.isNotEmpty).join(', ');

    // Public event entry leads with the event's own cover at compact widths;
    // wide desktop keeps the cover composed beside the identity/context column.
    final coverBlock = (coverUrl != null && coverUrl.isNotEmpty)
        ? ClipRRect(
            key: const ValueKey<String>('public-event-cover'),
            borderRadius: BorderRadius.zero,
            child: AspectRatio(
              aspectRatio: publicDesktopLayout ? 0.6 : 0.93,
              child: KubusCachedImage(
                imageUrl: coverUrl,
                fit: BoxFit.cover,
                placeholderBuilder: (_) => Container(
                  color: publicDesktopLayout
                      ? roles.surfaceRaised
                      : scheme.surfaceContainerHighest,
                ),
                errorBuilder: (_, __, ___) => Container(
                  color: publicDesktopLayout
                      ? roles.surfaceRaised
                      : scheme.surfaceContainerHighest,
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.image_outlined,
                    size: 46,
                    color: publicDesktopLayout
                        ? roles.foregroundSubtle
                        : scheme.onSurface.withValues(alpha: 0.38),
                  ),
                ),
              ),
            ),
          )
        : ClipRRect(
            key: const ValueKey<String>('public-event-cover'),
            child: AspectRatio(
              aspectRatio: publicDesktopLayout ? 0.6 : 0.93,
              child: ProgrammeCoverFallback(
                kind: ProgrammeCoverKind.event,
                wide: publicDesktopLayout,
              ),
            ),
          );

    // Identity reads as open typography on the page; only the practical
    // metadata sits in a calm card below it.
    Widget buildIdentityBlock() {
      final titleStyle = publicEntry
          ? TextStyle(
              color: roles.foreground,
              fontFamily: 'Sofia Sans',
              fontSize: publicDesktopLayout ? 56 : 40,
              fontWeight: FontWeight.w700,
              height: 1.02,
              letterSpacing: publicDesktopLayout ? -0.65 : -0.4,
            )
          : null;
      // A desktop sub-screen header above this screen already shows the event
      // title when the sub-screen was opened with it. The body does not repeat
      // it. A raw deep link (a different shell label) keeps the body title.
      final subScreenTitle = context
          .findAncestorWidgetOfExactType<DesktopSubScreen>()
          ?.title
          .trim();
      final shellShowsEventTitle = subScreenTitle != null &&
          subScreenTitle.isNotEmpty &&
          !(DesktopShellScope.of(context)?.isCanonicalPublicEntry ?? false) &&
          subScreenTitle == event.title.trim();
      if (publicEntry) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!shellShowsEventTitle)
              Semantics(
                key: const ValueKey<String>('public-event-title-heading'),
                container: true,
                header: true,
                label: event.title,
                child: ExcludeSemantics(
                  child: Text(
                    event.title,
                    key: const ValueKey<String>('public-event-title'),
                    softWrap: true,
                    style: titleStyle,
                  ),
                ),
              ),
            if (hostLabel != null && hostLabel.trim().isNotEmpty) ...[
              const SizedBox(height: DetailSpacing.sm),
              Text(
                hostLabel,
                softWrap: true,
                style: DetailTypography.caption(context).copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        );
      }
      return DetailIdentityBlock(
        title: event.title,
        kicker: l10n.mapMarkerSubjectTypeEvent,
        subtitle: hostLabel,
        titleStyle: titleStyle,
        showTitle: !shellShowsEventTitle,
      );
    }

    final scheduleLabel = l10n.eventScheduleStatus(event.scheduleStatus ?? '');
    final statusItems = [
      if (scheduleLabel.isNotEmpty)
        DetailMetaItem(icon: Icons.event_note_outlined, label: scheduleLabel),
      if (showPublicationStatus && (event.status ?? '').trim().isNotEmpty)
        DetailMetaItem(
            icon: Icons.event_available_outlined,
            label: _labelForStatus(l10n, event.status)),
    ];
    final ordinaryPublicVenue = event.isPublished &&
        (location.isNotEmpty || mapAction != null || institutionId != null);
    final ordinaryMetadata = DetailMetadataBlock(
      items: [
        if (dateRange.isNotEmpty)
          DetailMetaItem(icon: Icons.schedule, label: dateRange),
        if (hasZonedTime)
          DetailMetaItem(
            icon: Icons.schedule,
            label: l10n.eventDetailScheduleTimeZone(scheduleZone.name),
          ),
        if (location.isNotEmpty && !ordinaryPublicVenue)
          DetailMetaItem(
            icon: Icons.place_outlined,
            label: event.hasVerifiedVenue
                ? l10n.eventDetailVerifiedVenue(location)
                : location,
          ),
      ],
    );
    final ordinaryOverview = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ordinaryMetadata,
        if (ordinaryPublicVenue) ...[
          const SizedBox(height: DetailSpacing.md),
          _PublicEventPlaceRow(
            name: placeName.isEmpty ? location : placeName,
            address: placeAddress,
            verified: event.hasVerifiedVenue,
            mapAction: mapAction,
            institutionId: institutionId,
            projection: venueProjection,
            itemId: event.id,
          ),
        ],
      ],
    );
    final publicOverview = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (event.startSchedule != null || event.endSchedule != null)
          _PublicEventSchedule(event: event),
        if (hasZonedTime) ...[
          const SizedBox(height: DetailSpacing.sm),
          Text(
            l10n.eventDetailScheduleTimeZone(scheduleZone.name),
            style: DetailTypography.caption(context).copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        if (location.isNotEmpty ||
            mapAction != null ||
            institutionId != null) ...[
          const SizedBox(height: DetailSpacing.md),
          _PublicEventPlaceRow(
            name: placeName.isEmpty ? location : placeName,
            address: placeAddress,
            verified: event.hasVerifiedVenue,
            mapAction: mapAction,
            institutionId: institutionId,
            projection: venueProjection,
            itemId: event.id,
          ),
        ],
      ],
    );
    final overviewContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (statusItems.isNotEmpty) ...[
          DetailMetadataBlock(items: statusItems),
          const SizedBox(height: DetailSpacing.sm),
        ],
        if (publicEntry) publicOverview else ordinaryOverview,
        ProgrammeSourceCredit(credit: event.sourceAttribution),
        for (final source in venueSources)
          if (source.attributionLine.isNotEmpty)
            _EventVenueCredit(source: source),
        if (!publicEntry) ...[
          const SizedBox(height: DetailSpacing.lg),
          DetailContextCluster(
            compact: true,
            items: [
              DetailContextItem(
                icon: AppColorUtils.exhibitionIcon,
                value: '$exhibitionsCount',
                label: l10n.eventDetailLinkedExhibitionsLabel,
              ),
            ],
          ),
        ],
      ],
    );
    final overviewCard = publicEntry
        ? Container(
            padding: EdgeInsets.symmetric(
              vertical: publicDesktopLayout ? DetailSpacing.md : 0,
            ),
            decoration: BoxDecoration(
              border: publicDesktopLayout
                  ? Border(
                      top: BorderSide(color: roles.rule),
                      bottom: BorderSide(color: roles.rule),
                    )
                  : null,
            ),
            child: overviewContent,
          )
        : DetailCard(
            borderRadius: DetailRadius.md,
            padding: DetailSpacing.editorialCardPadding,
            child: overviewContent,
          );

    final hasDescription = (event.description ?? '').trim().isNotEmpty;

    // Editorial description reads long-form on the quiet reading surface
    // (never glass) and can expand cleanly without crowding the metadata.
    final publicContextColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        buildIdentityBlock(),
        const SizedBox(height: DetailSpacing.heroGap),
        overviewCard,
        if (afterOverview != null) ...[
          const SizedBox(height: DetailSpacing.cardGap),
          afterOverview!,
        ],
        if (hasDescription) ...[
          const SizedBox(height: DetailSpacing.cardGap),
          KubusReadingSurface(
            padding: DetailSpacing.editorialCardPadding,
            child: ExpandableDetailText(text: event.description!.trim()),
          ),
        ],
      ],
    );

    if (publicDesktopLayout) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 3, child: coverBlock),
          const SizedBox(width: 34),
          Expanded(flex: 6, child: publicContextColumn),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        coverBlock,
        const SizedBox(height: DetailSpacing.heroGap),
        buildIdentityBlock(),
        const SizedBox(height: DetailSpacing.heroGap),
        overviewCard,
        if (afterOverview != null) ...[
          const SizedBox(height: DetailSpacing.cardGap),
          afterOverview!,
        ],
        if (hasDescription) ...[
          const SizedBox(height: DetailSpacing.cardGap),
          KubusReadingSurface(
            padding: DetailSpacing.editorialCardPadding,
            child: ExpandableDetailText(text: event.description!.trim()),
          ),
        ],
      ],
    );
  }

  static String _formatScheduleDate(
    DateTime local,
    MaterialLocalizations localizations,
    bool use24Hours,
  ) {
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: use24Hours,
    );
    return '${localizations.formatMediumDate(local)} · $time';
  }

  static String _fmtDate(DateTime d) {
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }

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
    final scheme = Theme.of(context).colorScheme;

    return Row(
      key: const ValueKey<String>('public-event-schedule'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 77,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                DateFormat.E(locale).format(date),
                key: const ValueKey<String>('public-event-weekday'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
              ),
              Text(
                DateFormat.d(locale).format(date),
                key: const ValueKey<String>('public-event-day-number'),
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontFamily: 'Sofia Sans',
                      fontSize: 44,
                      fontWeight: FontWeight.w700,
                      height: 1,
                    ),
              ),
              Text(
                DateFormat.MMMM(locale).format(date),
                key: const ValueKey<String>('public-event-month'),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (showYear)
                Text(
                  DateFormat.y(locale).format(date),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
            ],
          ),
        ),
        const SizedBox(width: DetailSpacing.lg),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: DetailSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (timeRange.isNotEmpty)
                  Text(
                    timeRange,
                    key: const ValueKey<String>('public-event-time-range'),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontFamily: 'Sofia Sans',
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                if (endDayDiffers)
                  Text(
                    (showYear
                            ? DateFormat.yMMMd(locale)
                            : DateFormat.MMMd(locale))
                        .format(end),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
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
  final DetailSecondaryAction? mapAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final mapTap = mapAction?.onTap;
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
                  icon: const Icon(Icons.account_balance_outlined, size: 18),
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
          TextButton.icon(
            key: const ValueKey<String>('event-open-map'),
            onPressed: mapTap,
            icon: const Icon(Icons.map_outlined),
            label: Text(l10n.commonOpenOnMap),
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: DetailSpacing.sm),
            ),
          ),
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
      return const DetailCard(
        borderRadius: DetailRadius.md,
        padding: DetailSpacing.editorialCardPadding,
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: InlineLoading(tileSize: 4),
          ),
        ),
      );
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

    return DetailCard(
      borderRadius: DetailRadius.md,
      padding: DetailSpacing.editorialCardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DetailSectionLabel(label: l10n.eventDetailPoapTitle),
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

    return DetailCard(
      borderRadius: DetailRadius.md,
      padding: DetailSpacing.editorialCardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: DetailSectionLabel(
                  label: l10n.eventDetailLinkedExhibitionsTitle,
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
          if (exhibitions.isEmpty)
            Text(
              l10n.eventDetailLinkedExhibitionsEmpty,
              style: DetailTypography.caption(context),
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
            Wrap(
              spacing: DetailSpacing.sm,
              runSpacing: DetailSpacing.xs,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey<String>('event-link-exhibitions'),
                  onPressed: onLink,
                  icon: const Icon(Icons.link_outlined, size: 18),
                  label: Text(l10n.eventDetailLinkExhibition),
                ),
                OutlinedButton.icon(
                  onPressed: onCreate,
                  icon: const Icon(Icons.add_outlined, size: 18),
                  label: Text(l10n.eventDetailCreateExhibition),
                ),
              ],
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
    final scheme = Theme.of(context).colorScheme;
    final coverUrl = MediaUrlResolver.resolveDisplayUrl(exhibition.coverUrl);

    String? dateRange;
    if (exhibition.startsAt != null || exhibition.endsAt != null) {
      final localizations = MaterialLocalizations.of(context);
      final start = exhibition.startsAt != null
          ? localizations.formatMediumDate(exhibition.startsAt!.toLocal())
          : null;
      final end = exhibition.endsAt != null
          ? localizations.formatMediumDate(exhibition.endsAt!.toLocal())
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

    return DetailCard(
      borderRadius: DetailRadius.sm,
      padding: const EdgeInsets.symmetric(
        horizontal: DetailSpacing.lg,
        vertical: DetailSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(DetailRadius.sm),
                child: Container(
                  width: 64,
                  height: 64,
                  color: scheme.surfaceContainerHighest,
                  child: coverUrl != null && coverUrl.isNotEmpty
                      ? KubusCachedImage(
                          imageUrl: coverUrl,
                          fit: BoxFit.cover,
                          placeholderBuilder: (_) => Icon(
                            AppColorUtils.exhibitionIcon,
                            color: scheme.onSurface.withValues(alpha: 0.45),
                          ),
                          errorBuilder: (_, __, ___) => Icon(
                            AppColorUtils.exhibitionIcon,
                            color: scheme.onSurface.withValues(alpha: 0.45),
                          ),
                        )
                      : Icon(
                          AppColorUtils.exhibitionIcon,
                          color: scheme.onSurface.withValues(alpha: 0.45),
                        ),
                ),
              ),
              const SizedBox(width: DetailSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      exhibition.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: DetailTypography.cardTitle(context),
                    ),
                    const SizedBox(height: DetailSpacing.md),
                    Wrap(
                      spacing: DetailSpacing.md,
                      runSpacing: DetailSpacing.sm,
                      children: [
                        if (dateRange != null)
                          Text(
                            dateRange,
                            style: DetailTypography.caption(context),
                          ),
                        if (statusLabel != null)
                          Text(
                            statusLabel,
                            style: DetailTypography.caption(context),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (canManage)
                IconButton(
                  tooltip: l10n.eventDetailUnlinkExhibition,
                  onPressed: onUnlink,
                  icon: const Icon(Icons.link_off_outlined, size: 18),
                ),
            ],
          ),
          const SizedBox(height: DetailSpacing.md),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onOpen,
              icon: const Icon(AppColorUtils.exhibitionIcon, size: 18),
              label: Text(l10n.eventDetailOpenExhibitionCta),
            ),
          ),
        ],
      ),
    );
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

    return DetailCard(
      borderRadius: DetailRadius.md,
      padding: DetailSpacing.editorialCardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DetailSectionLabel(label: l10n.exhibitionDetailPoapTitle),
          const SizedBox(height: DetailSpacing.sm),
          Text(
            l10n.eventDetailPoapAggregationHint,
            style: DetailTypography.caption(context),
          ),
          const SizedBox(height: DetailSpacing.lg),
          ...cards,
        ],
      ),
    );
  }
}
