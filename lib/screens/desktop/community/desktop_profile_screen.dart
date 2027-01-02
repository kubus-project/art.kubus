import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../../widgets/common/kubus_family_brand.dart';
import '../../../widgets/profile/absent_own_profile.dart';
import '../../../widgets/profile/profile_cover_field.dart';
import '../../../widgets/profile/profile_owner_roles.dart';
import '../../../widgets/profile/profile_owner_identity.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/common/kubus_account_watch.dart';
import '../../../widgets/common/kubus_icon.dart';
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
import '../../../services/account_identity.dart';
import '../../../services/share/share_service.dart';
import '../../../services/share/share_types.dart';
import '../../../utils/artwork_navigation.dart';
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
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/profile/family_page_measure.dart';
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
  late final OwnerProfileBinding _ownerBinding = OwnerProfileBinding(
    isMounted: () => mounted,
    onChanged: () {
      if (mounted) setState(() {});
    },
    desktop: true,
  );
  bool get _artistDataLoading => _ownerBinding.artistDataLoading;
  bool get _artistDataLoaded => _ownerBinding.artistDataLoaded;
  List<Map<String, dynamic>> get _artistArtworks =>
      _ownerBinding.artistArtworks;
  int? get _artistAuthoredTotal => _ownerBinding.artistAuthoredTotal;
  List<Map<String, dynamic>> get _artistDocumentedArtworks =>
      _ownerBinding.documentedArtworks;
  int? get _artistDocumentedTotal => _ownerBinding.documentedArtworksTotal;
  List<Map<String, dynamic>> get _artistCollections =>
      _ownerBinding.artistCollections;
  List<Map<String, dynamic>> get _artistEvents => _ownerBinding.artistEvents;
  bool get _artistAuthorshipUnavailable =>
      _ownerBinding.artistAuthorshipUnavailable;
  bool get _artistDocumentedUnavailable =>
      _ownerBinding.documentedArtworksUnavailable;
  bool get _artistCollectionsUnavailable =>
      _ownerBinding.artistCollectionsUnavailable;
  bool get _artistEventsUnavailable => _ownerBinding.artistEventsUnavailable;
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
      } catch (_) {
        // History is optional until the owner opens performance details.
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    _ownerBinding.bind(profileProvider);
    if (_listenedProfileProvider != profileProvider) {
      _listenedProfileProvider
          ?.removeListener(_handleProfilePreferencesChanged);
      profileProvider.addListener(_handleProfilePreferencesChanged);
      _listenedProfileProvider = profileProvider;
    }
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    _handleAccountIdentityChanged();
    if (_ownerBinding.scheduleInitialLoad()) {
      _postsFuture = _ownerBinding.loadUserPosts(context)..ignore();
      try {
        Future(() async {
          try {
            await profileProvider.refreshStats(forceRefresh: true);
          } catch (e) {
            AppConfig.debugPrint('ProfileScreen: refreshStats failed: $e');
          }
        });
      } catch (_) {
        // The background stats refresh is optional during profile entry.
      }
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
    _ownerBinding.loadArtistData(context);
  }

  @override
  void dispose() {
    // Use the reference captured in didChangeDependencies: looking a provider
    // up through `context` here would query a deactivated element.
    _scrollController.dispose();
    _listenedProfileProvider?.removeListener(_handleProfilePreferencesChanged);
    _listenedProfileProvider = null;
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    _ownerBinding.dispose();
    super.dispose();
  }

  void _handleAccountIdentityChanged() {
    _reloadPostsIfIdentityChanged();
    final profileProvider = _listenedProfileProvider;
    final profileConfirmed =
        profileProvider != null && profileProvider.isSignedIn;
    _ownerBinding.resetForIdentity(
      profileConfirmed: profileConfirmed,
      profileLoading: profileProvider?.isLoading ?? false,
    );
  }

  @override
  Widget build(BuildContext context) => ProfileScreenMethods.ownerGallery(
        context,
        _buildProfileWithGallery,
      );

  Widget _buildProfileWithGallery(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final profileProvider = Provider.of<ProfileProvider>(context);
    final verification = Provider.of<AccountVerificationProvider>(context);
    final hosted = DesktopPagePresentation.maybeOf(context) != null;
    final isEmbeddedSubScreen =
        !hosted && (DesktopShellScope.of(context)?.canPop ?? false);
    if (!profileProvider.isSignedIn || profileProvider.currentUser == null) {
      const absent = AbsentOwnProfile(hosted: true);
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
      ProfileScreenMethods.showFigures(context, _figuresKey.currentContext);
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
          title: Text(l10n.navigationScreenAnalytics),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.desktopProfileAnalyticsDialogIntro),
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
                future: _postsFuture ?? _ownerBinding.loadUserPosts(context),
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
                _postsFuture = _ownerBinding.loadUserPosts(context)..ignore();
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
      final l10n = AppLocalizations.of(context)!;
      parts.add(
        _buildOwnerCollectionsSection(
          title: isArtist
              ? l10n.userProfileCollectionsTitle
              : isInstitution
                  ? l10n.desktopProfilePermanentCollectionTitle
                  : l10n.userProfileCollectionsTitle,
          showViewAll: true,
        ),
      );
    }
    if (eventsAreVisible) {
      parts.add(
        _buildOwnerEventsSection(
          title: isInstitution
              ? AppLocalizations.of(context)!
                  .desktopProfileInstitutionProgramsTitle
              : AppLocalizations.of(context)!.desktopProfileEventsTitle,
        ),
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
  }) =>
      ProfileScreenMethods.ownerStatistics(
        context,
        profileProvider,
        desktop: desktop,
        includeWorks: includeWorks,
        postsReadCount: _ownerBinding.postsReadCount,
        postsReadSucceeded: _ownerBinding.postsReadSucceeded,
        authoredTotal: _ownerBinding.artistAuthoredTotal,
        loadedAuthoredCount: _ownerBinding.artistArtworks.length,
      );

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
              : () => _ownerBinding.loadArtistData(context, force: true),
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
      onRetry: _artistDataLoading
          ? null
          : () => _ownerBinding.loadArtistData(context, force: true),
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
    return ProfileScreenMethods.collections(
      context,
      entries: _artistCollections,
      title: title,
      isLoading: _artistDataLoading && !_artistDataLoaded,
      loadFailed: _artistCollectionsUnavailable,
      onRetry: _artistDataLoading
          ? null
          : () => _ownerBinding.loadArtistData(context, force: true),
      onViewAll: showViewAll
          ? () => ProfileScreenMethods.showCollections(context)
          : null,
      openCollection: (id) => _openDesktopShellAwareScreen(
          CollectionDetailScreen(collectionId: id)),
    );
  }

  Widget _buildOwnerEventsSection({required String title}) {
    return ProfileScreenMethods.events(
      context,
      entries: _artistEvents,
      title: title,
      isLoading: _artistDataLoading && !_artistDataLoaded,
      loadFailed: _artistEventsUnavailable,
      onRetry: _artistDataLoading
          ? null
          : () => _ownerBinding.loadArtistData(context, force: true),
    );
  }

  Widget _buildPerformanceStatsSection() {
    return Consumer3<ProfileProvider, ArtworkProvider, StatsProvider>(
      builder: (context, profileProvider, artworkProvider, statsProvider, _) {
        if (!statsProvider.analyticsEnabled) return const SizedBox.shrink();
        final l10n = AppLocalizations.of(context)!;
        final wallet =
            (profileProvider.currentUser?.walletAddress ?? '').trim();
        final items = ProfileScreenMethods.ownerFigures(
          profileProvider,
          artworkProvider,
          statsProvider,
          l10n,
          walletlessAuthoredCount: ProfileScreenMethods.walletlessAuthoredCount(
            wallet,
            serverTotal: _artistAuthoredTotal,
            loadedCount: _artistArtworks.length,
          ),
        );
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
      future: _postsFuture ?? _ownerBinding.loadUserPosts(context),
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
            _postsFuture = _ownerBinding.loadUserPosts(context)..ignore();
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
      _postsFuture = _ownerBinding.loadUserPosts(context)..ignore();
      _ownerBinding.prepareArtistDataRefresh();
    });

    try {
      await _postsFuture;
    } catch (_) {
      // FutureBuilder presents the posts read failure in the activity section.
    }

    if (!mounted) return;
    if (!sameAccount()) return;
    await _ownerBinding.loadArtistData(context, force: true);
    if (!mounted) return;
    if (!sameAccount()) return;
    try {
      await taskProvider.refreshAchievementsForCurrentUser();
    } catch (e) {
      AppConfig.debugPrint(
          'DesktopProfileScreen: achievements refresh failed: $e');
    }

    // Somebody else may have come in meanwhile.
    if (!mounted) return;
    if (!sameAccount()) return;
    if (wallet.isNotEmpty) {
      try {
        await profileProvider.loadProfile(wallet);
      } catch (_) {
        // Keep the loaded owner profile when its background refresh fails.
      }
    } else if (profileProvider.isSignedIn) {
      try {
        await profileProvider.loadAuthenticatedProfile();
      } catch (_) {
        // Keep the loaded owner profile when its background refresh fails.
      }
    }
  }

  void _reloadPostsIfIdentityChanged() {
    if (!mounted || !_ownerBinding.updatePostsScope()) return;
    setState(() {
      _postsFuture = _ownerBinding.loadUserPosts(context)..ignore();
    });
  }

  Future<void> _loadPrivacySettings() async {
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    try {
      final prefsModel = profileProvider.preferences;
      setState(() => _showActivityStatus = prefsModel.showActivityStatus);
    } catch (_) {
      // Shared preferences provide the fallback when the profile model is absent.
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
      _ownerBinding.prepareArtistDataRefresh();
    });

    try {
      await _ownerBinding.loadArtistData(context, force: true);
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
    _ownerBinding.syncProfileHydration(
      profileConfirmed: profileProvider.isSignedIn,
      profileLoading: profileProvider.isLoading,
    );
    if (profileProvider.isSignedIn) {
      _ownerBinding.loadArtistData(context);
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
          () => ProfileScreenMethods.openSocialUrl(
            context,
            'https://x.com/$handle',
          ),
          start: true,
        ),
      );
    }
    if (social['instagram']?.isNotEmpty == true) {
      final handle = social['instagram']!.trim().replaceFirst('@', '');
      links.add(
        HomeLink(
          'instagram.com/$handle',
          () => ProfileScreenMethods.openSocialUrl(
            context,
            'https://instagram.com/$handle',
          ),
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
          HomeLink(
            displayUrl,
            () => ProfileScreenMethods.openSocialUrl(context, url),
            start: true,
          ),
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
}
