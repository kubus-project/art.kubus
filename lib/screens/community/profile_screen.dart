import 'dart:async';

import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/common/kubus_family_brand.dart';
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
import 'package:url_launcher/url_launcher.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/profile_data_key.dart';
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
import '../../providers/saved_items_provider.dart';
import '../../providers/community_interactions_provider.dart';
import '../../services/backend_api_service.dart';
import '../../services/profile_package_service.dart';
import '../../services/account_identity.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../utils/profile_showcase_normalizer.dart';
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
import '../../utils/creator_shell_navigation.dart';
import '../art/collection_detail_screen.dart';
import '../../widgets/email_verification_status_badge.dart';
import '../../widgets/profile/profile_account_rows.dart';
import '../../widgets/common/kubus_sheet.dart';
import '../../widgets/profile/profile_achievements_preview_section.dart';
import '../../widgets/profile/profile_badges_verification_section.dart';
import '../../config/config.dart';
import '../../core/shell_routes.dart';
import '../activity/advanced_analytics_screen.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../widgets/states/kubus_product_states.dart';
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
  String _postsScope = '';
  int _postsReadCount = 0;
  bool _postsReadSucceeded = false;
  bool _didScheduleDataFetch = false;
  bool _artistDataRequested = false;
  bool _artistDataLoading = false;
  bool _artistDataLoaded = false;
  List<Map<String, dynamic>> _artistArtworks = [];
  int? _artistAuthoredTotal;
  List<Map<String, dynamic>> _documentedArtworks = [];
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
      } catch (_) {}
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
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
    if (!_didScheduleDataFetch) {
      _didScheduleDataFetch = true;
      _postsScope = _currentPostsScope;
      _postsFuture = _loadUserPosts()..ignore();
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
              'ProfileScreen: achievements hydration failed: $e',
            );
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
      _documentedArtworks = [];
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
      body: failed
          ? KubusStateView.reading(
              kind: KubusFailureKind.unknown,
              title: l10n.stateReadFailedTitle,
              onRetry: () => unawaited(
                provider.loadAuthenticatedProfile().catchError((Object _) {}),
              ),
            )
          : KubusPageLoading(label: l10n.commonLoading),
    );
  }

  Widget _buildProfileWithGallery(BuildContext context) {
    final profileProvider = Provider.of<ProfileProvider>(context);
    if (!profileProvider.isSignedIn || profileProvider.currentUser == null) {
      return _buildAbsentProfile(profileProvider);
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
    const gap = SliverToBoxAdapter(child: SizedBox(height: KubusSpace.s55));
    switch (section) {
      case ProfileSection.identity:
        return const [];
      case ProfileSection.work:
        return [
          if (isArtist) ...[
            SliverToBoxAdapter(
              child: _buildArtistWorkSections(
                includeCollections: !isInstitution,
              ),
            ),
            gap,
            if (!isInstitution) ...[
              SliverToBoxAdapter(child: _buildArtistEventsShowcase()),
            ],
          ],
          if (isInstitution) ...[
            SliverToBoxAdapter(child: _buildInstitutionHighlightsSection()),
          ],
          if (!isArtist && !isInstitution && _hasPublicWork) ...[
            SliverToBoxAdapter(
              child: _buildArtistWorkSections(
                contentOnly: true,
              ),
            ),
          ],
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
      _showFigures();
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
                l10n.navigationScreenAnalytics,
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
    final user = context.read<ProfileProvider>().currentUser;
    if (user == null) return;
    final targetId = user.publicProfileLookupId;
    if (targetId.isEmpty) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => mobile_public.UserProfileScreen(
          userId: targetId,
          username: user.username,
          publicPreview: true,
        ),
      ),
    );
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

  Widget _buildOwnerFigures(
    ProfileProvider profileProvider, {
    required bool includeWorks,
  }) {
    final currentProfile = profileProvider.currentUser;
    final walletAddress = currentProfile?.walletAddress;
    final wallet = (walletAddress ?? '').trim();
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: walletAddress,
      accountId: currentProfile?.accountId,
      profileId: currentProfile?.id,
    );
    return ProfileOwnerStatistics(
      includeWorks: includeWorks,
      postsCount: _postsReadSucceeded
          ? ownerPostsTotal(_postsReadCount, profileProvider.knownPostsCount,
              complete: _postsReadCount < ownerPostsPageSize)
          : profileProvider.knownPostsCount,
      followersCount: profileProvider.knownFollowersCount,
      followingCount: profileProvider.knownFollowingCount,
      worksCount: _knownOwnerArtworkCount(profileProvider, walletAddress),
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
      AppConfig.debugPrint('ProfileScreen: achievements refresh failed: $e');
    }

    // Somebody else may have come in meanwhile.
    if (!mounted || !sameAccount()) return;
    if (wallet.isNotEmpty) {
      try {
        await verificationProvider.refresh();
      } catch (e) {
        debugPrint('ProfileScreen: account verification refresh failed: $e');
      }
      try {
        if (!mounted || !sameAccount()) return;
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

  Widget _buildPostsSection() {
    final l10n = AppLocalizations.of(context)!;
    final profile = context.read<ProfileProvider>();
    return FutureBuilder<List<CommunityPost>>(
      future: _postsFuture ?? _loadUserPosts(),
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
              _postsFuture = _loadUserPosts()..ignore();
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

  Future<void> _maybeLoadArtistData({bool force = false}) async {
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    if (!profileProvider.isSignedIn) return;
    // Profile/account id first (wallet only as a legacy fallback), so a
    // walletless artist still loads authored artworks and collections.
    final wallet = profileArtistDataKey(profileProvider.currentUser);
    final eventsKey = profileEventsMatchKey(profileProvider.currentUser);
    final legacyWallet = profileLegacyWalletKey(profileProvider.currentUser);
    if (wallet.isEmpty) {
      return;
    }
    final verification = Provider.of<AccountVerificationProvider>(
      context,
      listen: false,
    );
    final (:isArtist, :isInstitution) =
        ownerProfileRoles(profileProvider.currentUser, verification);
    if (_artistDataLoading && !force) {
      return;
    }
    if (_artistDataRequested && !force) {
      return;
    }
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

  Future<void> _loadArtistData(
    String walletAddress, {
    required String eventsKey,
    String legacyWallet = '',
    String linkedWallet = '',
    String? authorProfileId,
    String? hostAccountId,
    required int generation,
    required String identity,
    bool loadEvents = true,
  }) async {
    if (!mounted) return;
    setState(() {
      _artistDataLoading = true;
    });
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
            _documentedArtworks = sections.documented;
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
      if (!_isArtistDataCurrent(generation, identity)) return;
      setState(() {
        _artistDataLoaded = true;
        _artistAuthorshipUnavailable = sections == null;
        _artistDocumentedUnavailable = sections == null;
      });
    } finally {
      if (_isArtistDataCurrent(generation, identity)) {
        setState(() {
          _artistDataLoading = false;
        });
      }
    }
  }

  bool _isArtistDataCurrent(int generation, String identity) =>
      mounted &&
      generation == _artistDataGeneration &&
      identity == AccountIdentity.accountKey;

  Widget _buildArtistEventsShowcase() {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.zero,
      child: _buildOwnerEventsSection(
        l10n.userProfileEventsTitle,
      ),
    );
  }

  bool get _hasPublicWork =>
      _artistArtworks.isNotEmpty ||
      _documentedArtworks.isNotEmpty ||
      _artistCollections.isNotEmpty ||
      _artistAuthorshipUnavailable ||
      _artistDocumentedUnavailable ||
      _artistCollectionsUnavailable;

  Widget _buildArtistWorkSections({
    bool contentOnly = false,
    bool includeCollections = true,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final user = context.read<ProfileProvider>().currentUser;
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: user?.walletAddress,
      accountId: user?.accountId,
      profileId: user?.id,
    );
    final isLoading = _artistDataLoading && !_artistDataLoaded;
    final bands = <Widget>[
      if (!contentOnly ||
          _artistArtworks.isNotEmpty ||
          _artistAuthorshipUnavailable ||
          isLoading)
        ProfileArtworkWallSection(
          title: l10n.exhibitionCreatorWorksStep,
          items: _artistArtworks,
          slantedTitle: true,
          isLoading: isLoading,
          loadFailed: _artistAuthorshipUnavailable,
          onRetry: _artistDataLoading
              ? null
              : () => _maybeLoadArtistData(force: true),
          onOpen: (id) => openArtwork(context, id, source: 'profile_showcase'),
        ),
      if (!contentOnly ||
          _documentedArtworks.isNotEmpty ||
          (_artistDocumentedTotal ?? 0) > 0 ||
          _artistDocumentedUnavailable ||
          isLoading)
        ProfileArtworkWallSection(
          title: l10n.profilePublicArtAddedTitle,
          items: _documentedArtworks,
          totalCount: _artistDocumentedTotal,
          slantedTitle: false,
          isLoading: isLoading,
          loadFailed: _artistDocumentedUnavailable,
          onRetry: _artistDataLoading
              ? null
              : () => _maybeLoadArtistData(force: true),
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
      if (includeCollections &&
          (!contentOnly ||
              _artistCollections.isNotEmpty ||
              _artistCollectionsUnavailable ||
              isLoading))
        _buildOwnerCollectionsSection(l10n.userProfileCollectionsTitle),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < bands.length; index++) ...[
          if (index > 0) const SizedBox(height: KubusSpace.s55),
          bands[index],
        ],
      ],
    );
  }

  Widget _buildOwnerCollectionsSection(String title) {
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
              : () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (context) =>
                          CollectionDetailScreen(collectionId: collection.id!),
                    ),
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
      onViewAll: () => ProfileScreenMethods.showCollections(context),
    );
  }

  Widget _buildOwnerEventsSection(String title) {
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

  Widget _buildInstitutionHighlightsSection() {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildOwnerEventsSection(l10n.userProfileEventsTitle),
        const SizedBox(height: KubusSpace.s55),
        _buildOwnerCollectionsSection(l10n.userProfileCollectionsTitle),
      ],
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
              KubusHeaderText(
                title: l10n.profilePerformanceSectionTitle,
                kind: KubusHeaderKind.section,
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
        // Refresh artist data after profile edit
        setState(() {
          _artistDataRequested = false;
          _artistDataLoaded = false;
        });
        await _maybeLoadArtistData(force: true);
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
          () => _openSocialUrl(url),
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
