import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../community/community_interactions.dart';
import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../models/gallery_presentation.dart';
import '../../providers/account_verification_provider.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/attestation_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/stats_provider.dart';
import '../../providers/task_provider.dart';
import '../../providers/themeprovider.dart';
import '../../providers/web3provider.dart';
import '../../services/account_identity.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../utils/artwork_author_key.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/wallet_utils.dart';
import '../../widgets/avatar_widget.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_sheet.dart';
import '../../widgets/detail/gallery_presentation.dart';
import '../../widgets/email_verification_status_badge.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../widgets/profile/profile_account_rows.dart';
import '../../widgets/profile/profile_badges_verification_section.dart';
import '../../widgets/profile/profile_cover_field.dart';
import '../../widgets/profile/profile_opening.dart';
import '../../widgets/profile/profile_owner_identity.dart';
import '../../widgets/profile/profile_page_body.dart';
import '../../widgets/user_activity_status_line.dart';
import '../activity/view_history_screen.dart';
import '../art/collection_detail_screen.dart';
import '../support_center_screen.dart';
import 'post_detail_screen.dart';
import 'profile_posts_screen.dart';
import 'profile_screen_methods.dart';

/// What the phone page and the desktop page of one's own profile do alike:
/// their state, and the members each page gives in its own way.
mixin OwnerProfileBase<T extends StatefulWidget> on State<T> {
  /// Names this page in share and artwork telemetry.
  String get shareSource;
  String get artworkSource;
  bool get desktopLayout;
  void openPage(Widget page);
  void openPreview(String targetId, String? username);
  void openAnalytics(String wallet);
  void openInvites();
  void openSettings();
  void openSaved();
  void editProfile();
  Widget figuresHeading(String title);
  Widget buildProfile(BuildContext context);

  final _figuresKey = GlobalKey(debugLabel: 'owner profile figures');
  Future<List<CommunityPost>>? _postsFuture;
  late final OwnerProfileBinding ownerData = OwnerProfileBinding(
    isMounted: () => mounted,
    onChanged: () {
      if (mounted) setState(() {});
    },
  );

  /// Captured in `didChangeDependencies` so `dispose` never has to look the
  /// provider up through a deactivated `BuildContext`.
  ProfileProvider? _listenedProfileProvider;
  bool _didScheduleAchievementHydration = false;

  @override
  void initState() {
    super.initState();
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
    final profileProvider = context.read<ProfileProvider>();
    ownerData.bind(profileProvider);
    if (_listenedProfileProvider != profileProvider) {
      _listenedProfileProvider?.removeListener(_handleProfileChanged);
      profileProvider.addListener(_handleProfileChanged);
      _listenedProfileProvider = profileProvider;
    }
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    _handleAccountIdentityChanged();
    if (ownerData.scheduleInitialLoad()) {
      _postsFuture = ownerData.loadUserPosts(context)..ignore();
      // The counts in the head update shortly after the page opens.
      try {
        Future(() async {
          try {
            await profileProvider.refreshStats(forceRefresh: true);
          } catch (e) {
            AppConfig.debugPrint('OwnerProfileBase: refreshStats failed: $e');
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
                'OwnerProfileBase: achievements hydration failed: $e');
          }
        });
      }
    }
    ownerData.loadArtistData(context);
  }

  @override
  void dispose() {
    // Use the reference captured in didChangeDependencies: looking a provider
    // up through `context` here would query a deactivated element.
    _listenedProfileProvider?.removeListener(_handleProfileChanged);
    _listenedProfileProvider = null;
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    ownerData.dispose();
    super.dispose();
  }

  void _handleAccountIdentityChanged() {
    _reloadPostsIfIdentityChanged();
    final profileProvider = _listenedProfileProvider;
    ownerData.resetForIdentity(
      profileConfirmed: profileProvider != null && profileProvider.isSignedIn,
      profileLoading: profileProvider?.isLoading ?? false,
    );
  }

  void _handleProfileChanged() {
    if (!mounted) return;
    _reloadPostsIfIdentityChanged();
    final profileProvider = context.read<ProfileProvider>();
    ownerData.syncProfileHydration(
      profileConfirmed: profileProvider.isSignedIn,
      profileLoading: profileProvider.isLoading,
    );
    if (profileProvider.isSignedIn) {
      ownerData.loadArtistData(context);
    }
  }

  void _reloadPostsIfIdentityChanged() {
    if (!mounted || !ownerData.updatePostsScope()) return;
    retryPosts();
  }

  void retryPosts() => setState(() {
        _postsFuture = ownerData.loadUserPosts(context)..ignore();
      });

  Future<List<CommunityPost>> get posts =>
      _postsFuture ?? ownerData.loadUserPosts(context);

  Future<void> handleRefresh() async {
    final profileProvider = context.read<ProfileProvider>();
    final verificationProvider = context.read<AccountVerificationProvider>();
    final taskProvider = context.read<TaskProvider>();
    final sameAccount = kubusSameAccount(context);
    // The account's own wallet, never one left on the device by another.
    final wallet = AppConfig.web3Enabled
        ? (profileProvider.currentUser?.walletAddress ?? '').trim()
        : '';

    if (!mounted) return;
    setState(() {
      _postsFuture = ownerData.loadUserPosts(context)..ignore();
      ownerData.prepareArtistDataRefresh();
    });
    try {
      await _postsFuture;
    } catch (_) {
      // FutureBuilder presents the posts read failure in the activity section.
    }
    if (!mounted) return;
    if (!sameAccount()) return;
    await ownerData.loadArtistData(context, force: true);
    if (!mounted) return;
    if (!sameAccount()) return;
    try {
      await taskProvider.refreshAchievementsForCurrentUser();
    } catch (e) {
      AppConfig.debugPrint('OwnerProfileBase: achievements refresh failed: $e');
    }

    // Somebody else may have come in meanwhile.
    if (!mounted) return;
    if (!sameAccount()) return;
    if (wallet.isNotEmpty) {
      try {
        await verificationProvider.refresh();
      } catch (e) {
        debugPrint('OwnerProfileBase: account verification refresh failed: $e');
      }
      try {
        if (!mounted) return;
        if (!sameAccount()) return;
        await profileProvider.loadProfile(wallet);
      } catch (e) {
        debugPrint('OwnerProfileBase: profile reload failed: $e');
      }
    } else if (profileProvider.isSignedIn) {
      try {
        await profileProvider.loadAuthenticatedProfile();
      } catch (e) {
        debugPrint('OwnerProfileBase: profile reload failed: $e');
      }
    }
  }

  Future<void> refreshProfileAfterEdit() async {
    final profileProvider = context.read<ProfileProvider>();
    final web3Provider = Provider.of<Web3Provider?>(context, listen: false);
    final wallet = (web3Provider?.walletAddress ?? '').trim();
    final hasWallet =
        (web3Provider?.hasWalletIdentity ?? false) && wallet.isNotEmpty;
    // A wallet is optional: an email/Google account reloads by its session.
    if (!hasWallet && !profileProvider.isSignedIn) return;

    try {
      if (hasWallet) {
        await profileProvider.loadProfile(wallet);
      } else {
        await profileProvider.loadAuthenticatedProfile();
      }
    } catch (e) {
      debugPrint('OwnerProfileBase: profile reload after edit failed: $e');
    }

    if (!mounted) return;
    setState(ownerData.prepareArtistDataRefresh);
    await ownerData.loadArtistData(context, force: true);
  }

  @override
  Widget build(BuildContext context) => GalleryHostScope(
        type: GalleryHostType.profile,
        hostId: context.watch<ProfileProvider>().currentUser?.id,
        builder: buildProfile,
      );

  /// The owner's identity: the head of the page, with editing and the owner's
  /// utilities where another person's page has Follow and Message.
  Widget ownerOpening({
    required bool desktop,
    required bool isArtist,
    required bool isInstitution,
    required Widget Function({required bool onCover}) tools,
    Widget Function(BuildContext context, double overhang)? below,
  }) {
    final profileProvider = Provider.of<ProfileProvider>(context);
    final web3Provider = Provider.of<Web3Provider?>(context);
    final l10n = AppLocalizations.of(context)!;
    final small = KubusFamilyType.of(context).small;
    final user = profileProvider.currentUser;
    final showActivityStatus = profileProvider.preferences.showActivityStatus;
    final wallet = user?.walletAddress ?? '';
    final cover = ProfileCover.owner(
      user,
      isArtist: isArtist,
      isInstitution: isInstitution,
    );
    return ProfileOpening(
      desktop: desktop,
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
        showStatusIndicator: showActivityStatus,
      ),
      identity: ProfileOpeningIdentity(
        name: user?.displayName ??
            user?.username ??
            l10n.profilePersonaArtEnthusiast,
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
        onEdit: editProfile,
        onPublicView: _openPublicPreview,
      ),
      tools: tools,
      addCover: HomeLink(
        ProfileOpeningText.addCover(context),
        editProfile,
        start: true,
      ),
      bio: ProfileOwnerPracticeBlock(
        bio: user?.bio ?? '',
        fieldOfWork: user?.artistInfo?.specialty ?? const <String>[],
        yearsActive: user?.artistInfo?.yearsActive ?? 0,
        emptyBioTitle: l10n.profileNoBioYetTitle,
        socialLinks:
            user?.social.isNotEmpty == true ? _socialLinks(user!.social) : null,
        status: [
          const EmailVerificationStatusBadge(
              padding: ProfileOwnerPracticeBlock.statusGap),
          UserActivityStatusLine(
            padding: ProfileOwnerPracticeBlock.statusGap,
            walletAddress: wallet,
            textAlign: TextAlign.start,
            textStyle: small,
          ),
          if (AppConfig.enableWeb3 &&
              (web3Provider?.hasWalletIdentity ?? false))
            Text(
              web3Provider!.formatAddress(web3Provider.walletAddress),
              style: small,
            ),
        ],
      ),
      figures: _statistics(
        profileProvider,
        desktop: desktop,
        includeWorks: isArtist || !isInstitution,
      ),
      below: below,
    );
  }

  Widget _statistics(
    ProfileProvider profileProvider, {
    required bool desktop,
    required bool includeWorks,
  }) {
    final profile = profileProvider.currentUser;
    final walletAddress = profile?.walletAddress;
    final wallet = (walletAddress ?? '').trim();
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: walletAddress,
      accountId: profile?.accountId,
      profileId: profile?.id,
    );
    return ProfileOwnerStatistics(
      desktop: desktop,
      includeWorks: includeWorks,
      postsCount: ownerData.postsReadSucceeded
          ? ownerPostsTotal(
              ownerData.postsReadCount,
              profileProvider.knownPostsCount,
              complete: ownerData.postsReadCount < ownerPostsPageSize,
            )
          : profileProvider.knownPostsCount,
      followersCount: profileProvider.knownFollowersCount,
      followingCount: profileProvider.knownFollowingCount,
      worksCount: ProfileScreenMethods.ownerArtworkCount(
        profileProvider,
        walletAddress,
        serverTotal: ownerData.artistAuthoredTotal,
        loadedCount: ownerData.artistArtworks.length,
      ),
      collectionsCount: profileProvider.knownCollectionsCount,
      onFollowers: wallet.isEmpty
          ? null
          : () => ProfileScreenMethods.showFollowers(context,
              walletAddress: wallet),
      onFollowing: wallet.isEmpty
          ? null
          : () => ProfileScreenMethods.showFollowing(context,
              walletAddress: wallet),
      onWorks: authorKey == null
          ? null
          : () =>
              ProfileScreenMethods.showArtworks(context, authorKey: authorKey),
      onCollections: () => ProfileScreenMethods.showCollections(context),
    );
  }

  /// The owner utilities, in their order; each page lays them out.
  List<Widget> utilitySquares() {
    final l10n = AppLocalizations.of(context)!;
    return [
      HomeSquare(KubusGlyph.share, l10n.commonShare, _shareProfile),
      HomeSquare(KubusGlyph.invite, l10n.profileInvitesTooltip, openInvites),
      HomeSquare(
        KubusGlyph.chart,
        ProfileOpeningText.figures(context),
        _openFigures,
      ),
      HomeSquare(
        KubusGlyph.settings,
        l10n.navigationScreenSettings,
        openSettings,
      ),
    ];
  }

  void _shareProfile() {
    final profile = context.read<ProfileProvider>().currentUser;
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
      sourceScreen: shareSource,
    );
  }

  void _openPublicPreview() {
    final profile = context.read<ProfileProvider>().currentUser;
    if (profile == null) return;
    final targetId = profile.publicProfileLookupId;
    if (targetId.isEmpty) return;
    openPreview(targetId, profile.username);
  }

  /// The full figures where this account has them, else the row on this page.
  void _openFigures() {
    final wallet =
        (context.read<ProfileProvider>().currentUser?.walletAddress ?? '')
            .trim();
    if (AppConfig.isFeatureEnabled('analytics') && wallet.isNotEmpty) {
      openAnalytics(wallet);
      return;
    }
    final target = _figuresKey.currentContext;
    if (target == null) return;
    unawaited(
      Scrollable.ensureVisible(
        target,
        alignment: 0.5,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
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
            _performanceStats(),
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

  Widget _performanceStats() {
    return Consumer3<ProfileProvider, ArtworkProvider, StatsProvider>(
      builder: (context, profileProvider, artworkProvider, statsProvider, _) {
        if (!statsProvider.analyticsEnabled) return const SizedBox.shrink();
        final l10n = AppLocalizations.of(context)!;
        final items = ProfileScreenMethods.ownerFigures(
          profileProvider,
          artworkProvider,
          statsProvider,
          l10n,
          walletlessAuthoredCount: ProfileScreenMethods.walletlessAuthoredCount(
            (profileProvider.currentUser?.walletAddress ?? '').trim(),
            serverTotal: ownerData.artistAuthoredTotal,
            loadedCount: ownerData.artistArtworks.length,
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            figuresHeading(l10n.profilePerformanceSectionTitle),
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

  /// The account part, after the public-facing sections.
  Widget accountPart() => ProfileAccountPart(
        onSaved: openSaved,
        onHistory: () => openPage(const ViewHistoryScreen()),
        onFigures: _openFiguresList,
        onHelp: () => openPage(const SupportCenterScreen()),
      );

  /// Which recognition parts the owner has something to see in.
  ({bool achievements, bool badges}) watchRecognition() => (
        achievements:
            context.watch<ProfileProvider>().preferences.showAchievements,
        badges: ProfileBadgesVerificationSection.isVisible(
          context.watch<AttestationProvider>(),
        ),
      );

  /// The first read of works, collections and events is still out.
  bool get relationsLoading =>
      ownerData.artistDataLoading && !ownerData.artistDataLoaded;
  bool get hasOwnWorks =>
      ownerData.artistArtworks.isNotEmpty ||
      ownerData.artistAuthorshipUnavailable;
  bool get collectionsVisible =>
      ownerData.artistCollections.isNotEmpty ||
      ownerData.artistCollectionsUnavailable ||
      relationsLoading;
  bool get eventsVisible =>
      ownerData.artistEvents.isNotEmpty ||
      ownerData.artistEventsUnavailable ||
      relationsLoading;

  VoidCallback? get _retryArtistData => ownerData.artistDataLoading
      ? null
      : () => ownerData.loadArtistData(context, force: true);

  Widget worksWall({bool showHeading = true}) => ProfileArtworkWallSection(
        title: AppLocalizations.of(context)!.exhibitionCreatorWorksStep,
        items: ownerData.artistArtworks,
        slantedTitle: true,
        showHeading: showHeading,
        isLoading: relationsLoading,
        loadFailed: ownerData.artistAuthorshipUnavailable,
        onRetry: _retryArtistData,
        onOpen: (id) => openArtwork(context, id, source: artworkSource),
      );

  Widget documentedWall() {
    final user = context.read<ProfileProvider>().currentUser;
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: user?.walletAddress,
      accountId: user?.accountId,
      profileId: user?.id,
    );
    return ProfileArtworkWallSection(
      title: AppLocalizations.of(context)!.profilePublicArtAddedTitle,
      items: ownerData.documentedArtworks,
      totalCount: ownerData.documentedArtworksTotal,
      slantedTitle: false,
      isLoading: relationsLoading,
      loadFailed: ownerData.documentedArtworksUnavailable,
      onRetry: _retryArtistData,
      onViewAll: authorKey == null
          ? null
          : () => ProfileScreenMethods.showDocumentedArtworks(
                context,
                profileKey: authorKey.wallet ??
                    authorKey.profileId ??
                    authorKey.accountId!,
                knownTotal: ownerData.documentedArtworksTotal,
                asOwner: true,
              ),
      onOpen: (id) => openArtwork(context, id, source: artworkSource),
    );
  }

  Widget collectionsSection(String title) => ProfileScreenMethods.collections(
        context,
        entries: ownerData.artistCollections,
        title: title,
        isLoading: relationsLoading,
        loadFailed: ownerData.artistCollectionsUnavailable,
        onRetry: _retryArtistData,
        onViewAll: () => ProfileScreenMethods.showCollections(context),
        openCollection: (id) =>
            openPage(CollectionDetailScreen(collectionId: id)),
      );

  Widget eventsSection(String title) => ProfileScreenMethods.events(
        context,
        entries: ownerData.artistEvents,
        title: title,
        isLoading: relationsLoading,
        loadFailed: ownerData.artistEventsUnavailable,
        onRetry: _retryArtistData,
      );

  /// [board]: the desktop board's column, which heads it itself.
  Widget postsSection({bool board = false}) {
    final l10n = AppLocalizations.of(context)!;
    final profile = context.read<ProfileProvider>();
    return FutureBuilder<List<CommunityPost>>(
      future: posts,
      builder: (context, snapshot) {
        final read = snapshot.data ?? const <CommunityPost>[];
        return ProfilePostsPreviewBlock(
          desktop: board,
          showHeading: !board,
          posts: read,
          isLoading: snapshot.connectionState == ConnectionState.waiting &&
              read.isEmpty,
          error: snapshot.hasError ? l10n.commonDidNotLoad : null,
          totalCount: ownerPostsTotal(read.length, profile.knownPostsCount,
              complete: read.length < ownerPostsPageSize),
          emptyText: l10n.profileNoPostsYetDescription,
          accentColor: context.read<ThemeProvider>().accentColor,
          onRetry: () async => retryPosts(),
          onOpenPost: (post) => openPage(PostDetailScreen(post: post)),
          onViewAll: () {
            final user = profile.currentUser;
            openPage(
              ProfileScreenMethods.postsHistory(
                context,
                desktop: desktopLayout,
                screen: (embedded) => ProfilePostsScreen(
                  userId: user?.accountId ?? user?.walletAddress ?? '',
                  username: user?.username,
                  displayName: user?.displayName,
                  embedded: embedded,
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _socialLinks(Map<String, String> social) {
    final links = <Widget>[];
    void add(String label, String url) => links.add(
          HomeLink(label, () => unawaited(_openSocialUrl(url)), start: true),
        );

    for (final (key, host) in const [
      ('twitter', 'x.com'),
      ('instagram', 'instagram.com'),
    ]) {
      if (social[key]?.isNotEmpty == true) {
        final handle = social[key]!.trim().replaceFirst('@', '');
        add('$host/$handle', 'https://$host/$handle');
      }
    }

    final website = social['website']?.trim() ?? '';
    if (website.isNotEmpty) {
      final hasScheme =
          website.startsWith('http://') || website.startsWith('https://');
      add(
        website
            .replaceAll(RegExp(r'^https?://'), '')
            .replaceAll(RegExp(r'/$'), ''),
        hasScheme ? website : 'https://$website',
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
    if (!mounted) return;
    if (!opened) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.commonActionFailedToast),
        ),
      );
    }
  }
}
