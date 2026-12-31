import 'dart:async';
import 'dart:math' as math;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../config/config.dart';
import '../../../core/place_navigation.dart';
import '../../../features/map/nearby/public_programme_flags.dart'
    show kProgrammeCountableStatuses;
import '../../../models/account_verification.dart';
import '../../../models/event.dart';
import '../../../models/exhibition.dart';
import '../../../models/promotion.dart';
import '../../../models/public_venue_projection.dart';
import '../../../providers/account_verification_provider.dart';
import '../../../providers/collab_provider.dart';
import '../../../providers/events_provider.dart';
import '../../../providers/exhibitions_provider.dart';
import '../../../providers/institution_provider.dart';
import '../../../providers/marker_management_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/promotion_provider.dart';
import '../../../providers/stats_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../providers/web3provider.dart';
import '../../../services/backend_api_service.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../../utils/kubus_entity_semantics.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/media_url_resolver.dart';
import '../../../utils/wallet_utils.dart';
import '../../../widgets/common/kubus_cached_image.dart';
import '../../../widgets/common/kubus_cube.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_kind_square.dart';
import '../../../widgets/common/kubus_pressable.dart';
import '../../../widgets/common/programme_cover_fallback.dart';
import '../../../widgets/common/subject_options_sheet.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/identity/default_portrait.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/kubus_snackbar.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/common/kubus_square_title.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../widgets/promotion/promotion_builder_sheet.dart';
import '../../../widgets/verification/institution_verification_panel.dart';
import '../../collab/invites_inbox_screen.dart';
import '../../desktop/desktop_shell_scope.dart';
import '../../events/exhibition_list_screen.dart';
import '../../home_updates_screen.dart';
import '../../support_center_screen.dart';
import 'event_manager.dart';
import 'institution_analytics.dart';
import '../../../utils/kubus_date_format.dart';

/// The programme counters of the `/api/stats` user snapshot. There is no
/// revenue metric: `achievementTokensTotal` is an achievement reward sum, not
/// income.
@visibleForTesting
const List<String> institutionDashboardMetrics = <String>[
  'eventsHosted',
  'visitorsReceived',
  'exhibitionArtworks',
];

/// From this content width the event manager stands beside the page.
const double _besideFrom = 720;

/// Where the name starts beside the word on a phone, with its picture.
const double _identityStart = KubusSpace.s144 + KubusSpace.s55 + KubusSpace.s13;

/// Reading width of the sentences and forms of the page.
const double _readingWidth = 560;

/// The Institution Hub: one page, on a phone and on a desktop.
///
/// Access is the account's server-confirmed institution membership. No wallet,
/// persona or artist standing is consulted. A section with nothing in it is
/// left out, and a read that failed says so with one Retry.
class InstitutionHub extends StatefulWidget implements KubusIslandAware {
  /// True where an enclosing panel supplies the navigation.
  final bool embedded;

  const InstitutionHub({super.key, this.embedded = false});

  @override
  State<InstitutionHub> createState() => _InstitutionHubState();
}

class _InstitutionHubState extends State<InstitutionHub> {
  /// The account and institution the page below was read for.
  String? _readFor;

  /// The same and the wallet the counters were asked for: an account can link
  /// one while the page stands.
  String? _countedFor;

  /// Bumped with [_readFor]: an answer of an earlier run is dropped.
  int _run = 0;
  bool _showsRead = false;
  bool _showsFailed = false;

  /// The events the account hosts itself.
  List<KubusEvent> _own = const [];
  bool _ownRead = false;
  bool _ownFailed = false;

  /// The public shows of this venue, whoever published them.
  List<PublicVenueItemProjection> _venueShows = const [];
  bool _venueRead = false;
  bool _venueFailed = false;

  /// Withdrawals on their way.
  final Set<String> _withdrawing = <String>{};

  /// The wallet the account has, whatever this build offers for it.
  String _wallet({bool listen = false}) {
    final profile = listen
        ? context.watch<ProfileProvider>()
        : context.read<ProfileProvider>();
    final wallet = Provider.of<WalletProvider?>(context, listen: listen);
    final web3 = Provider.of<Web3Provider?>(context, listen: listen);
    return WalletUtils.coalesce(
      walletAddress: profile.currentUser?.walletAddress,
      wallet: wallet?.currentWalletAddress ?? web3?.walletAddress ?? '',
    );
  }

  String _walletForActions() => AppConfig.web3Enabled &&
          AppConfig.allowsDestination(AppDestination.wallet)
      ? _wallet()
      : '';

  /// Reads what the page shows for the account it now stands for.
  Future<void> _read() async {
    if (!mounted) return;
    final run = _run;
    final membership =
        context.read<AccountVerificationProvider>().selectedMembership;
    if (membership == null) return;
    final id = membership.institutionId;

    final institutions = context.read<InstitutionProvider?>();
    if (institutions != null) {
      // Only for the picture beside the name; without it the block stands.
      unawaited(institutions.fetchInstitution(id).catchError((_) => null));
    }
    // Asked each time, so that the row follows the server's switch.
    final promotions = context.read<PromotionProvider?>();
    if (promotions != null && AppConfig.web3Enabled) {
      unawaited(
        promotions.loadConfig(force: true).then((_) {
          if (mounted) setState(() {});
        }),
      );
      unawaited(promotions.loadMyRequests(force: true).catchError((_) {}));
    }

    final today = _civilDay(DateTime.now()).toIso8601String().split('T').first;
    final events = context.read<EventsProvider?>();
    if (events != null && AppConfig.isFeatureEnabled('events')) {
      unawaited(events.loadInstitutionProgramme(id));
      final account = context.read<AccountVerificationProvider>().accountId;
      if (account != null) unawaited(_readOwn(events, account, today, run));
    }

    final shows = context.read<ExhibitionsProvider?>();
    if (shows == null || !AppConfig.isFeatureEnabled('exhibitions')) return;
    unawaited(_readVenue(id, run));
    final read = await shows.loadMyCurrentExhibitions(from: today);
    if (!mounted || run != _run) return;
    setState(() {
      _showsRead = true;
      _showsFailed = !read;
    });
  }

  Future<void> _readVenue(String institutionId, int run) async {
    List<PublicVenueItemProjection>? read;
    try {
      final venue = await BackendApiService().getPublicVenueProjection(
        institutionId,
        throwOnFailure: true,
      );
      read = [
        for (final item in venue?.items ?? const <PublicVenueItemProjection>[])
          if (item.type == 'exhibition' &&
              kProgrammeCountableStatuses.contains(item.scheduleStatus))
            item,
      ];
    } catch (_) {
      read = null;
    }
    if (!mounted || run != _run) return;
    setState(() {
      if (read != null) _venueShows = read;
      _venueRead = true;
      _venueFailed = read == null;
    });
  }

  Future<void> _readOwn(
    EventsProvider events,
    String account,
    String from,
    int run,
  ) async {
    List<KubusEvent>? read;
    try {
      read = await events.readHostedEvents(account, from: from);
    } catch (_) {
      read = null;
    }
    if (!mounted || run != _run) return;
    setState(() {
      // What was read before stays beside the failure.
      if (read != null) _own = read;
      _ownRead = true;
      _ownFailed = read == null;
    });
  }

  void _readStats({required bool forceRefresh}) {
    final stats = context.read<StatsProvider?>();
    final wallet = _wallet();
    if (stats == null || wallet.isEmpty) return;
    unawaited(
      stats.ensureSnapshot(
        entityType: 'user',
        entityId: wallet,
        metrics: institutionDashboardMetrics,
        scope: 'public',
        forceRefresh: forceRefresh,
      ),
    );
  }

  /// Reads again for the same account: what was read stays while it does.
  void _reload() {
    if (!mounted) return;
    setState(() {
      _run++;
      _showsRead = _showsRead && !_showsFailed;
      _showsFailed = false;
      _ownRead = _ownRead && !_ownFailed;
      _ownFailed = false;
      _venueRead = _venueRead && !_venueFailed;
      _venueFailed = false;
    });
    unawaited(_read());
    _readStats(forceRefresh: false);
  }

  Future<void> _refresh() async {
    await context.read<AccountVerificationProvider>().refresh();
    _reload();
    final markers = mounted ? context.read<MarkerManagementProvider?>() : null;
    await markers?.refresh(force: true);
  }

  // ----------------------------------------------------------------- places

  Future<void> _openEvents() {
    final l10n = AppLocalizations.of(context)!;
    final inShell = DesktopShellScope.of(context) != null;
    return openInShell(
      context,
      title: l10n.desktopInstitutionManageEventsTitle,
      page: EventManager(embedded: inShell),
      phonePage: const EventManager(),
      phonePageOwnsIsland: true,
    );
  }

  Future<void> _openExhibitions() {
    final l10n = AppLocalizations.of(context)!;
    final inShell = DesktopShellScope.of(context) != null;
    return openInShell(
      context,
      title: l10n.institutionHubTabExhibitions,
      page: ExhibitionListScreen(embedded: inShell),
      phonePage: const ExhibitionListScreen(),
      phonePageOwnsIsland: true,
    );
  }

  Future<void> _openReach() {
    final l10n = AppLocalizations.of(context)!;
    final inShell = DesktopShellScope.of(context) != null;
    return openInShell(
      context,
      title: l10n.desktopArtistStudioQuickActionAnalyticsTitle,
      page: InstitutionAnalytics(embedded: inShell),
      phonePage: const InstitutionAnalytics(embedded: false),
      phonePageOwnsIsland: true,
    );
  }

  Future<void> _newEvent() async {
    await CreatorShellNavigation.openEventCreatorWorkspace(context);
    _reload();
  }

  Future<void> _newExhibition() async {
    await CreatorShellNavigation.openExhibitionCreatorWorkspace(context);
    _reload();
  }

  /// What can be made here. One kind opens at once; two are offered.
  Future<void> _new() async {
    final l10n = AppLocalizations.of(context)!;
    final events = AppConfig.isFeatureEnabled('events');
    final exhibitions = AppConfig.isFeatureEnabled('exhibitions');
    if (!exhibitions) return _newEvent();
    if (!events) return _newExhibition();
    await showSubjectOptionsSheet(
      context: context,
      title: l10n.hubCubeNew,
      actions: [
        SubjectOptionsAction(
          id: 'new-event',
          icon: Icons.event_outlined,
          label: l10n.hubNewEvent,
          onSelected: () => unawaited(_newEvent()),
        ),
        SubjectOptionsAction(
          id: 'new-exhibition',
          icon: Icons.museum_outlined,
          label: l10n.hubNewExhibition,
          onSelected: () => unawaited(_newExhibition()),
        ),
      ],
    );
  }

  void _openInvites() {
    final openPlace = DesktopShellScope.of(context)?.openPlace;
    if (openPlace != null) {
      openPlace(KubusPlace.invites);
      return;
    }
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const InvitesInboxScreen()));
  }

  void _openHelp() {
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.pushScreen(const SupportCenterScreen());
      return;
    }
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const SupportCenterScreen()));
  }

  void _openSettings() {
    final openPlace = DesktopShellScope.of(context)?.openPlace;
    if (openPlace != null) {
      openPlace(KubusPlace.settings);
      return;
    }
    unawaited(openPlaceOnPhone(context, KubusPlace.settings));
  }

  /// Promotion is a paid, wallet-keyed action, so a wallet is needed for THAT
  /// action only. Eligibility starts from the server-confirmed membership of the
  /// institution the account is acting for; the server decides the rest.
  Future<void> _promote() async {
    if (!AppConfig.web3Enabled ||
        context.read<PromotionProvider?>()?.isOpen != true) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final membership =
        context.read<AccountVerificationProvider>().selectedMembership;
    final wallet = _walletForActions();
    final reason = membership == null || !membership.canAdminister
        ? l10n.desktopInstitutionPromotionRequiresApprovalReason
        : wallet.isEmpty
            ? l10n.desktopInstitutionPromotionWalletRequiredReason
            : null;
    if (reason != null) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(reason)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }
    final profile = context.read<ProfileProvider>().currentUser;
    final entityId = WalletUtils.coalesce(
      walletAddress: profile?.walletAddress,
      wallet: wallet,
    ).trim();
    if (entityId.isEmpty) return;

    await showPromotionBuilderSheet(
      context: context,
      entityType: PromotionEntityType.institution,
      entityId: entityId,
      entityLabel: profile?.displayName ?? l10n.navigationScreenInstitutionHub,
      loadRequests: false,
    );
  }

  Future<void> _openOwnPromotionRequests() async {
    if (!AppConfig.web3Enabled) return;
    final promotions = context.read<PromotionProvider?>();
    if (promotions?.requestsLoaded != true || promotions!.myRequests.isEmpty) {
      return;
    }
    final membership =
        context.read<AccountVerificationProvider>().selectedMembership;
    if (membership == null || membership.institutionId.isEmpty) return;
    await showPromotionBuilderSheet(
      context: context,
      entityType: PromotionEntityType.institution,
      entityId: membership.institutionId,
      entityLabel: membership.institutionName,
      requestsOnly: true,
      loadRequests: false,
    );
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final verification = context.watch<AccountVerificationProvider>();
    final membership = verification.selectedMembership;
    final profile = context.watch<ProfileProvider>();
    final desktop = KubusGrid.of(context).isDesktop;

    // Nothing of an earlier account may stand under this one.
    final readFor = '${profile.currentUser?.id}|${verification.generation}|'
        '${membership?.institutionId}';
    if (readFor != _readFor) {
      _readFor = readFor;
      _run++;
      _showsRead = false;
      _showsFailed = false;
      _own = const [];
      _ownRead = false;
      _ownFailed = false;
      _venueShows = const [];
      _venueRead = false;
      _venueFailed = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_read()));
    }

    final countedFor = '$readFor|${_wallet(listen: true)}';
    if (membership != null && countedFor != _countedFor) {
      _countedFor = countedFor;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _readStats(forceRefresh: false);
      });
    }

    final member = membership != null;
    final events = AppConfig.isFeatureEnabled('events');
    final exhibitions = AppConfig.isFeatureEnabled('exhibitions');
    final cubes = <KubusCubeItem>[
      if (member) ...[
        if (exhibitions)
          KubusCubeItem.place(
            id: 'hub-exhibitions',
            label: l10n.institutionHubTabExhibitions,
            glyph: KubusGlyph.exhibition,
            onPressed: () => unawaited(_openExhibitions()),
          ),
        KubusCubeItem.place(
          id: 'hub-events',
          label: l10n.hubCubeEvents,
          glyph: KubusGlyph.event,
          onPressed: () => unawaited(_openEvents()),
        ),
        KubusCubeItem.place(
          id: 'hub-reach',
          label: l10n.hubCubeReach,
          glyph: KubusGlyph.chart,
          onPressed: () => unawaited(_openReach()),
        ),
        // On a desktop the boards set this as a link under the stair.
        if (!desktop && (events || exhibitions))
          KubusCubeItem.action(
            id: 'hub-new',
            label: l10n.hubCubeNew,
            glyph: KubusGlyph.add,
            onPressed: () => unawaited(_new()),
          ),
      ],
    ];

    // Built here, not in the LayoutBuilder below: the page listens to what it
    // shows from its own build.
    final (main, lead: mainLead) = _main(verification, membership, profile);

    final identity = _identityOf(verification, membership, profile);

    // Beside the word there is little room on a narrow phone and at large
    // text: there the name stands under the stair, on the full width.
    final media = MediaQuery.of(context);
    final besideWord = (desktop ||
            media.size.width - KubusSpace.s34 - _identityStart >=
                media.textScaler.scale(15) * 8) &&
        _fitsBesideWord(l10n.hubTitle, verification, desktop: desktop);

    return KubusPage(
      title: l10n.hubTitle,
      place: KubusPlace.institution,
      embedded: widget.embedded,
      onRefresh: _refresh,
      actions: _actions(l10n, guest: _isGuest(verification, profile)),
      underHighEnd: besideWord ? identity : null,
      stair: cubes,
      side: [
        if (!besideWord && identity != null)
          Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s34),
            child: identity,
          ),
        if (desktop && member && events)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: HomeLink(
              l10n.hubNewEvent,
              () => unawaited(_newEvent()),
              icon: KubusGlyph.add,
              start: true,
            ),
          ),
      ],
      slivers: [
        SliverToBoxAdapter(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (!member || constraints.maxWidth < _besideFrom) {
                // Rows and sentences keep a reading width on a wide window.
                return Align(
                  alignment: AlignmentDirectional.topStart,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _readingWidth),
                    child: main,
                  ),
                );
              }
              final column = (constraints.maxWidth - KubusSpace.s34) / 2;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: column,
                    // Its first line stands level with the manager's, which
                    // shares its row with a 48 square.
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: math.max(0, (48 - mainLead) / 2),
                      ),
                      child: main,
                    ),
                  ),
                  const SizedBox(width: KubusSpace.s34),
                  SizedBox(
                    width: column,
                    child: EventManager(
                      key: ValueKey<String>('hub-manager-$readFor'),
                      column: true,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _actions(AppLocalizations l10n, {required bool guest}) {
    // Invitations are sent to an account.
    final invites = !guest && AppConfig.isFeatureEnabled('collabInvites');
    final pending =
        invites ? context.watch<CollabProvider?>()?.pendingInviteCount ?? 0 : 0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        HomeSquare(
          KubusGlyph.help,
          l10n.institutionHubHelpTooltip,
          _openHelp,
          key: const ValueKey<String>('hub-help'),
        ),
        if (invites)
          HomeSquare(
            KubusGlyph.invite,
            l10n.institutionHubInvitesTooltip,
            _openInvites,
            key: const ValueKey<String>('hub-invites'),
            unread: pending,
          ),
        HomeSquare(
          KubusGlyph.settings,
          l10n.settingsTitle,
          _openSettings,
          key: const ValueKey<String>('hub-settings'),
        ),
      ],
    );
  }

  /// The institution in the corner of the word: the one the account acts for,
  /// or the one place it is waiting for.
  Widget? _identityOf(
    AccountVerificationProvider verification,
    InstitutionMembership? membership,
    ProfileProvider profile,
  ) {
    final l10n = AppLocalizations.of(context)!;
    if (membership != null) {
      return _identity(
        membership.institutionId,
        membership.institutionName.isEmpty
            ? l10n.profileEditVerifiedInstitutionTitle
            : membership.institutionName,
        l10n.hubApprovedInstitution,
        MediaUrlResolver.resolveDisplayUrl(
          context
              .watch<InstitutionProvider?>()
              ?.getInstitutionById(membership.institutionId)
              ?.logoUrl,
        ),
      );
    }
    if (_isGuest(verification, profile)) return null;
    final open = _openRequests(verification);
    if (open.length != 1) return null;
    return _identity(open.single.id, open.single.name, l10n.hubWaiting, null);
  }

  /// Whether every word [_identityOf] writes stays whole in the corner under
  /// [title] on a desktop. A longer title leaves less room there.
  bool _fitsBesideWord(
    String title,
    AccountVerificationProvider verification, {
    required bool desktop,
  }) {
    // The word may use the gap before the reading text, its corners may not.
    final grid = KubusGrid.of(context);
    final content = MediaQuery.sizeOf(context).width - 2 * KubusSpace.s21;
    final ramp = KubusSquareTitle.rampOf(
      context,
      title,
      slant: KubusSlant.rising,
      room: desktop ? grid.titleWidth : content,
    );
    if (ramp == null) return false;
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final membership = verification.selectedMembership;
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      text: TextSpan(
        children: [
          for (final (text, style) in [
            if (membership != null) ...[
              (membership.institutionName, type.subheading),
              (l10n.hubApprovedInstitution, type.small),
            ] else ...[
              for (final request in _openRequests(verification))
                (request.name, type.subheading),
              (l10n.hubWaiting, type.small),
            ],
          ])
            TextSpan(text: '${text.split(' ').join('\n')}\n', style: style),
        ],
      ),
    )..layout();
    final widest = painter.width;
    painter.dispose();
    if (!desktop) return _identityStart + widest <= content;
    return ramp.end * 0.55 + KubusSpace.s55 + KubusSpace.s13 + widest <=
        grid.span(3);
  }

  Widget _identity(String id, String name, String standing, String? logo) {
    final type = KubusFamilyType.of(context);
    // A place without a picture of its own has its default one everywhere.
    final portrait = DefaultPortrait(
      subjectId: id,
      isInstitution: true,
      size: KubusSpace.s55,
    );
    return MergeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: KubusSpace.s55,
            child: logo == null || logo.isEmpty
                ? portrait
                : KubusCachedImage(
                    imageUrl: logo,
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                    placeholderBuilder: (_) => portrait,
                    errorBuilder: (_, __, ___) => portrait,
                  ),
          ),
          const SizedBox(width: KubusSpace.s13),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: type.subheading),
                Text(standing, style: type.small),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static bool _isGuest(
    AccountVerificationProvider verification,
    ProfileProvider profile,
  ) =>
      // The requests stay for an account whose standing was read for it.
      profile.isGuest && verification.load == AccountVerificationLoad.signedOut;

  /// The requests an editor has not decided yet. Only a request for a new
  /// page can be withdrawn.
  List<({String id, String name, String? withdrawId})> _openRequests(
    AccountVerificationProvider verification,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return [
      for (final request in verification.presenceRequests)
        if (request.isOpen)
          (id: request.id, name: request.name, withdrawId: request.id),
      for (final claim in verification.claims)
        if (claim.isOpen)
          (
            id: claim.institutionId,
            name: claim.institutionName ?? l10n.verificationRequestKindClaim,
            withdrawId: null,
          ),
    ];
  }

  Future<void> _find() async {
    final verification = context.read<AccountVerificationProvider>();
    if (await showInstitutionDirectorySheet(context)) {
      await verification.refresh();
    }
  }

  Future<void> _ask() async {
    final verification = context.read<AccountVerificationProvider>();
    if (await showInstitutionPresenceRequestSheet(context)) {
      await verification.refresh();
    }
  }

  Future<void> _withdraw(String requestId) async {
    // A second tap would be refused and reported as a failure.
    if (!_withdrawing.add(requestId)) return;
    final l10n = AppLocalizations.of(context)!;
    try {
      await context.read<AccountVerificationProvider>().withdrawPresenceRequest(
            requestId,
          );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.verificationSubmitFailed)),
        tone: KubusSnackBarTone.warning,
      );
    } finally {
      _withdrawing.remove(requestId);
    }
  }

  /// The page's own column, and how high its first line is.
  (Widget, {double lead}) _main(
    AccountVerificationProvider verification,
    InstitutionMembership? membership,
    ProfileProvider profile,
  ) {
    final groups = <Widget>[
      if (membership != null) ...[
        if (verification.memberships.length > 1) const _Selector(),
      ] else
        _standing(verification, profile),
    ];
    final programme =
        membership == null ? null : _onNow(membership.institutionId);
    final numbers = membership == null ? null : _numbers();
    final rowsLead = groups.isEmpty && programme == null;
    final heading = KubusFamilyType.of(context).subheading;
    final lead = groups.isNotEmpty || rowsLead
        ? 48.0
        : programme is Column
            ? MediaQuery.textScalerOf(context).scale(heading.fontSize!) *
                heading.height!
            : 40.0;
    groups.addAll([
      if (programme != null) programme,
      // Markers and notifications belong to an account.
      if (membership != null || !_isGuest(verification, profile))
        _rows(membership, leads: rowsLead),
      if (numbers != null) numbers,
    ]);
    return (
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: KubusSpace.s34,
        children: groups,
      ),
      lead: lead,
    );
  }

  /// The page of an account that is not a member of an institution.
  Widget _standing(
    AccountVerificationProvider verification,
    ProfileProvider profile,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    if (verification.isLoading || profile.isAccountArriving) {
      return const Align(
        alignment: AlignmentDirectional.centerStart,
        child: InlineLoading(width: 40, height: 40),
      );
    }
    if (profile.isAccountUnread) {
      return _Failed(onRetry: profile.readAccountAgain);
    }
    final guest = _isGuest(verification, profile);
    // A failed read denies nothing.
    if (!guest && verification.isUnavailable) {
      return _Failed(onRetry: () => unawaited(verification.refresh()));
    }
    final open = guest
        ? const <({String id, String name, String? withdrawId})>[]
        : _openRequests(verification);
    final canAct = verification.isReady && verification.institutionsAvailable;

    Widget start(Widget child) =>
        Align(alignment: AlignmentDirectional.centerStart, child: child);
    Widget withdraw(String id, String name) => start(
          HomeLink(
            l10n.hubWithdraw,
            () => unawaited(_withdraw(id)),
            key: ValueKey<String>('hub-withdraw-$id'),
            semanticLabel: '${l10n.hubWithdraw}, $name',
            start: true,
          ),
        );
    Widget request(String name, String standing, [Widget? after]) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(name, style: type.rowTitle),
            Text(standing, style: type.small),
            if (after != null) after,
          ],
        );

    String? refusal(String status) => switch (status) {
          'rejected' => l10n.verificationRequestStatusRejected,
          'revoked' => l10n.verificationRequestStatusRevoked,
          _ => null,
        };
    final refused = <Widget>[
      for (final asked in verification.presenceRequests)
        if (refusal(asked.status) case final standing?)
          request(
            asked.name,
            standing,
            asked.decisionReason == null
                ? null
                : Text(asked.decisionReason!, style: type.body),
          ),
      for (final claim in verification.claims)
        if (refusal(claim.status) case final standing?)
          request(
            claim.institutionName ?? l10n.verificationRequestKindClaim,
            standing,
          ),
    ];
    // Read, and the server takes no requests: the invitation offers nothing.
    final closed =
        !guest && verification.isReady && !verification.institutionsAvailable;

    final groups = <Widget>[
      if (verification.legacyRoleWithoutMembership)
        Text(l10n.verificationInstitutionLegacyNotice, style: type.body),
      if (open.isEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(l10n.hubOpenTitle, style: type.subheading),
            ),
            const SizedBox(height: KubusSpace.s8),
            Text(
              closed ? l10n.institutionClaimUnavailableToast : l10n.hubOpenText,
              style: type.body,
            ),
            if (guest) ...[
              const SizedBox(height: KubusSpace.s21),
              start(
                _InkAction(
                  l10n.commonSignIn,
                  () => unawaited(
                    signInForPlace(context, KubusPlace.institution),
                  ),
                ),
              ),
            ] else if (canAct) ...[
              const SizedBox(height: KubusSpace.s21),
              start(
                _InkAction(
                  l10n.hubFindPlace,
                  () => unawaited(_find()),
                  key: const ValueKey<String>('verification-claim-action'),
                ),
              ),
              const SizedBox(height: KubusSpace.s8),
              start(
                HomeLink(
                  l10n.hubAskPage,
                  () => unawaited(_ask()),
                  key: const ValueKey<String>('verification-request-action'),
                  start: true,
                ),
              ),
              const SizedBox(height: KubusSpace.s8),
              Text(
                l10n.hubEditorChecks,
                style: type.small.copyWith(
                  color: KubusFamilyColors.of(context).secondary,
                ),
              ),
            ],
          ],
        )
      else
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: KubusSpace.s21,
          children: [
            // With several requests no one place stands in the corner of the
            // word to name the state, so a sentence does.
            if (open.length > 1)
              Text(
                '${l10n.hubRequestsWaiting} ${l10n.hubEditorChecks}',
                style: type.body,
              )
            else
              Text(l10n.hubEditorChecks, style: type.body),
            // One request stands in the corner of the word.
            if (open.length > 1)
              for (final asked in open)
                request(
                  asked.name,
                  l10n.hubWaiting,
                  asked.withdrawId == null
                      ? null
                      : withdraw(asked.withdrawId!, asked.name),
                )
            else if (open.single.withdrawId != null)
              withdraw(open.single.withdrawId!, open.single.name),
          ],
        ),
      ...refused,
      if (open.isNotEmpty && canAct)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HomeRow(
              HomeEntry(
                l10n.hubFindPlace,
                () => unawaited(_find()),
                glyph: KubusGlyph.search,
              ),
              key: const ValueKey<String>('verification-claim-action'),
              arrow: true,
            ),
            HomeRow(
              HomeEntry(
                l10n.hubAskPage,
                () => unawaited(_ask()),
                glyph: KubusGlyph.add,
              ),
              key: const ValueKey<String>('verification-request-action'),
              arrow: true,
            ),
          ],
        ),
    ];
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _readingWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: KubusSpace.s34,
          children: groups,
        ),
      ),
    );
  }

  Widget _rows(InstitutionMembership? membership, {bool leads = false}) {
    final l10n = AppLocalizations.of(context)!;
    final markers = context.watch<MarkerManagementProvider?>();
    final count = markers == null ||
            !markers.initialized ||
            markers.isLoading ||
            markers.error != null
        ? 0
        : markers.markers.length;
    final unread = context.watch<NotificationProvider?>()?.unreadCount ?? 0;
    final name = membership?.institutionName ?? '';
    // A failed or refused read of the policy offers nothing.
    final promotions = context.watch<PromotionProvider?>();
    final promotionsOpen = promotions?.isOpen == true;
    final offered = promotions != null &&
        promotionsOpen &&
        (promotions.config.fiatEnabled || promotions.config.kub8Enabled);
    final canPromote = AppConfig.web3Enabled &&
        offered &&
        membership != null &&
        membership.canAdminister;
    final hasOwnPromotionRequests = AppConfig.web3Enabled &&
        !promotionsOpen &&
        promotions?.requestsLoaded == true &&
        promotions!.myRequests.isNotEmpty;
    final entries = <HomeEntry>[
      if (AppConfig.markerWritesEnabled)
        HomeEntry(
          l10n.hubMarkers,
          () => unawaited(
            CreatorShellNavigation.openManageMarkersWorkspace(context),
          ),
          id: 'hub-markers',
          glyph: KubusGlyph.map,
          detail: count > 0 ? '$count' : null,
        ),
      if (canPromote || hasOwnPromotionRequests)
        HomeEntry(
          canPromote
              ? name.isEmpty
                  ? l10n.desktopInstitutionPromoteProfileTitle
                  : l10n.hubPromote(name)
              : l10n.verificationInstitutionRequestsTitle,
          () =>
              unawaited(canPromote ? _promote() : _openOwnPromotionRequests()),
          id: 'hub-promote',
          glyph: canPromote ? KubusGlyph.announce : KubusGlyph.document,
        ),
      HomeEntry(
        l10n.commonNotifications,
        () => openHomeUpdates(context),
        id: 'hub-notifications',
        glyph: KubusGlyph.bell,
        detail: unread > 0 ? l10n.hubNewCount(unread) : null,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, entry) in entries.indexed)
          HomeRow(entry, arrow: true, height: leads && index == 0 ? 48 : 56),
      ],
    );
  }

  /// What runs today: the programme of this institution, and the member's own
  /// that is not recorded at another one. A show without a recorded place that
  /// somebody else owns is left out: an invitation may come from any house.
  /// Null when there is nothing to say: no heading stands over nothing.
  Widget? _onNow(String institutionId) {
    final l10n = AppLocalizations.of(context)!;
    // Switched off, events are neither read nor shown.
    final events = AppConfig.isFeatureEnabled('events')
        ? context.watch<EventsProvider?>()
        : null;
    final shows = context.watch<ExhibitionsProvider?>();
    final exhibitions = AppConfig.isFeatureEnabled('exhibitions');
    final programme = events?.institutionProgramme(institutionId);
    final now = DateTime.now();
    bool here(String? id) =>
        id == null || id.isEmpty || id.toLowerCase() == institutionId;

    final openShows = <(Exhibition, DateTime)>[
      if (exhibitions && _showsRead && shows != null)
        for (final show in shows.myCurrentExhibitions)
          if (show.isPublished &&
              here(show.venueInstitutionId) &&
              ((show.venueInstitutionId ?? '').isNotEmpty ||
                  show.myRole == 'owner'))
            if (_lastDayIfRunning(
              show.startSchedule,
              show.endSchedule,
              show.startScheduleLocation,
              show.endScheduleLocation,
              now,
              // The exhibition form takes days and stores their midnight.
              midnightIsDay: show.endPrecision == null,
            )
                case final last?)
              (show, last),
    ];
    final listed = {for (final (show, _) in openShows) show.id};
    final openVenueShows = <(PublicVenueItemProjection, DateTime)>[
      if (exhibitions)
        for (final show in _venueShows)
          if (!listed.contains(show.id))
            if (_lastDayIfRunning(
              _schedule(show.startsOn, show.startsAt),
              _schedule(show.endsOn, show.endsAt),
              EventScheduleTime.location(show.timeZone),
              EventScheduleTime.location(show.timeZone),
              now,
            )
                case final last?)
              (show, last),
    ];
    final candidates = <String, KubusEvent>{
      for (final event in programme?.events ?? const <KubusEvent>[])
        event.id: event,
      if (events != null)
        for (final read in _own)
          if (!events.isEventConfirmedAbsent(read.id))
            if (events.eventById(read.id) ?? read case final event
                when event.isPublished &&
                    here(event.venue?.id) &&
                    here(event.locationProvenance?.institutionId))
              event.id: event,
    };
    final openEvents = <(KubusEvent, DateTime)>[
      for (final event in candidates.values)
        if (event.scheduleStatus != 'cancelled')
          if (_lastDayIfRunning(
            event.startSchedule,
            event.endSchedule,
            event.scheduleLocation,
            event.scheduleLocation,
            now,
          )
              case final last?)
            (event, last),
    ];

    final failed = _showsFailed ||
        _venueFailed ||
        _ownFailed ||
        programme?.state == ProgrammeLoadState.failed;
    final loading =
        exhibitions && shows != null && (!_showsRead || !_venueRead) ||
            events != null &&
                (!_ownRead ||
                    programme == null ||
                    programme.state == ProgrammeLoadState.loading);
    if (openShows.isEmpty &&
        openVenueShows.isEmpty &&
        openEvents.isEmpty &&
        !failed) {
      if (!loading) return null;
      return const Align(
        alignment: AlignmentDirectional.centerStart,
        child: InlineLoading(width: 40, height: 40),
      );
    }

    final locale = l10n.localeName;
    final rows = <Widget>[
      for (final (show, last) in openShows)
        _ProgrammeRow(
          key: ValueKey<String>('hub-show-${show.id}'),
          kind: KubusEntityKind.exhibition,
          recordId: show.id,
          coverUrl: show.coverUrl,
          meta: show.artworkIds.isEmpty
              ? l10n.commonExhibition
              : l10n.hubExhibitionWorks(show.artworkIds.length),
          title: show.title,
          until: l10n.hubUntil(KubusDateFormat.dMMM(locale).format(last)),
          onPressed: () => unawaited(
            CreatorShellNavigation.openExhibitionDetailWorkspace(
              context,
              exhibitionId: show.id,
              initialExhibition: show,
              titleOverride: show.title,
            ),
          ),
        ),
      for (final (show, last) in openVenueShows)
        _ProgrammeRow(
          key: ValueKey<String>('hub-show-${show.id}'),
          kind: KubusEntityKind.exhibition,
          recordId: show.id,
          coverUrl: null,
          meta: l10n.commonExhibition,
          title: show.title,
          until: l10n.hubUntil(KubusDateFormat.dMMM(locale).format(last)),
          onPressed: () => unawaited(
            CreatorShellNavigation.openExhibitionDetailWorkspace(
              context,
              exhibitionId: show.id,
              titleOverride: show.title,
            ),
          ),
        ),
      for (final (event, last) in openEvents)
        _ProgrammeRow(
          key: ValueKey<String>('hub-event-${event.id}'),
          kind: KubusEntityKind.event,
          recordId: event.id,
          coverUrl: event.coverUrl,
          meta: _eventTime(context, event, locale, now),
          spokenKind: l10n.commonEvent,
          title: event.title,
          until: last.isAfter(_civilDay(now))
              ? l10n.hubUntil(KubusDateFormat.dMMM(locale).format(last))
              : null,
          onPressed: () => unawaited(
            CreatorShellNavigation.openEventDetailWorkspace(
              context,
              eventId: event.id,
              initialEvent: event,
            ),
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: KubusSpace.s13,
      children: [
        _Heading(l10n.homeBoardNow),
        ...rows,
        if (failed) _Failed(onRetry: _reload),
      ],
    );
  }

  /// The calendar day of [time], free of any zone.
  static DateTime _civilDay(DateTime time) =>
      DateTime.utc(time.year, time.month, time.day);

  /// The last day of what is running at [now], or null when it is not. A start
  /// or end without a time counts as its whole day, read in the record's zone
  /// where it has one.
  static DateTime? _lastDayIfRunning(
    EventScheduleTime? start,
    EventScheduleTime? end,
    tz.Location? startZone,
    tz.Location? endZone,
    DateTime now, {
    bool midnightIsDay = false,
  }) {
    if (start == null || end == null) return null;
    bool dayOnly(EventScheduleTime time) =>
        !time.hasTime || midnightIsDay && time.value == _civilDay(time.value);
    DateTime wall(tz.Location? zone) =>
        zone == null ? now : tz.TZDateTime.from(now, zone);
    // Negative before [time], by its day or by its clock.
    bool before(EventScheduleTime time, tz.Location? zone) {
      final instant =
          time.isInstant || zone != null ? time.resolve(zone) : null;
      if (instant != null) return now.isBefore(instant);
      final here = wall(zone);
      return DateTime.utc(
        here.year,
        here.month,
        here.day,
        here.hour,
        here.minute,
      ).isBefore(time.value);
    }

    final started = dayOnly(start)
        ? !_civilDay(start.value).isAfter(_civilDay(wall(startZone)))
        : !before(start, startZone);
    if (!started) return null;
    if (dayOnly(end)) {
      final last = _civilDay(end.value);
      return last.isBefore(_civilDay(wall(endZone))) ? null : last;
    }
    return before(end, endZone) ? _civilDay(end.forDisplay(endZone)) : null;
  }

  /// The venue read names a day, or an instant.
  static EventScheduleTime? _schedule(DateTime? day, DateTime? instant) =>
      day != null
          ? EventScheduleTime.parse(
              day.toIso8601String().split('T').first,
              hasTime: false,
            )
          : EventScheduleTime.parse(instant);

  static String _eventTime(
      BuildContext context, KubusEvent event, String locale, DateTime now) {
    final start = event.startWall;
    if (start == null) return '';
    // A day of another month says which one.
    final day = (start.year == now.year && start.month == now.month
            // In Slovene a day alone carries its dot.
            ? DateFormat(locale.startsWith('sl') ? 'E, d.' : 'E d', locale)
            : KubusDateFormat.eDMMM(locale))
        .format(start);
    return event.startSchedule!.hasTime
        ? '$day · ${KubusDateFormat.wallClock(context, start)}'
        : day;
  }

  /// The programme counters of the account's wallet. Unknown is left out.
  Widget? _numbers() {
    final l10n = AppLocalizations.of(context)!;
    final stats = context.watch<StatsProvider?>();
    final wallet = _wallet(listen: true);
    if (stats == null || wallet.isEmpty) return null;
    final snapshot = stats.getSnapshot(
      entityType: 'user',
      entityId: wallet,
      metrics: institutionDashboardMetrics,
      scope: 'public',
    );
    if (snapshot == null) {
      final error = stats.snapshotError(
        entityType: 'user',
        entityId: wallet,
        metrics: institutionDashboardMetrics,
        scope: 'public',
      );
      return error == null
          ? null
          : _Failed(onRetry: () => _readStats(forceRefresh: true));
    }
    final type = KubusFamilyType.of(context);
    final figures = <(String, String)>[
      ('eventsHosted', l10n.userProfileAchievementCategoryEvents),
      ('visitorsReceived', l10n.institutionStatProgrammeViews),
      ('exhibitionArtworks', l10n.desktopArtistStudioStatArtworks),
    ].where((figure) => snapshot.counters[figure.$1] != null);
    if (figures.isEmpty) return null;
    return Wrap(
      spacing: KubusSpace.s34,
      runSpacing: KubusSpace.s13,
      children: [
        for (final (key, label) in figures)
          MergeSemantics(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  NumberFormat.decimalPattern(
                    l10n.localeName,
                  ).format(snapshot.counters[key]),
                  style: type.numeral,
                ),
                Text(label, style: type.small),
              ],
            ),
          ),
      ],
    );
  }
}

/// The institution the account acts for.
class _Selector extends StatelessWidget {
  const _Selector();

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _readingWidth),
          child: const InstitutionSelector(),
        ),
      );
}

/// The page's one ink action. Words on two lines keep their air above and
/// below them.
class _InkAction extends StatelessWidget {
  const _InkAction(this.label, this.onPressed, {super.key});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return KubusPressable(
      label: label,
      onPressed: onPressed,
      child: ColoredBox(
        color: colors.ink,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: KubusSpace.s21,
              vertical: KubusSpace.s8,
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                style: KubusFamilyType.of(
                  context,
                ).control.copyWith(color: colors.ground),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(text, style: KubusFamilyType.of(context).subheading),
      );
}

/// A read that failed, with its one Retry.
class _Failed extends StatelessWidget {
  const _Failed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      liveRegion: true,
      child: Wrap(
        spacing: KubusSpace.s13,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(l10n.hubLoadFailed, style: KubusFamilyType.of(context).body),
          HomeLink(l10n.commonRetry, onRetry, start: true),
        ],
      ),
    );
  }
}

class _ProgrammeRow extends StatelessWidget {
  const _ProgrammeRow({
    super.key,
    required this.kind,
    required this.recordId,
    required this.coverUrl,
    required this.meta,
    required this.title,
    required this.onPressed,
    this.spokenKind,
    this.until,
  });

  static const double _picture = 77;

  final KubusEntityKind kind;
  final String recordId;
  final String? coverUrl;
  final String meta;

  /// The kind, where [meta] does not name it: seen as the coloured square.
  final String? spokenKind;
  final String title;
  final String? until;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final large = MediaQuery.textScalerOf(context).scale(15) > 20;
    return KubusPressable(
      label: [
        if (spokenKind != null) spokenKind,
        meta,
        title,
        if (until != null) until,
      ].join(', '),
      onPressed: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _picture),
        child: Row(
          children: [
            SizedBox.square(
              dimension: _picture,
              child: HomePhoto(
                coverUrl,
                programme: kind == KubusEntityKind.event
                    ? ProgrammeCoverKind.event
                    : ProgrammeCoverKind.exhibition,
                recordId: recordId,
              ),
            ),
            const SizedBox(width: KubusSpace.s13),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(
                            top:
                                KubusKindSquare.topBeside(context, type.small)),
                        child: KubusKindSquare(kind: kind),
                      ),
                      const SizedBox(width: KubusSpace.s8),
                      Expanded(child: Text(meta, style: type.small)),
                    ],
                  ),
                  Text(title, style: type.rowTitle),
                  if (large && until != null) Text(until!, style: type.small),
                ],
              ),
            ),
            if (!large && until != null) ...[
              const SizedBox(width: KubusSpace.s13),
              Text(until!, style: type.small),
            ],
          ],
        ),
      ),
    );
  }
}
