import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/providers/gallery_controller.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';

import 'exhibition_workspace_role.dart';
import 'exhibition_link_picker.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/unavailable_entity_scaffold.dart';
import 'package:latlong2/latlong.dart';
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
import '../../providers/promotion_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../screens/desktop/desktop_shell.dart';
import '../../services/backend_api_service.dart'
    show BackendApiRequestException, BackendApiService;
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/public_entity_load_outcome.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_entity_semantics.dart';
import '../../utils/map_coordinate_rules.dart';
import '../../utils/programme_schedule.dart';
import '../../utils/programme_clock.dart';
import '../../utils/poap_eligibility.dart';
import '../../widgets/creator/creator_poap_section.dart'
    show localizedPoapRarityLabel;
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_kind_square.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/common/programme_load_failure.dart';
import '../../widgets/common/programme_place_row.dart' show GapAboveIfAny;
import '../../widgets/common/programme_host_line.dart';
import '../../widgets/common/programme_source_credit.dart';
import '../../widgets/detail/place_square.dart' show placeLinkStyle;
import '../../widgets/kubus_button.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_opened_page.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/collaboration_panel.dart';
import '../../widgets/detail/account_reload.dart';
import '../../widgets/detail/detail_shell_components.dart';
import '../../widgets/detail/public_venue_map_action.dart';
import '../../widgets/detail/poap_detail_card.dart';
import '../../widgets/detail/record_date_square.dart';
import '../../widgets/detail/record_columns.dart';
import '../../widgets/detail/record_opening.dart';
import '../../widgets/detail/record_when.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/app_color_utils.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/map_navigation.dart';
import '../../utils/institution_navigation.dart';
import '../../utils/design_tokens.dart';
import '../../config/config.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../widgets/promotion/promotion_builder_sheet.dart';
import '../../widgets/common/subject_options_sheet.dart';
import '../../widgets/profile/family_page_measure.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import '../../widgets/report_record.dart';
import '../../services/telemetry/telemetry_service.dart';
import '../../providers/activation_prompt_provider.dart';
import '../../widgets/common/artwork_wall.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../models/artwork.dart';

class ExhibitionDetailScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  @override
  bool get ownsDesktopBack => true;

  @override
  KubusPlace get desktopPlace => KubusPlace.map;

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

class _ExhibitionDetailScreenState extends State<ExhibitionDetailScreen>
    with AccountReload<ExhibitionDetailScreen> {
  final Map<String, Future<PublicVenueProjection?>> _venueProjectionFutures =
      {};
  String? _prefetchedAttendanceMarkerId;
  bool _isClaimingPoap = false;
  bool _scanProofExchangeAttempted = false;
  String? _claimProofToken;

  /// The account the scan proof and the attendance prefetch above belong to.
  String? _scanAccountId;
  final Set<String> _deleteDialogOpenExhibitionIds = <String>{};
  final Set<String> _deleteInFlightExhibitionIds = <String>{};

  String get _effectiveProofSource {
    final source = (widget.proofSource ?? '').trim();
    return source.isNotEmpty ? source : 'system_camera_deeplink';
  }

  /// Set once the exhibition fetch has settled without an exhibition (see the
  /// matching field on the event screen).
  UnavailableEntityReason? _unavailableReason;
  bool _programLoadFailed = false;
  bool _poapLoadFailed = false;

  @override
  void initState() {
    super.initState();
    _scanAccountId = context.read<ProfileProvider>().currentUser?.accountId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final promotions = context.read<PromotionProvider?>();
      if (AppConfig.web3Enabled && promotions != null) {
        unawaited(promotions.loadConfig(force: true));
      }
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

  /// The route's preview belongs to the account that opened the page.
  bool _previewStale = false;

  @override
  void reloadForAccount() {
    final account = context.read<ProfileProvider>().currentUser?.accountId;
    setState(() {
      _previewStale = true;
      _unavailableReason = null;
      _isClaimingPoap = false;
      // Another account asks for its own proof. A sign-out is not another
      // account: the same one may come back.
      if (account != null && account != _scanAccountId) {
        // With no account before, the route's proof has not been anyone's yet.
        if (_scanAccountId != null) _routeProofStale = true;
        _scanAccountId = account;
        _claimProofToken = null;
        _scanProofExchangeAttempted = false;
        _prefetchedAttendanceMarkerId = null;
      }
    });
    unawaited(_load(keepPlace: true));
  }

  /// The route's proof token was issued to the account that opened the page.
  bool _routeProofStale = false;

  /// Counts the loads; only the newest one, for the account that started it,
  /// may still report anything.
  int _loadGeneration = 0;

  /// [keepPlace] is the reload for another account; every other load is the
  /// first one or the reader's own, and returns to no earlier place.
  Future<void> _load({bool keepPlace = false}) async {
    if (!keepPlace) dropPlace();
    final provider = context.read<ExhibitionsProvider>();
    final profile = context.read<ProfileProvider>();
    final account = profile.currentUser?.accountId;
    final generation = ++_loadGeneration;
    bool superseded() => !mounted || generation != _loadGeneration;
    bool current() =>
        !superseded() && profile.currentUser?.accountId == account;
    if (mounted) {
      setState(() {
        _programLoadFailed = false;
        _poapLoadFailed = false;
      });
    }
    UnavailableEntityReason? reason;
    try {
      final exhibition = await provider.fetchExhibition(
        widget.exhibitionId,
        force: true,
      );
      if (exhibition == null) reason = UnavailableEntityReason.loadFailed;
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
    // Program events and POAP are optional sections; their failures stay
    // local to their cards and never block the page.
    try {
      await provider.listExhibitionEvents(widget.exhibitionId, refresh: true);
    } catch (e) {
      debugPrint('ExhibitionDetailScreen: program load failed: $e');
      if (current()) setState(() => _programLoadFailed = true);
    }
    if (superseded()) return;
    try {
      await provider.fetchExhibitionPoap(widget.exhibitionId, force: true);
    } catch (e) {
      debugPrint('ExhibitionDetailScreen: POAP load failed: $e');
      if (current()) setState(() => _poapLoadFailed = true);
    }
    if (current() && reason == null) restorePlace(last: true);
  }

  Future<String?> _ensureClaimProofToken() async {
    final routeProof = _routeProofStale ? null : widget.claimProofToken;
    final current = (_claimProofToken ?? routeProof ?? '').trim();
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
    final account = _scanAccountId;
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
    // An answer for an account that has since been left is not kept.
    if (account != _scanAccountId) return null;
    if (token != null && token.isNotEmpty) {
      _claimProofToken = token;
      return token;
    }
    return null;
  }

  bool _canPromoteExhibition(Exhibition exhibition) {
    // Paid promotion is bought outside the store's billing: web only.
    return AppConfig.web3Enabled &&
        context.read<PromotionProvider?>()?.isOpen == true &&
        exhibition.canPublish &&
        exhibition.isPublished &&
        exhibition.id.trim().isNotEmpty;
  }

  Future<void> _openPromotionFlow(Exhibition exhibition) async {
    if (!mounted || !_canPromoteExhibition(exhibition)) return;
    final asked = accountChanges;
    await showPromotionBuilderSheet(
      onRouteOpened: (route) => closeWithAccount(route, since: asked),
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

  Future<void> _togglePublish(Exhibition exhibition, bool publish) async {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<ExhibitionsProvider>();

    final nextStatus = publish ? 'published' : 'draft';
    if ((exhibition.status ?? '').trim().toLowerCase() == nextStatus) return;

    final asked = accountChanges;
    bool left() => !mounted || asked != accountChanges;

    try {
      await provider.updateExhibition(exhibition.id, <String, dynamic>{
        'status': nextStatus,
      });
      if (!mounted || left()) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.commonSavedToast, style: KubusTypography.inter()),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted || left()) return;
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
    final provider = context.read<ExhibitionsProvider>();

    _deleteDialogOpenExhibitionIds.add(exhibition.id);
    final asked = accountChanges;
    bool left() => !mounted || asked != accountChanges;
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) {
        closeWithAccount(ModalRoute.of(dialogContext), since: asked);
        return KubusAlertDialog(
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
              style: kubusDestructiveStyle(dialogContext),
              child: Text(l10n.commonDelete),
            ),
          ],
        );
      },
    ).whenComplete(() {
      _deleteDialogOpenExhibitionIds.remove(exhibition.id);
    });
    if (confirmed != true || left()) return;
    if (_deleteInFlightExhibitionIds.contains(exhibition.id)) return;

    _deleteInFlightExhibitionIds.add(exhibition.id);
    try {
      await provider.deleteExhibition(exhibition.id);
      if (!mounted || left()) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.exhibitionDetailDeletedToast)),
      );
      Navigator.of(context).maybePop();
    } catch (_) {
      if (!mounted || left()) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    } finally {
      _deleteInFlightExhibitionIds.remove(exhibition.id);
    }
  }

  void _share(Exhibition ex, {String? title}) {
    ShareService().showShareSheet(
      context,
      title: title,
      target: ShareTarget.exhibition(exhibitionId: ex.id, title: ex.title),
      sourceScreen: 'exhibition_detail',
    );
  }

  List<SubjectOptionsAction> _exhibitionActions(
    Exhibition ex, {
    required bool allowManagerActions,
    bool placeholder = false,
    GalleryController? gallery,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final canManage = allowManagerActions && ex.canManage;
    final canPublish = canManage && ex.canPublish;
    final canPromote = canManage && _canPromoteExhibition(ex);
    return [
      if (!placeholder && !ex.isDraft)
        SubjectOptionsAction(
          id: 'share',
          icon: Icons.share_outlined,
          label: l10n.commonShare,
          onSelected: () => _share(ex),
        ),
      SubjectOptionsAction(
        id: 'refresh',
        icon: Icons.refresh,
        label: l10n.exhibitionDetailRefreshTooltip,
        onSelected: () {
          unawaited(_load());
          // Reading the gallery again would drop an unsaved curator draft.
          if (gallery != null && !gallery.dirty) unawaited(gallery.reload());
        },
      ),
      if (!placeholder && !canManage)
        SubjectOptionsAction(
          id: 'report',
          label: l10n.reportContentTitle,
          onSelected: () => unawaited(reportRecord(
            context,
            type: ShareEntityType.exhibition,
            id: ex.id,
            title: ex.title,
          )),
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
    if (!AppConfig.web3Enabled || _isClaimingPoap) return;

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
    // What comes back belongs to the account that asked.
    final asked = accountChanges;
    bool left() => !mounted || asked != accountChanges;

    try {
      final proofToken = await _ensureClaimProofToken();
      if (left()) return;

      final status = await provider.claimExhibitionPoap(
        widget.exhibitionId,
        attendanceMarkerId: widget.attendanceMarkerId,
        claimProofToken: proofToken,
        proofSource: proofToken == null ? null : _effectiveProofSource,
      );
      if (left()) return;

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
      if (left()) return;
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
      if (left()) return;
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
      // A newer account's claim has its own flag.
      if (!left()) {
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
    // The picked picture is saved by the account that picked it, or not at all.
    final asked = accountChanges;
    bool left() => !mounted || asked != accountChanges;

    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      // Closing the picker is a change of mind, not a failure.
      if (picked == null || left()) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      final fileName = file.name.trim();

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

      if (left()) return;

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

      if (left()) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.commonSavedToast, style: KubusTypography.inter()),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (left()) return;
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
    final asked = accountChanges;
    bool left() => !mounted || asked != accountChanges;
    final artworks = await pickExhibitionArtworks(
      context,
      exhibitionId: exhibition.id,
      excluded: exhibition.artworkIds.toSet(),
      onRouteOpened: (route) => closeWithAccount(route, since: asked),
    );
    if (left() || artworks.isEmpty) return;
    final selectedIds = artworks.map((art) => art.id);

    try {
      await exhibitionsProvider.linkExhibitionArtworks(
        exhibition.id,
        selectedIds.toList(),
      );
      if (left()) return;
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
      if (left()) return;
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
    unawaited(
      CreatorShellNavigation.openEventDetailWorkspace(
        context,
        eventId: event.id,
        initialEvent: event,
      ),
    );
  }

  Future<void> _showLinkEventsDialog(Exhibition exhibition) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final exhibitionsProvider = context.read<ExhibitionsProvider>();
    final asked = accountChanges;
    bool left() => !mounted || asked != accountChanges;
    final events = await pickExhibitionEvents(
      context,
      onRouteOpened: (route) => closeWithAccount(route, since: asked),
      excluded: exhibitionsProvider
          .programEventsFor(exhibition.id)
          .map((e) => e.id)
          .toSet(),
    );
    if (left() || events.isEmpty) return;
    final selectedIds = events.map((e) => e.id);

    try {
      await exhibitionsProvider.linkExhibitionEvents(
        exhibition.id,
        selectedIds.toList(),
      );
      if (left()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonSavedToast)),
        tone: KubusSnackBarTone.success,
      );
    } catch (e) {
      debugPrint('ExhibitionDetailScreen: link events failed: $e');
      if (left()) return;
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
    // What comes back belongs to the account that asked.
    final asked = accountChanges;
    bool left() => !mounted || asked != accountChanges;
    try {
      await provider.unlinkExhibitionEvent(exhibition.id, event.id);
      if (left()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonSavedToast)),
        tone: KubusSnackBarTone.success,
      );
    } catch (e) {
      debugPrint('ExhibitionDetailScreen: unlink event failed: $e');
      if (left()) return;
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
        if (!state.canOfferConfirm) {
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
                  size: 20,
                ),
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

    if (proximity == null || !proximity.withinRadius) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.exhibitionDetailAttendanceMoveCloserHint)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

    // What comes back belongs to the account that asked.
    final asked = accountChanges;
    bool left() => !mounted || asked != accountChanges;

    try {
      final result = await attendanceProvider.confirmAttendance(markerId);
      if (!mounted || left()) return;

      if (result == null) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(
                attendanceProvider.proximityFor(markerId)?.withinRadius == false
                    ? l10n.exhibitionDetailAttendanceMoveCloserHint
                    : l10n.exhibitionDetailAttendanceUnableToConfirmToast),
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
      if (AppConfig.web3Enabled && awarded != null && awarded > 0) {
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
      if (!mounted || left()) return;
      if (AppConfig.web3Enabled &&
          refreshedPoap?.claimed != true &&
          refreshedPoap?.canClaim == true) {
        unawaited(_claimExhibitionPoap());
      }
    } on BackendApiRequestException catch (e) {
      if (!mounted || left()) return;
      final message = e.statusCode == 403
          ? l10n.exhibitionDetailAttendanceMoveCloserHint
          : l10n.exhibitionDetailAttendanceUnableToConfirmToast;

      messenger.showKubusSnackBar(
        SnackBar(content: Text(message)),
        tone: KubusSnackBarTone.error,
      );
    } catch (_) {
      if (!mounted || left()) return;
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
        builder: (context) {
          context.watch<PromotionProvider?>();
          return _buildWithGallery(context);
        },
      );

  Widget _buildWithGallery(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final hosted = DesktopPagePresentation.maybeOf(context) != null;
    final standalone = !widget.embedded && !hosted;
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
        !_previewStale && widget.initialExhibition?.id == widget.exhibitionId
            ? widget.initialExhibition
            : null;
    final exactExhibition = loadedExhibition ?? initialExhibition;
    // A confirmed 404 also removes a stale preview or cached copy.
    if (_unavailableReason == UnavailableEntityReason.notFound ||
        _unavailableReason != null && exactExhibition == null) {
      // The address stays the record's own while the page says it is gone.
      return PublicEntityTakeoverReady(
        type: ShareEntityType.exhibition,
        entityId: widget.exhibitionId,
        signalReady: false,
        child: PublicEntityTakeoverOutcome(
          type: ShareEntityType.exhibition,
          entityId: widget.exhibitionId,
          outcome: _unavailableReason == UnavailableEntityReason.notFound
              ? PublicEntityOutcome.notFound
              : PublicEntityOutcome.failed,
          child: UnavailableEntityScaffold(
            reason: _unavailableReason!,
            place: KubusPlace.map,
            onRetry: () {
              setState(() => _unavailableReason = null);
              unawaited(_load());
            },
          ),
        ),
      );
    }
    final poap = provider.poapStatusFor(widget.exhibitionId);

    // Only a record the provider holds for this account supplies permissions.
    // A draft opened from "mine" is one, before and without the exact read.
    final ownRecord = loadedExhibition ??
        provider.myExhibitions
            .where((candidate) => candidate.id == widget.exhibitionId)
            .firstOrNull;
    // The owner's own list already names it while the exact read is on its way.
    final ex = exactExhibition ??
        ownRecord ??
        Exhibition(id: widget.exhibitionId, title: l10n.commonExhibition);
    final canManage = ownRecord != null && ownRecord.canManage;
    // Nobody else can open a draft, so it cannot be sent.
    final canBeSent = !(ownRecord ?? ex).isDraft;
    final actions = _exhibitionActions(
      ownRecord ?? ex,
      allowManagerActions: ownRecord != null,
      placeholder: exactExhibition == null && ownRecord == null,
      gallery: GalleryHostScope.maybeOf(context),
    );
    final content = IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(48),
          foregroundColor: colors.ink,
          shape: const RoundedRectangleBorder(),
          visualDensity: VisualDensity.standard,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final hasValidCoordinates = isUsableMapCoordinate(ex.lat, ex.lng);
          final saved = savedItems.isExhibitionSaved(ex.id);
          final share = IconButton(
            key: const ValueKey<String>('exhibition-share'),
            tooltip: l10n.commonShare,
            onPressed: exactExhibition == null ? null : () => _share(ex),
            icon: const KubusIcon(KubusGlyph.share, size: 24),
          );
          final saveAction = KubusButton(
            key: const ValueKey<String>('exhibition-save-action'),
            onPressed: exactExhibition == null
                ? null
                : () => unawaited(_toggleExhibitionSaved(ex)),
            label: saved ? l10n.commonSavedToast : l10n.commonSave,
            glyph: KubusGlyph.bookmark(saved),
            backgroundColor: saved ? colors.active : null,
            foregroundColor:
                saved ? AppColorUtils.onColor(colors.active) : null,
            isFullWidth: true,
            form: true,
            horizontalPadding: KubusSpace.s8,
          );
          // Nobody is invited to what is over; its page can still be sent.
          final isOver = ProgrammeScheduleProjection.exhibitionHasEnded(ex);
          final inviteLabel =
              isOver ? l10n.commonShare : l10n.recordOpeningInvite;
          final inviteAction = KubusButton(
            key: const ValueKey<String>('exhibition-invite-action'),
            // Inviting is sending this exhibition to somebody. The
            // invitations one has received are a page of their own.
            onPressed: exactExhibition == null
                ? null
                : () => _share(ex, title: inviteLabel),
            label: inviteLabel,
            glyph: isOver ? KubusGlyph.share : KubusGlyph.mail,
            variant: KubusButtonVariant.secondary,
            isFullWidth: true,
            form: true,
            horizontalPadding: KubusSpace.s8,
          );
          final actionPair = RecordOpeningActionPair(
            key: const ValueKey<String>('programme-actions'),
            first: Semantics(toggled: saved, child: saveAction),
            firstLabel: saved ? l10n.commonSavedToast : l10n.commonSave,
            second: canBeSent ? inviteAction : null,
            secondLabel: canBeSent ? inviteLabel : null,
          );
          // On the phone only Back and More stand on the picture, so Share is
          // the first entry of More.
          Widget moreButton({required bool withShare}) => IconButton(
                key: const ValueKey<String>('exhibition-more'),
                tooltip: l10n.commonActions,
                icon: const KubusIcon(KubusGlyph.more),
                onPressed: () => showSubjectOptionsSheet(
                  context: context,
                  onRouteOpened: closeWithAccount,
                  title: ex.title,
                  actions: [
                    for (final action in actions)
                      if (withShare || action.id != 'share') action,
                  ],
                ),
              );
          final details = _ExhibitionDetails(
            loaded: exactExhibition != null || ownRecord != null,
            exhibition: ex,
            venueProjection: _venueProjectionForExhibition(ex),
            openMap: hasValidCoordinates
                ? () => MapNavigation.open(
                      context,
                      center: LatLng(ex.lat!, ex.lng!),
                      zoom: 16,
                      autoFollow: false,
                    )
                : null,
            poap: poap,
            // Nobody is asked to sign in while their account is on its way.
            isSignedIn: !context.watch<ProfileProvider>().isGuest,
            isClaimingPoap: _isClaimingPoap,
            isPoapLoading: provider.isPoapLoading,
            isPoapFailed: _poapLoadFailed,
            canManage: canManage,
            onClaimPoap: poap?.claimed == true ? null : _claimExhibitionPoap,
            onRetryPoap: () => unawaited(_load()),
            showAttendanceHint:
                (widget.attendanceMarkerId ?? '').trim().isNotEmpty,
            actionPair: actionPair,
            // What is over has Share as its button.
            share: isOver || !canBeSent ? null : share,
            more: moreButton(withShare: false),
            phoneMore: moreButton(withShare: true),
            attendance: _buildAttendanceConfirmSection(),
          );
          final artworksCard = GalleryPanel(
            exhibitionDetail: true,
            fallback: RecordChapter(
              // The facts already say how many (R77.6).
              head: KubusSquareTitle(
                title: l10n.exhibitionCreatorWorksStep,
                headingLevel: 2,
                slant: KubusSlant.falling,
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _LinkedArtworksList(exhibition: ex),
                  if (canManage)
                    Padding(
                      padding: const EdgeInsets.only(top: KubusSpace.s13),
                      child: Text(
                        l10n.exhibitionDetailArtworksManageHint,
                        style: KubusFamilyType.of(context).small,
                      ),
                    ),
                ],
              ),
            ),
          );

          final programCard = _ProgramSection(
            exhibition: ex,
            canManage: canManage,
            hasFailed: _programLoadFailed,
            onRetry: () => unawaited(_load()),
            onOpenEvent: _openEvent,
            onLinkEvent: () => _showLinkEventsDialog(ex),
            onCreateEvent: () => _createProgramEvent(ex),
            onUnlinkEvent: (event) => _unlinkProgramEvent(ex, event),
          );

          final galleryPanels = orderedGallerySections(context, {
            // The works come first (R77.6), unless a curated page says otherwise.
            if (ex.artworkIds.isNotEmpty) 'artworks': artworksCard,
            if (provider.programEventsFor(ex.id).isNotEmpty ||
                canManage ||
                _programLoadFailed)
              'program': programCard,
            if (ex.artworkIds.isEmpty && canManage) 'artworks': artworksCard,
          });

          // The panel applies its own gates; a visitor has no session.
          final collab = loadedExhibition != null && isSignedIn
              ? CollaborationPanel(
                  entityType: 'exhibitions',
                  entityId: widget.exhibitionId,
                  myRole: loadedExhibition.myRole,
                  onOwnedRouteOpened: closeWithAccount,
                )
              : null;

          final knownBody = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final panel in galleryPanels) ...[
                const SizedBox(height: KubusSpace.s55),
                panel,
              ],
              RecordContent(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (canManage ||
                        actions.any((action) => action.id == 'promote')) ...[
                      const SizedBox(height: KubusSpace.s55),
                      if (canManage)
                        Text(
                          l10n.exhibitionDetailStatusRowLabel(
                            _labelForStatus(l10n, ex.status),
                          ),
                          style: KubusFamilyType.of(
                            context,
                          ).small.copyWith(fontSize: 15, height: 21 / 15),
                        ),
                      if (canManage) const SizedBox(height: KubusSpace.s21),
                      Wrap(
                        key: const ValueKey<String>('programme-manage-actions'),
                        spacing: KubusSpace.s13,
                        runSpacing: KubusSpace.s13,
                        children: [
                          for (final action in actions)
                            if (action.id != 'share' &&
                                action.id != 'refresh' &&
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
                                },
                              ),
                        ],
                      ),
                    ],
                    if (collab != null)
                      GapAboveIfAny(gap: KubusSpace.s34, child: collab),
                    if (MediaUrlResolver.resolveDisplayUrl(ex.coverUrl) ==
                            null &&
                        ProgrammeSourceCredit.hasContent(
                            ex.sourceAttribution)) ...[
                      const SizedBox(height: KubusSpace.s34),
                      ProgrammeSourceCredit(
                        key: const ValueKey<String>(
                            'programme-exhibition-sources'),
                        credit: ex.sourceAttribution,
                        officialSourceKey: const ValueKey<String>(
                          'exhibition-official-source',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
          // An own draft is known before its exact read.
          final nothingKnown = exactExhibition == null && ownRecord == null;
          final body = nothingKnown
              ? Center(
                  child: InlineLoading.square(
                    size: 34,
                    tileSize: 6,
                    semanticLabel: l10n.commonLoading,
                  ),
                )
              : knownBody;
          return Stack(
            children: [
              RecordColumns(
                  child: KubusPage(
                title: ex.title,
                rememberedAs: 'exhibition:${widget.exhibitionId}',
                place: KubusPlace.map,
                embedded: !standalone,
                // Pushed over a desktop window without a shell, an embedded page
                // still needs its own way back.
                onBack: DesktopPagePresentation.maybeOf(context)?.onBack ??
                    (widget.embedded &&
                            DesktopShellScope.of(context) == null &&
                            (ModalRoute.of(context)?.canPop ?? false)
                        ? () => unawaited(Navigator.of(context).maybePop())
                        : null),
                coverFullWidth: true,
                cover: details,
                coverHasPhoto:
                    MediaUrlResolver.resolveDisplayUrl(ex.coverUrl) != null,
                slivers: [
                  const SliverToBoxAdapter(
                    child: SizedBox(height: KubusSpace.s21),
                  ),
                  SliverToBoxAdapter(child: body),
                ],
              )),
              if (provider.isDetailLoading && !nothingKnown)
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
    );
    return PublicEntityTakeoverReady(
      type: ShareEntityType.exhibition,
      entityId: exactExhibition?.id ?? widget.exhibitionId,
      signalReady: exactExhibition != null,
      child: KubusOpenedPage(
        place: KubusPlace.map,
        builder: (_) => FamilyPageMeasure(child: keepPlace(content)),
      ),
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
    final artworkProvider = context.watch<ArtworkProvider>();
    final ids = widget.exhibition.artworkIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList();
    if (ids.isEmpty) {
      return Text(l10n.exhibitionDetailNoArtworksLinkedYet, style: type.small);
    }
    return ArtworkWall(
      maxColumns: 3,
      tileRatio: 4 / 5,
      step: KubusSpace.s34,
      phoneFalls: true,
      items: [
        for (final id in ids) _item(id, artworkProvider.getArtworkById(id)),
      ],
    );
  }

  ArtworkWallItem _item(String id, Artwork? artwork) => ArtworkWallItem(
        id: id,
        title: artwork?.title ?? '',
        credit: artwork?.artist,
        imageUrl: ArtworkMediaResolver.resolveCover(artwork: artwork),
        onOpen: () => openArtwork(context, id, source: 'exhibition_detail'),
      );
}

class _ExhibitionDetails extends StatelessWidget {
  const _ExhibitionDetails({
    required this.loaded,
    required this.exhibition,
    this.venueProjection,
    this.openMap,
    required this.poap,
    required this.isSignedIn,
    required this.isClaimingPoap,
    required this.onClaimPoap,
    required this.showAttendanceHint,
    this.isPoapLoading = false,
    this.isPoapFailed = false,
    this.canManage = false,
    this.onRetryPoap,
    required this.actionPair,
    required this.share,
    required this.phoneMore,
    required this.more,
    required this.attendance,
  });

  /// False while the exhibition only stands in for one still being read.
  final bool loaded;

  final Exhibition exhibition;
  final Future<PublicVenueProjection?>? venueProjection;
  final VoidCallback? openMap;
  final ExhibitionPoapStatus? poap;
  final bool isSignedIn;
  final bool isClaimingPoap;
  final VoidCallback? onClaimPoap;
  final bool showAttendanceHint;
  final bool isPoapLoading;
  final bool isPoapFailed;
  final bool canManage;
  final VoidCallback? onRetryPoap;
  final Widget actionPair;
  final Widget? share;
  final Widget? more;
  final Widget phoneMore;
  final Widget attendance;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final material = MaterialLocalizations.of(context);
    final use24Hours = programmeUses24HourClock(
      isBrowser: kIsWeb,
      devicePreference: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final schedule = ProgrammeScheduleProjection.forExhibition(
      exhibition,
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
    final mapProjection = venueProjection;
    final mapInstitutionId = exhibition.venueInstitutionId;
    final location = (exhibition.locationName ?? '').trim().isNotEmpty
        ? exhibition.locationName!.trim()
        : null;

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

    final venue = exhibition.venueInstitutionName ?? location;
    final placeName = venue ?? '';
    final placeCity = location != null &&
            !placeName.toLowerCase().contains(location.toLowerCase())
        ? location
        : '';
    var placeLabel = [
      placeName,
      placeCity,
    ].where((part) => part.trim().isNotEmpty).join(', ');
    if (placeLabel.isEmpty && mapInstitutionId != null) {
      placeLabel = l10n.commonInstitution;
    }
    final description = exhibition.description?.trim() ?? '';
    final coverUrl = MediaUrlResolver.resolveDisplayUrl(exhibition.coverUrl);
    final hasPlace =
        placeLabel.isNotEmpty || openMap != null || mapInstitutionId != null;
    // Under a line its words start at the target's top, beside one they stand
    // in its middle.
    Widget? openOnMap({required bool beside}) {
      final coordinates = openMap == null
          ? null
          : TextButton(
              key: const ValueKey<String>('exhibition-open-map'),
              onPressed: openMap,
              style: TextButton.styleFrom(
                alignment: beside
                    ? AlignmentDirectional.centerStart
                    : AlignmentDirectional.topStart,
                padding: EdgeInsets.zero,
                minimumSize: const Size(44, 48),
                textStyle: placeLinkStyle(context),
                foregroundColor: colors.active,
              ),
              child: Text(l10n.commonOpenOnMap),
            );
      return mapProjection != null && mapInstitutionId != null
          ? PublicVenueMapAction(
              institutionId: mapInstitutionId,
              itemId: exhibition.id,
              itemType: 'exhibition',
              label: l10n.commonOpenOnMap,
              projection: mapProjection,
              fallback: coordinates,
              beside: beside,
            )
          : coordinates;
    }

    Widget? poapCard;
    if (poap?.poap == null && isPoapFailed) {
      // A visitor is not told about a badge that may never have existed.
      if (isSignedIn) {
        poapCard = ProgrammeLoadFailure(
          message: l10n.programmeBadgeLoadFailed,
          onRetry: onRetryPoap,
        );
      }
    } else if (poap?.poap == null && isPoapLoading) {
      poapCard = const Center(child: InlineLoading(tileSize: 4));
    } else if (poap?.hasConfiguredBadge != true && canManage) {
      poapCard = Text(
        l10n.exhibitionDetailPoapNoneConfiguredOwnerHint,
        style: type.small,
      );
    } else if (poap?.hasConfiguredBadge == true) {
      final eligibility = PoapEligibility.decide(
        context: PoapEligibilityContext.exhibitionPage,
        claimed: poap!.claimed,
        canClaim: poap!.canClaim,
        reason: poap!.eligibilityReason,
        isSignedIn: isSignedIn,
        showAttendanceHint: showAttendanceHint,
      );
      poapCard = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.exhibitionDetailPoapTitle,
              style: KubusFamilyType.of(context).subheading,
            ),
          ),
          const SizedBox(height: KubusSpace.s13),
          PoapDetailCard(
            title: poap!.poap.title.trim().isNotEmpty
                ? poap!.poap.title.trim()
                : exhibition.title,
            description: poap!.poap.description?.trim().isNotEmpty == true
                ? poap!.poap.description!.trim()
                : l10n.exhibitionDetailPoapDescription,
            code: poap!.poap.code,
            iconUrl: poap!.poap.iconUrl,
            rarityLabel: localizedPoapRarityLabel(l10n, poap!.poap.rarity),
            rewardLabel: AppConfig.web3Enabled && poap!.poap.rewardKub8 > 0
                ? '+${poap!.poap.rewardKub8} KUB8'
                : null,
            stateLabel: poap!.claimed
                ? l10n.exhibitionDetailPoapClaimedStatus
                : l10n.exhibitionDetailPoapNotClaimedStatus,
            eligibilityLabel: eligibility.label.localized(l10n),
            eligibilityHint: eligibility.hint?.localized(l10n),
            signedOutHint: null,
            contextItems: buildPoapContextItems(),
            isClaimed: poap!.claimed,
            canClaim: eligibility.canClaim,
            isClaiming: isClaimingPoap,
            onClaim: onClaimPoap,
            claimActionLabel: l10n.exhibitionDetailPoapClaimAction,
            claimingActionLabel: l10n.exhibitionDetailPoapClaimingAction,
          ),
        ],
      );
    }

    final phonePlace = hasPlace
        ? RecordOpeningPhonePlace(
            key: const ValueKey<String>('exhibition-place'),
            // Without a photograph the place stands under the name only.
            label: coverUrl == null ? '' : placeLabel,
            mapAction: openOnMap(beside: false),
          )
        : null;
    final placeUnderName = placeLabel.isEmpty
        ? null
        : KeyedSubtree(
            key: const ValueKey<String>('exhibition-under-name-place'),
            child: mapInstitutionId == null
                ? Text(placeLabel, style: type.body)
                : TextButton(
                    key: const ValueKey<String>('exhibition-open-venue'),
                    onPressed: () => InstitutionNavigation.open(
                      context,
                      institutionId: mapInstitutionId,
                      title: placeName.isEmpty ? placeLabel : placeName,
                      recordOnly: true,
                    ),
                    style: TextButton.styleFrom(
                      alignment: AlignmentDirectional.centerStart,
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(48, 48),
                      textStyle: type.body.copyWith(
                        decoration: TextDecoration.underline,
                      ),
                      foregroundColor: colors.active,
                    ),
                    child: Text(placeLabel),
                  ),
          );
    // A phone has the way to the map at the square; from a tablet up it belongs
    // to the place under the name: beside it, or below it in a narrow column.
    // Larger letters need more room for both, so no word of the place breaks.
    final besidePlace = placeUnderName != null &&
        MediaQuery.sizeOf(context).width >
            110 * MediaQuery.textScalerOf(context).scale(10);
    final widePlaceAction = hasPlace ? openOnMap(beside: besidePlace) : null;
    final widePlace = placeUnderName == null || widePlaceAction == null
        ? placeUnderName ?? widePlaceAction
        : besidePlace
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(child: placeUnderName),
                  const SizedBox(width: KubusSpace.s21),
                  widePlaceAction,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [placeUnderName, widePlaceAction],
              );
    final workCount = exhibition.artworkIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .length;
    final exhibitionHost = exhibition.host;
    final hasExhibitionHostName = exhibitionHost != null &&
        ((exhibitionHost.displayName?.trim().isNotEmpty ?? false) ||
            (exhibitionHost.username?.trim().isNotEmpty ?? false));
    final when = RecordWhen(schedule, l10n, exhibition: true);
    final recordFacts = <RecordFact>[
      if (workCount > 0)
        RecordFact(
          label: l10n.recordFactWorks,
          value: Text('$workCount'),
        ),
      if (hasExhibitionHostName)
        RecordFact(
          label: l10n.recordFactHostedBy,
          value: ProgrammeHostLine(
            host: exhibitionHost,
            includeLabel: false,
          ),
        ),
    ];
    final openingFacts = <RecordFact>[...when.facts, ...recordFacts];
    final openingFactTable =
        openingFacts.isEmpty ? null : RecordFactTable(facts: openingFacts);
    final phoneFactTable =
        recordFacts.isEmpty ? null : RecordFactTable(facts: recordFacts);
    final whenNotes = when.desktopNoteLines(context);
    final phoneWhen = when.phoneLines(context);
    final afterOpening = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        attendance,
        if (poapCard != null) ...[
          const SizedBox(height: KubusSpace.s34),
          poapCard,
        ],
        if (poap?.poap != null && isPoapFailed) ...[
          const SizedBox(height: KubusSpace.s8),
          ProgrammeLoadFailure(
            message: l10n.programmeBadgeLoadFailed,
            onRetry: onRetryPoap,
          ),
        ],
      ],
    );
    return RecordOpening(
      picture: coverUrl == null
          ? null
          : RecordOpeningPicture(
              url: coverUrl,
              semanticLabel: '${l10n.commonExhibition}: ${exhibition.title}',
            ),
      square: schedule.shape == ProgrammeScheduleShape.none
          ? const SizedBox.shrink()
          : KeyedSubtree(
              key: const ValueKey<String>('public-exhibition-schedule'),
              child: RecordDateSquare(
                key: const ValueKey<String>('programme-schedule-head'),
                projection: schedule,
                exhibition: true,
              ),
            ),
      kindLine: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: KubusSpace.s8,
        children: [
          const KubusKindSquare(kind: KubusEntityKind.exhibition),
          // While the exhibition loads its name is the kind already.
          Text(
            !loaded
                ? ''
                : schedule.isEnded
                    ? '${l10n.commonExhibition} · ${l10n.programmeEnded}'
                    : l10n.commonExhibition,
            style: type.smallStrong,
          ),
        ],
      ),
      name: exhibition.title,
      nameTextKey: const ValueKey<String>('public-exhibition-title'),
      nameSemanticsKey:
          const ValueKey<String>('public-exhibition-title-heading'),
      actions: [actionPair],
      description: description.isEmpty
          ? null
          : ExpandableDetailText(text: description, style: type.lede),
      facts: [
        if (openingFactTable != null) openingFactTable,
        if (whenNotes != null) whenNotes,
      ],
      phoneFacts: [if (phoneFactTable != null) phoneFactTable],
      phoneTextBesideSquare: phonePlace == null && phoneWhen.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ...phoneWhen,
                if (phonePlace != null) phonePlace,
              ],
            ),
      headTools: [if (share != null) share!, if (more != null) more!],
      phoneHeadTools: [phoneMore],
      lineUnderName: widePlace,
      lineUnderNameForPhoto: (_) => placeUnderName,
      captionCreditsRecord: true,
      pictureCaption: coverUrl != null &&
              ProgrammeSourceCredit.hasContent(exhibition.sourceAttribution)
          ? KeyedSubtree(
              key: const ValueKey<String>('exhibition-photo-credits'),
              child: ProgrammeSourceCredit(
                key: const ValueKey<String>('programme-exhibition-sources'),
                credit: exhibition.sourceAttribution,
                officialSourceKey: const ValueKey<String>(
                  'exhibition-official-source',
                ),
              ),
            )
          : null,
      below: afterOpening,
    );
  }
}

String _labelForStatus(AppLocalizations l10n, String? raw) {
  final v = (raw ?? '').trim().toLowerCase();
  if (v.isEmpty) return l10n.commonUnknown;
  if (v == 'published') return l10n.commonPublished;
  if (v == 'draft') return l10n.commonDraft;
  return v;
}

class _ManageAction extends StatelessWidget {
  const _ManageAction({
    required this.label,
    required this.glyph,
    required this.onPressed,
  });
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
    required this.hasFailed,
    required this.onRetry,
    required this.onOpenEvent,
    required this.onLinkEvent,
    required this.onCreateEvent,
    required this.onUnlinkEvent,
  });

  final Exhibition exhibition;
  final bool canManage;
  final bool hasFailed;
  final VoidCallback onRetry;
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
    final head = KubusSquareTitle(
      title: l10n.exhibitionDetailProgramTitle,
      headingLevel: 2,
      slant: KubusSlant.falling,
      overLowEnd: provider.isRelationSyncing
          ? const InlineLoading(tileSize: 4)
          : events.isEmpty
              ? null
              : Text(
                  l10n.venueProgrammeEventsCount(events.length),
                  style: type.smallStrong.copyWith(fontSize: 15),
                ),
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (events.isEmpty && hasFailed)
          ProgrammeLoadFailure(
            message: l10n.programmeProgramLoadFailed,
            onRetry: onRetry,
          )
        else if (events.isEmpty && canManage)
          Text(l10n.exhibitionDetailProgramEmpty, style: type.body)
        else if (events.isNotEmpty)
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final twoColumns = width >=
                  2 * MediaQuery.textScalerOf(context).scale(360) +
                      KubusSpace.s21;
              return Wrap(
                spacing: KubusSpace.s21,
                runSpacing: KubusSpace.s34,
                children: [
                  for (final event in events)
                    SizedBox(
                      width: twoColumns ? (width - KubusSpace.s21) / 2 : width,
                      child: _ProgramEventCard(
                        event: event,
                        hasPoap: eventsProvider.poapStatusFor(event.id) != null,
                        canManage: canManage,
                        onOpen: () => onOpenEvent(event),
                        onUnlink: () => onUnlinkEvent(event),
                      ),
                    ),
                ],
              );
            },
          ),
        if (events.isNotEmpty && hasFailed) ...[
          const SizedBox(height: KubusSpace.s8),
          ProgrammeLoadFailure(
            message: l10n.programmeProgramLoadFailed,
            onRetry: onRetry,
          ),
        ],
        if (canManage) ...[
          const SizedBox(height: KubusSpace.s21),
          Wrap(
            spacing: KubusSpace.s13,
            runSpacing: KubusSpace.s13,
            children: [
              _ManageAction(
                label: l10n.exhibitionDetailProgramLinkEvent,
                glyph: KubusGlyph.link,
                onPressed: onLinkEvent,
              ),
              _ManageAction(
                label: l10n.exhibitionDetailProgramCreateEvent,
                glyph: KubusGlyph.add,
                onPressed: onCreateEvent,
              ),
            ],
          ),
        ],
      ],
    );
    return RecordChapter(head: head, body: body);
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
    final date = event.startWall;
    final location = (event.locationName ?? '').trim();
    final statusLabel = switch (event.status?.trim().toLowerCase()) {
      'published' => l10n.commonPublished,
      'draft' => l10n.commonDraft,
      _ => null,
    };
    final use24Hours = programmeUses24HourClock(
      isBrowser: kIsWeb,
      devicePreference: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final detailStyle = type.small.copyWith(
      fontSize: 15,
      height: 21 / 15,
      letterSpacing: 0,
    );
    // Inside the Program list a row does not say "Program" again; other kinds
    // keep their name.
    final kind = localizedEventRelationTypeLabel(l10n, event.relationType);
    final details = [
      if (kind != l10n.eventRelationTypeProgram) kind,
      if (date != null) DateFormat.yMMM(l10n.localeName).format(date),
      if (date != null && schedule!.hasTime)
        MaterialLocalizations.of(context).formatTimeOfDay(
          TimeOfDay.fromDateTime(date),
          alwaysUse24HourFormat: use24Hours,
        ),
      if (location.isNotEmpty) location,
      if (canManage && statusLabel != null) statusLabel,
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
                        label: MaterialLocalizations.of(
                          context,
                        ).formatMediumDate(date),
                        child: SizedBox(
                          width: MediaQuery.textScalerOf(
                            context,
                          ).scale(55).clamp(55, 89).toDouble(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                DateFormat.E(l10n.localeName).format(date),
                                style: detailStyle,
                              ),
                              Text(
                                KubusDateFormat.dayNumber(
                                    date, l10n.localeName),
                                style: type.numeral.copyWith(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w300,
                                  height: 1,
                                  letterSpacing: 0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: KubusSpace.s13),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          KubusFamilyBrandText(event.title,
                              style: type.rowTitle),
                          const SizedBox(height: KubusSpace.s8),
                          // A line never begins with the dot.
                          Text(details.join('\u00a0· '), style: detailStyle),
                          if (hasPoap)
                            KubusIcon(
                              KubusGlyph.award,
                              size: 16,
                              color: colors.secondary,
                              semanticLabel: l10n.exhibitionDetailPoapTitle,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (canManage)
          IconButton(
            tooltip: l10n.exhibitionDetailProgramRemoveEvent,
            onPressed: onUnlink,
            icon: const KubusIcon(KubusGlyph.minus),
          ),
      ],
    );
  }
}
