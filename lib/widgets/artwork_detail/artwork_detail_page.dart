import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/config.dart';
import '../../core/document_title_observer.dart';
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
import '../../utils/artwork_location_actions.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/design_tokens.dart';
import '../../utils/family_picture_variant.dart';
import '../../utils/keyboard_inset_resolver.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_entity_semantics.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/wallet_action_guard.dart';
import '../artwork_author_line.dart';
import '../artwork_gallery_view.dart';
import '../artwork_private_preview_image.dart';
import '../collaboration_panel.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_arrival.dart';
import '../common/programme_cover.dart';
import '../common/programme_detail_head.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_kind_square.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_reading_order.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_square_title.dart';
import '../common/subject_options_sheet.dart';
import '../detail/artwork_provenance_section.dart';
import '../detail/detail_shell_components.dart';
import '../detail/public_link_blocks.dart';
import '../glass_components.dart';
import '../identity/kubus_identity_avatar.dart';
import '../inline_loading.dart';
import '../map/dialogs/street_art_claims_dialog.dart';
import '../navigation/kubus_family_header.dart';
import '../navigation/kubus_island.dart';
import '../navigation/kubus_island_mount.dart';
import '../navigation/kubus_place.dart';
import '../profile/family_page_measure.dart';
import '../public_entity_takeover_ready.dart';
import '../spatial/artwork_spatial_archive_section.dart';
import '../spatial/prepared_scan_line.dart';
import '../spatial/walk/walk_around_mount.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../creator/flat/creator_fields.dart';
import '../common/kubus_family_brand.dart';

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

// Route and shell-entry keys keep visit effects stable across responsive
// remounts without persisting view history.
final Expando<Set<String>> _artworkPageVisitEffects =
    Expando<Set<String>>('artworkPageVisitEffects');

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
  final Set<String> _localArtworkViewEffects = <String>{};
  _ArtworkPageAccount? _session;
  int _sessionGeneration = 0;
  bool _expandedTeam = false, _writing = false, _sending = false;
  final Map<String, Object> _pendingArtworkSaveTokens = <String, Object>{};
  final Map<String, Object> _pendingAttendanceTokens = <String, Object>{};
  final _visitFocus = FocusNode(debugLabel: 'work-visit');
  ModalRoute<void>? _editorSheet;
  StateSetter? _refreshEditor;
  String? _submitFailure;
  final _postedKey = GlobalKey();
  String? _postedId;
  final _composerKey = GlobalKey();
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

  bool _claimArtworkPageVisitEffect(
    String effect,
    String artworkId,
    Object? visitIdentity,
  ) {
    final key = '$effect:$artworkId';
    if (visitIdentity == null) return _localArtworkViewEffects.add(key);
    final effects = _artworkPageVisitEffects[visitIdentity] ?? <String>{};
    _artworkPageVisitEffects[visitIdentity] = effects;
    return effects.add(key);
  }

  void _scheduleArtworkViewAfterVisibleFrame({
    required String artworkId,
    required _ArtworkPageSessionCapture session,
    required Object? visitIdentity,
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
      if (shellIdentity != null) {
        final currentShellIdentity =
            DesktopShellScope.read(context)?.currentScreenIdentity;
        if (!identical(shellIdentity, currentShellIdentity)) return;
      }

      // Claim all effects before invoking providers: view-count updates may
      // notify listeners synchronously and rebuild this page.
      final shouldRecordViewCount = _claimArtworkPageVisitEffect(
        'view_count',
        artworkId,
        visitIdentity,
      );
      final shouldReportOptionalView = _claimArtworkPageVisitEffect(
        'artwork_viewed',
        artworkId,
        visitIdentity,
      );
      final shouldRecordPhoneEffects = !widget.desktop &&
          _claimArtworkPageVisitEffect(
            'phone_effects',
            artworkId,
            visitIdentity,
          );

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
  bool _showComments = false;
  int _commentsScrollGeneration = 0;

  Future<void> _openCommentsAndScroll(ArtworkProvider provider) async {
    final session = _capturePageSession();
    final generation = ++_commentsScrollGeneration;
    if (!_isCommentsScrollCurrent(generation, session)) return;
    final loading = provider.isLoading('load_comments_${widget.artworkId}')
        ? Future<void>.value()
        : provider.loadComments(widget.artworkId);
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
      _showComments &&
      _commentsScrollGeneration == generation;
  Future<void> _scrollToComments(
    int generation,
    _ArtworkPageSessionCapture session,
  ) async {
    if (!_isCommentsScrollCurrent(generation, session)) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted ||
        !_pageSessionStillHolds(session) ||
        !_showComments ||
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
    _commentController = TextEditingController();
    _scrollController = ScrollController();
    // Defer context-dependent work until after the first frame so inherited
    // widgets (localizations/theme) are available.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (widget.desktop) {
        await _loadArtworkDetails();
        if (!mounted) return;
        final provider = context.read<ArtworkProvider>();
        unawaited(provider.loadComments(widget.artworkId));
        return;
      }
      unawaited(_loadArtworkDetails());
    });
  }

  @override
  void dispose() {
    _commentController.dispose();
    _scrollController.dispose();
    _visitFocus.dispose();
    super.dispose();
  }

  /// Loading, error and not-found views hold the requested entity's URL without
  /// telling the takeover it is ready (see [PublicEntityTakeoverReady]).
  Widget _holdEntryUrl(Widget child, {PublicEntityOutcome? outcome}) =>
      PublicEntityTakeoverReady(
        type: widget.publicEntityType,
        entityId: widget.publicEntryId,
        signalReady: false,
        child: outcome == null
            ? child
            : PublicEntityTakeoverOutcome(
                type: widget.publicEntityType,
                entityId: widget.publicEntryId,
                outcome: outcome,
                child: child,
              ),
      );

  /// The link blocks the takeover holds for this artwork (contract 3.2 and 7.7), in page order. Empty when the
  /// takeover holds none, for example on any visit after the first frame.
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
  Widget build(BuildContext context) =>
      _withPhoneIsland(context, _buildPage(context));

  Widget _buildPage(BuildContext context) {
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
        _sessionGeneration++;
        final previous = _commentController;
        final ownedSurfaces = _ownedSurfaces;
        _submitFailure = null;
        _postedId = null;
        _sending = false;
        _refreshEditor = null;
        _commentController = TextEditingController();
        _replyToCommentId = null;
        _replyToAuthorName = null;
        _pendingArtworkLikeTokens.clear();
        _pendingArtworkSaveTokens.clear();
        _pendingAttendanceTokens.clear();
        _writing = false;
        _expandedTeam = false;
        _prefetchedAttendanceMarkerId = null;
        _artworkLoading = true;
        _artworkError = null;
        _artworkNotFound = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ownedSurfaces.closeAll();
          previous.dispose();
          if (mounted) unawaited(_loadArtworkDetails());
        });
      }
      _session = session;
      // Owning an artwork is an account fact: nobody owns it without a session.
      final isOwner = profileProvider.isCurrentAccount(artwork?.walletAddress);

      final host = DesktopPagePresentation.maybeOf(context);
      Widget frame(Widget Function(KubusGrid grid, double outer) content,
              {VoidCallback? options}) =>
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
                    // On the desktop ground the options belong to the page head
                    // and move with it. Over the phone picture they float on an
                    // offset block, as Back does.
                    final more = options == null
                        ? null
                        : _action(context, 'more', KubusGlyph.more,
                            l10n.commonActions, options);
                    final moreInHead = grid.isDesktop ? more : null;
                    final moreFloating = grid.isDesktop ? null : more;
                    // Heard and reached with Tab in this order: Back, the
                    // options, the page.
                    return KubusReadingOrder(
                        child: Stack(children: [
                      KubusReadingOrderPart(
                          order: 2,
                          child: CustomScrollView(
                              controller: _scrollController,
                              slivers: [
                                SliverToBoxAdapter(
                                    child: moreInHead == null
                                        ? content(grid, outer)
                                        : KubusReadingOrder(
                                            child: Stack(children: [
                                            KubusReadingOrderPart(
                                                order: 1,
                                                child: content(grid, outer)),
                                            Positioned(
                                                right: outer + inset,
                                                top: inset,
                                                child: KubusReadingOrderPart(
                                                    order: 0,
                                                    child: moreInHead)),
                                          ]))),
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
                            left: inset,
                            top: inset,
                            child: KubusReadingOrderPart(
                                order: 0,
                                child: KubusBackSquare(
                                    onPressed: back,
                                    size: Size(grid.isDesktop ? 56 : 48, 48)))),
                      if (moreFloating != null)
                        Positioned(
                            right: inset,
                            top: inset,
                            child: KubusReadingOrderPart(
                                order: 1,
                                child: KubusOffsetBlock(child: moreFloating))),
                    ]));
                  })));
      if (artwork == null ||
          !_isArtworkReadyForView(artwork, widget.artworkId)) {
        final failed = _artworkError != null;
        return _holdEntryUrl(
            frame((g, outer) => Padding(
                padding: EdgeInsets.only(
                    top: 144,
                    left: outer + g.readingX,
                    right: outer + g.gutter),
                child: Semantics(
                    liveRegion: true,
                    child: _stack([
                      if (_artworkLoading) ...[
                        const InlineLoading(),
                        const SizedBox(height: 13),
                        Text(l10n.artDetailLoadingTitle)
                      ] else if (failed) ...[
                        Text(_artworkError!),
                        const SizedBox(height: 21),
                        _action(context, 'retry', KubusGlyph.refresh,
                            l10n.commonRetry, _loadArtworkDetails,
                            text: l10n.commonRetry)
                      ] else
                        Text(widget.publicEntityType == ShareEntityType.nft
                            ? l10n.workEditionUnavailable
                            : l10n.workUnavailable)
                    ])))),
            outcome: _artworkLoading
                ? null
                : failed
                    ? PublicEntityOutcome.failed
                    : PublicEntityOutcome.notFound);
      }
      final shellIdentity =
          DesktopShellScope.of(context)?.currentScreenIdentity;
      final route = ModalRoute.of(context);
      final canonicalPublicRoute = host?.isPublicEntityView == true;
      final visitIdentity = canonicalPublicRoute && route != null
          ? route
          : (shellIdentity ?? route);
      _scheduleArtworkViewAfterVisibleFrame(
        artworkId: widget.artworkId,
        session: _capturePageSession(),
        visitIdentity: visitIdentity,
        shellIdentity:
            identical(visitIdentity, shellIdentity) ? shellIdentity : null,
        route: route,
      );
      final links = _publicLinkSectionsFor(context);
      return PublicEntityTakeoverReady(
          type: widget.publicEntityType,
          entityId: widget.publicEntryId,
          child: DocumentTitle(
              title: artworkDocumentTitle(artwork.title, artwork.artist),
              child: frame(
                  (grid, outer) => _composition(
                      artwork,
                      grid,
                      outer,
                      links,
                      isOwner,
                      isSignedIn,
                      artworkProvider,
                      savedItemsProvider.isArtworkSaved(artwork.id)),
                  options:
                      isOwner ? () => _showArtworkOptions(artwork) : null)));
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
            pathname: Uri.base.path,
          );
    } catch (_) {
      return null;
    }
  }
}
