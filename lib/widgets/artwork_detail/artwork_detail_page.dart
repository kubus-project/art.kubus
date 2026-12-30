import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/config.dart';
import '../../core/document_title_observer.dart';
import '../../core/public_entry_navigation.dart';
import '../../core/record_page_memory.dart';
import '../../features/map/detail/work_category_label.dart';
import '../../features/map/shared/map_screen_shared_helpers.dart';
import '../../models/artwork.dart';
import '../../models/artwork_comment.dart';
import '../../models/collectible.dart';
import '../../models/saved_item.dart';
import '../../providers/activation_prompt_provider.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/collab_provider.dart';
import '../../providers/main_tab_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/pending_action_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/task_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../screens/art/found_screen.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../../screens/web3/artist/artwork_ar_manager_screen.dart';
import '../../services/backend_api_service.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/map_data_controller.dart';
import '../../services/meta/meta_conversion_adapter.dart';
import '../../services/nft_minting_service.dart';
import '../../services/profile_package_mutation_tracker.dart';
import '../../services/public_entity_load_outcome.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../services/telemetry/telemetry_service.dart';
import '../../utils/artwork_edit_navigation.dart';
import '../../utils/artwork_editorial_hold_message.dart';
import '../../models/art_marker.dart';
import '../../utils/artwork_location_actions.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/design_tokens.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/keyboard_inset_resolver.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_entity_semantics.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/user_profile_navigation.dart';
import '../../utils/wallet_action_guard.dart';
import '../artwork_author_line.dart';
import '../artwork_gallery_view.dart';
import '../artwork_private_preview_image.dart';
import '../collaboration_panel.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_arrival.dart';
import '../common/programme_cover.dart';
import '../common/programme_load_failure.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_problem_line.dart';
import '../common/kubus_kind_square.dart';
import '../detail/close_by_row.dart';
import '../detail/place_square.dart';
import '../detail/record_columns.dart';
import '../detail/record_opening.dart';
import '../map_marker_style_config.dart';
import '../map/map_record_drawing.dart';
import '../map/marker_model.dart';
import '../navigation/kubus_page.dart';
import '../unavailable_entity_scaffold.dart';
import '../kubus_button.dart';
import '../common/kubus_reading_order.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_square_title.dart';
import '../common/subject_options_sheet.dart';
import '../detail/artwork_provenance_section.dart';
import '../detail/detail_shell_components.dart';
import '../detail/public_link_blocks.dart';
import '../glass_components.dart';
import '../home/home_parts.dart';
import '../inline_loading.dart';
import '../map/dialogs/street_art_claims_dialog.dart';
import '../navigation/kubus_family_header.dart';
import '../navigation/kubus_island.dart';
import '../navigation/kubus_island_mount.dart';
import '../navigation/kubus_place.dart';
import '../profile/family_page_measure.dart';
import '../public_entity_takeover_ready.dart';
import '../report_record.dart';
import '../spatial/artwork_spatial_archive_section.dart';
import '../spatial/prepared_scan_line.dart';
import '../spatial/walk/walk_around_mount.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../creator/flat/creator_fields.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_stock_icon.dart';
import '../../utils/kubus_date_format.dart';

part 'composition.dart';
part 'conversation.dart';
part 'management.dart';
part 'photographs.dart';
part 'visit.dart';

typedef _ArtworkPageAccount = ({
  bool signedIn,
  String? accountId,
  String? profileId,
  String? walletAddress,
});
typedef _ArtworkPageSessionCapture = ({
  _ArtworkPageAccount account,
  int generation,
});

class _ArtworkPageOwnedSurfaces {
  final Map<Object, VoidCallback> _closeByKey = <Object, VoidCallback>{};

  void trackRoute(Route<dynamic>? route) {
    if (route == null) return;
    _closeByKey[route] = () {
      if (route.isActive) route.navigator?.removeRoute(route);
    };
    route.popped.whenComplete(() => _closeByKey.remove(route));
  }

  void trackShellEntry(DesktopShellScope scope, Object identity) {
    _closeByKey[identity] = () {
      scope.removeScreen?.call(identity);
    };
  }

  void closeAll() {
    final closers = _closeByKey.values.toList(growable: false);
    _closeByKey.clear();
    for (final close in closers) {
      close();
    }
  }
}

class ArtworkDetailPage extends StatefulWidget {
  const ArtworkDetailPage(
      {super.key,
      required this.artworkId,
      required this.desktop,
      required this.publicEntityType,
      required this.publicEntryId,
      this.attendanceMarkerId,
      this.openedFromMap = false});

  @visibleForTesting
  static void Function(String artworkId)? artworkViewedRecorderForTesting;

  /// Replace the nearby read and the block list behind "Close by".
  @visibleForTesting
  static CloseByMarkerReader? closeByReaderForTesting;
  @visibleForTesting
  static CloseByBlockedReader? closeByBlockedForTesting;

  final String artworkId, publicEntryId;
  final String? attendanceMarkerId;
  final ShareEntityType publicEntityType;
  final bool desktop, openedFromMap;
  @override
  State<ArtworkDetailPage> createState() => _ArtworkDetailState();
}

class _ArtworkDetailState extends State<ArtworkDetailPage> {
  final _ownedSurfaces = _ArtworkPageOwnedSurfaces();
  final Set<String> _scheduledArtworkViewIds = <String>{};
  final Set<String> _scheduledCommentEditorIds = <String>{};
  late RecordPageMemory _memory;
  _ArtworkPageAccount? _session;
  int _sessionGeneration = 0;
  bool _expandedTeam = false, _writing = false;
  bool _memoryWasSending = false;
  bool _teamReadEmpty = false;
  Object? _teamScope;
  final Map<String, Object> _pendingArtworkSaveTokens = <String, Object>{};
  final Map<String, Object> _pendingAttendanceTokens = <String, Object>{};
  final _visitFocus = FocusNode(debugLabel: 'work-visit');
  ModalRoute<void>? _editorSheet;
  StateSetter? _refreshEditor;
  String? _submitFailure;
  final _postedKey = GlobalKey();
  String? _postedId;
  final _composerKey = GlobalKey();
  // Moves the one "Close by" between the phone's body and the desktop's
  // opening without a second read; a new account reads again.
  GlobalKey _closeByKey = GlobalKey();
  double? _coverRatio;
  void _update(VoidCallback change) => setState(change);

  _ArtworkPageAccount get _currentPageAccount {
    final profile = context.read<ProfileProvider>();
    final user = profile.currentUser;
    final accountId = user?.accountId;
    return (
      signedIn: profile.isSignedIn,
      accountId: accountId,
      profileId: accountId == null ? user?.id : null,
      walletAddress: accountId == null ? user?.walletAddress : null,
    );
  }

  _ArtworkPageSessionCapture _capturePageSession() => (
        account: _currentPageAccount,
        generation: _sessionGeneration,
      );

  bool _pageSessionStillHolds(_ArtworkPageSessionCapture capture) {
    if (!mounted || capture.generation != _sessionGeneration) return false;
    final account = _currentPageAccount;
    return account == capture.account && account == _session;
  }

  void _rememberCommentDraft() {
    _memory.write(
      text: _commentController.text,
      replyToCommentId: _replyToCommentId,
      replyToAuthorName: _replyToAuthorName,
    );
  }

  void _clearCommentDraft() => _memory.clear();

  void _restoreKeptRecordComment() {
    PendingActionProvider? pending;
    try {
      pending = context.read<PendingActionProvider>();
    } catch (_) {
      return;
    }
    final intent = pending.takeRestoredCommentDraft(
      targetType: PendingActionTargetType.artwork,
      targetId: widget.publicEntryId,
    );
    if (intent == null) return;
    final current = _memory.draft;
    if (current?.text.isNotEmpty == true) {
      _memory.keep(intent);
      _syncRecordComment();
      return;
    }
    _memory.write(
      text: intent.draftText ?? '',
      replyToCommentId: intent.replyToCommentId,
      replyToAuthorName: intent.replyToAuthorName,
      keptAction: intent,
    );
  }

  void _syncRecordComment() {
    final draft = _memory.draft;
    final wasSending = _memoryWasSending;
    final sending = draft?.sending ?? false;
    _memoryWasSending = sending;
    final text = draft?.text ?? '';
    if (_commentController.text != text) {
      _commentController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    _replyToCommentId = draft?.replyToCommentId;
    _replyToAuthorName = draft?.replyToAuthorName;
    if (draft?.text.isNotEmpty == true) _writing = true;
    if (wasSending && draft == null) {
      _writing = false;
      _closeEditor();
    }
    if (_editorSheet?.isCurrent == true) _refreshEditor?.call(() {});
    _takeUnsaidFailure(_memory);
    if (mounted) setState(() {});
  }

  void _scheduleRememberedPhoneEditor(Artwork artwork) {
    final route = ModalRoute.of(context);
    if (widget.desktop ||
        !_writing ||
        _commentController.text.isEmpty ||
        _editorSheet?.isCurrent == true ||
        (route != null && !route.isCurrent) ||
        !_scheduledCommentEditorIds.add(artwork.id)) {
      return;
    }
    final session = _capturePageSession();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_pageSessionStillHolds(session) ||
          (route != null && !route.isCurrent) ||
          !_writing ||
          _commentController.text.isEmpty ||
          _editorSheet?.isCurrent == true) {
        _scheduledCommentEditorIds.remove(artwork.id);
        return;
      }
      unawaited(
        _write(artwork, null, true).whenComplete(
          () => _scheduledCommentEditorIds.remove(artwork.id),
        ),
      );
    });
  }

  bool get _sending => _memory.draft?.sending ?? false;

  void _takeUnsaidFailure(RecordPageMemory memory) {
    if (!identical(memory, _memory)) return;
    final failure = memory.takeUnsaidFailure();
    if (failure == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(memory, _memory)) return;
      final l10n = AppLocalizations.of(context);
      if (l10n == null) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            failure == RecordPageUnsaidFailure.unconfirmed
                ? l10n.postDetailCommentSendUnconfirmed
                : l10n.commonSomethingWentWrong,
          ),
        ),
      );
    });
  }

  bool _isArtworkReadyForView(Artwork? artwork, String artworkId) {
    if (_artworkLoading ||
        _artworkError != null ||
        _artworkNotFound ||
        artwork == null ||
        artwork.id != artworkId) {
      return false;
    }
    return widget.publicEntityType != ShareEntityType.nft ||
        (artwork.isNft && artwork.isPublic && artwork.isActive);
  }

  void _scheduleArtworkViewAfterVisibleFrame({
    required String artworkId,
    required _ArtworkPageSessionCapture session,
    required Object? shellIdentity,
    required ModalRoute<dynamic>? route,
  }) {
    if (_scheduledArtworkViewIds.contains(artworkId)) return;
    _scheduledArtworkViewIds.add(artworkId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduledArtworkViewIds.remove(artworkId);
      if (!_pageSessionStillHolds(session) ||
          widget.artworkId != artworkId ||
          (route != null && !route.isCurrent) ||
          !_isArtworkReadyForView(
            context.read<ArtworkProvider>().getArtworkById(artworkId),
            artworkId,
          )) {
        return;
      }
      final currentShell = DesktopShellScope.read(context);
      if (currentShell?.isCovered == true) return;
      if (shellIdentity != null &&
          !identical(shellIdentity, currentShell?.currentScreenIdentity)) {
        return;
      }

      // Claim all effects before invoking providers: view-count updates may
      // notify listeners synchronously and rebuild this page.
      final shouldRecordViewCount = _memory.countsNow('view_count');
      final shouldReportOptionalView = _memory.countsNow('artwork_viewed');
      final shouldRecordPhoneEffects =
          !widget.desktop && _memory.countsNow('phone_effects');

      if (shouldReportOptionalView) {
        final recorder = ArtworkDetailPage.artworkViewedRecorderForTesting;
        if (recorder != null) {
          recorder(artworkId);
        } else {
          unawaited(TelemetryService().trackArtworkViewed(artworkId));
        }
      }
      if (shouldRecordViewCount) {
        unawaited(
          context.read<ArtworkProvider>().incrementViewCount(artworkId),
        );
      }
      if (shouldRecordPhoneEffects) {
        ActivationPromptProvider.recordEntityViewFor(context);
        unawaited(
          MetaConversionAdapter.instance.trackViewContent(
            contentType: 'artwork',
            contentId: artworkId,
          ),
        );
      }
    });
  }

  late TextEditingController _commentController;
  late ScrollController _scrollController;
  final GlobalKey _commentsSectionKey = GlobalKey();
  // One read of the thread for each account that looks at the page.
  bool _commentsRead = false, _allComments = false;
  int _commentsScrollGeneration = 0;

  Future<void> _readComments() {
    if (!mounted || _commentsRead) return Future<void>.value();
    _commentsRead = true;
    return context.read<ArtworkProvider>().loadComments(widget.artworkId);
  }

  Future<void> _openCommentsAndScroll(ArtworkProvider provider) async {
    final session = _capturePageSession();
    final generation = ++_commentsScrollGeneration;
    if (!_isCommentsScrollCurrent(generation, session)) return;
    final loading = _readComments();
    await _scrollToComments(generation, session);
    if (!_isCommentsScrollCurrent(generation, session)) return;
    await loading;
    if (!_isCommentsScrollCurrent(generation, session)) return;
    await _scrollToComments(generation, session);
  }

  bool _isCommentsScrollCurrent(
    int generation,
    _ArtworkPageSessionCapture session,
  ) =>
      _pageSessionStillHolds(session) &&
      _commentsScrollGeneration == generation;
  Future<void> _scrollToComments(
    int generation,
    _ArtworkPageSessionCapture session,
  ) async {
    if (!_isCommentsScrollCurrent(generation, session)) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted ||
        !_pageSessionStillHolds(session) ||
        _commentsScrollGeneration != generation ||
        !_scrollController.hasClients) {
      return;
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 250);

    for (var attempt = 0; attempt < 3; attempt++) {
      if (!_isCommentsScrollCurrent(generation, session)) return;
      final targetContext = _commentsSectionKey.currentContext;
      if (targetContext != null) {
        if (!targetContext.mounted) return;
        await Scrollable.ensureVisible(
          targetContext,
          alignment: 0.08,
          duration: duration,
          curve: Curves.easeOutCubic,
        );
        return;
      }

      final position = _scrollController.position;
      if (!position.hasContentDimensions) return;
      if (reduceMotion) {
        _scrollController.jumpTo(position.maxScrollExtent);
      } else {
        await _scrollController.animateTo(
          position.maxScrollExtent,
          duration: duration,
          curve: Curves.easeOutCubic,
        );
      }
      if (!_isCommentsScrollCurrent(generation, session)) return;
      await WidgetsBinding.instance.endOfFrame;
      if (!_isCommentsScrollCurrent(generation, session)) return;
    }
  }

  String _publicReturnRoute(BuildContext context) {
    try {
      return context.read<PublicEntityTakeoverProvider>().returnRouteFor(
                widget.publicEntityType,
                widget.publicEntryId,
              ) ??
          '/${widget.publicEntityType == ShareEntityType.nft ? 'n' : 'a'}/${Uri.encodeComponent(widget.publicEntryId)}';
    } catch (_) {
      return '/${widget.publicEntityType == ShareEntityType.nft ? 'n' : 'a'}/${Uri.encodeComponent(widget.publicEntryId)}';
    }
  }

  Map<String, String> get _returnArguments => {
        'artworkId': widget.artworkId,
        if (widget.attendanceMarkerId != null)
          'attendanceMarkerId': widget.attendanceMarkerId!,
      };

  Future<void> _toggleSaved(ArtworkProvider provider, String artworkId) async {
    if (_pendingArtworkSaveTokens.containsKey(artworkId)) return;
    final requestToken = Object();
    _pendingArtworkSaveTokens[artworkId] = requestToken;
    _update(() {});
    final session = _capturePageSession();
    try {
      final l10n = AppLocalizations.of(context)!;
      final authenticated =
          await const ContextualAuthGate().ensureAuthenticated(
        context,
        actionLabel: l10n.commonSave.toLowerCase(),
        returnRoute: _publicReturnRoute(context),
        returnArguments: _returnArguments,
        actionType: PendingActionType.save,
        targetType: PendingActionTargetType.artwork,
        targetId: artworkId,
        targetLabel: provider.getArtworkById(artworkId)?.title,
        sourceScreen:
            widget.desktop ? 'desktop_artwork_detail' : 'artwork_detail',
      );
      if (!authenticated || !_pageSessionStillHolds(session)) return;
      await provider.toggleArtworkSaved(artworkId);
    } finally {
      if (identical(_pendingArtworkSaveTokens[artworkId], requestToken)) {
        _pendingArtworkSaveTokens.remove(artworkId);
      }
      if (_pageSessionStillHolds(session)) _update(() {});
    }
  }

  Future<void> _toggleArtworkLike(
    ArtworkProvider provider,
    String artworkId,
  ) async {
    if (_pendingArtworkLikeTokens.containsKey(artworkId)) return;
    final requestToken = Object();
    _pendingArtworkLikeTokens[artworkId] = requestToken;
    _update(() {});
    final session = _capturePageSession();
    try {
      final l10n = AppLocalizations.of(context)!;
      final authenticated =
          await const ContextualAuthGate().ensureAuthenticated(
        context,
        actionLabel: l10n.artworkDetailLike.toLowerCase(),
        returnRoute: _publicReturnRoute(context),
        returnArguments: _returnArguments,
        actionType: PendingActionType.like,
        targetType: PendingActionTargetType.artwork,
        targetId: artworkId,
        targetLabel: provider.getArtworkById(artworkId)?.title,
        sourceScreen:
            widget.desktop ? 'desktop_artwork_detail' : 'artwork_detail',
      );
      if (!authenticated || !_pageSessionStillHolds(session)) return;
      await provider.toggleLike(artworkId);
    } finally {
      if (identical(_pendingArtworkLikeTokens[artworkId], requestToken)) {
        _pendingArtworkLikeTokens.remove(artworkId);
      }
      if (_pageSessionStillHolds(session)) _update(() {});
    }
  }

  String? _replyToCommentId;
  String? _replyToAuthorName;
  String? _prefetchedAttendanceMarkerId;
  bool _artworkLoading = true;
  String? _artworkError;
  // The API answered 404 or 410: the app's not-found screen, not a failed load.
  bool _artworkNotFound = false;

  final Map<String, Object> _pendingArtworkLikeTokens = <String, Object>{};
  final Set<String> _deleteDialogOpenCommentIds = <String>{};
  final Set<String> _deleteInFlightCommentIds = <String>{};

  @override
  void initState() {
    super.initState();
    _memory =
        RecordPageMemory.of(widget.publicEntityType, widget.publicEntryId);
    _commentController = TextEditingController();
    _memory.addListener(_syncRecordComment);
    _syncRecordComment();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _restoreKeptRecordComment();
      _takeUnsaidFailure(_memory);
    });
    _scrollController = ScrollController();
    // Defer context-dependent work until after the first frame so inherited
    // widgets (localizations/theme) are available.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (widget.desktop) {
        await _loadArtworkDetails();
        if (!mounted) return;
        unawaited(_readComments());
        return;
      }
      unawaited(_loadArtworkDetails());
    });
  }

  @override
  void dispose() {
    _memory.removeListener(_syncRecordComment);
    _commentController.dispose();
    _scrollController.dispose();
    _visitFocus.dispose();
    super.dispose();
  }

  /// The validated link blocks for this artwork, in page order. They stay
  /// available while the public entry names this record.
  List<PublicLinkSection> _publicLinkSectionsFor(BuildContext context) {
    final links = publicLinksForEntity(
      context,
      type: widget.publicEntityType == ShareEntityType.nft
          ? 'collectible'
          : 'artwork',
      id: widget.publicEntryId,
    );
    return publicArtworkLinkSections(
      links: links,
      l10n: AppLocalizations.of(context)!,
    );
  }

  Widget _withPhoneIsland(BuildContext context, Widget child) {
    if (widget.desktop || DesktopPagePresentation.maybeOf(context) != null) {
      return child;
    }
    // The standard detail frame reserves a bottom bar. The artwork extends
    // under the floating island and reserves clearance only at the scroll end.
    if (MediaQuery.sizeOf(context).width >= KubusIslandMetrics.uprightFrom ||
        context.read<MainTabProvider?>() == null ||
        context.read<NotificationProvider?>() == null ||
        context.read<CollabProvider?>() == null) {
      return child;
    }
    return Stack(fit: StackFit.expand, children: [
      child,
      if (!KeyboardInsetResolver.isKeyboardVisible(context))
        const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Material(
                type: MaterialType.transparency,
                child: KubusPhoneIsland(current: KubusPlace.map))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Consumer3<ArtworkProvider, ProfileProvider, SavedItemsProvider>(
        builder: (
      context,
      artworkProvider,
      profileProvider,
      savedItemsProvider,
      child,
    ) {
      final artwork = artworkProvider.getArtworkById(widget.artworkId);
      final isSignedIn = profileProvider.isSignedIn;
      final session = _currentPageAccount;
      if (_session != null && session != _session) {
        _memory.removeListener(_syncRecordComment);
        _memory =
            RecordPageMemory.of(widget.publicEntityType, widget.publicEntryId);
        _memory.addListener(_syncRecordComment);
        _sessionGeneration++;
        final previous = _commentController;
        final ownedSurfaces = _ownedSurfaces;
        _submitFailure = null;
        _postedId = null;
        _refreshEditor = null;
        _commentController = TextEditingController();
        _replyToCommentId = null;
        _replyToAuthorName = null;
        _pendingArtworkLikeTokens.clear();
        _pendingArtworkSaveTokens.clear();
        _pendingAttendanceTokens.clear();
        _writing = false;
        _memoryWasSending = false;
        _expandedTeam = false;
        _teamReadEmpty = false;
        _commentsRead = false;
        _allComments = false;
        _closeByKey = GlobalKey();
        _prefetchedAttendanceMarkerId = null;
        _artworkLoading = true;
        _artworkError = null;
        _artworkNotFound = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ownedSurfaces.closeAll();
          _closeEditor();
          previous.dispose();
          if (mounted) {
            _restoreKeptRecordComment();
            _syncRecordComment();
            _takeUnsaidFailure(_memory);
            unawaited(_loadArtworkDetails());
          }
        });
      }
      _session = session;
      // Owning an artwork is an account fact: nobody owns it without a session.
      final isOwner = profileProvider.isCurrentAccount(artwork?.walletAddress);
      final teamScope = (
        artworkId: widget.artworkId,
        ownerWallet: artwork?.walletAddress?.trim().toLowerCase(),
        session: session,
        canManage: isOwner,
      );
      if (_teamScope != teamScope) {
        _teamScope = teamScope;
        _teamReadEmpty = false;
      }

      final host = DesktopPagePresentation.maybeOf(context);
      Widget frame(Widget Function(KubusGrid grid, double outer) content) =>
          Scaffold(
              backgroundColor: KubusFamilyColors.of(context).ground,
              body: SafeArea(
                  bottom: false,
                  child: LayoutBuilder(builder: (context, box) {
                    // On a very wide window the page keeps the 1440 grid,
                    // centred; only a photograph reaches the window's edge.
                    final grid = KubusGrid.forWidth(
                        math.min(box.maxWidth, FamilyPageMeasure.maxWidth));
                    final outer = (box.maxWidth - grid.width) / 2;
                    final inset = grid.gutter;
                    final back = host?.onBack ??
                        (host == null && Navigator.canPop(context)
                            ? () {
                                Navigator.maybePop(context);
                              }
                            : null);
                    // Heard and reached with Tab in this order: Back, the
                    // page.
                    return KubusReadingOrder(
                        child: Stack(children: [
                      KubusReadingOrderPart(
                          order: 1,
                          child: CustomScrollView(
                              controller: _scrollController,
                              slivers: [
                                SliverToBoxAdapter(child: content(grid, outer)),
                                SliverToBoxAdapter(
                                    child: SizedBox(
                                        height: grid.isDesktop
                                            ? KubusSpace.s89
                                            : KubusIslandMetrics
                                                .contentClearance(context))),
                              ])),
                      if (back != null &&
                          (KubusIslandScope.maybeOf(context)?.uprightInset ??
                                  0) ==
                              0)
                        Positioned(
                            left: outer + inset,
                            top: inset,
                            child: KubusReadingOrderPart(
                                order: 0,
                                child: KubusBackSquare(
                                    onPressed: back,
                                    size: Size(grid.isDesktop ? 56 : 48, 48)))),
                    ]));
                  })));
      if (artwork == null ||
          !_isArtworkReadyForView(artwork, widget.artworkId)) {
        if (_artworkLoading) {
          return PublicEntityTakeoverReady(
            type: widget.publicEntityType,
            entityId: widget.publicEntryId,
            signalReady: false,
            child: _withPhoneIsland(
              context,
              frame(
                (g, outer) => Padding(
                  padding: EdgeInsets.only(top: 144, left: outer, right: outer),
                  child: RecordColumns(
                    child: Semantics(
                      liveRegion: true,
                      child: _stack([
                        const InlineLoading(),
                        const SizedBox(height: 13),
                        Text(l10n.artDetailLoadingTitle)
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          );
        }
        final failed = _artworkError != null;
        return PublicEntityTakeoverReady(
          type: widget.publicEntityType,
          entityId: widget.publicEntryId,
          signalReady: false,
          child: PublicEntityTakeoverOutcome(
            type: widget.publicEntityType,
            entityId: widget.publicEntryId,
            outcome: failed
                ? PublicEntityOutcome.failed
                : PublicEntityOutcome.notFound,
            child: UnavailableEntityScaffold(
              reason: failed
                  ? UnavailableEntityReason.loadFailed
                  : UnavailableEntityReason.notFound,
              onRetry: _loadArtworkDetails,
              place: KubusPlace.map,
              // The shell has the menu and Back; outside it the page has them.
              embedded: widget.desktop && DesktopShellScope.of(context) != null,
            ),
          ),
        );
      }
      final shellIdentity =
          DesktopShellScope.of(context)?.currentScreenIdentity;
      final route = ModalRoute.of(context);
      _scheduleRememberedPhoneEditor(artwork);
      _scheduleArtworkViewAfterVisibleFrame(
        artworkId: widget.artworkId,
        session: _capturePageSession(),
        shellIdentity: shellIdentity,
        route: route,
      );
      final links = _publicLinkSectionsFor(context);
      return PublicEntityTakeoverReady(
          type: widget.publicEntityType,
          entityId: widget.publicEntryId,
          child: DocumentTitle(
              title: artworkDocumentTitle(artwork.title, artwork.artist),
              child: _recordPage(
                  artwork,
                  links,
                  isOwner,
                  isSignedIn,
                  artworkProvider,
                  savedItemsProvider.isArtworkSaved(artwork.id))));
    });
  }

  bool _isShareableArtwork(Artwork artwork) =>
      !_artworkNotFound &&
      artwork.isPublic &&
      artwork.isActive &&
      (widget.publicEntityType != ShareEntityType.nft || artwork.isNft);

  void _share(Artwork artwork) {
    final session = _capturePageSession();
    final current = context.read<ArtworkProvider>().getArtworkById(artwork.id);
    if (!_pageSessionStillHolds(session)) return;
    if (current == null || !_isShareableArtwork(current)) {
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.workShareUnavailable)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }
    ShareService().showShareSheet(
      context,
      target: ShareTarget.artworkDetail(
        artworkId: current.id,
        publicEntityType: widget.publicEntityType,
        publicEntityId: widget.publicEntryId,
        title: current.title,
      ),
      sourceScreen: widget.desktop ? 'desktop_art_detail' : 'art_detail',
      onRouteOpened: _ownedSurfaces.trackRoute,
      canContinue: () {
        if (!_pageSessionStillHolds(session)) return false;
        final latest =
            context.read<ArtworkProvider>().getArtworkById(artwork.id);
        return latest != null && _isShareableArtwork(latest);
      },
      onContinuationRejected: () {
        if (!_pageSessionStillHolds(session)) return;
        final latest =
            context.read<ArtworkProvider>().getArtworkById(artwork.id);
        if (latest != null && _isShareableArtwork(latest)) return;
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.workShareUnavailable),
          ),
          tone: KubusSnackBarTone.warning,
        );
      },
    );
  }

  Future<void> _loadArtworkDetails() async {
    final session = _capturePageSession();
    final provider = context.read<ArtworkProvider>();
    final saved = context.read<SavedItemsProvider>();
    final id = widget.artworkId;
    final cached = provider.getArtworkById(id) != null;
    setState(() {
      _artworkLoading = true;
      _artworkError = null;
      _artworkNotFound = false;
    });
    bool missing = false, failed = false;
    try {
      final row = cached
          ? await provider.refreshArtworkDetailMetadata(id)
          : await provider.fetchArtworkIfNeeded(id);
      if (!_pageSessionStillHolds(session)) return;
      if (row == null) {
        missing = cached && provider.detailRefreshFoundNotFound(id);
        failed = !missing;
      } else {
        await saved.hydrateSavedStatus(type: SavedItemType.artwork, ids: [id]);
        if (!_pageSessionStillHolds(session)) return;
      }
    } catch (error) {
      if (!_pageSessionStillHolds(session)) return;
      missing = isEntityNotFoundError(error);
      failed = !missing;
    }
    if (!_pageSessionStillHolds(session)) return;
    setState(() {
      _artworkLoading = false;
      _artworkNotFound = missing;
      _artworkError = failed
          ? AppLocalizations.of(context)!.artDetailLoadFailedMessage
          : null;
    });
  }

  String? _publicEntryPlaceLabel() {
    try {
      return context
          .read<PublicEntityTakeoverProvider>()
          .publicPlaceLabelForCanonicalPath(
            type: widget.publicEntityType == ShareEntityType.nft
                ? 'collectible'
                : 'artwork',
            id: widget.publicEntryId,
            pathname: PublicEntryNavigation.instance.browserUri.path,
          );
    } catch (_) {
      return null;
    }
  }
}
