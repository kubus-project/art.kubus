import 'dart:async';

import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/profile/absent_own_profile.dart';
import '../../widgets/profile/profile_cover_field.dart';
import '../../widgets/profile/profile_owner_roles.dart';
import '../../widgets/profile/profile_owner_identity.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_offset_block.dart';
import '../../widgets/community/community_post_media_carousel.dart';
import '../../widgets/profile/profile_page_body.dart';
import '../../widgets/profile/profile_opening.dart';
import 'package:provider/provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/wallet_utils.dart';
import '../../utils/artwork_author_key.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../providers/themeprovider.dart';
import '../../providers/web3provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/attestation_provider.dart';
import '../../providers/account_verification_provider.dart';
import '../../providers/task_provider.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/stats_provider.dart';
import '../../services/account_identity.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../community/community_interactions.dart';
import '../settings_screen.dart';
import '../support_center_screen.dart';
import '../activity/saved_items_screen.dart';
import 'profile_screen_methods.dart';
import 'profile_section_order.dart';
import '../activity/view_history_screen.dart';
import '../collab/invites_inbox_screen.dart';
import 'profile_edit_screen.dart';
import '../../widgets/avatar_widget.dart';
import '../../widgets/user_activity_status_line.dart';
import '../../widgets/common/kubus_screen_header.dart';
import 'post_detail_screen.dart';
import 'profile_posts_screen.dart';
import '../../utils/artwork_navigation.dart';
import '../art/collection_detail_screen.dart';
import '../../widgets/email_verification_status_badge.dart';
import '../../widgets/profile/profile_account_rows.dart';
import '../../widgets/common/kubus_sheet.dart';
import '../../widgets/profile/profile_achievements_preview_section.dart';
import '../../widgets/profile/profile_badges_verification_section.dart';
import '../../config/config.dart';
import '../../core/shell_routes.dart';
import '../activity/advanced_analytics_screen.dart';
import '../../widgets/navigation/kubus_opened_page.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/profile/family_page_measure.dart';
import 'user_profile_screen.dart' as mobile_public;

class ProfileScreen extends StatefulWidget with DesktopPageHead {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final GlobalKey _figuresKey = GlobalKey(debugLabel: 'owner profile figures');
  Future<List<CommunityPost>>? _postsFuture;
  late final OwnerProfileBinding _ownerBinding = OwnerProfileBinding(
    isMounted: () => mounted,
    onChanged: () {
      if (mounted) setState(() {});
    },
  );
  bool get _artistDataLoading => _ownerBinding.artistDataLoading;
  bool get _artistDataLoaded => _ownerBinding.artistDataLoaded;
  List<Map<String, dynamic>> get _artistArtworks =>
      _ownerBinding.artistArtworks;
  int? get _artistAuthoredTotal => _ownerBinding.artistAuthoredTotal;
  List<Map<String, dynamic>> get _documentedArtworks =>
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

  /// Captured in `didChangeDependencies` so `dispose` never has to look the
  /// provider up through a deactivated `BuildContext`.
  ProfileProvider? _listenedProfileProvider;
  bool _didScheduleAchievementHydration = false;

  // Privacy settings state
  bool _showActivityStatus = true;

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
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    _ownerBinding.bind(profileProvider);
    if (_listenedProfileProvider != profileProvider) {
      _listenedProfileProvider?.removeListener(
        _handleProfilePreferencesChanged,
      );
      profileProvider.addListener(_handleProfilePreferencesChanged);
      _listenedProfileProvider = profileProvider;
    }
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    _handleAccountIdentityChanged();
    if (_ownerBinding.scheduleInitialLoad()) {
      _postsFuture = _ownerBinding.loadUserPosts(context)..ignore();
      // Trigger a background refresh of aggregated stats (followers/following/posts)
      // so the counts on the profile header update shortly after open.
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
              'ProfileScreen: achievements hydration failed: $e',
            );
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
    final profileProvider = Provider.of<ProfileProvider>(context);
    if (!profileProvider.isSignedIn || profileProvider.currentUser == null) {
      return const AbsentOwnProfile(hosted: false);
    }
    final verification = Provider.of<AccountVerificationProvider>(context);
    final (:isArtist, :isInstitution) =
        ownerProfileRoles(profileProvider.currentUser, verification);

    return ContentRise(
      child: CommunityMediaViewport(
        child: KubusPage(
          title: AppLocalizations.of(context)!.commonYou,
          place: KubusPlace.profile,
          isTab: true,
          // R73: the word, the portrait and the utilities are one head, so
          // the page draws it itself.
          showTitle: false,
          headAtWindowEdge: true,
          headTop: 0,
          contentReach: CommunityPostCard.flatActionReach,
          slivers: [
            SliverToBoxAdapter(
              child: _buildOwnerOpening(
                isArtist: isArtist,
                isInstitution: isInstitution,
              ),
            ),
            ..._profileSlivers(
              isArtist: isArtist,
              isInstitution: isInstitution,
            ),
          ],
          onRefresh: _handleRefresh,
        ),
      ),
    );
  }

  List<Widget> _profileSlivers({
    required bool isArtist,
    required bool isInstitution,
  }) {
    final sections = <ProfileSection>[
      ProfileSection.work,
      ProfileSection.activity,
      ProfileSection.recognition,
      ProfileSection.ownerTools,
    ];
    final result = <Widget>[];
    var hasPrevious = false;
    for (final section in sections) {
      final slivers = _sectionSlivers(
        section,
        isArtist: isArtist,
        isInstitution: isInstitution,
      );
      if (slivers.isEmpty) continue;
      if (hasPrevious) {
        result.add(
          SliverToBoxAdapter(
            child: SizedBox(
              height: section == ProfileSection.ownerTools
                  ? KubusSpace.s34
                  : KubusSpace.s55,
            ),
          ),
        );
      }
      result.addAll([
        for (final sliver in slivers)
          section == ProfileSection.activity ? sliver : _onColumn(sliver),
      ]);
      hasPrevious = true;
    }
    return result;
  }

  /// A post's action row reaches past the column's edge, so its icons stand on
  /// it; every other part is set back by the same distance.
  static Widget _onColumn(Widget sliver) => SliverPadding(
        padding: const EdgeInsetsDirectional.only(
          start: CommunityPostCard.flatActionReach,
        ),
        sliver: sliver,
      );

  /// The slivers of one [ProfileSection] of "My profile".
  List<Widget> _sectionSlivers(
    ProfileSection section, {
    required bool isArtist,
    required bool isInstitution,
  }) {
    switch (section) {
      case ProfileSection.identity:
        return const [];
      case ProfileSection.work:
        final parts = _workParts(
          isArtist: isArtist,
          isInstitution: isInstitution,
        );
        if (parts.isEmpty) return const [];
        return [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, part) in parts.indexed) ...[
                  if (index > 0) const SizedBox(height: KubusSpace.s55),
                  part,
                ],
              ],
            ),
          ),
        ];
      case ProfileSection.publicArt:
        // The owner reads documented works beside the Works wall.
        return const [];
      case ProfileSection.activity:
        return [SliverToBoxAdapter(child: _buildPostsSection())];
      case ProfileSection.recognition:
        final showAchievements =
            context.watch<ProfileProvider>().preferences.showAchievements;
        final showAttestations = ProfileBadgesVerificationSection.isVisible(
          context.watch<AttestationProvider>(),
        );
        if (!showAchievements && !showAttestations) return const [];
        return [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (showAchievements)
                  const ProfileAchievementsPreviewSection(
                    mode: ProfileAchievementsPreviewMode.ownProfile,
                    padding: EdgeInsets.zero,
                  ),
                if (showAchievements && showAttestations)
                  const SizedBox(height: KubusSpace.s13),
                if (showAttestations)
                  const ProfileBadgesVerificationSection(
                    padding: EdgeInsets.zero,
                  ),
              ],
            ),
          ),
        ];
      case ProfileSection.stats:
        return const [];
      case ProfileSection.ownerTools:
        return [
          SliverToBoxAdapter(
            child: ProfileAccountPart(
              onSaved: _navigateToSavedItems,
              onHistory: _navigateToViewHistory,
              onFigures: _openFiguresList,
              onHelp: _navigateToHelpSupport,
            ),
          ),
        ];
    }
  }

  /// The four owner utilities are offset plates only while a cover supports
  /// them. A no-cover profile keeps the same actions in the reading flow.
  Widget _buildOwnerUtilityActions({required bool onCover}) {
    final l10n = AppLocalizations.of(context)!;
    final actions = <Widget>[
      HomeSquare(KubusGlyph.share, l10n.commonShare, _shareProfile),
      HomeSquare(
        KubusGlyph.invite,
        l10n.profileInvitesTooltip,
        () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const InvitesInboxScreen()),
        ),
      ),
      HomeSquare(
        KubusGlyph.chart,
        ProfileOpeningText.figures(context),
        _openFigures,
      ),
      HomeSquare(
        KubusGlyph.settings,
        l10n.navigationScreenSettings,
        () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SettingsScreen()),
        ),
      ),
    ];
    return Wrap(
      spacing: onCover ? KubusSpace.s21 : KubusSpace.s8,
      runSpacing: onCover ? KubusSpace.s21 : KubusSpace.s8,
      children: [
        for (final action in actions)
          onCover ? KubusOffsetBlock(child: action) : action,
      ],
    );
  }

  Widget _buildOwnerOpening({
    required bool isArtist,
    required bool isInstitution,
  }) {
    final profileProvider = Provider.of<ProfileProvider>(context);
    final l10n = AppLocalizations.of(context)!;
    final user = profileProvider.currentUser;
    final displayName =
        user?.displayName ?? user?.username ?? l10n.profilePersonaArtEnthusiast;
    final wallet = user?.walletAddress ?? '';
    final cover = ProfileCover.owner(
      user,
      isArtist: isArtist,
      isInstitution: isInstitution,
    );
    return ProfileOpening(
      desktop: false,
      coverImageUrl: cover.imageUrl,
      figuresKey: _figuresKey,
      portraitBuilder: (side, {required onCover}) => AvatarWidget(
        subjectId: cover.subjectId,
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
        isPageTitle: false,
      ),
      word: ProfileOpeningText.you(context),
      actions: ProfileOwnerPrimaryActions(
        editLabel: l10n.settingsEditProfileTileTitle,
        publicViewLabel: ProfileOpeningText.publicView(context),
        onEdit: _editProfile,
        onPublicView: _openPublicPreview,
      ),
      bio: _buildOwnerPracticeBlock(),
      figures: _buildOwnerFigures(
        context.read<ProfileProvider>(),
        includeWorks: isArtist || !isInstitution,
      ),
      tools: ({required onCover}) =>
          _buildOwnerUtilityActions(onCover: onCover),
      addCover: HomeLink(
        ProfileOpeningText.addCover(context),
        _editProfile,
        start: true,
      ),
    );
  }

  Widget _buildOwnerPracticeBlock() {
    final web3Provider = Provider.of<Web3Provider?>(context);
    final user = context.read<ProfileProvider>().currentUser;
    final l10n = AppLocalizations.of(context)!;
    final ownerSmall = KubusFamilyType.of(context).small;
    final wallet = user?.walletAddress ?? '';
    return ProfileOwnerPracticeBlock(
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
          textStyle: ownerSmall,
        ),
        if (AppConfig.enableWeb3 && (web3Provider?.hasWalletIdentity ?? false))
          Text(
            web3Provider!.formatAddress(web3Provider.walletAddress),
            style: ownerSmall,
          ),
      ],
    );
  }

  /// The full figures where this account has them, else the row on this page.
  void _openFigures() {
    final wallet =
        (context.read<ProfileProvider>().currentUser?.walletAddress ?? '')
            .trim();
    if (!AppConfig.isFeatureEnabled('analytics') || wallet.isEmpty) {
      ProfileScreenMethods.showFigures(context, _figuresKey.currentContext);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: ShellRoutes.analytics),
        builder: (_) => AdvancedAnalyticsScreen(
          statType: '',
          walletAddress: wallet,
          initialContext: AnalyticsExperienceContext.profile,
          contexts: const <AnalyticsExperienceContext>[
            AnalyticsExperienceContext.profile,
            AnalyticsExperienceContext.community,
          ],
        ),
      ),
    );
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
            _buildPerformanceStats(),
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

  void _openPublicPreview() {
    final user = context.read<ProfileProvider>().currentUser;
    if (user == null) return;
    final targetId = user.publicProfileLookupId;
    if (targetId.isEmpty) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => KubusOpenedPage(
          place: KubusPlace.profile,
          // A phone's profile stays one when its tablet is turned.
          aware: false,
          builder: (_) => mobile_public.UserProfileScreen(
            userId: targetId,
            username: user.username,
            publicPreview: true,
          ),
        ),
      ),
    );
  }

  Widget _buildOwnerFigures(
    ProfileProvider profileProvider, {
    required bool includeWorks,
  }) =>
      ProfileScreenMethods.ownerStatistics(
        context,
        profileProvider,
        desktop: false,
        includeWorks: includeWorks,
        postsReadCount: _ownerBinding.postsReadCount,
        postsReadSucceeded: _ownerBinding.postsReadSucceeded,
        authoredTotal: _ownerBinding.artistAuthoredTotal,
        loadedAuthoredCount: _ownerBinding.artistArtworks.length,
      );

  Future<void> _handleRefresh() async {
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    final verificationProvider =
        Provider.of<AccountVerificationProvider>(context, listen: false);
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
      AppConfig.debugPrint('ProfileScreen: achievements refresh failed: $e');
    }

    // Somebody else may have come in meanwhile.
    if (!mounted) return;
    if (!sameAccount()) return;
    if (wallet.isNotEmpty) {
      try {
        await verificationProvider.refresh();
      } catch (e) {
        debugPrint('ProfileScreen: account verification refresh failed: $e');
      }
      try {
        if (!mounted) return;
        if (!sameAccount()) return;
        await profileProvider.loadProfile(wallet);
      } catch (e) {
        debugPrint('ProfileScreen: profile reload failed: $e');
      }
    } else if (profileProvider.isSignedIn) {
      try {
        await profileProvider.loadAuthenticatedProfile();
      } catch (e) {
        debugPrint('ProfileScreen: profile reload failed: $e');
      }
    }
  }

  void _handleProfilePreferencesChanged() {
    if (!mounted) return;
    _reloadPostsIfIdentityChanged();
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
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

  void _reloadPostsIfIdentityChanged() {
    if (!mounted || !_ownerBinding.updatePostsScope()) return;
    setState(() {
      _postsFuture = _ownerBinding.loadUserPosts(context)..ignore();
    });
  }

  Widget _buildPostsSection() {
    final l10n = AppLocalizations.of(context)!;
    final profile = context.read<ProfileProvider>();
    return FutureBuilder<List<CommunityPost>>(
      future: _postsFuture ?? _ownerBinding.loadUserPosts(context),
      builder: (context, snapshot) {
        final posts = snapshot.data ?? const <CommunityPost>[];
        return ProfilePostsPreviewBlock(
          posts: posts,
          isLoading: snapshot.connectionState == ConnectionState.waiting &&
              posts.isEmpty,
          error: snapshot.hasError ? l10n.commonDidNotLoad : null,
          totalCount: ownerPostsTotal(posts.length, profile.knownPostsCount,
              complete: posts.length < ownerPostsPageSize),
          emptyText: l10n.profileNoPostsYetDescription,
          accentColor:
              Provider.of<ThemeProvider>(context, listen: false).accentColor,
          onRetry: () async {
            setState(() {
              _postsFuture = _ownerBinding.loadUserPosts(context)..ignore();
            });
          },
          onOpenPost: (post) => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => PostDetailScreen(post: post),
            ),
          ),
          onViewAll: () {
            final user = profile.currentUser;
            Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ProfilePostsScreen(
                  userId: user?.accountId ?? user?.walletAddress ?? '',
                  username: user?.username,
                  displayName: user?.displayName,
                ),
              ),
            );
          },
        );
      },
    );
  }

  bool get _hasPublicWork =>
      _artistArtworks.isNotEmpty ||
      _documentedArtworks.isNotEmpty ||
      _artistCollections.isNotEmpty ||
      _artistAuthorshipUnavailable ||
      _artistDocumentedUnavailable ||
      _artistCollectionsUnavailable;

  /// The parts of the work section, in their order. A part that shows nothing
  /// is left out, so it takes no distance either.
  List<Widget> _workParts({
    required bool isArtist,
    required bool isInstitution,
  }) {
    final works = isArtist || !isInstitution && _hasPublicWork;
    final l10n = AppLocalizations.of(context)!;
    final user = context.read<ProfileProvider>().currentUser;
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: user?.walletAddress,
      accountId: user?.accountId,
      profileId: user?.id,
    );
    final isLoading = _artistDataLoading && !_artistDataLoaded;
    final collections = _artistCollections.isNotEmpty ||
            _artistCollectionsUnavailable ||
            isLoading
        ? _buildOwnerCollectionsSection(l10n.userProfileCollectionsTitle)
        : null;
    final events =
        _artistEvents.isNotEmpty || _artistEventsUnavailable || isLoading
            ? _buildOwnerEventsSection(l10n.userProfileEventsTitle)
            : null;
    return <Widget>[
      if (works &&
          (_artistArtworks.isNotEmpty ||
              _artistAuthorshipUnavailable ||
              isLoading))
        ProfileArtworkWallSection(
          title: l10n.exhibitionCreatorWorksStep,
          items: _artistArtworks,
          slantedTitle: true,
          isLoading: isLoading,
          loadFailed: _artistAuthorshipUnavailable,
          onRetry: _artistDataLoading
              ? null
              : () => _ownerBinding.loadArtistData(context, force: true),
          onOpen: (id) => openArtwork(context, id, source: 'profile_showcase'),
        ),
      if (works &&
          (_documentedArtworks.isNotEmpty ||
              (_artistDocumentedTotal ?? 0) > 0 ||
              _artistDocumentedUnavailable ||
              isLoading))
        ProfileArtworkWallSection(
          title: l10n.profilePublicArtAddedTitle,
          items: _documentedArtworks,
          totalCount: _artistDocumentedTotal,
          slantedTitle: false,
          isLoading: isLoading,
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
          onOpen: (id) => openArtwork(context, id, source: 'profile_showcase'),
        ),
      // An institution's programme stands before its collections.
      if (works && !isInstitution && collections != null) collections,
      if ((isArtist || isInstitution) && events != null) events,
      if (isInstitution && collections != null) collections,
    ];
  }

  Widget _buildOwnerCollectionsSection(String title) {
    return ProfileScreenMethods.collections(
      context,
      entries: _artistCollections,
      title: title,
      isLoading: _artistDataLoading && !_artistDataLoaded,
      loadFailed: _artistCollectionsUnavailable,
      onRetry: _artistDataLoading
          ? null
          : () => _ownerBinding.loadArtistData(context, force: true),
      onViewAll: () => ProfileScreenMethods.showCollections(context),
      openCollection: (id) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (context) => CollectionDetailScreen(collectionId: id),
        ),
      ),
    );
  }

  Widget _buildOwnerEventsSection(String title) {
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

  Widget _buildPerformanceStats() {
    return Padding(
      padding: EdgeInsets.zero,
      child: Consumer3<ProfileProvider, ArtworkProvider, StatsProvider>(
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
            walletlessAuthoredCount:
                ProfileScreenMethods.walletlessAuthoredCount(
              wallet,
              serverTotal: _artistAuthoredTotal,
              loadedCount: _artistArtworks.length,
            ),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KubusHeaderText(
                title: l10n.profilePerformanceSectionTitle,
              ),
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
      ),
    );
  }

  // Navigation and interaction methods
  void _shareProfile() {
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    final profile = profileProvider.currentUser;
    final wallet = (profile?.walletAddress ?? '').trim();
    final profileId = (profile?.id ?? '').trim();
    if (wallet.isEmpty && !WalletUtils.isAccountUuid(profileId)) return;
    ShareService().showShareSheet(
      context,
      target: ShareTarget.profile(
        walletAddress: wallet.isEmpty ? null : wallet,
        profileId: WalletUtils.isAccountUuid(profileId) ? profileId : null,
        title: profile?.displayName ?? profile?.username,
      ),
      sourceScreen: 'profile',
    );
  }

  void _editProfile() async {
    final navigator = Navigator.of(context);
    final result = await navigator.push(
      MaterialPageRoute(builder: (context) => const ProfileEditScreen()),
    );

    // Reload profile if changes were saved
    if (result == true && mounted) {
      final profileProvider = Provider.of<ProfileProvider>(
        context,
        listen: false,
      );
      final web3Provider = Provider.of<Web3Provider?>(context, listen: false);
      final walletAddress = web3Provider?.walletAddress ?? '';
      if (web3Provider?.hasWalletIdentity == true && walletAddress.isNotEmpty) {
        await profileProvider.loadProfile(walletAddress);
        if (!mounted) return;
        // Refresh artist data after profile edit
        setState(() {
          _ownerBinding.prepareArtistDataRefresh();
        });
        await _ownerBinding.loadArtistData(context, force: true);
      }
    }
  }

  // Navigation methods for menu options
  void _navigateToSavedItems() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const SavedItemsScreen()),
    );
  }

  void _navigateToViewHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ViewHistoryScreen()),
    );
  }

  Future<void> _loadPrivacySettings() async {
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    try {
      final prefsModel = profileProvider.preferences;
      setState(() {
        _showActivityStatus = prefsModel.showActivityStatus;
      });
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _showActivityStatus = prefs.getBool('show_activity_status') ?? true;
      });
    }
  }

  void _navigateToHelpSupport() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const SupportCenterScreen()));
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
      final rawWebsite = social['website']!.trim();
      final hasScheme =
          rawWebsite.startsWith('http://') || rawWebsite.startsWith('https://');
      final url = hasScheme ? rawWebsite : 'https://$rawWebsite';
      final displayUrl = rawWebsite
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

    if (links.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: KubusSpace.s21,
      runSpacing: KubusSpace.s8,
      alignment: WrapAlignment.start,
      children: links,
    );
  }
}
