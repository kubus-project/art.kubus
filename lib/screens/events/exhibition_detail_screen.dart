import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'exhibition_workspace_role.dart';
import 'exhibition_link_picker.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/unavailable_entity_scaffold.dart';
import 'package:latlong2/latlong.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/widgets/glass_components.dart';

import '../../models/event.dart';
import '../../models/exhibition.dart';
import '../../models/public_venue_projection.dart';
import '../../models/promotion.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/attestation_provider.dart';
import '../../providers/events_provider.dart';
import '../../providers/exhibitions_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../screens/collab/invites_inbox_screen.dart';
import '../../screens/desktop/desktop_shell.dart';
import '../../services/backend_api_service.dart'
    show BackendApiRequestException, BackendApiService;
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/public_entity_load_outcome.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/programme_cover_fallback.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/collaboration_panel.dart';
import '../../widgets/detail/detail_shell_components.dart';
import '../../widgets/detail/public_venue_map_action.dart';
import '../../widgets/detail/poap_detail_card.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/map_navigation.dart';
import '../../utils/institution_navigation.dart';
import '../../utils/design_tokens.dart';
import '../../config/config.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../widgets/promotion/promotion_builder_sheet.dart';
import '../../widgets/common/subject_options_sheet.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import 'event_detail_screen.dart';
import '../../services/telemetry/telemetry_service.dart';
import '../../providers/activation_prompt_provider.dart';

class ExhibitionDetailScreen extends StatefulWidget {
  final String exhibitionId;
  final Exhibition? initialExhibition;
  final String? attendanceMarkerId;
  final bool autoClaimPoap;
  final String? claimProofToken;
  final String? handoffToken;
  final String? proofSource;
  final bool embedded;

  const ExhibitionDetailScreen({
    super.key,
    required this.exhibitionId,
    this.initialExhibition,
    this.attendanceMarkerId,
    this.autoClaimPoap = false,
    this.claimProofToken,
    this.handoffToken,
    this.proofSource,
    this.embedded = false,
  });

  @override
  State<ExhibitionDetailScreen> createState() => _ExhibitionDetailScreenState();
}

class _ExhibitionDetailScreenState extends State<ExhibitionDetailScreen> {
  final Map<String, Future<PublicVenueProjection?>> _venueProjectionFutures =
      {};
  String? _prefetchedAttendanceMarkerId;
  bool _isClaimingPoap = false;
  bool _scanProofExchangeAttempted = false;
  String? _claimProofToken;
  final Set<String> _deleteDialogOpenExhibitionIds = <String>{};
  final Set<String> _deleteInFlightExhibitionIds = <String>{};

  String get _effectiveProofSource {
    final source = (widget.proofSource ?? '').trim();
    return source.isNotEmpty ? source : 'system_camera_deeplink';
  }

  /// Set once the exhibition fetch has settled without an exhibition (see the
  /// matching field on the event screen).
  UnavailableEntityReason? _unavailableReason;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<ExhibitionsProvider>();
      unawaited(
        provider.recordExhibitionView(
          widget.exhibitionId,
          source: 'exhibition_detail',
        ),
      );
      unawaited(TelemetryService().trackExhibitionViewed(widget.exhibitionId));
      ActivationPromptProvider.recordEntityViewFor(context);
      unawaited(_load());
    });
  }

  Future<PublicVenueProjection?>? _venueProjectionForExhibition(
    Exhibition exhibition,
  ) {
    final id = exhibition.venueInstitutionId;
    if (id == null || !InstitutionNavigation.looksLikeInstitutionRecordId(id)) {
      return null;
    }
    return _venueProjectionFutures.putIfAbsent(
      id,
      () => BackendApiService().getPublicVenueProjection(id),
    );
  }

  Future<void> _load() async {
    final provider = context.read<ExhibitionsProvider>();
    UnavailableEntityReason? reason;
    try {
      final exhibition =
          await provider.fetchExhibition(widget.exhibitionId, force: true);
      if (exhibition == null) reason = UnavailableEntityReason.loadFailed;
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
    // Program events and POAP are optional sections; their failures stay
    // local to their cards and never block the page.
    try {
      await provider.listExhibitionEvents(widget.exhibitionId, refresh: true);
    } catch (e) {
      debugPrint('ExhibitionDetailScreen: program load failed: $e');
    }
    try {
      await provider.fetchExhibitionPoap(widget.exhibitionId, force: true);
    } catch (e) {
      debugPrint('ExhibitionDetailScreen: POAP load failed: $e');
    }
  }

  Future<String?> _ensureClaimProofToken() async {
    final current = (_claimProofToken ?? widget.claimProofToken ?? '').trim();
    if (current.isNotEmpty) {
      _claimProofToken = current;
      return current;
    }

    final handoff = (widget.handoffToken ?? '').trim();
    final markerId = (widget.attendanceMarkerId ?? '').trim();
    if (handoff.isEmpty || markerId.isEmpty || _scanProofExchangeAttempted) {
      return null;
    }

    _scanProofExchangeAttempted = true;
    final provider = context.read<ExhibitionsProvider>();
    final payload = await provider.createScanClaimProof(
      exhibitionId: widget.exhibitionId,
      markerId: markerId,
      proofSource: _effectiveProofSource,
      handoffToken: handoff,
    );
    final token = (payload?['claimProofToken'] ??
            payload?['scanProofToken'] ??
            payload?['claim_proof_token'] ??
            payload?['scan_proof_token'])
        ?.toString()
        .trim();
    if (token != null && token.isNotEmpty) {
      _claimProofToken = token;
      return token;
    }
    return null;
  }

  bool _canPromoteExhibition(Exhibition exhibition) {
    return exhibition.canPublish &&
        exhibition.isPublished &&
        exhibition.id.trim().isNotEmpty;
  }

  Future<void> _openPromotionFlow(Exhibition exhibition) async {
    if (!_canPromoteExhibition(exhibition)) return;
    await showPromotionBuilderSheet(
      context: context,
      entityType: PromotionEntityType.exhibition,
      entityId: exhibition.id,
      entityLabel: exhibition.title,
    );
  }

  Future<void> _toggleExhibitionSaved(Exhibition exhibition) async {
    final l10n = AppLocalizations.of(context)!;
    final returnRoute =
        context.read<PublicEntityTakeoverProvider>().returnRouteFor(
                  ShareEntityType.exhibition,
                  exhibition.id,
                ) ??
            Uri.base.path;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonSave.toLowerCase(),
      returnRoute: returnRoute,
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.exhibition,
      targetId: exhibition.id,
      targetLabel: exhibition.title,
      sourceScreen: 'exhibition_detail',
    );
    if (!authenticated || !mounted) return;
    await context.read<SavedItemsProvider>().toggleExhibitionSaved(
          exhibition.id,
        );
  }

  void _openInvites() {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(DesktopSubScreen(
        title: AppLocalizations.of(context)!.exhibitionDetailInvitesTooltip,
        child: const InvitesInboxScreen(embedded: true),
      ));
      return;
    }
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const InvitesInboxScreen()));
  }

  Future<void> _togglePublish(Exhibition exhibition, bool publish) async {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<ExhibitionsProvider>();

    final nextStatus = publish ? 'published' : 'draft';
    if ((exhibition.status ?? '').trim().toLowerCase() == nextStatus) return;

    try {
      await provider.updateExhibition(exhibition.id, <String, dynamic>{
        'status': nextStatus,
      });
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.commonSavedToast, style: KubusTypography.inter()),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.commonActionFailedToast,
            style: KubusTypography.inter(),
          ),
          backgroundColor: scheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _deleteExhibition(Exhibition exhibition) async {
    if (_deleteDialogOpenExhibitionIds.contains(exhibition.id) ||
        _deleteInFlightExhibitionIds.contains(exhibition.id)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final provider = context.read<ExhibitionsProvider>();

    _deleteDialogOpenExhibitionIds.add(exhibition.id);
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        title: Text(l10n.exhibitionDetailDeleteDialogTitle),
        content: Text(
          l10n.exhibitionDetailDeleteDialogContent(exhibition.title),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: scheme.error),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    ).whenComplete(() {
      _deleteDialogOpenExhibitionIds.remove(exhibition.id);
    });
    if (confirmed != true) return;
    if (_deleteInFlightExhibitionIds.contains(exhibition.id)) return;

    _deleteInFlightExhibitionIds.add(exhibition.id);
    try {
      await provider.deleteExhibition(exhibition.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.exhibitionDetailDeletedToast)),
      );
      Navigator.of(context).maybePop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    } finally {
      _deleteInFlightExhibitionIds.remove(exhibition.id);
    }
  }

  void _share(Exhibition ex) {
    ShareService().showShareSheet(
      context,
      target: ShareTarget.exhibition(exhibitionId: ex.id, title: ex.title),
      sourceScreen: 'exhibition_detail',
    );
  }

  List<SubjectOptionsAction> _exhibitionActions(Exhibition ex) {
    final l10n = AppLocalizations.of(context)!;
    final canManage = ex.canManage;
    final canPublish = ex.canPublish;
    final canPromote = _canPromoteExhibition(ex);
    return [
      SubjectOptionsAction(
        id: 'share',
        icon: Icons.share_outlined,
        label: l10n.commonShare,
        onSelected: () => _share(ex),
      ),
      if (canManage)
        SubjectOptionsAction(
          id: 'edit',
          icon: Icons.edit_outlined,
          label: l10n.commonEdit,
          onSelected: () =>
              CreatorShellNavigation.openExhibitionCreatorWorkspace(
            context,
            initialExhibition: ex,
          ),
        ),
      if (canManage)
        SubjectOptionsAction(
          id: 'change_cover',
          icon: Icons.image_outlined,
          label: l10n.commonChangeCover,
          onSelected: () => _changeCover(ex),
        ),
      if (canManage)
        SubjectOptionsAction(
          id: 'link_artworks',
          icon: Icons.link_outlined,
          label: l10n.commonLink,
          onSelected: () => _showLinkArtworksDialog(ex),
        ),
      if (canPublish)
        SubjectOptionsAction(
          id: ex.isPublished ? 'unpublish' : 'publish',
          icon: ex.isPublished
              ? Icons.visibility_off_outlined
              : Icons.publish_outlined,
          label: ex.isPublished ? l10n.commonUnpublish : l10n.commonPublish,
          onSelected: () => _togglePublish(ex, !ex.isPublished),
        ),
      if (canPromote)
        SubjectOptionsAction(
          id: 'promote',
          icon: Icons.campaign_outlined,
          label: l10n.exhibitionDetailPromoteTooltip,
          onSelected: () => _openPromotionFlow(ex),
        ),
      if (canManage)
        SubjectOptionsAction(
          id: 'delete',
          icon: Icons.delete_outline,
          label: l10n.commonDelete,
          isDestructive: true,
          onSelected: () => _deleteExhibition(ex),
        ),
    ];
  }

  Future<void> _claimExhibitionPoap() async {
    if (_isClaimingPoap) return;

    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<ExhibitionsProvider>();
    final attestationProvider = context.read<AttestationProvider>();
    final currentPoap = provider.poapStatusFor(widget.exhibitionId);
    if (currentPoap?.claimed == true) return;

    setState(() {
      _isClaimingPoap = true;
    });

    try {
      final proofToken = await _ensureClaimProofToken();
      if (!mounted) return;

      final status = await provider.claimExhibitionPoap(
        widget.exhibitionId,
        attendanceMarkerId: widget.attendanceMarkerId,
        claimProofToken: proofToken,
        proofSource: proofToken == null ? null : _effectiveProofSource,
      );
      if (!mounted) return;

      if (status == null) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(
              l10n.exhibitionDetailPoapClaimFailedToast,
              style: KubusTypography.inter(),
            ),
            behavior: SnackBarBehavior.floating,
          ),
          tone: KubusSnackBarTone.warning,
        );
        return;
      }

      unawaited(attestationProvider.refresh(force: true));

      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            status.eligibilityReason == 'already_claimed'
                ? l10n.scanProofAlreadyClaimedToast
                : l10n.exhibitionDetailPoapClaimSuccessToast,
            style: KubusTypography.inter(),
          ),
          behavior: SnackBarBehavior.floating,
        ),
        tone: KubusSnackBarTone.success,
      );
    } on BackendApiRequestException catch (e) {
      if (!mounted) return;
      String? backendMessage;
      try {
        final raw = (e.body ?? '').trim();
        if (raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            final details = decoded['details'];
            final code =
                details is Map ? (details['code'] ?? '').toString().trim() : '';
            if (code == 'scan_proof_expired' ||
                code == 'scan_handoff_expired' ||
                code == 'scan_handoff_consumed') {
              backendMessage = l10n.scanProofExpiredToast;
            } else if (code == 'poap_in_person_proof_required') {
              backendMessage =
                  l10n.exhibitionDetailPoapEligibilityAttendanceHint;
            } else if (code == 'marker_not_linked_to_exhibition') {
              backendMessage =
                  l10n.exhibitionDetailPoapEligibilityMarkerLinkHint;
            } else if (code == 'exhibition_not_published') {
              backendMessage =
                  l10n.exhibitionDetailPoapEligibilityNotPublishedHint;
            } else if (code.startsWith('scan_proof_') ||
                code.startsWith('scan_handoff_')) {
              backendMessage = l10n.scanProofExpiredToast;
            }
          }
        }
      } catch (_) {
        // ignore
      }

      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            backendMessage ?? l10n.exhibitionDetailPoapClaimFailedToast,
            style: KubusTypography.inter(),
          ),
          behavior: SnackBarBehavior.floating,
        ),
        tone: KubusSnackBarTone.error,
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.exhibitionDetailPoapClaimFailedToast,
            style: KubusTypography.inter(),
          ),
          backgroundColor: scheme.error,
          behavior: SnackBarBehavior.floating,
        ),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isClaimingPoap = false;
        });
      }
    }
  }

  Future<void> _changeCover(Exhibition exhibition) async {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<ExhibitionsProvider>();

    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      final file = picked?.files.single;
      final bytes = file?.bytes;
      final fileName = (file?.name ?? '').trim();

      if (!mounted) return;

      if (bytes == null || bytes.isEmpty) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(
              l10n.commonActionFailedToast,
              style: KubusTypography.inter(),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      final url = await provider.uploadExhibitionCover(
        bytes: bytes,
        fileName: fileName.isEmpty ? 'cover.jpg' : fileName,
      );

      if (!mounted) return;

      if (url == null || url.isEmpty) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(
              l10n.commonActionFailedToast,
              style: KubusTypography.inter(),
            ),
            backgroundColor: scheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      await provider.updateExhibition(exhibition.id, <String, dynamic>{
        'coverUrl': url,
      });

      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.commonSavedToast, style: KubusTypography.inter()),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.commonActionFailedToast,
            style: KubusTypography.inter(),
          ),
          backgroundColor: scheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showLinkArtworksDialog(Exhibition exhibition) async {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final messenger = ScaffoldMessenger.of(context);

    final exhibitionsProvider = context.read<ExhibitionsProvider>();
    final artworks = await pickExhibitionArtworks(context,
        exhibitionId: exhibition.id, excluded: exhibition.artworkIds.toSet());
    if (!mounted || artworks.isEmpty) return;
    final selectedIds = artworks.map((art) => art.id);

    try {
      await exhibitionsProvider.linkExhibitionArtworks(
        exhibition.id,
        selectedIds.toList(),
      );
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.exhibitionDetailArtworksLinkedToast,
            style: KubusTypography.inter(),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.exhibitionDetailLinkArtworksFailedToast,
            style: KubusTypography.inter(),
          ),
          backgroundColor: scheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _openEvent(KubusEvent event) {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(
        DesktopSubScreen(
          title: event.title,
          child: EventDetailScreen(eventId: event.id, initialEvent: event),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            EventDetailScreen(eventId: event.id, initialEvent: event),
      ),
    );
  }

  Future<void> _showLinkEventsDialog(Exhibition exhibition) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final exhibitionsProvider = context.read<ExhibitionsProvider>();
    final events = await pickExhibitionEvents(context,
        excluded: exhibitionsProvider
            .programEventsFor(exhibition.id)
            .map((e) => e.id)
            .toSet());
    if (!mounted || events.isEmpty) return;
    final selectedIds = events.map((e) => e.id);

    try {
      await exhibitionsProvider.linkExhibitionEvents(
        exhibition.id,
        selectedIds.toList(),
      );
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
      debugPrint('ExhibitionDetailScreen: link events failed: $e');
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  Future<void> _unlinkProgramEvent(
    Exhibition exhibition,
    KubusEvent event,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<ExhibitionsProvider>();
    try {
      await provider.unlinkExhibitionEvent(exhibition.id, event.id);
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonSavedToast)),
        tone: KubusSnackBarTone.success,
      );
    } catch (e) {
      debugPrint('ExhibitionDetailScreen: unlink event failed: $e');
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  Future<void> _createProgramEvent(Exhibition exhibition) async {
    await CreatorShellNavigation.openEventCreatorWorkspace(context);
    if (!mounted) return;
    // Refresh in case the creator linked the new event to this exhibition.
    unawaited(
      context
          .read<ExhibitionsProvider>()
          .listExhibitionEvents(exhibition.id, refresh: true)
          .catchError((_) => const <KubusEvent>[]),
    );
  }

  Widget _buildAttendanceConfirmSection() {
    final l10n = AppLocalizations.of(context)!;
    if (!AppConfig.isFeatureEnabled('attendance')) {
      return const SizedBox.shrink();
    }

    final markerIdCandidate = (widget.attendanceMarkerId ?? '').trim();
    if (markerIdCandidate.isEmpty) {
      return const SizedBox.shrink();
    }

    final isSignedIn = context.watch<ProfileProvider>().isSignedIn;
    if (!isSignedIn) {
      return const SizedBox.shrink();
    }

    return Consumer<AttendanceProvider>(
      builder: (context, attendanceProvider, _) {
        final state = attendanceProvider.stateFor(markerIdCandidate);
        final proximity = state.proximity;
        if (proximity == null || !state.canAttemptConfirm) {
          return const SizedBox.shrink();
        }

        if (state.challenge == null &&
            !state.isFetchingChallenge &&
            _prefetchedAttendanceMarkerId != markerIdCandidate) {
          _prefetchedAttendanceMarkerId = markerIdCandidate;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            unawaited(
              attendanceProvider
                  .ensureChallenge(markerIdCandidate)
                  .catchError((_) => null),
            );
          });
        }

        final colors = KubusFamilyColors.of(context);
        final alreadyAttended = state.challenge?.alreadyAttended == true;
        final isConfirming = state.isConfirming;

        final label = isConfirming
            ? l10n.exhibitionDetailAttendanceConfirmingAction
            : (alreadyAttended
                ? l10n.exhibitionDetailAttendanceAlreadyCheckedIn
                : l10n.exhibitionDetailAttendanceConfirmAction);
        return Padding(
          padding: const EdgeInsets.only(top: KubusSpace.s13),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: colors.ink,
                  foregroundColor: colors.ground,
                  minimumSize: const Size(double.infinity, 55),
                  shape: const RoundedRectangleBorder(),
                  textStyle: KubusFamilyType.of(context).control,
                ),
                icon: KubusIcon(
                    isConfirming ? KubusGlyph.time : KubusGlyph.check,
                    size: 20),
                label: Text(label),
                onPressed: (alreadyAttended || isConfirming)
                    ? null
                    : () => unawaited(_confirmAttendance(markerIdCandidate)),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmAttendance(String markerId) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final attendanceProvider = context.read<AttendanceProvider>();
    final state = attendanceProvider.stateFor(markerId);
    final proximity = state.proximity;

    if (proximity == null ||
        !state.hasFreshProximity ||
        !proximity.withinRadius) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.exhibitionDetailAttendanceMoveCloserHint)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

    try {
      final result = await attendanceProvider.confirmAttendance(markerId);
      if (!mounted) return;

      if (result == null) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(l10n.exhibitionDetailAttendanceUnableToConfirmToast),
          ),
          tone: KubusSnackBarTone.warning,
        );
        return;
      }

      final kub8 = result.kub8;
      final rawAmount = kub8?['awardedAmount'] ?? kub8?['awarded_amount'];
      final awarded = rawAmount is num
          ? rawAmount.toDouble()
          : double.tryParse('${rawAmount ?? ''}');

      final wasIdempotent =
          result.attendanceRecorded != true && result.viewedAdded != true;
      final parts = <String>[
        wasIdempotent
            ? l10n.exhibitionDetailAttendanceAlreadyCheckedInToast
            : l10n.exhibitionDetailAttendanceConfirmedToast,
      ];
      if (awarded != null && awarded > 0) {
        parts.add(
          l10n.exhibitionDetailAttendanceRewardPending(
            awarded.toStringAsFixed(awarded % 1 == 0 ? 0 : 1),
          ),
        );
      }

      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(parts.join(' · ')),
          duration: const Duration(seconds: 4),
        ),
        tone: KubusSnackBarTone.success,
      );

      final exhibitionsProvider = context.read<ExhibitionsProvider>();
      final refreshedPoap = await exhibitionsProvider.fetchExhibitionPoap(
        widget.exhibitionId,
        force: true,
      );
      if (!mounted) return;
      if (refreshedPoap?.claimed != true && refreshedPoap?.canClaim == true) {
        unawaited(_claimExhibitionPoap());
      }
    } on BackendApiRequestException catch (e) {
      if (!mounted) return;
      final message = e.statusCode == 403
          ? l10n.exhibitionDetailAttendanceMoveCloserHint
          : l10n.exhibitionDetailAttendanceUnableToConfirmToast;

      messenger.showKubusSnackBar(
        SnackBar(content: Text(message)),
        tone: KubusSnackBarTone.error,
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonSomethingWentWrong)),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) => GalleryHostScope(
        type: GalleryHostType.exhibition,
        hostId: widget.exhibitionId,
        builder: _buildWithGallery,
      );

  Widget _buildWithGallery(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final isCanonicalPublicEntry = isCanonicalPublicEntityEntry(
      context,
      type: 'exhibition',
      id: widget.exhibitionId,
    );
    final isDesktopCanonicalPublicEntry =
        DesktopShellScope.of(context)?.isCanonicalPublicEntry ?? false;
    final provider = context.watch<ExhibitionsProvider>();
    final savedItems = context.watch<SavedItemsProvider>();
    final isSignedIn = context.watch<ProfileProvider>().isSignedIn;

    Exhibition? loadedExhibition;
    for (final candidate in provider.exhibitions) {
      if (candidate.id == widget.exhibitionId) {
        loadedExhibition = candidate;
        break;
      }
    }
    final initialExhibition =
        widget.initialExhibition?.id == widget.exhibitionId
            ? widget.initialExhibition
            : null;
    final exactExhibition = loadedExhibition ?? initialExhibition;
    if (_unavailableReason != null &&
        exactExhibition == null &&
        !widget.embedded) {
      return PublicEntityTakeoverOutcome(
        type: ShareEntityType.exhibition,
        entityId: widget.exhibitionId,
        outcome: _unavailableReason == UnavailableEntityReason.notFound
            ? PublicEntityOutcome.notFound
            : PublicEntityOutcome.failed,
        child: UnavailableEntityScaffold(
          entityLabel: l10n.commonExhibition,
          reason: _unavailableReason!,
          canonicalPublicEntry: isCanonicalPublicEntry,
          showAppBar: !isDesktopCanonicalPublicEntry,
          onRetry: () {
            setState(() => _unavailableReason = null);
            unawaited(_load());
          },
        ),
      );
    }
    final ex = exactExhibition ??
        Exhibition(id: widget.exhibitionId, title: l10n.commonExhibition);

    final poap = provider.poapStatusFor(widget.exhibitionId);

    final canManage = ex.canManage;
    final actions = _exhibitionActions(ex);
    final standalone = !widget.embedded && !isDesktopCanonicalPublicEntry;
    final content = Scaffold(
        backgroundColor: colors.ground,
        appBar: standalone && isCanonicalPublicEntry
            ? AppBar(
                backgroundColor: colors.ground,
                title: KubusFamilyBrandText('art.kubus',
                    style: KubusTextStyles.screenTitle),
              )
            : null,
        body: IconButtonTheme(
          data: IconButtonThemeData(
              style: IconButton.styleFrom(
            minimumSize: const Size.square(48),
            foregroundColor: colors.ink,
            shape: const RoundedRectangleBorder(),
            visualDensity: VisualDensity.standard,
          )),
          child: SafeArea(
            child: LayoutBuilder(builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 900;
              final grid = KubusGrid.forWidth(constraints.maxWidth);
              final hasValidCoordinates = ex.lat != null &&
                  ex.lng != null &&
                  ex.lat!.isFinite &&
                  ex.lng!.isFinite &&
                  ex.lat! >= -90 &&
                  ex.lat! <= 90 &&
                  ex.lng! >= -180 &&
                  ex.lng! <= 180;
              final saved = savedItems.isExhibitionSaved(ex.id);
              final toolbar = Semantics(
                container: true,
                explicitChildNodes: true,
                label: l10n.subjectActionsSocialHeading,
                child: Wrap(children: [
                  Semantics(
                      toggled: saved,
                      child: IconButton(
                        tooltip:
                            saved ? l10n.commonSavedToast : l10n.commonSave,
                        onPressed: () => unawaited(_toggleExhibitionSaved(ex)),
                        icon: KubusIcon(KubusGlyph.save,
                            color: saved ? colors.active : colors.ink),
                      )),
                  IconButton(
                      tooltip: l10n.commonShare,
                      onPressed: () => _share(ex),
                      icon: const KubusIcon(KubusGlyph.share)),
                  if (isCanonicalPublicEntry && hasValidCoordinates)
                    IconButton(
                      tooltip: l10n.commonOpenOnMap,
                      icon: const KubusIcon(KubusGlyph.map),
                      onPressed: () => MapNavigation.open(context,
                          center: LatLng(ex.lat!, ex.lng!),
                          zoom: 16,
                          autoFollow: false),
                    ),
                  IconButton(
                      tooltip: l10n.exhibitionDetailInvitesTooltip,
                      onPressed: _openInvites,
                      icon: const KubusIcon(KubusGlyph.mail)),
                  IconButton(
                      tooltip: l10n.exhibitionDetailRefreshTooltip,
                      onPressed: _load,
                      icon: const KubusIcon(KubusGlyph.refresh)),
                ]),
              );
              final more = IconButton(
                tooltip: l10n.commonActions,
                icon: const KubusIcon(KubusGlyph.more),
                onPressed: () => showSubjectOptionsSheet(
                    context: context,
                    title: ex.title,
                    subtitle: l10n.commonActions,
                    actions: actions),
              );
              final details = _ExhibitionDetails(
                exhibition: ex,
                venueProjection: _venueProjectionForExhibition(ex),
                poap: poap,
                isSignedIn: isSignedIn,
                isClaimingPoap: _isClaimingPoap,
                isPoapLoading: provider.isPoapLoading,
                canManage: canManage,
                onClaimPoap:
                    poap?.claimed == true ? null : _claimExhibitionPoap,
                showAttendanceHint:
                    (widget.attendanceMarkerId ?? '').trim().isNotEmpty,
                toolbar: toolbar,
                more: isWide ? more : null,
                attendance: _buildAttendanceConfirmSection(),
              );
              final artworksCard = GalleryPanel(
                exhibitionDetail: true,
                fallback: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    KubusSquareTitle(
                      title: l10n.exhibitionCreatorWorksStep,
                      headingLevel: 2,
                      slant: isWide ? KubusSlant.falling : KubusSlant.rising,
                      beside: Text(ex.artworkIds.length.toString(),
                          style: KubusFamilyType.of(context).smallStrong),
                    ),
                    _LinkedArtworksList(exhibition: ex),
                    if (canManage)
                      Padding(
                        padding: const EdgeInsets.only(top: KubusSpace.s13),
                        child: Text(l10n.exhibitionDetailArtworksManageHint,
                            style: KubusFamilyType.of(context).small),
                      ),
                  ],
                ),
              );

              final programCard = _ProgramSection(
                exhibition: ex,
                canManage: canManage,
                onOpenEvent: _openEvent,
                onLinkEvent: () => _showLinkEventsDialog(ex),
                onCreateEvent: () => _createProgramEvent(ex),
                onUnlinkEvent: (event) => _unlinkProgramEvent(ex, event),
              );

              final galleryPanels = orderedGallerySections(context, {
                'program': programCard,
                'artworks': artworksCard,
              });

              final collab = CollaborationPanel(
                entityType: 'exhibitions',
                entityId: widget.exhibitionId,
                myRole: ex.myRole,
              );

              final cover = Stack(
                children: [
                  _ExhibitionCoverFrame(
                    exhibition: ex,
                    availableHeight: constraints.maxHeight,
                  ),
                  if (standalone &&
                      !isCanonicalPublicEntry &&
                      Navigator.canPop(context))
                    PositionedDirectional(
                        start: grid.gap,
                        top: grid.gap,
                        child: ColoredBox(
                            color: colors.ground,
                            child: IconButton(
                              tooltip: MaterialLocalizations.of(context)
                                  .backButtonTooltip,
                              icon: const KubusIcon(KubusGlyph.back),
                              onPressed: () => Navigator.maybePop(context),
                            ))),
                  if (!isWide)
                    PositionedDirectional(
                        end: grid.gap,
                        top: grid.gap,
                        child: ColoredBox(color: colors.ground, child: more)),
                ],
              );
              final body = Padding(
                padding: EdgeInsets.fromLTRB(
                    isWide ? grid.gap : grid.gutter,
                    isWide ? KubusSpace.s34 : KubusSpace.s21,
                    grid.gutter,
                    KubusSpace.s89),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      details,
                      for (final panel in galleryPanels) ...[
                        const SizedBox(height: KubusSpace.s55),
                        panel,
                      ],
                      if (canManage ||
                          actions.any((action) => action.id == 'promote')) ...[
                        const SizedBox(height: KubusSpace.s55),
                        Wrap(
                            spacing: KubusSpace.s13,
                            runSpacing: KubusSpace.s13,
                            children: [
                              for (final action in actions)
                                if (action.id != 'share' &&
                                    !action.isDestructive)
                                  _ManageAction(
                                      label: action.id == 'link_artworks'
                                          ? l10n.exhibitionCreatorWorksHint
                                          : action.label,
                                      onPressed: action.onSelected,
                                      glyph: switch (action.id) {
                                        'edit' => KubusGlyph.edit,
                                        'change_cover' => KubusGlyph.camera,
                                        'link_artworks' => KubusGlyph.artwork,
                                        'unpublish' => KubusGlyph.eyeoff,
                                        'publish' => KubusGlyph.check,
                                        'promote' => KubusGlyph.chart,
                                        _ => null,
                                      }),
                            ]),
                      ],
                      const SizedBox(height: KubusSpace.s34),
                      collab,
                    ]),
              );
              return Stack(children: [
                SingleChildScrollView(
                  child: isWide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                              Expanded(child: cover),
                              Expanded(flex: 2, child: body),
                            ])
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [cover, body]),
                ),
                if (provider.isDetailLoading)
                  Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: InlineLoading(height: 4, color: colors.active)),
              ]);
            }),
          ),
        ));
    return PublicEntityTakeoverReady(
      type: ShareEntityType.exhibition,
      entityId: exactExhibition?.id ?? widget.exhibitionId,
      signalReady: exactExhibition != null,
      child: content,
    );
  }
}

class _LinkedArtworksList extends StatefulWidget {
  const _LinkedArtworksList({required this.exhibition});

  final Exhibition exhibition;

  @override
  State<_LinkedArtworksList> createState() => _LinkedArtworksListState();
}

class _LinkedArtworksListState extends State<_LinkedArtworksList> {
  final Set<String> _requested = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _prefetchMissingArtworks();
    });
  }

  @override
  void didUpdateWidget(covariant _LinkedArtworksList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exhibition.id != widget.exhibition.id) {
      _requested.clear();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _prefetchMissingArtworks();
    });
  }

  void _prefetchMissingArtworks() {
    final provider = context.read<ArtworkProvider>();
    for (final rawId in widget.exhibition.artworkIds) {
      final id = rawId.trim();
      if (id.isEmpty) continue;
      if (_requested.contains(id)) continue;
      if (provider.getArtworkById(id) != null) continue;
      _requested.add(id);
      unawaited(provider.fetchArtworkIfNeeded(id).catchError((_) => null));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final artworkProvider = context.watch<ArtworkProvider>();
    final ids = widget.exhibition.artworkIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList();
    if (ids.isEmpty) {
      return Text(l10n.exhibitionDetailNoArtworksLinkedYet, style: type.small);
    }
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 640;
      final count = wide ? 4 : 2;
      final gap = wide ? KubusSpace.s21 : KubusSpace.s13;
      final width = (constraints.maxWidth - gap * (count - 1)) / count;
      Widget tile(String id) {
        final art = artworkProvider.getArtworkById(id);
        final title = (art?.title ?? '').trim().isNotEmpty
            ? art!.title
            : l10n.commonUntitled;
        final url = ArtworkMediaResolver.resolveCover(artwork: art);
        final missing = AspectRatio(
            aspectRatio: 1,
            child: ColoredBox(
                color: colors.photo,
                child: const Center(child: KubusIcon(KubusGlyph.nopicture))));
        return Semantics(
            button: true,
            child: InkWell(
              onTap: () =>
                  openArtwork(context, id, source: 'exhibition_detail'),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (url == null)
                      missing
                    else
                      KubusCachedImage(
                          imageUrl: url,
                          fit: BoxFit.contain,
                          placeholderBuilder: (_) => missing,
                          errorBuilder: (_, __, ___) => missing),
                    const SizedBox(height: KubusSpace.s8),
                    Text(title, style: type.rowTitle),
                    if (art != null && art.artist.trim().isNotEmpty)
                      Text(art.artist, style: type.small),
                  ]),
            ));
      }

      return Wrap(spacing: gap, runSpacing: KubusSpace.s21, children: [
        for (var i = 0; i < ids.length; i++)
          SizedBox(
              width: width,
              child: Padding(
                  padding: EdgeInsets.only(
                      top: wide
                          ? (i % count) * gap
                          : (i.isEven ? KubusSpace.s55 : 0)),
                  child: tile(ids[i]))),
      ]);
    });
  }
}

class _ExhibitionDetails extends StatelessWidget {
  const _ExhibitionDetails({
    required this.exhibition,
    this.venueProjection,
    required this.poap,
    required this.isSignedIn,
    required this.isClaimingPoap,
    required this.onClaimPoap,
    required this.showAttendanceHint,
    this.isPoapLoading = false,
    this.canManage = false,
    required this.toolbar,
    required this.more,
    required this.attendance,
  });

  final Exhibition exhibition;
  final Future<PublicVenueProjection?>? venueProjection;
  final ExhibitionPoapStatus? poap;
  final bool isSignedIn;
  final bool isClaimingPoap;
  final VoidCallback? onClaimPoap;
  final bool showAttendanceHint;
  final bool isPoapLoading;
  final bool canManage;
  final Widget toolbar;
  final Widget? more;
  final Widget attendance;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final material = MaterialLocalizations.of(context);
    final use24Hours = MediaQuery.alwaysUse24HourFormatOf(context);
    final startSchedule = exhibition.startSchedule;
    final endSchedule = exhibition.endSchedule;
    final dateValues = [
      if (startSchedule != null)
        _formatScheduleDate(
          startSchedule,
          exhibition.startScheduleLocation,
          material,
          use24Hours,
        ),
      if (endSchedule != null)
        _formatScheduleDate(
          endSchedule,
          exhibition.endScheduleLocation,
          material,
          use24Hours,
        ),
    ];
    final dateRange = dateValues.isEmpty ? null : dateValues.join(' \u2192 ');
    final sourceUrl = exhibition.sourceAttribution?.sourceUrl;
    final sourceLabel = exhibition.sourceAttribution?.label ?? sourceUrl?.host;
    final mapProjection = venueProjection;
    final mapInstitutionId = exhibition.venueInstitutionId;
    final location = (exhibition.locationName ?? '').trim().isNotEmpty
        ? exhibition.locationName!.trim()
        : null;

    final hostName = exhibition.host == null
        ? null
        : (exhibition.host!.displayName ??
            exhibition.host!.username ??
            l10n.commonUnknown);
    final hostLabel =
        hostName == null ? null : l10n.exhibitionDetailHostedBy(hostName);

    List<DetailContextItem> buildPoapContextItems() {
      final items = <DetailContextItem>[];
      if (poap?.proofType?.trim().isNotEmpty == true) {
        items.add(
          DetailContextItem(
            icon: Icons.verified_outlined,
            value: l10n.exhibitionDetailPoapProofTypeMarkerAttendance,
          ),
        );
      }
      if ((poap?.linkedMarkerCount ?? 0) > 0) {
        items.add(
          DetailContextItem(
            icon: Icons.route_outlined,
            value: poap!.linkedMarkerCount.toString(),
            label: l10n.exhibitionDetailPoapLinkedMarkersLabel,
          ),
        );
      }
      if (poap?.latestAttendanceAt != null) {
        final latest = MaterialLocalizations.of(
          context,
        ).formatMediumDate(poap!.latestAttendanceAt!.toLocal());
        items.add(
          DetailContextItem(
            icon: Icons.schedule_outlined,
            value: latest,
            label: l10n.exhibitionDetailPoapLatestCheckInLabel,
          ),
        );
      }
      return items;
    }

    String? poapEligibilityLabel() {
      if (poap == null) return null;
      if (poap!.claimed) {
        return l10n.exhibitionDetailPoapEligibilityClaimed;
      }
      if (poap!.canClaim) {
        return l10n.exhibitionDetailPoapEligibilityVerified;
      }
      switch ((poap!.eligibilityReason ?? '').trim().toLowerCase()) {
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

    String? poapEligibilityHint() {
      if (poap == null || poap!.claimed) return null;
      if (poap!.canClaim) {
        return l10n.exhibitionDetailPoapEligibilityClaimReadyHint;
      }
      switch ((poap!.eligibilityReason ?? '').trim().toLowerCase()) {
        case 'sign_in_required':
          return l10n.exhibitionDetailPoapSignedOutHint;
        case 'exhibition_not_published':
          return l10n.exhibitionDetailPoapEligibilityNotPublishedHint;
        case 'marker_link_required':
          return l10n.exhibitionDetailPoapEligibilityMarkerLinkHint;
        case 'marker_attendance_required':
          return l10n.exhibitionDetailPoapEligibilityAttendanceHint;
        default:
          return showAttendanceHint
              ? l10n.exhibitionDetailPoapAttendanceHint
              : null;
      }
    }

    final venue = exhibition.venueInstitutionName ?? location;
    final description = exhibition.description?.trim() ?? '';
    Widget? poapCard;
    if (poap?.poap == null && isPoapLoading) {
      poapCard = const Center(child: InlineLoading(tileSize: 4));
    } else if (poap?.poap == null && canManage) {
      poapCard = Text(l10n.exhibitionDetailPoapNoneConfiguredOwnerHint,
          style: type.small);
    } else if (poap?.poap != null) {
      poapCard = Padding(
        padding: const EdgeInsets.only(top: KubusSpace.s8),
        child: PoapDetailCard(
          title: l10n.exhibitionDetailPoapTitle,
          description: poap!.poap.description?.trim().isNotEmpty == true
              ? poap!.poap.description!.trim()
              : l10n.exhibitionDetailPoapDescription,
          code: poap!.poap.code,
          iconUrl: poap!.poap.iconUrl,
          rarityLabel: poap!.poap.rarity,
          rewardLabel: poap!.poap.rewardKub8 > 0
              ? '+${poap!.poap.rewardKub8} KUB8'
              : null,
          stateLabel: poap!.claimed
              ? l10n.exhibitionDetailPoapClaimedStatus
              : l10n.exhibitionDetailPoapNotClaimedStatus,
          eligibilityLabel: poapEligibilityLabel(),
          eligibilityHint: poapEligibilityHint(),
          signedOutHint:
              isSignedIn ? null : l10n.exhibitionDetailPoapSignedOutHint,
          contextItems: buildPoapContextItems(),
          isClaimed: poap!.claimed,
          canClaim: !poap!.claimed && poap!.canClaim && isSignedIn,
          isClaiming: isClaimingPoap,
          onClaim: onClaimPoap,
          claimActionLabel: l10n.exhibitionDetailPoapClaimAction,
          claimingActionLabel: l10n.exhibitionDetailPoapClaimingAction,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          ColoredBox(
              color: colors.artMember,
              child: const SizedBox.square(dimension: KubusSpace.s13)),
          const SizedBox(width: KubusSpace.s8),
          Text(l10n.commonExhibition, style: type.smallStrong),
          if (venue != null || mapInstitutionId != null) ...[
            Text(' · ', style: type.small),
            Expanded(
                child: mapInstitutionId == null
                    ? Text(venue!, style: type.small)
                    : Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton(
                          key: const ValueKey<String>(
                              'exhibition-open-institution'),
                          onPressed: () => InstitutionNavigation.open(context,
                              institutionId: mapInstitutionId,
                              title: venue ?? '',
                              recordOnly: true),
                          style: TextButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              padding: EdgeInsets.zero),
                          child: Text(venue ?? l10n.commonInstitution,
                              style: type.link),
                        ))),
          ] else
            const Spacer(),
          if (more != null) more!,
        ]),
        const SizedBox(height: KubusSpace.s8),
        Semantics(
            header: true,
            child: Text(exhibition.title, style: type.objectTitle)),
        const SizedBox(height: KubusSpace.s13),
        if (dateRange != null) Text(dateRange, style: type.lede),
        if (location != null && location != venue)
          Text(location, style: type.body),
        if (hostLabel != null) Text(hostLabel, style: type.body),
        Text(
            l10n.exhibitionDetailStatusRowLabel(
                _labelForStatus(l10n, exhibition.status)),
            style: type.small),
        if (sourceUrl != null && sourceLabel != null)
          Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                link: true,
                label: l10n.institutionDetailDataSourceLinkSemantics(
                    l10n.eventDetailOfficialSource(sourceLabel)),
                child: TextButton.icon(
                  key: const ValueKey<String>('exhibition-official-source'),
                  style: TextButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: EdgeInsets.zero,
                      foregroundColor: colors.active),
                  icon: const KubusIcon(KubusGlyph.external, size: 16),
                  label: Text(l10n.eventDetailOfficialSource(sourceLabel),
                      style: type.link),
                  onPressed: () => unawaited(launchUrl(sourceUrl,
                      mode: LaunchMode.externalApplication)),
                ),
              )),
        if (mapProjection != null && mapInstitutionId != null)
          PublicVenueMapAction(
              institutionId: mapInstitutionId,
              itemId: exhibition.id,
              itemType: 'exhibition',
              label: l10n.commonOpenOnMap,
              projection: mapProjection),
        toolbar,
        attendance,
        if (description.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s21),
          ExpandableDetailText(text: description, style: type.body),
        ],
        if (poapCard != null) ...[
          const SizedBox(height: KubusSpace.s21),
          poapCard,
        ],
      ],
    );
  }

  static String _formatScheduleDate(
    EventScheduleTime schedule,
    tz.Location? location,
    MaterialLocalizations localizations,
    bool use24Hours,
  ) {
    final display = schedule.forDisplay(location);
    final date = localizations.formatMediumDate(display);
    if (!schedule.hasTime) return date;
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(display),
      alwaysUse24HourFormat: use24Hours,
    );
    return '$date \u00b7 $time';
  }

  static String _labelForStatus(AppLocalizations l10n, String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    if (v.isEmpty) return l10n.commonUnknown;
    if (v == 'published') return l10n.commonPublished;
    if (v == 'draft') return l10n.commonDraft;
    return v;
  }
}

class _ExhibitionCoverFrame extends StatelessWidget {
  const _ExhibitionCoverFrame({
    required this.exhibition,
    required this.availableHeight,
  });
  final Exhibition exhibition;
  final double availableHeight;

  @override
  Widget build(BuildContext context) {
    final url = MediaUrlResolver.resolveDisplayUrl(exhibition.coverUrl);
    final fallback = LayoutBuilder(builder: (context, constraints) {
      // Use the drawing's native gallery cut, switching to the landscape
      // asset when a portrait would fill most of a short viewport.
      final portrait = constraints.maxWidth * 5 / 4 <= availableHeight * .75;
      return AspectRatio(
        aspectRatio: portrait ? 4 / 5 : 2,
        child: ProgrammeCoverFallback(
            kind: ProgrammeCoverKind.exhibition, recordId: exhibition.id),
      );
    });
    return Semantics(
      key: const ValueKey<String>('public-exhibition-cover'),
      image: true,
      label: exhibition.title,
      child: url == null
          ? fallback
          : ConstrainedBox(
              constraints: BoxConstraints(maxHeight: availableHeight * .9),
              child: KubusCachedImage(
                  imageUrl: url,
                  width: double.infinity,
                  fit: BoxFit.contain,
                  placeholderBuilder: (_) => fallback,
                  errorBuilder: (_, __, ___) => fallback),
            ),
    );
  }
}

class _ManageAction extends StatelessWidget {
  const _ManageAction(
      {required this.label, required this.glyph, required this.onPressed});
  final String label;
  final KubusGlyph? glyph;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: glyph == null ? null : KubusIcon(glyph!, size: 20),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: const RoundedRectangleBorder(),
        side: BorderSide(color: colors.ink, width: 2),
        foregroundColor: colors.ink,
        textStyle: KubusFamilyType.of(context).control,
      ),
    );
  }
}

String localizedEventRelationTypeLabel(AppLocalizations l10n, String? raw) {
  switch ((raw ?? '').trim().toLowerCase()) {
    case 'opening':
      return l10n.eventRelationTypeOpening;
    case 'artist_talk':
      return l10n.eventRelationTypeArtistTalk;
    case 'guided_tour':
      return l10n.eventRelationTypeGuidedTour;
    case 'workshop':
      return l10n.eventRelationTypeWorkshop;
    case 'performance':
      return l10n.eventRelationTypePerformance;
    case 'lecture':
      return l10n.eventRelationTypeLecture;
    case 'screening':
      return l10n.eventRelationTypeScreening;
    case 'other':
      return l10n.eventRelationTypeOther;
    case 'program':
    case 'legacy':
    default:
      return l10n.eventRelationTypeProgram;
  }
}

class _ProgramSection extends StatelessWidget {
  const _ProgramSection({
    required this.exhibition,
    required this.canManage,
    required this.onOpenEvent,
    required this.onLinkEvent,
    required this.onCreateEvent,
    required this.onUnlinkEvent,
  });

  final Exhibition exhibition;
  final bool canManage;
  final ValueChanged<KubusEvent> onOpenEvent;
  final VoidCallback onLinkEvent;
  final VoidCallback onCreateEvent;
  final ValueChanged<KubusEvent> onUnlinkEvent;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final provider = context.watch<ExhibitionsProvider>();
    final events = provider.programEventsFor(exhibition.id);
    final eventsProvider = context.watch<EventsProvider>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KubusSquareTitle(
          title: l10n.exhibitionDetailProgramTitle,
          headingLevel: 2,
          slant: KubusSlant.falling,
          overLowEnd: provider.isRelationSyncing
              ? const InlineLoading(tileSize: 4)
              : events.isEmpty
                  ? null
                  : Text(l10n.venueProgrammeEventsCount(events.length),
                      style: type.smallStrong),
        ),
        if (events.isEmpty)
          Text(l10n.exhibitionDetailProgramEmpty, style: type.body)
        else
          LayoutBuilder(builder: (context, constraints) {
            final width = constraints.maxWidth;
            final twoColumns = width >=
                2 * MediaQuery.textScalerOf(context).scale(300) +
                    KubusSpace.s21;
            return Wrap(
                spacing: KubusSpace.s21,
                runSpacing: KubusSpace.s34,
                children: [
                  for (final event in events)
                    SizedBox(
                        width:
                            twoColumns ? (width - KubusSpace.s21) / 2 : width,
                        child: _ProgramEventCard(
                          event: event,
                          hasPoap:
                              eventsProvider.poapStatusFor(event.id) != null,
                          canManage: canManage,
                          onOpen: () => onOpenEvent(event),
                          onUnlink: () => onUnlinkEvent(event),
                        )),
                ]);
          }),
        if (canManage) ...[
          const SizedBox(height: KubusSpace.s21),
          Wrap(spacing: KubusSpace.s13, runSpacing: KubusSpace.s13, children: [
            _ManageAction(
                label: l10n.exhibitionDetailProgramLinkEvent,
                glyph: KubusGlyph.link,
                onPressed: onLinkEvent),
            _ManageAction(
                label: l10n.exhibitionDetailProgramCreateEvent,
                glyph: KubusGlyph.add,
                onPressed: onCreateEvent),
          ]),
          if (events.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s8),
            Text(l10n.exhibitionDetailProgramManage, style: type.small),
          ],
        ],
      ],
    );
  }
}

class _ProgramEventCard extends StatelessWidget {
  const _ProgramEventCard({
    required this.event,
    required this.hasPoap,
    required this.canManage,
    required this.onOpen,
    required this.onUnlink,
  });

  final KubusEvent event;
  final bool hasPoap;
  final bool canManage;
  final VoidCallback onOpen;
  final VoidCallback onUnlink;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final schedule = event.startSchedule;
    final date = schedule?.forDisplay(event.scheduleLocation);
    final location = (event.locationName ?? '').trim();
    final statusLabel = switch (event.status?.trim().toLowerCase()) {
      'published' => l10n.commonPublished,
      'draft' => l10n.commonDraft,
      _ => null,
    };
    final details = [
      localizedEventRelationTypeLabel(l10n, event.relationType),
      if (date != null) DateFormat.yMMM(l10n.localeName).format(date),
      if (date != null && schedule!.hasTime)
        MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(date),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context)),
      if (location.isNotEmpty) location,
      if (statusLabel != null) statusLabel,
    ];
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
          child: Semantics(
              button: true,
              hint: l10n.exhibitionDetailProgramOpenEvent,
              child: InkWell(
                onTap: onOpen,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (date != null) ...[
                            Semantics(
                              container: true,
                              excludeSemantics: true,
                              label: MaterialLocalizations.of(context)
                                  .formatMediumDate(date),
                              child: SizedBox(
                                width: MediaQuery.textScalerOf(context)
                                    .scale(55)
                                    .clamp(55, 89),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                          DateFormat.E(l10n.localeName)
                                              .format(date),
                                          style: type.small),
                                      Text(
                                          DateFormat.d(l10n.localeName)
                                              .format(date),
                                          style: type.numeral),
                                    ]),
                              ),
                            ),
                            const SizedBox(width: KubusSpace.s13),
                          ],
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(event.title, style: type.rowTitle),
                                const SizedBox(height: KubusSpace.s8),
                                Text(details.join(' · '), style: type.small),
                                if (hasPoap)
                                  KubusIcon(KubusGlyph.award,
                                      size: 16,
                                      color: colors.secondary,
                                      semanticLabel:
                                          l10n.exhibitionDetailPoapTitle),
                              ])),
                        ])),
              ))),
      if (canManage)
        IconButton(
            tooltip: l10n.exhibitionDetailProgramRemoveEvent,
            onPressed: onUnlink,
            icon: const KubusIcon(KubusGlyph.minus)),
    ]);
  }
}
