import 'dart:async';
import 'dart:math' as math;

import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'package:flutter/material.dart';
import '../../../widgets/common/kubus_family_brand.dart';
import '../../../widgets/profile/profile_cover_field.dart';
import '../../../widgets/profile/profile_owner_roles.dart';
import '../../../widgets/profile/profile_owner_identity.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/common/kubus_account_watch.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../utils/profile_data_key.dart';
import '../../../utils/wallet_utils.dart';
import 'package:provider/provider.dart';
import '../../../l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../providers/themeprovider.dart';
import '../../../providers/web3provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/attestation_provider.dart';
import '../../../utils/artwork_author_key.dart';
import '../../../providers/saved_items_provider.dart';
import '../../../providers/account_verification_provider.dart';
import '../../../providers/task_provider.dart';
import '../../../providers/artwork_provider.dart';
import '../../../providers/stats_provider.dart';
import '../../../providers/community_interactions_provider.dart';
import '../../../services/backend_api_service.dart';
import '../../../services/profile_package_service.dart';
import '../../../services/account_identity.dart';
import '../../../services/share/share_service.dart';
import '../../../services/share/share_types.dart';
import '../../../utils/artwork_navigation.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../../utils/profile_showcase_normalizer.dart';
import '../../../community/community_interactions.dart';
import '../../web3/achievements/achievements_page.dart';
import '../desktop_settings_screen.dart';
import '../../activity/saved_items_screen.dart';
import '../../community/post_detail_screen.dart';
import '../../community/profile_posts_screen.dart';
import 'desktop_profile_edit_screen.dart';
import '../../../widgets/avatar_widget.dart';
import '../../../widgets/user_activity_status_line.dart';
import '../../../utils/restoring_scroll_controller.dart';
import '../../community/profile_screen_methods.dart';
import '../../../widgets/email_verification_status_badge.dart';
import '../../../widgets/profile/profile_account_rows.dart';
import '../../../widgets/common/kubus_sheet.dart';
import '../../../widgets/profile/profile_achievements_preview_section.dart';
import '../../../widgets/profile/profile_badges_verification_section.dart';
import '../../../widgets/profile/profile_page_body.dart';
import '../../../widgets/profile/profile_opening.dart';
import '../../../widgets/profile/profile_desktop_board.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/profile/family_page_measure.dart';
import '../../../widgets/states/kubus_product_states.dart';
import '../components/desktop_widgets.dart';
import '../desktop_shell.dart';
import '../../art/collection_detail_screen.dart';
import '../../collab/invites_inbox_screen.dart';
import '../../activity/view_history_screen.dart';
import '../../support_center_screen.dart';
import '../../../config/config.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../activity/advanced_analytics_screen.dart';
import '../../../widgets/profile/profile_posts_preview_section.dart';
import '../../../widgets/community/community_post_media_carousel.dart';
import '../../../widgets/glass_components.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../widgets/kubus_snackbar.dart';
import '../../../widgets/common/kubus_offset_block.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/navigation/kubus_rail_ground.dart';
import 'desktop_user_profile_screen.dart' as desktop_public;

/// The owner's desktop profile on the shared family page grid.
class ProfileScreen extends StatefulWidget
    with
        DesktopPageHead
    // The cover runs under the menu to the window's edge.
    implements
        KubusIslandAware {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileBody extends StatelessWidget with DesktopPageHead {
  const _ProfileBody({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

class _ProfileScreenState extends State<ProfileScreen> {
  final GlobalKey _figuresKey = GlobalKey(debugLabel: 'desktop owner figures');
  final _scrollController = RestoringScrollController('own-profile');
  Future<List<CommunityPost>>? _postsFuture;
  String _postsScope = '';
  int _postsReadCount = 0;
  bool _postsReadSucceeded = false;
  bool _didScheduleDataFetch = false;
  bool _artistDataRequested = false;
  bool _artistDataLoading = false;
  bool _artistDataLoaded = false;
  List<Map<String, dynamic>> _artistArtworks = [];
  int? _artistAuthoredTotal;
  List<Map<String, dynamic>> _artistDocumentedArtworks = [];
  int? _artistDocumentedTotal;
  List<Map<String, dynamic>> _artistCollections = [];
  List<Map<String, dynamic>> _artistEvents = [];
  bool _artistAuthorshipUnavailable = false;
  bool _artistDocumentedUnavailable = false;
  bool _artistCollectionsUnavailable = false;
  bool _artistEventsUnavailable = false;
  bool _artistProfileHydrationStarted = false;
  int _artistDataGeneration = 0;
  String _artistDataIdentity = '';
  bool _showActivityStatus = true;

  /// Captured in `didChangeDependencies` so `dispose` never has to look the
  /// provider up through a deactivated `BuildContext`.
  ProfileProvider? _listenedProfileProvider;
  bool _didScheduleAchievementHydration = false;

  @override
  void initState() {
    super.initState();
    _loadPrivacySettings();
    final artworkProvider = context.read<ArtworkProvider>();
    Future.microtask(() {
      try {
        artworkProvider.ensureHistoryLoaded();
      } catch (_) {}
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    if (_listenedProfileProvider != profileProvider) {
      _listenedProfileProvider
          ?.removeListener(_handleProfilePreferencesChanged);
      profileProvider.addListener(_handleProfilePreferencesChanged);
      _listenedProfileProvider = profileProvider;
    }
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    _handleAccountIdentityChanged();
    if (!_didScheduleDataFetch) {
      _didScheduleDataFetch = true;
      _postsScope = _currentPostsScope;
      _postsFuture = _loadUserPosts()..ignore();
      try {
        Future(() async {
          try {
            await profileProvider.refreshStats(forceRefresh: true);
          } catch (e) {
            AppConfig.debugPrint('ProfileScreen: refreshStats failed: $e');
          }
        });
      } catch (_) {}
    }
    if (!_didScheduleAchievementHydration) {
      _didScheduleAchievementHydration = true;
      final taskProvider = context.read<TaskProvider>();
      if (taskProvider.achievementHydrationStatus ==
          AchievementHydrationStatus.idle) {
        Future.microtask(() async {
          try {
            await taskProvider.refreshAchievementsForCurrentUser();
          } catch (e) {
            AppConfig.debugPrint(
                'DesktopProfileScreen: achievements hydration failed: $e');
          }
        });
      }
    }
    _maybeLoadArtistData();
  }

  @override
  void dispose() {
    // Use the reference captured in didChangeDependencies: looking a provider
    // up through `context` here would query a deactivated element.
    _scrollController.dispose();
    _listenedProfileProvider?.removeListener(_handleProfilePreferencesChanged);
    _listenedProfileProvider = null;
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    super.dispose();
  }

  void _handleAccountIdentityChanged() {
    _reloadPostsIfIdentityChanged();
    final identity = AccountIdentity.accountKey;
    if (identity == _artistDataIdentity) return;
    _artistDataIdentity = identity;
    _artistDataGeneration++;
    final profileProvider = _listenedProfileProvider;
    final profileConfirmed =
        profileProvider != null && profileProvider.isSignedIn;
    _artistProfileHydrationStarted =
        !profileConfirmed && (profileProvider?.isLoading ?? false);
    if (!mounted) return;
    setState(() {
      _artistDataRequested = false;
      _artistDataLoading = !profileConfirmed;
      _artistDataLoaded = false;
      _artistArtworks = [];
      _artistAuthoredTotal = null;
      _artistDocumentedArtworks = [];
      _artistDocumentedTotal = null;
      _artistCollections = [];
      _artistEvents = [];
      _artistAuthorshipUnavailable = false;
      _artistDocumentedUnavailable = false;
      _artistCollectionsUnavailable = false;
      _artistEventsUnavailable = false;
    });
  }

  @override
  Widget build(BuildContext context) => GalleryHostScope(
        type: GalleryHostType.profile,
        hostId: context.watch<ProfileProvider>().currentUser?.id,
        builder: _buildProfileWithGallery,
      );

  /// No profile of this account is held: it is being read, or the read failed.
  /// Nothing of a former account is painted in either case.
  Widget _buildAbsentProfile(ProfileProvider provider) {
    final l10n = AppLocalizations.of(context)!;
    final failed = provider.currentUser == null &&
        !provider.isLoading &&
        !provider.isAccountProfileHydrationPending &&
        provider.error != null;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Padding(
        padding: EdgeInsets.only(
          left: KubusIslandScope.maybeOf(context)?.uprightInset ?? 0,
        ),
        child: failed
            ? KubusStateView.reading(
                kind: KubusFailureKind.unknown,
                title: l10n.stateReadFailedTitle,
                onRetry: () => unawaited(
                  provider.loadAuthenticatedProfile().catchError((Object _) {}),
                ),
              )
            : KubusPageLoading(label: l10n.commonLoading),
      ),
    );
  }

  Widget _buildProfileWithGallery(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final profileProvider = Provider.of<ProfileProvider>(context);
    final verification = Provider.of<AccountVerificationProvider>(context);
    final hosted = DesktopPagePresentation.maybeOf(context) != null;
    final isEmbeddedSubScreen =
        !hosted && (DesktopShellScope.of(context)?.canPop ?? false);
    if (!profileProvider.isSignedIn || profileProvider.currentUser == null) {
      final absent = _buildAbsentProfile(profileProvider);
      if (!isEmbeddedSubScreen) return absent;
      return DesktopSubScreen(
        title: AppLocalizations.of(context)!.commonYou,
        child: _ProfileBody(child: absent),
      );
    }

    final (:isArtist, :isInstitution) =
        ownerProfileRoles(profileProvider.currentUser, verification);
    final page = FamilyPageMeasure(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: CommunityMediaViewport(
          child: ContentRise(
            child: KubusStatusGround(
              child: RefreshIndicator(
                onRefresh: _handleRefresh,
                color: KubusColorRoles.of(context).active,
                child: SingleChildScrollView(
                  key: const ValueKey<String>('own-profile'),
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: LayoutBuilder(builder: (context, constraints) {
                    final useDesktopBoard = constraints.maxWidth >= 1024;
                    return Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: useDesktopBoard ? double.infinity : 534,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildOwnerHead(
                              themeProvider,
                              profileProvider,
                              isArtist,
                              isInstitution,
                              useDesktopBoard: useDesktopBoard,
                            ),
                            if (!useDesktopBoard)
                              _buildOwnerPhoneSections(
                                themeProvider: themeProvider,
                                isArtist: isArtist,
                                isInstitution: isInstitution,
                              ),
                            const SizedBox(height: KubusSpace.s55),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (isEmbeddedSubScreen) {
      return DesktopSubScreen(
        title: AppLocalizations.of(context)!.commonYou,
        actions: null,
        child: _ProfileBody(child: page),
      );
    }
    return page;
  }

  /// [ProfileSection.ownerTools]: the account part, after the public-facing
  /// sections, as one clearly separate block.
  List<Widget> _ownerTools({bool includeTopSpacing = true}) {
    return [
      if (includeTopSpacing) const SizedBox(height: KubusSpace.s89),
      ProfileAccountPart(
        onSaved: () => _navigateToSavedItems(
          showClearAll: context.read<SavedItemsProvider>().totalSavedCount > 0,
        ),
        onHistory: () =>
            _openDesktopShellAwareScreen(const ViewHistoryScreen()),
        onFigures: _openFiguresList,
        onHelp: () => _openDesktopShellAwareScreen(const SupportCenterScreen()),
      ),
    ];
  }

  void _openFigures() {
    final wallet =
        (context.read<ProfileProvider>().currentUser?.walletAddress ?? '')
            .trim();
    if (AppConfig.isFeatureEnabled('analytics') && wallet.isNotEmpty) {
      _openAnalyticsDialog(wallet);
    } else {
      _showFigures();
    }
  }

  /// The account's own numbers, with the way to the full figures.
  void _openFiguresList() {
    if (!context.read<StatsProvider>().analyticsEnabled) {
      _openFigures();
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    unawaited(
      showKubusSheet<void>(
        context: context,
        title: ProfileOpeningText.figures(context),
        builder: (sheetContext) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPerformanceStatsSection(),
            if (AppConfig.isFeatureEnabled('analytics') &&
                (context.read<ProfileProvider>().currentUser?.walletAddress ??
                        '')
                    .trim()
                    .isNotEmpty)
              HomeLink(
                l10n.profileFiguresAll,
                () {
                  Navigator.of(sheetContext).pop();
                  _openFigures();
                },
                start: true,
              ),
          ],
        ),
      ),
    );
  }

  /// Owner utility actions use the same canonical square controls as the
  /// public profile and the community overlay, so all five profile surfaces
  /// share one action vocabulary, hit area and focus treatment.
  Widget _buildUtilityActions({required bool onCover}) {
    final l10n = AppLocalizations.of(context)!;
    final squares = <Widget>[
      HomeSquare(KubusGlyph.share, l10n.commonShare, _shareProfile),
      HomeSquare(
        KubusGlyph.invite,
        l10n.profileInvitesTooltip,
        () {
          final shellScope = DesktopShellScope.of(context);
          if (shellScope != null) {
            shellScope.pushSubScreen(
              title: l10n.profileInvitesTooltip,
              child: const InvitesInboxScreen(embedded: true),
            );
            return;
          }
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const InvitesInboxScreen()),
          );
        },
      ),
      HomeSquare(
        KubusGlyph.chart,
        ProfileOpeningText.figures(context),
        _openFigures,
      ),
      HomeSquare(
        KubusGlyph.settings,
        l10n.navigationScreenSettings,
        () {
          final shellScope = DesktopShellScope.of(context);
          if (shellScope != null) {
            shellScope.pushScreen(
              const DesktopSettingsScreen(embeddedInShell: true),
            );
            return;
          }
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const DesktopSettingsScreen(),
            ),
          );
        },
      ),
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < squares.length; index++) ...[
          if (index > 0)
            SizedBox(width: onCover ? KubusSpace.s21 : KubusSpace.s8),
          if (onCover)
            KubusOffsetBlock(child: squares[index])
          else
            squares[index],
        ],
      ],
    );
  }

  void _navigateToSavedItems({required bool showClearAll}) {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      final actions = <Widget>[];
      if (showClearAll) {
        final l10n = AppLocalizations.of(context)!;
        actions.add(
          HomeLink(
            l10n.savedItemsClearAllTooltip,
            () => showSavedItemsClearAllDialog(context),
            destructive: true,
            start: true,
          ),
        );
      }

      shellScope.pushSubScreen(
        title: AppLocalizations.of(context)!.profileMenuSavedItemsTitle,
        actions: actions.isEmpty ? null : actions,
        child: const SavedItemsScreen(embedded: true),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const SavedItemsScreen(),
      ),
    );
  }

  void _openAnalyticsDialog(String wallet) {
    final l10n = AppLocalizations.of(context)!;
    showKubusDialog<void>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return KubusAlertDialog(
          backgroundColor: scheme.surface,
          title: Text(
            l10n.navigationScreenAnalytics,
            style: KubusTypography.inter(fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.desktopProfileAnalyticsDialogIntro,
                style: KubusFamilyType.of(dialogContext).small,
              ),
              const SizedBox(height: KubusSpace.s21),
              HomeLink(
                l10n.profileAnalyticsProfileTitle,
                () {
                  Navigator.pop(dialogContext);
                  _openDesktopShellAwareScreen(
                    AdvancedAnalyticsScreen(
                      statType: '',
                      walletAddress: wallet,
                      initialContext: AnalyticsExperienceContext.profile,
                      contexts: const <AnalyticsExperienceContext>[
                        AnalyticsExperienceContext.profile,
                        AnalyticsExperienceContext.community,
                      ],
                    ),
                  );
                },
                icon: KubusGlyph.profile,
                start: true,
              ),
              Text(
                l10n.desktopProfileAnalyticsProfileSubtitle,
                style: KubusFamilyType.of(dialogContext).small,
              ),
              const SizedBox(height: KubusSpace.s13),
              HomeLink(
                l10n.profileAnalyticsCommunityTitle,
                () {
                  Navigator.pop(dialogContext);
                  _openDesktopShellAwareScreen(
                    AdvancedAnalyticsScreen(
                      statType: '',
                      walletAddress: wallet,
                      initialContext: AnalyticsExperienceContext.community,
                      contexts: const <AnalyticsExperienceContext>[
                        AnalyticsExperienceContext.profile,
                        AnalyticsExperienceContext.community,
                      ],
                    ),
                  );
                },
                icon: KubusGlyph.community,
                start: true,
              ),
              Text(
                l10n.desktopProfileAnalyticsCommunitySubtitle,
                style: KubusFamilyType.of(dialogContext).small,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l10n.commonClose),
            ),
          ],
        );
      },
    );
  }

  /// The owner's identity is the public hero and practice block, so "My
  /// profile" is the same profile implementation as the viewed one; only the
  /// actions differ (editing and the owner's utilities).
  Widget _buildOwnerHead(
    ThemeProvider themeProvider,
    ProfileProvider profileProvider,
    bool isArtist,
    bool isInstitution, {
    required bool useDesktopBoard,
  }) {
    final user = profileProvider.currentUser;
    final web3Provider = Provider.of<Web3Provider?>(context);
    final l10n = AppLocalizations.of(context)!;
    final media = ProfileCover.owner(
      user,
      isArtist: isArtist,
      isInstitution: isInstitution,
    );
    final wallet = user?.walletAddress ?? '';
    final displayName =
        user?.displayName ?? user?.username ?? l10n.profilePersonaArtEnthusiast;
    return ProfileOpening(
      desktop: useDesktopBoard,
      coverImageUrl: media.imageUrl,
      figuresKey: _figuresKey,
      portraitBuilder: (side, {required onCover}) => AvatarWidget(
        subjectId: media.subjectId,
        isInstitution: isInstitution,
        wallet: wallet,
        displayName: user?.displayName,
        avatarUrl: user?.avatar,
        radius: side / 2,
        margin: onCover ? 2 : 0,
        borderWidth: 0,
        borderColor: Colors.transparent,
        enableProfileNavigation: false,
        showStatusIndicator: _showActivityStatus,
      ),
      identity: ProfileOpeningIdentity(
        name: displayName,
        handle: user?.username,
        roles: <String>[
          if (isInstitution) l10n.peopleRoleInstitution,
          if (isArtist) l10n.peopleRoleArtist,
        ],
        joinedDate: user?.createdAt.toIso8601String(),
        verified: user?.artistInfo?.verified ?? false,
      ),
      word: ProfileOpeningText.you(context),
      actions: ProfileOwnerPrimaryActions(
        editLabel: l10n.settingsEditProfileTileTitle,
        publicViewLabel: ProfileOpeningText.publicView(context),
        onEdit: _editProfile,
        onPublicView: _openPublicPreview,
      ),
      tools: ({required onCover}) => _buildUtilityActions(onCover: onCover),
      addCover: HomeLink(
        ProfileOpeningText.addCover(context),
        _editProfile,
        start: true,
      ),
      bio: ProfileOwnerPracticeBlock(
        bio: user?.bio ?? '',
        fieldOfWork: user?.artistInfo?.specialty ?? const <String>[],
        yearsActive: user?.artistInfo?.yearsActive ?? 0,
        emptyBioTitle: l10n.profileNoBioYetTitle,
        socialLinks: user?.social.isNotEmpty == true
            ? _buildSocialLinks(user!.social)
            : null,
        status: [
          const EmailVerificationStatusBadge(
              padding: ProfileOwnerPracticeBlock.statusGap),
          UserActivityStatusLine(
            padding: ProfileOwnerPracticeBlock.statusGap,
            walletAddress: wallet,
            textAlign: TextAlign.start,
            textStyle: KubusFamilyType.of(context).small,
          ),
          if (AppConfig.enableWeb3 &&
              (web3Provider?.hasWalletIdentity ?? false))
            Text(
              web3Provider!.formatAddress(web3Provider.walletAddress),
              style: KubusFamilyType.of(context).small,
            ),
        ],
      ),
      figures: _buildOwnerStatistics(
        profileProvider,
        includeWorks: isArtist || !isInstitution,
        desktop: useDesktopBoard,
      ),
      below: useDesktopBoard
          ? (context, overhang) => FutureBuilder<List<CommunityPost>>(
                future: _postsFuture ?? _loadUserPosts(),
                builder: (context, postsSnapshot) => _buildBoardSections(
                  themeProvider: themeProvider,
                  isArtist: isArtist,
                  isInstitution: isInstitution,
                  overhang: overhang,
                  postsSnapshot: postsSnapshot,
                ),
              )
          : null,
    );
  }

  /// Own desktop and visitor profiles use the same measured two-column board.
  Widget _buildBoardSections({
    required ThemeProvider themeProvider,
    required bool isArtist,
    required bool isInstitution,
    required double overhang,
    required AsyncSnapshot<List<CommunityPost>> postsSnapshot,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final successfulEmptyPosts =
        postsSnapshot.connectionState == ConnectionState.done &&
            postsSnapshot.hasData &&
            postsSnapshot.data!.isEmpty &&
            !postsSnapshot.hasError;
    final loadingRelations = _artistDataLoading && !_artistDataLoaded;
    final documentedIsVisible = _artistDocumentedArtworks.isNotEmpty ||
        _artistDocumentedUnavailable ||
        loadingRelations;
    final authoredIsVisible = _artistArtworks.isNotEmpty ||
        _artistAuthorshipUnavailable ||
        loadingRelations;
    final collectionsAreVisible = _artistCollections.isNotEmpty ||
        _artistCollectionsUnavailable ||
        loadingRelations;
    final eventsAreVisible = (isArtist || isInstitution) &&
        (_artistEvents.isNotEmpty ||
            _artistEventsUnavailable ||
            loadingRelations);
    final hasWorks = _artistArtworks.isNotEmpty ||
        _artistAuthorshipUnavailable ||
        ((isArtist || isInstitution) && loadingRelations);
    final showAchievements =
        context.watch<ProfileProvider>().preferences.showAchievements;
    final showAttestations = ProfileBadgesVerificationSection.isVisible(
      context.watch<AttestationProvider>(),
    );
    final showRecognition = showAchievements || showAttestations;
    final works = (isArtist || authoredIsVisible)
        ? _buildArtistPortfolioSection(showHeading: false)
        : null;
    final listParts = _buildOwnerLists(
      isArtist: isArtist,
      isInstitution: isInstitution,
      documentedIsVisible: documentedIsVisible,
      collectionsAreVisible: collectionsAreVisible,
      eventsAreVisible: eventsAreVisible,
    );
    final lists = listParts.isEmpty
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < listParts.length; index++) ...[
                if (index > 0) const SizedBox(height: KubusSpace.s55),
                listParts[index],
              ],
            ],
          );
    final badges = !showRecognition
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showAchievements) _buildAchievementsSection(),
              if (showAchievements && showAttestations)
                const SizedBox(height: KubusSpace.s13),
              if (showAttestations) _buildBadgesVerificationSection(),
            ],
          );
    return ProfileDesktopBoard(
      overhang: overhang,
      hasWorks: hasWorks,
      works: works,
      posts: successfulEmptyPosts
          ? null
          : _buildPostsSection(
              themeProvider,
              desktop: true,
              showHeading: false,
            ),
      emptyPosts: successfulEmptyPosts
          ? ProfilePostsPreviewBlock(
              posts: const <CommunityPost>[],
              isLoading: false,
              error: null,
              totalCount: 0,
              emptyText: l10n.profileNoPostsYetDescription,
              accentColor: themeProvider.accentColor,
              onRetry: () async => setState(() {
                _postsFuture = _loadUserPosts()..ignore();
              }),
              onOpenPost: (post) =>
                  _openDesktopShellAwareScreen(PostDetailScreen(post: post)),
              onViewAll: () {},
              desktop: true,
              showHeading: false,
            )
          : null,
      lists: lists,
      badges: badges,
      account: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _ownerTools(includeTopSpacing: false),
      ),
    );
  }

  List<Widget> _buildOwnerLists({
    required bool isArtist,
    required bool isInstitution,
    required bool documentedIsVisible,
    required bool collectionsAreVisible,
    required bool eventsAreVisible,
  }) {
    final parts = <Widget>[];
    if (documentedIsVisible) parts.add(_buildArtistDocumentedSection());
    if (collectionsAreVisible) {
      if (isArtist) {
        parts.add(_buildArtistCollectionsSection());
      } else if (isInstitution) {
        parts.add(_buildInstitutionCollectionsSection());
      } else {
        parts.add(
          _buildOwnerCollectionsSection(
            title: AppLocalizations.of(context)!.userProfileCollectionsTitle,
            showViewAll: true,
          ),
        );
      }
    }
    if (eventsAreVisible) {
      parts.add(
        isInstitution
            ? _buildInstitutionEventsSection()
            : _buildArtistEventsSection(),
      );
    }
    return parts;
  }

  Widget _buildOwnerPhoneSections({
    required ThemeProvider themeProvider,
    required bool isArtist,
    required bool isInstitution,
  }) {
    final loadingRelations = _artistDataLoading && !_artistDataLoaded;
    final documentedIsVisible = _artistDocumentedArtworks.isNotEmpty ||
        _artistDocumentedUnavailable ||
        loadingRelations;
    final authoredIsVisible = _artistArtworks.isNotEmpty ||
        _artistAuthorshipUnavailable ||
        ((isArtist || isInstitution) && loadingRelations);
    final collectionsAreVisible = _artistCollections.isNotEmpty ||
        _artistCollectionsUnavailable ||
        loadingRelations;
    final eventsAreVisible = (isArtist || isInstitution) &&
        (_artistEvents.isNotEmpty ||
            _artistEventsUnavailable ||
            loadingRelations);
    final showAchievements =
        context.watch<ProfileProvider>().preferences.showAchievements;
    final showAttestations = ProfileBadgesVerificationSection.isVisible(
      context.watch<AttestationProvider>(),
    );
    // A part that shows nothing takes no distance either.
    final work = authoredIsVisible ? _buildArtistPortfolioSection() : null;
    final listParts = _buildOwnerLists(
      isArtist: isArtist,
      isInstitution: isInstitution,
      documentedIsVisible: documentedIsVisible,
      collectionsAreVisible: collectionsAreVisible,
      eventsAreVisible: eventsAreVisible,
    );
    final posts = _buildPostsSection(
      themeProvider,
      desktop: false,
      showHeading: true,
    );
    final badges = <Widget>[
      if (showAchievements) _buildAchievementsSection(),
      if (showAttestations) ...[
        if (showAchievements) const SizedBox(height: KubusSpace.s13),
        _buildBadgesVerificationSection(),
      ],
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final contentWidth = math.max(0.0, constraints.maxWidth - 2 * 21);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (work != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 21),
                child: work,
              ),
              const SizedBox(height: KubusSpace.s55),
            ],
            for (var index = 0; index < listParts.length; index++) ...[
              if (index > 0) const SizedBox(height: KubusSpace.s55),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 21),
                child: listParts[index],
              ),
            ],
            if (work != null || listParts.isNotEmpty)
              const SizedBox(height: KubusSpace.s55),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 21),
              child: ProfilePostsReach(width: contentWidth, child: posts),
            ),
            if (badges.isNotEmpty) ...[
              const SizedBox(height: KubusSpace.s55),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 21),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: badges,
                ),
              ),
            ],
            const SizedBox(height: KubusSpace.s34),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 21),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _ownerTools(includeTopSpacing: false),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOwnerStatistics(
    ProfileProvider profileProvider, {
    required bool includeWorks,
    required bool desktop,
  }) {
    final profile = profileProvider.currentUser;
    final wallet = (profile?.walletAddress ?? '').trim();
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: wallet,
      accountId: profile?.accountId,
      profileId: profile?.id,
    );
    return ProfileOwnerStatistics(
      desktop: desktop,
      includeWorks: includeWorks,
      postsCount: _postsReadSucceeded
          ? ownerPostsTotal(_postsReadCount, profileProvider.knownPostsCount,
              complete: _postsReadCount < ownerPostsPageSize)
          : profileProvider.knownPostsCount,
      followersCount: profileProvider.knownFollowersCount,
      followingCount: profileProvider.knownFollowingCount,
      worksCount: _knownOwnerArtworkCount(profileProvider, wallet),
      collectionsCount: profileProvider.knownCollectionsCount,
      // The server finds both lists by wallet only: for an account without one
      // they would open empty beside a figure that says otherwise.
      onFollowers: wallet.isEmpty
          ? null
          : () => ProfileScreenMethods.showFollowers(
                context,
                walletAddress: wallet,
              ),
      onFollowing: wallet.isEmpty
          ? null
          : () => ProfileScreenMethods.showFollowing(
                context,
                walletAddress: wallet,
              ),
      onWorks: authorKey == null
          ? null
          : () => ProfileScreenMethods.showArtworks(
                context,
                authorKey: authorKey,
              ),
      onCollections: () => ProfileScreenMethods.showCollections(context),
    );
  }

  Widget _buildArtistPortfolioSection({bool showHeading = true}) {
    final l10n = AppLocalizations.of(context)!;
    final isLoading = _artistDataLoading && !_artistDataLoaded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProfileArtworkWallSection(
          title: l10n.exhibitionCreatorWorksStep,
          items: _artistArtworks,
          slantedTitle: true,
          showHeading: showHeading,
          isLoading: isLoading,
          loadFailed: _artistAuthorshipUnavailable,
          onRetry: _artistDataLoading
              ? null
              : () => _maybeLoadArtistData(force: true),
          onOpen: (id) => openArtwork(context, id, source: 'desktop_profile'),
        ),
      ],
    );
  }

  Widget _buildArtistDocumentedSection() {
    final l10n = AppLocalizations.of(context)!;
    final user = context.read<ProfileProvider>().currentUser;
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: user?.walletAddress,
      accountId: user?.accountId,
      profileId: user?.id,
    );
    return ProfileArtworkWallSection(
      title: l10n.profilePublicArtAddedTitle,
      items: _artistDocumentedArtworks,
      totalCount: _artistDocumentedTotal,
      slantedTitle: false,
      isLoading: _artistDataLoading && !_artistDataLoaded,
      loadFailed: _artistDocumentedUnavailable,
      onRetry:
          _artistDataLoading ? null : () => _maybeLoadArtistData(force: true),
      onViewAll: authorKey == null
          ? null
          : () => ProfileScreenMethods.showDocumentedArtworks(
                context,
                profileKey: authorKey.wallet ??
                    authorKey.profileId ??
                    authorKey.accountId!,
                knownTotal: _artistDocumentedTotal,
                asOwner: true,
              ),
      onOpen: (id) => openArtwork(context, id, source: 'desktop_profile'),
    );
  }

  Widget _buildOwnerCollectionsSection({
    required String title,
    bool showViewAll = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final rows = <Widget>[];
    for (final data in _artistCollections) {
      final collection = ProfileCollectionShowcaseData.fromMap(
        data,
        fallbackTitle: l10n.userProfileCollectionFallbackTitle,
      );
      rows.add(
        ProfileCollectionRelationRow(
          title: collection.title,
          count: collection.artworkCount,
          recordId: collection.coverRecordId,
          imageUrl: collection.imageUrl,
          onOpen: collection.id == null || collection.id!.isEmpty
              ? null
              : () => _openDesktopShellAwareScreen(
                    CollectionDetailScreen(collectionId: collection.id!),
                  ),
        ),
      );
    }
    return ProfileRelationSection(
      title: title,
      rows: rows,
      isLoading: _artistDataLoading && !_artistDataLoaded,
      loadFailed: _artistCollectionsUnavailable,
      onRetry:
          _artistDataLoading ? null : () => _maybeLoadArtistData(force: true),
      onViewAll: showViewAll
          ? () => ProfileScreenMethods.showCollections(context)
          : null,
    );
  }

  Widget _buildOwnerEventsSection({required String title}) {
    final l10n = AppLocalizations.of(context)!;
    final rows = <Widget>[];
    for (final data in _artistEvents) {
      final event = ProfileEventShowcaseData.fromMap(
        data,
        fallbackTitle: l10n.userProfileEventFallbackTitle,
        fallbackLocation: '',
      );
      final id = event.id;
      if (id == null || id.isEmpty) continue;
      final location = event.location?.trim();
      rows.add(
        ProfileEventRelationRow(
          title: event.title,
          dateLabel: event.startWall == null
              ? null
              : profileEventDayLabel(
                  event.startWall!,
                  Localizations.localeOf(context).toLanguageTag(),
                ),
          location: location == null || location.isEmpty ? null : location,
          recordId: id,
          imageUrl: event.imageUrl,
          onOpen: () => unawaited(
            CreatorShellNavigation.openEventDetailWorkspace(
              context,
              eventId: id,
              titleOverride: event.title,
            ),
          ),
        ),
      );
    }
    return ProfileRelationSection(
      title: title,
      rows: rows,
      isLoading: _artistDataLoading && !_artistDataLoaded,
      loadFailed: _artistEventsUnavailable,
      onRetry:
          _artistDataLoading ? null : () => _maybeLoadArtistData(force: true),
    );
  }

  Widget _buildArtistCollectionsSection() => _buildOwnerCollectionsSection(
        title: AppLocalizations.of(context)!.userProfileCollectionsTitle,
        showViewAll: true,
      );

  Widget _buildArtistEventsSection() => _buildOwnerEventsSection(
        title: AppLocalizations.of(context)!.desktopProfileEventsTitle,
      );

  Widget _buildInstitutionEventsSection() => _buildOwnerEventsSection(
        title: AppLocalizations.of(context)!
            .desktopProfileInstitutionProgramsTitle,
      );

  Widget _buildInstitutionCollectionsSection() => _buildOwnerCollectionsSection(
        title: AppLocalizations.of(context)!
            .desktopProfilePermanentCollectionTitle,
        showViewAll: true,
      );

  Widget _buildPerformanceStatsSection() {
    return Consumer3<ProfileProvider, ArtworkProvider, StatsProvider>(
      builder: (context, profileProvider, artworkProvider, statsProvider, _) {
        if (!statsProvider.analyticsEnabled) return const SizedBox.shrink();
        final l10n = AppLocalizations.of(context)!;
        final wallet =
            (profileProvider.currentUser?.walletAddress ?? '').trim();
        const publicMetrics = <String>[
          'artworks',
          'nftsMinted',
          'publicStreetArtAdded',
        ];
        const privateMetrics = <String>['artworksDiscovered'];
        const authorshipMetrics = <String>[
          'authoredArtworks',
          'documentedArtworks',
        ];
        if (wallet.isNotEmpty) {
          statsProvider.ensureSnapshot(
            entityType: 'user',
            entityId: wallet,
            metrics: publicMetrics,
            scope: 'public',
          );
          statsProvider.ensureSnapshot(
            entityType: 'user',
            entityId: wallet,
            metrics: privateMetrics,
            scope: 'private',
          );
          statsProvider.ensureSnapshot(
            entityType: 'user',
            entityId: wallet,
            metrics: authorshipMetrics,
            scope: 'public',
          );
        }
        final publicSnapshot = wallet.isEmpty
            ? null
            : statsProvider.getSnapshot(
                entityType: 'user',
                entityId: wallet,
                metrics: publicMetrics,
                scope: 'public',
              );
        final privateSnapshot = wallet.isEmpty
            ? null
            : statsProvider.getSnapshot(
                entityType: 'user',
                entityId: wallet,
                metrics: privateMetrics,
                scope: 'private',
              );
        final authorshipSnapshot = wallet.isEmpty
            ? null
            : statsProvider.getSnapshot(
                entityType: 'user',
                entityId: wallet,
                metrics: authorshipMetrics,
                scope: 'public',
              );
        final publicCounters =
            publicSnapshot?.counters ?? const <String, int>{};
        final privateCounters =
            privateSnapshot?.counters ?? const <String, int>{};
        final authorshipCounters =
            authorshipSnapshot?.counters ?? const <String, int>{};
        final created = authorshipCounters['authoredArtworks'] ??
            publicCounters['artworks'] ??
            _walletlessAuthoredCount(wallet);
        final discoveries = privateCounters['artworksDiscovered'];
        final owned = publicCounters['nftsMinted'];
        final publicArt = authorshipCounters['documentedArtworks'] ??
            publicCounters['publicStreetArtAdded'];
        final items = <ProfileOwnerMetric>[
          if (artworkProvider.historyLoaded)
            ProfileOwnerMetric(
              label: l10n.profilePerformanceArtworksViewedTitle,
              value: artworkProvider.viewHistoryEntries.length,
            ),
          if (discoveries != null)
            ProfileOwnerMetric(
              label: l10n.profilePerformanceDiscoveriesTitle,
              value: discoveries,
            ),
          if (created != null)
            ProfileOwnerMetric(
              label: l10n.desktopProfilePerformanceCreatedTitle,
              value: created,
            ),
          if (AppConfig.allowsDestination('editions') && owned != null)
            ProfileOwnerMetric(
              label: l10n.desktopProfilePerformanceNftsOwnedTitle,
              value: owned,
            ),
          if (publicArt != null)
            ProfileOwnerMetric(
              label: l10n.profilePerformancePublicStreetArtAddedTitle,
              value: publicArt,
            ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DesktopSectionHeader(title: l10n.profilePerformanceSectionTitle),
            const SizedBox(height: KubusSpace.s13),
            if (items.isEmpty)
              KubusFamilyBrandText(
                l10n.homeNoStatsAvailableDescription,
                style: KubusFamilyType.of(context).small,
              )
            else
              ProfileOwnerPerformance(items: items),
          ],
        );
      },
    );
  }

  Widget _buildBadgesVerificationSection() {
    final l10n = AppLocalizations.of(context)!;
    return ProfileBadgesVerificationSection(
      title: l10n.profileBadgesVerificationTitle,
      compact: true,
    );
  }

  Widget _buildAchievementsSection() {
    return ProfileAchievementsPreviewSection(
      mode: ProfileAchievementsPreviewMode.ownProfile,
      compact: true,
      onViewAll: () {
        final shellScope = DesktopShellScope.of(context);
        if (shellScope != null) {
          shellScope.pushScreen(const AchievementsPage());
          return;
        }
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AchievementsPage()),
        );
      },
    );
  }

  Widget _buildPostsSection(
    ThemeProvider themeProvider, {
    bool desktop = true,
    bool showHeading = true,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final profile = context.read<ProfileProvider>();
    return FutureBuilder<List<CommunityPost>>(
      future: _postsFuture ?? _loadUserPosts(),
      builder: (context, snapshot) {
        final posts = snapshot.data ?? const <CommunityPost>[];
        return ProfilePostsPreviewBlock(
          desktop: desktop,
          showHeading: showHeading,
          posts: posts,
          isLoading: snapshot.connectionState == ConnectionState.waiting &&
              posts.isEmpty,
          error: snapshot.hasError ? l10n.commonDidNotLoad : null,
          totalCount: ownerPostsTotal(posts.length, profile.knownPostsCount,
              complete: posts.length < ownerPostsPageSize),
          emptyText: l10n.profileNoPostsYetDescription,
          accentColor: themeProvider.accentColor,
          onRetry: () async => setState(() {
            _postsFuture = _loadUserPosts()..ignore();
          }),
          onOpenPost: (post) =>
              _openDesktopShellAwareScreen(PostDetailScreen(post: post)),
          onViewAll: () {
            final user = profile.currentUser;
            final hosted = DesktopShellScope.of(context) != null;
            final screen = ProfilePostsScreen(
              userId: user?.accountId ?? user?.walletAddress ?? '',
              username: user?.username,
              displayName: user?.displayName,
              embedded: hosted,
            );
            _openDesktopShellAwareScreen(
              hosted
                  ? DesktopSubScreen(
                      title: l10n.userProfilePostsTitle,
                      child: screen,
                    )
                  : screen,
            );
          },
        );
      },
    );
  }

  // Helper methods
  Future<void> _handleRefresh() async {
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final taskProvider = context.read<TaskProvider>();
    final sameAccount = kubusSameAccount(context);
    // The account's own wallet, never one left on the device by another.
    final wallet = AppConfig.web3Enabled
        ? (profileProvider.currentUser?.walletAddress ?? '').trim()
        : '';

    if (!mounted) return;
    setState(() {
      _postsFuture = _loadUserPosts()..ignore();
      _artistDataRequested = false;
      _artistDataLoaded = false;
    });

    try {
      await _postsFuture;
    } catch (_) {}

    await _maybeLoadArtistData(force: true);
    try {
      await taskProvider.refreshAchievementsForCurrentUser();
    } catch (e) {
      AppConfig.debugPrint(
          'DesktopProfileScreen: achievements refresh failed: $e');
    }

    // Somebody else may have come in meanwhile.
    if (!mounted || !sameAccount()) return;
    if (wallet.isNotEmpty) {
      try {
        await profileProvider.loadProfile(wallet);
      } catch (_) {}
    } else if (profileProvider.isSignedIn) {
      try {
        await profileProvider.loadAuthenticatedProfile();
      } catch (_) {}
    }
  }

  String get _currentPostsAccountId =>
      _listenedProfileProvider?.currentUser?.accountId?.trim() ?? '';

  String get _currentPostsScope {
    final user = _listenedProfileProvider?.currentUser;
    return '${AccountIdentity.accountKey}|${user?.accountId ?? ''}|'
        '${user?.id ?? ''}|${user?.walletAddress ?? ''}';
  }

  void _reloadPostsIfIdentityChanged() {
    if (!mounted || !_didScheduleDataFetch) return;
    final scope = _currentPostsScope;
    if (_postsScope == scope) return;
    setState(() {
      _postsScope = scope;
      _postsReadCount = 0;
      _postsReadSucceeded = false;
      _postsFuture = _loadUserPosts()..ignore();
    });
  }

  // A failed read is shown where the posts stand; while another account loads
  // nothing shows them, and then nobody hears it ([Future.ignore]).
  Future<List<CommunityPost>> _loadUserPosts() async {
    final api = BackendApiService();
    // The account's own wallet, never one left on the device by another. An
    // account without one has its posts under its account id.
    final wallet = AppConfig.web3Enabled
        ? (_listenedProfileProvider?.currentUser?.walletAddress ?? '').trim()
        : '';
    final accountId = wallet.isEmpty ? _currentPostsAccountId : '';
    final scope = _currentPostsScope;
    final epoch = api.authSessionEpoch;
    bool isCurrentAccount() =>
        epoch == api.authSessionEpoch && scope == _currentPostsScope;
    if (!mounted || (wallet.isEmpty && accountId.isEmpty)) return [];
    try {
      final savedItemsProvider = context.read<SavedItemsProvider>();
      final posts = wallet.isNotEmpty
          ? await api.getCommunityPosts(
              page: 1, limit: 50, authorWallet: wallet)
          : await CommunityService.loadAccountPosts(accountId);
      if (!mounted || !isCurrentAccount()) return [];
      await CommunityService.loadSavedInteractions(
        posts,
        savedItemsProvider: savedItemsProvider,
        isCurrentAccount: wallet.isNotEmpty ? null : isCurrentAccount,
      );
      if (!mounted || !isCurrentAccount()) return [];
      context
          .read<CommunityInteractionsProvider>()
          .hydratePostsFromServer(posts);
      if (mounted && isCurrentAccount()) {
        setState(() {
          _postsReadCount = posts.length;
          _postsReadSucceeded = true;
        });
      }
      return posts;
    } catch (e) {
      if (!mounted || !isCurrentAccount()) return [];
      debugPrint('Error loading user posts: $e');
      rethrow;
    }
  }

  /// Authored-works count for an account without a wallet (no wallet-keyed
  /// stats snapshot exists), or null when the account has a wallet or the
  /// count is not known yet.
  int? _walletlessAuthoredCount(String? wallet) {
    if ((wallet ?? '').trim().isNotEmpty) return null;
    return ownerAuthoredWorksCount(
      serverTotal: _artistAuthoredTotal,
      loadedCount: _artistArtworks.length,
    );
  }

  int? _knownOwnerArtworkCount(
    ProfileProvider profileProvider,
    String? wallet,
  ) {
    final walletlessCount = _walletlessAuthoredCount(wallet);
    if (walletlessCount != null) return walletlessCount;
    final profileCount = profileProvider.knownWorksCount;
    if (profileCount != null && profileCount >= 0) return profileCount;
    final serverTotal = _artistAuthoredTotal;
    if (serverTotal != null && serverTotal >= 0) return serverTotal;
    return null;
  }

  Future<void> _maybeLoadArtistData({bool force = false}) async {
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    if (!profileProvider.isSignedIn) return;
    // Profile/account id first; wallet only as a legacy fallback.
    final wallet = profileArtistDataKey(profileProvider.currentUser);
    final eventsKey = profileEventsMatchKey(profileProvider.currentUser);
    final legacyWallet = profileLegacyWalletKey(profileProvider.currentUser);
    if (wallet.isEmpty) return;

    final verification =
        Provider.of<AccountVerificationProvider>(context, listen: false);
    final (:isArtist, :isInstitution) =
        ownerProfileRoles(profileProvider.currentUser, verification);
    if (_artistDataLoading && !force) return;
    if (_artistDataRequested && !force) return;

    _artistDataRequested = true;
    final generation = _artistDataGeneration;
    final identity = AccountIdentity.accountKey;
    await _loadArtistData(
      wallet,
      eventsKey: eventsKey,
      legacyWallet: legacyWallet,
      linkedWallet: profileProvider.currentUser?.walletAddress ?? '',
      authorProfileId: profileProvider.currentUser?.id,
      hostAccountId: profileProvider.currentUser?.accountId,
      generation: generation,
      identity: identity,
      loadEvents: isArtist || isInstitution,
    );
  }

  Future<void> _loadArtistData(String walletAddress,
      {required String eventsKey,
      String legacyWallet = '',
      String linkedWallet = '',
      String? authorProfileId,
      String? hostAccountId,
      required int generation,
      required String identity,
      bool loadEvents = true}) async {
    if (!mounted) return;
    setState(() => _artistDataLoading = true);

    ProfileArtworkSections? sections;
    try {
      final api = BackendApiService();
      try {
        sections = await ProfilePackageService.loadProfileArtworkSections(
          walletAddress,
          limit: 6,
          asOwner: context.read<ProfileProvider>().preferences.isPrivate,
          authorProfileId: authorProfileId,
          legacyWalletAddress:
              linkedWallet.isNotEmpty ? linkedWallet : legacyWallet,
        );
      } catch (_) {
        if (!_isArtistDataCurrent(generation, identity)) return;
        _artistAuthorshipUnavailable = true;
      }
      if (!_isArtistDataCurrent(generation, identity)) return;
      setState(() {
        if (sections != null) {
          if (!sections.authoredUnavailable) {
            _artistArtworks = sections.authored;
            _artistAuthoredTotal = sections.authoredTotal;
          }
          if (!sections.documentedUnavailable) {
            _artistDocumentedArtworks = sections.documented;
            _artistDocumentedTotal = sections.documentedTotal;
          }
        }
        _artistDataLoaded = true;
        _artistAuthorshipUnavailable =
            sections == null || sections.authoredUnavailable;
        _artistDocumentedUnavailable =
            sections == null || sections.documentedUnavailable;
      });
      try {
        final collections = await api.getCollectionsForProfile(
          walletAddress: walletAddress,
          legacyWalletAddress: legacyWallet,
          limit: 6,
        );
        if (!_isArtistDataCurrent(generation, identity)) return;
        setState(() {
          _artistCollections = collections;
          _artistCollectionsUnavailable = false;
        });
      } catch (e) {
        debugPrint('Error loading artist collections: $e');
        if (_isArtistDataCurrent(generation, identity)) {
          setState(() => _artistCollectionsUnavailable = true);
        }
      }
      if (loadEvents) {
        try {
          final hostUserId = profileEventHostUserId(hostAccountId);
          final eventsResponse = await api.listEventsForProfile(
            limit: 100,
            hostUserId: hostUserId,
          );
          if (!_isArtistDataCurrent(generation, identity)) return;
          final filteredEvents = profileEventShowcase(
            eventsResponse,
            walletAddress: eventsKey,
            hostUserId: hostUserId,
          );
          setState(() {
            _artistEvents = filteredEvents;
            _artistEventsUnavailable = false;
          });
        } catch (e) {
          debugPrint('Error loading artist events: $e');
          if (_isArtistDataCurrent(generation, identity)) {
            setState(() => _artistEventsUnavailable = true);
          }
        }
      }
    } catch (e) {
      debugPrint('Error loading artist data: $e');
      if (_isArtistDataCurrent(generation, identity)) {
        setState(() {
          _artistAuthorshipUnavailable =
              sections == null || sections.authoredUnavailable;
          _artistDocumentedUnavailable =
              sections == null || sections.documentedUnavailable;
        });
      }
    } finally {
      if (_isArtistDataCurrent(generation, identity)) {
        setState(() => _artistDataLoading = false);
      }
    }
  }

  bool _isArtistDataCurrent(int generation, String identity) =>
      mounted &&
      generation == _artistDataGeneration &&
      identity == AccountIdentity.accountKey;

  Future<void> _loadPrivacySettings() async {
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    try {
      final prefsModel = profileProvider.preferences;
      setState(() => _showActivityStatus = prefsModel.showActivityStatus);
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      setState(() =>
          _showActivityStatus = prefs.getBool('show_activity_status') ?? true);
    }
  }

  Future<void> _refreshProfileAfterEdit() async {
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final web3Provider = Provider.of<Web3Provider?>(context, listen: false);
    final wallet = (web3Provider?.walletAddress ?? '').trim();
    final hasWallet =
        (web3Provider?.hasWalletIdentity ?? false) && wallet.isNotEmpty;
    // A wallet is optional: an email/Google account reloads by its session.
    if (!hasWallet && !profileProvider.isSignedIn) {
      return;
    }

    try {
      if (hasWallet) {
        await profileProvider.loadProfile(wallet);
      } else {
        await profileProvider.loadAuthenticatedProfile();
      }
    } catch (e) {
      debugPrint(
          'DesktopProfileScreen._refreshProfileAfterEdit loadProfile failed: $e');
    }

    if (!mounted) return;
    setState(() {
      _artistDataRequested = false;
      _artistDataLoaded = false;
    });

    try {
      await _maybeLoadArtistData(force: true);
    } catch (e) {
      debugPrint(
          'DesktopProfileScreen._refreshProfileAfterEdit artist reload failed: $e');
    }
  }

  void _editProfile() async {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(
        ProfileEditScreen(onSaved: _refreshProfileAfterEdit),
      );
      return;
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileEditScreen()),
    );

    if (result == true && mounted) {
      await _refreshProfileAfterEdit();
    }
  }

  void _showFigures() {
    final target = _figuresKey.currentContext;
    if (target == null) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    unawaited(
      Scrollable.ensureVisible(
        target,
        alignment: 0.5,
        duration:
            reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
      ),
    );
  }

  void _openPublicPreview() {
    final profile = context.read<ProfileProvider>().currentUser;
    if (profile == null) return;
    final targetId = profile.publicProfileLookupId;
    if (targetId.isEmpty) return;
    final preview = desktop_public.UserProfileScreen(
      userId: targetId,
      username: profile.username,
      publicPreview: true,
    );
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(preview);
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => preview),
    );
  }

  void _handleProfilePreferencesChanged() {
    if (!mounted) return;
    _reloadPostsIfIdentityChanged();
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final nextShowStatus = profileProvider.preferences.showActivityStatus;
    if (nextShowStatus != _showActivityStatus) {
      setState(() => _showActivityStatus = nextShowStatus);
    }
    if (profileProvider.isSignedIn) {
      _artistProfileHydrationStarted = false;
      if (_artistDataLoading && !_artistDataRequested) {
        setState(() => _artistDataLoading = false);
      }
      _maybeLoadArtistData();
    } else if (AccountIdentity.accountKey.isNotEmpty) {
      if (profileProvider.isLoading) {
        _artistProfileHydrationStarted = true;
      } else if (_artistProfileHydrationStarted) {
        _artistProfileHydrationStarted = false;
        setState(() {
          _artistDataLoading = false;
          _artistDataLoaded = true;
          _artistAuthorshipUnavailable = true;
        });
      }
    }
  }

  void _shareProfile() {
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final wallet = (profileProvider.currentUser?.walletAddress ?? '').trim();
    final profile = profileProvider.currentUser;
    final profileId = (profile?.id ?? '').trim();
    if (wallet.isEmpty && !WalletUtils.isAccountUuid(profileId)) return;
    ShareService().showShareSheet(
      context,
      target: ShareTarget.profile(
        walletAddress: wallet.isEmpty ? null : wallet,
        profileId: WalletUtils.isAccountUuid(profileId) ? profileId : null,
        title: profile?.displayName ?? profile?.username,
      ),
      sourceScreen: 'desktop_profile',
    );
  }

  void _openDesktopShellAwareScreen(Widget screen) {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(screen);
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  Widget _buildSocialLinks(Map<String, String> social) {
    final links = <Widget>[];

    if (social['twitter']?.isNotEmpty == true) {
      final handle = social['twitter']!.trim().replaceFirst('@', '');
      links.add(
        HomeLink(
          'x.com/$handle',
          () => _openSocialUrl('https://x.com/$handle'),
          start: true,
        ),
      );
    }
    if (social['instagram']?.isNotEmpty == true) {
      final handle = social['instagram']!.trim().replaceFirst('@', '');
      links.add(
        HomeLink(
          'instagram.com/$handle',
          () => _openSocialUrl('https://instagram.com/$handle'),
          start: true,
        ),
      );
    }
    if (social['website']?.isNotEmpty == true) {
      final website = social['website'] ?? '';
      if (website.isNotEmpty) {
        final hasScheme =
            website.startsWith('http://') || website.startsWith('https://');
        final url = hasScheme ? website : 'https://$website';
        final displayUrl = website
            .replaceAll(RegExp(r'^https?://'), '')
            .replaceAll(RegExp(r'/$'), '');
        links.add(
          HomeLink(displayUrl, () => _openSocialUrl(url), start: true),
        );
      }
    }

    if (links.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: KubusSpace.s21,
      runSpacing: KubusSpace.s8,
      alignment: WrapAlignment.start,
      children: links,
    );
  }

  Future<void> _openSocialUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;

    final messenger = ScaffoldMessenger.of(context);
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.commonActionFailedToast),
        ),
      );
    }
  }
}
