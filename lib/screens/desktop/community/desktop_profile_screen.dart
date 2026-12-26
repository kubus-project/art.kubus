import 'dart:async';

import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import '../../../widgets/common/artwork_wall.dart';
import 'package:flutter/material.dart';
import '../../../widgets/profile/profile_section_heading.dart';
import '../../../widgets/profile/profile_identity_hero.dart';
import '../../../widgets/profile/profile_owner_roles.dart';
import '../../../widgets/profile/profile_owner_identity.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../utils/profile_data_key.dart';
import '../../../widgets/inline_loading.dart';
import 'package:provider/provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../utils/kubus_date_format.dart';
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
import '../../../services/stored_wallet_address.dart';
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
import '../../../models/artwork.dart';
import 'desktop_profile_edit_screen.dart';
import '../../../widgets/avatar_widget.dart';
import '../../../widgets/user_activity_status_line.dart';
import '../../../utils/restoring_scroll_controller.dart';
import '../../community/profile_screen_methods.dart';
import '../../community/profile_section_order.dart';
import '../../../widgets/email_verification_status_badge.dart';
import '../../../widgets/profile/profile_account_health_section.dart';
import '../../../widgets/profile/profile_achievements_preview_section.dart';
import '../../../widgets/profile/profile_badges_verification_section.dart';
import '../../../widgets/profile/profile_page_body.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/profile/family_page_measure.dart';
import '../../../widgets/states/kubus_product_states.dart';
import '../../../widgets/common/kubus_square_title.dart';
import '../components/desktop_widgets.dart';
import '../desktop_shell.dart';
import '../../art/collection_detail_screen.dart';
import '../../collab/invites_inbox_screen.dart';
import '../../activity/view_history_screen.dart';
import '../../support_center_screen.dart';
import '../../../config/config.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../activity/advanced_analytics_screen.dart';
import '../../../widgets/community/community_post_card.dart';
import '../../../widgets/community/community_post_media_carousel.dart';
import '../../../widgets/glass_components.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../widgets/kubus_snackbar.dart';

/// The owner's desktop profile on the shared family page grid.
class ProfileScreen extends StatefulWidget with DesktopPageHead {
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
  final _scrollController = RestoringScrollController();
  Future<List<CommunityPost>>? _postsFuture;
  String _postsScope = '';
  bool _didScheduleDataFetch = false;
  bool _artistDataRequested = false;
  bool _artistDataLoading = false;
  bool _artistDataLoaded = false;
  List<Map<String, dynamic>> _artistArtworks = [];
  int? _artistAuthoredTotal;
  List<Map<String, dynamic>> _artistDocumentedArtworks = [];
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
      _postsFuture = _loadUserPosts();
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
            child: RefreshIndicator(
              onRefresh: _handleRefresh,
              color: KubusColorRoles.of(context).active,
              child: SingleChildScrollView(
                key: const PageStorageKey<String>('own-profile'),
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                child: LayoutBuilder(builder: (context, constraints) {
                  final grid = KubusGrid.forWidth(constraints.maxWidth);
                  final useDesktopBoard = constraints.maxWidth >= 1200;
                  return Padding(
                    // The board places its own columns; the single column
                    // keeps the gutter here, once.
                    padding: useDesktopBoard
                        ? EdgeInsets.zero
                        : EdgeInsets.only(
                            left:
                                grid.gutter - CommunityPostCard.flatActionReach,
                            right: grid.gutter,
                          ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height:
                              useDesktopBoard ? KubusSpace.s34 : KubusSpace.s55,
                        ),
                        if (!useDesktopBoard) ...[
                          _onColumn(_buildHeader()),
                          const SizedBox(height: KubusSpace.s34),
                        ],
                        Padding(
                          padding: EdgeInsets.only(
                            left: useDesktopBoard
                                ? 0
                                : CommunityPostCard.flatActionReach,
                          ),
                          child: _buildOwnerHead(
                            themeProvider,
                            profileProvider,
                            isArtist,
                            isInstitution,
                            useDesktopBoard: useDesktopBoard,
                            grid: grid,
                          ),
                        ),
                        if (useDesktopBoard)
                          Padding(
                            padding: EdgeInsets.only(
                              left: grid.readingX,
                              right: grid.gutter,
                            ),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 669),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: _ownerTools(
                                  isArtist: isArtist,
                                  isInstitution: isInstitution,
                                ),
                              ),
                            ),
                          )
                        else if (GalleryHostScope.maybeOf(context)
                                ?.published
                                ?.automatic ==
                            false) ...[
                          ...composeProfileSections<Widget>(
                            order: gallerySectionOrder(
                                    context, ownerProfileSections)
                                .where(
                              (section) =>
                                  section != ProfileSection.identity &&
                                  section != ProfileSection.ownerTools,
                            ),
                            gap: (_, __) =>
                                const SizedBox(height: KubusSpace.s34),
                            build: (section) => _sectionOnColumn(
                              section,
                              section == ProfileSection.stats
                                  ? [
                                      _buildOwnerStatistics(
                                        profileProvider,
                                        includeWorks:
                                            isArtist || !isInstitution,
                                      ),
                                      _buildOwnerCover(
                                        isArtist: isArtist,
                                        isInstitution: isInstitution,
                                      ),
                                    ]
                                  : _contentSectionWidgets(
                                      section,
                                      themeProvider,
                                      isArtist: isArtist,
                                      isInstitution: isInstitution,
                                    ),
                            ),
                          ),
                          for (final tool in _ownerTools(
                            isArtist: isArtist,
                            isInstitution: isInstitution,
                          ))
                            _onColumn(tool),
                        ] else
                          _buildSingleColumnContent(
                            themeProvider: themeProvider,
                            profileProvider: profileProvider,
                            isArtist: isArtist,
                            isInstitution: isInstitution,
                          ),
                        const SizedBox(height: KubusSpace.s55),
                      ],
                    ),
                  );
                }),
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

  /// What one [ProfileSection] contributes to the content column(s) of "My
  /// profile"; empty when the section does not apply to this profile. Identity
  /// (the card above), the statistics after practice and the owner's tools are laid out
  /// full width by the callers, not here.
  List<Widget> _contentSectionWidgets(
    ProfileSection section,
    ThemeProvider themeProvider, {
    required bool isArtist,
    required bool isInstitution,
  }) {
    const gap = SizedBox(height: KubusSpace.s21);
    switch (section) {
      case ProfileSection.work:
        // Events remain role-gated. Authored works and public collections are
        // profile content, so show their bands to any owner when populated.
        return [
          if (isArtist) ...[
            GalleryPanel(
              fallback: _buildArtistPortfolioSection(),
            ),
            if (_artistDocumentedArtworks.isNotEmpty) ...[
              gap,
              _buildArtistDocumentedSection(),
            ],
            gap,
            _buildArtistCollectionsSection(),
            gap,
            _buildArtistEventsSection(),
          ] else if (isInstitution) ...[
            _buildInstitutionEventsSection(),
            gap,
            _buildInstitutionCollectionsSection(),
          ] else if (_hasPublicWork) ...[
            if (_artistArtworks.isNotEmpty || _artistAuthorshipUnavailable)
              GalleryPanel(
                fallback: _buildArtistPortfolioSection(),
              ),
            if (_artistDocumentedArtworks.isNotEmpty) ...[
              if (_artistArtworks.isNotEmpty) gap,
              _buildArtistDocumentedSection(),
            ],
            if (_artistCollections.isNotEmpty) ...[
              if (_artistArtworks.isNotEmpty ||
                  _artistDocumentedArtworks.isNotEmpty)
                gap,
              _buildArtistCollectionsSection(),
            ],
          ],
        ];
      case ProfileSection.activity:
        return [_buildPostsSection(themeProvider)];
      case ProfileSection.recognition:
        final showAchievements =
            context.watch<ProfileProvider>().preferences.showAchievements;
        final showAttestations = ProfileBadgesVerificationSection.isVisible(
          context.watch<AttestationProvider>(),
        );
        return [
          if (showAchievements) _buildAchievementsSection(),
          if (showAttestations) ...[
            if (showAchievements) gap,
            _buildBadgesVerificationSection(),
          ],
        ];
      case ProfileSection.publicArt:
      // Reached through the Artworks statistic below.
      case ProfileSection.identity:
      case ProfileSection.stats:
      case ProfileSection.ownerTools:
        return const <Widget>[];
    }
  }

  /// A column of the shared hierarchy: [sections] in canonical order, with the
  /// ones that do not apply left out.
  Widget _contentColumn(
    Iterable<ProfileSection> sections,
    ThemeProvider themeProvider, {
    required bool isArtist,
    required bool isInstitution,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: composeProfileSections<Widget>(
        order: sections,
        gap: (previous, next) => const SizedBox(height: KubusSpace.s21),
        build: (section) => _sectionOnColumn(
          section,
          _contentSectionWidgets(
            section,
            themeProvider,
            isArtist: isArtist,
            isInstitution: isInstitution,
          ),
        ),
      ),
    );
  }

  /// The narrative between the identity and the statistics after practice, in
  /// canonical order.
  static final List<ProfileSection> _narrativeSections = publicProfileSections
      .where((section) =>
          section != ProfileSection.identity && section != ProfileSection.stats)
      .toList(growable: false);

  /// Single column when the owner board does not fit, in canonical order.
  Widget _buildSingleColumnContent({
    required ThemeProvider themeProvider,
    required ProfileProvider profileProvider,
    required bool isArtist,
    required bool isInstitution,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _onColumn(
          _buildOwnerStatistics(
            profileProvider,
            includeWorks: isArtist || !isInstitution,
          ),
        ),
        _onColumn(
          _buildOwnerCover(
            isArtist: isArtist,
            isInstitution: isInstitution,
          ),
        ),
        const SizedBox(height: KubusSpace.s34),
        _contentColumn(
          _narrativeSections,
          themeProvider,
          isArtist: isArtist,
          isInstitution: isInstitution,
        ),
        for (final tool in _ownerTools(
          isArtist: isArtist,
          isInstitution: isInstitution,
        ))
          _onColumn(tool),
      ],
    );
  }

  /// [ProfileSection.ownerTools]: account health, saved items, what the owner
  /// has viewed and performance. After the public-facing sections, as one
  /// clearly separate block, never inside the profile narrative.
  List<Widget> _ownerTools({
    required bool isArtist,
    required bool isInstitution,
  }) {
    final l10n = AppLocalizations.of(context)!;
    const gap = SizedBox(height: KubusSpace.s21);
    return [
      const SizedBox(height: KubusSpace.s89),
      Divider(
        height: KubusSizes.hairline,
        thickness: KubusSizes.hairline,
      ),
      gap,
      Semantics(
        header: true,
        child: Text(
          l10n.settingsGroupAccount,
          style: KubusFamilyType.of(context).subheading,
        ),
      ),
      const SizedBox(height: KubusSpace.s13),
      const ProfileAccountHealthSection(bottomSpacing: KubusSpace.s21),
      _buildSavedItemsSection(),
      if (!isArtist && !isInstitution) ...[
        gap,
        _buildViewedArtworksSection(),
      ],
      gap,
      _buildPerformanceStatsSection(),
      const SizedBox(height: KubusSpace.s13),
      Wrap(
        spacing: KubusSpace.s21,
        runSpacing: KubusSpace.s8,
        children: [
          HomeLink(
            l10n.profileMenuViewHistoryTitle,
            () => _openDesktopShellAwareScreen(const ViewHistoryScreen()),
            start: true,
          ),
          HomeLink(
            l10n.profileMenuHelpSupportTitle,
            () => _openDesktopShellAwareScreen(const SupportCenterScreen()),
            start: true,
          ),
        ],
      ),
    ];
  }

  /// Owner utility actions use the same canonical square controls as the
  /// public profile and the community overlay, so all five profile surfaces
  /// share one action vocabulary, hit area and focus treatment.
  Widget _buildUtilityActions() {
    final l10n = AppLocalizations.of(context)!;
    final wallet =
        (context.read<ProfileProvider>().currentUser?.walletAddress ?? '')
            .trim();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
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
        if (AppConfig.isFeatureEnabled('analytics') && wallet.isNotEmpty)
          HomeSquare(
            KubusGlyph.chart,
            l10n.navigationScreenAnalytics,
            () => _openAnalyticsDialog(wallet),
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
      ],
    );
  }

  /// Standalone (not pushed in the shell): the page title leads its own
  /// header row with the same utilities.
  Widget _buildHeader() {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: KubusSquareTitle(
            title: l10n.commonYou,
            slant: KubusSlant.falling,
            headingLevel: 1,
          ),
        ),
        _buildUtilityActions(),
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

  Widget _buildSavedItemsSection() {
    return Consumer2<SavedItemsProvider, ArtworkProvider>(
      builder: (context, savedProvider, artworkProvider, _) {
        final l10n = AppLocalizations.of(context)!;
        final savedIds = savedProvider.getSortedSavedIds(type: 'artwork');
        final savedArtworks = savedIds
            .map(artworkProvider.getArtworkById)
            .whereType<Artwork>()
            .take(6)
            .toList(growable: false);

        final wallItems = savedArtworks
            .map(
              (artwork) => ArtworkWallItem(
                id: artwork.id,
                title: artwork.title,
                credit: artwork.artist,
                imageUrl: artwork.imageUrl,
                onOpen: () => openArtwork(
                  context,
                  artwork.id,
                  source: 'desktop_profile_saved_items',
                ),
              ),
            )
            .toList(growable: false);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfileSectionHeading(
              l10n.profileMenuSavedItemsTitle,
              subtitle: savedIds.isEmpty
                  ? null
                  : l10n.savedItemsSummaryCount(savedIds.length),
              action: l10n.commonViewAll,
              onAction: () => _navigateToSavedItems(
                showClearAll: savedProvider.totalSavedCount > 0,
              ),
            ),
            const SizedBox(height: KubusSpace.s13),
            if (savedIds.isEmpty)
              Text(
                l10n.savedItemsEmptySectionDescription(
                  l10n.savedItemsArtworkLabel,
                ),
                style: KubusFamilyType.of(context).small,
              )
            else if (wallItems.isEmpty)
              Text(
                l10n.savedItemsSummaryCount(savedIds.length),
                style: KubusFamilyType.of(context).small,
              )
            else
              ArtworkWall(
                items: wallItems,
                pageSize: 6,
                riseToRight: true,
              ),
          ],
        );
      },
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
    required KubusGrid grid,
  }) {
    final user = profileProvider.currentUser;
    final web3Provider = Provider.of<Web3Provider?>(context);
    final l10n = AppLocalizations.of(context)!;
    final ownerSmall = KubusFamilyType.of(context).small;
    final media = ProfileCover.owner(
      user,
      isArtist: isArtist,
      isInstitution: isInstitution,
    );
    final wallet = user?.walletAddress ?? '';
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: wallet,
      accountId: user?.accountId,
      profileId: user?.id,
    );
    final displayName = user?.displayName ?? user?.username ?? 'Art Enthusiast';
    final avatarRadius = useDesktopBoard ? 104.5 : 67.0;
    final portrait = ProfileOwnerPortrait(
      label: l10n.profileChangePictureLabel,
      onPressed: _editProfile,
      avatar: AvatarWidget(
        subjectId: media.subjectId,
        isInstitution: isInstitution,
        wallet: wallet,
        displayName: user?.displayName,
        avatarUrl: user?.avatar,
        radius: avatarRadius,
        borderWidth: 0,
        borderColor: Colors.transparent,
        enableProfileNavigation: false,
        showStatusIndicator: _showActivityStatus,
      ),
    );
    final identity = ProfileOwnerIdentityText(
      displayName: displayName,
      handle: user?.username,
      roleLabel: isInstitution
          ? l10n.settingsRoleInstitutionTitle
          : isArtist
              ? l10n.settingsRoleArtistTitle
              : null,
      desktop: true,
    );
    final utilityRow = _buildUtilityActions();
    final actions = useDesktopBoard
        ? SizedBox(
            width: 208,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ProfileOwnerActions(
                  editLabel: l10n.settingsEditProfileTileTitle,
                  onEdit: _editProfile,
                  width: 208,
                ),
                const SizedBox(height: KubusSpace.s8),
                utilityRow,
              ],
            ),
          )
        : ProfileOwnerActions(
            editLabel: l10n.settingsEditProfileTileTitle,
            onEdit: _editProfile,
          );
    final practice = ProfileOwnerPracticeBlock(
      bio: user?.bio ?? '',
      fieldOfWork: user?.artistInfo?.specialty ?? const <String>[],
      yearsActive: user?.artistInfo?.yearsActive ?? 0,
      emptyBioTitle: l10n.profileNoBioYetTitle,
      socialLinks: user?.social.isNotEmpty == true
          ? _buildSocialLinks(user!.social)
          : null,
      status: [
        const EmailVerificationStatusBadge(),
        UserActivityStatusLine(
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
    final statistics = ProfileOwnerStatistics(
      includeWorks: isArtist || !isInstitution,
      postsCount: profileProvider.knownPostsCount,
      followersCount: profileProvider.knownFollowersCount,
      followingCount: profileProvider.knownFollowingCount,
      worksCount: _knownOwnerArtworkCount(profileProvider, wallet),
      collectionsCount: profileProvider.knownCollectionsCount,
      onFollowers: wallet.trim().isEmpty
          ? null
          : () => ProfileScreenMethods.showFollowers(
                context,
                walletAddress: wallet,
              ),
      onFollowing: wallet.trim().isEmpty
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
    final publicIdentity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        practice,
        if (useDesktopBoard) ...[
          const SizedBox(height: KubusSpace.s21),
          statistics,
        ],
      ],
    );
    final cover = media.hasImage
        ? SizedBox(
            width: 324,
            child: ProfileCoverMedia(
              cover: media,
              semanticLabel: displayName,
              unobstructed: true,
            ),
          )
        : null;

    if (useDesktopBoard) {
      return Padding(
        padding: EdgeInsets.only(left: grid.titleX, right: grid.gutter),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: grid.titleWidth - grid.gap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  KubusSquareTitle(
                    title: l10n.commonYou,
                    slant: KubusSlant.falling,
                    headingLevel: 1,
                  ),
                  const SizedBox(height: KubusSpace.s21),
                  portrait,
                ],
              ),
            ),
            SizedBox(width: grid.gap - CommunityPostCard.flatActionReach),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _onColumn(Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: identity),
                      const SizedBox(width: KubusSpace.s21),
                      actions,
                    ],
                  )),
                  const SizedBox(height: KubusSpace.s21),
                  _onColumn(Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 669),
                          child: publicIdentity,
                        ),
                      ),
                      if (cover != null) ...[
                        const SizedBox(width: KubusSpace.s55),
                        cover,
                      ],
                    ],
                  )),
                  const SizedBox(height: KubusSpace.s55),
                  _buildBoardSections(
                    themeProvider: themeProvider,
                    isArtist: isArtist,
                    isInstitution: isInstitution,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            portrait,
            const SizedBox(width: KubusSpace.s21),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  identity,
                  const SizedBox(height: KubusSpace.s21),
                  actions,
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: KubusSpace.s21),
        publicIdentity,
      ],
    );
  }

  Widget _buildOwnerCover({
    required bool isArtist,
    required bool isInstitution,
  }) {
    final user = context.read<ProfileProvider>().currentUser;
    final cover = ProfileCover.owner(
      user,
      isArtist: isArtist,
      isInstitution: isInstitution,
    );
    if (!cover.hasImage) return const SizedBox.shrink();
    final displayName = user?.displayName ??
        user?.username ??
        AppLocalizations.of(context)!.profilePersonaArtEnthusiast;
    return ProfileCoverMedia(
      cover: cover,
      semanticLabel: displayName,
    );
  }

  /// Section order and columns follow the desktop profile board: Works, then
  /// documented items beside Posts, then recognition.
  Widget _buildBoardSections({
    required ThemeProvider themeProvider,
    required bool isArtist,
    required bool isInstitution,
  }) {
    final documentedIsVisible = _artistDocumentedArtworks.isNotEmpty ||
        _artistDocumentedUnavailable ||
        (_artistDataLoading && !_artistDataLoaded);
    final authoredIsVisible = _artistArtworks.isNotEmpty ||
        _artistAuthorshipUnavailable ||
        (_artistDataLoading && !_artistDataLoaded);
    final collectionsAreVisible =
        _artistCollections.isNotEmpty || _artistCollectionsUnavailable;
    // With nothing to stand beside them, Posts take the first column and
    // recognition the second: never a blank half next to a title.
    final eventsAreVisible = (isArtist || isInstitution) &&
        (_artistEvents.isNotEmpty || _artistEventsUnavailable);
    final relationsLoad =
        (isArtist || isInstitution) && _artistDataLoading && !_artistDataLoaded;
    final postsLead = !documentedIsVisible &&
        !collectionsAreVisible &&
        !eventsAreVisible &&
        !relationsLoad;
    final showAchievements =
        context.watch<ProfileProvider>().preferences.showAchievements;
    final showAttestations = ProfileBadgesVerificationSection.isVisible(
      context.watch<AttestationProvider>(),
    );
    final showRecognition = showAchievements || showAttestations;
    final posts = _buildPostsSection(themeProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isArtist || authoredIsVisible)
          _onColumn(_buildArtistPortfolioSection()),
        const SizedBox(height: KubusSpace.s55),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (postsLead) posts,
                  if (documentedIsVisible)
                    _onColumn(_buildArtistDocumentedSection()),
                  if (isInstitution) ...[
                    _onColumn(_buildInstitutionEventsSection()),
                    const SizedBox(height: KubusSpace.s34),
                    _onColumn(_buildInstitutionCollectionsSection()),
                  ] else if (isArtist) ...[
                    const SizedBox(height: KubusSpace.s34),
                    _onColumn(_buildArtistCollectionsSection()),
                    const SizedBox(height: KubusSpace.s34),
                    _onColumn(_buildArtistEventsSection()),
                  ] else if (collectionsAreVisible)
                    _onColumn(_buildOwnerCollectionsSection(
                      title: AppLocalizations.of(context)!
                          .userProfileCollectionsTitle,
                      showViewAll: true,
                    )),
                ],
              ),
            ),
            const SizedBox(
              width: KubusSpace.s55 - CommunityPostCard.flatActionReach,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!postsLead) ...[
                    posts,
                    if (showRecognition) const SizedBox(height: KubusSpace.s55),
                  ],
                  if (showAchievements) _onColumn(_buildAchievementsSection()),
                  if (showAchievements && showAttestations)
                    const SizedBox(height: KubusSpace.s34),
                  if (showAttestations)
                    _onColumn(_buildBadgesVerificationSection()),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOwnerStatistics(
    ProfileProvider profileProvider, {
    required bool includeWorks,
  }) {
    final profile = profileProvider.currentUser;
    final wallet = profile?.walletAddress;
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: wallet,
      accountId: profile?.accountId,
      profileId: profile?.id,
    );
    return ProfileOwnerStatistics(
      includeWorks: includeWorks,
      postsCount: profileProvider.knownPostsCount,
      followersCount: profileProvider.knownFollowersCount,
      followingCount: profileProvider.knownFollowingCount,
      worksCount: _knownOwnerArtworkCount(profileProvider, wallet),
      collectionsCount: profileProvider.knownCollectionsCount,
      onFollowers: (wallet ?? '').trim().isEmpty
          ? null
          : () => ProfileScreenMethods.showFollowers(
                context,
                walletAddress: wallet,
              ),
      onFollowing: (wallet ?? '').trim().isEmpty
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

  Widget _buildArtistPortfolioSection() {
    final l10n = AppLocalizations.of(context)!;
    final isLoading = _artistDataLoading && !_artistDataLoaded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProfileArtworkWallSection(
          title: l10n.exhibitionCreatorWorksStep,
          items: _artistArtworks,
          slantedTitle: true,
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
    return ProfileArtworkWallSection(
      title: l10n.profilePublicArtAddedTitle,
      subtitle: l10n.profilePublicArtAddedSubtitle,
      items: _artistDocumentedArtworks,
      slantedTitle: false,
      isLoading: _artistDataLoading && !_artistDataLoaded,
      loadFailed: _artistDocumentedUnavailable,
      onRetry:
          _artistDataLoading ? null : () => _maybeLoadArtistData(force: true),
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
      final countLabel = collection.artworkCount == null
          ? null
          : l10n.userProfileArtworksCountLabel(collection.artworkCount!);
      rows.add(
        ProfileCollectionRelationRow(
          title: collection.title,
          countLabel: countLabel,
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
              : _formatEventDate(event.startWall),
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

  Widget _buildViewedArtworksSection() {
    return Consumer<ArtworkProvider>(
      builder: (context, artworkProvider, _) {
        final l10n = AppLocalizations.of(context)!;
        final entries = artworkProvider.viewHistoryEntries.take(6);
        final wallItems = <ArtworkWallItem>[];
        for (final entry in entries) {
          final artwork = artworkProvider.getArtworkById(entry.artworkId);
          if (artwork == null) continue;
          wallItems.add(
            ArtworkWallItem(
              id: artwork.id,
              title: artwork.title,
              credit: artwork.artist,
              imageUrl: artwork.imageUrl,
              onOpen: () => openArtwork(
                context,
                artwork.id,
                source: 'desktop_profile_viewed_items',
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfileSectionHeading(
              l10n.desktopProfileRecentlyViewedTitle,
            ),
            const SizedBox(height: KubusSpace.s21),
            if (artworkProvider.historyUnreadable)
              // A failed read must not spin for ever.
              Wrap(
                spacing: KubusSpace.s13,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    l10n.stateReadFailedTitle,
                    style: KubusFamilyType.of(context).small,
                  ),
                  HomeLink(
                    l10n.commonRetry,
                    () => unawaited(artworkProvider.ensureHistoryLoaded()),
                    start: true,
                  ),
                ],
              )
            else if (!artworkProvider.historyLoaded)
              const InlineLoading(width: 40, height: 40)
            else if (wallItems.isEmpty)
              Text(
                l10n.desktopProfileNoViewedArtworksDescription,
                style: KubusFamilyType.of(context).small,
              )
            else
              ArtworkWall(
                items: wallItems,
                pageSize: 6,
                riseToRight: true,
              ),
          ],
        );
      },
    );
  }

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
              Text(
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

  Widget _buildPostsSection(ThemeProvider themeProvider) {
    final l10n = AppLocalizations.of(context)!;
    final profile = context.read<ProfileProvider>();
    return FutureBuilder<List<CommunityPost>>(
      future: _postsFuture ?? _loadUserPosts(),
      builder: (context, snapshot) {
        final posts = snapshot.data ?? const <CommunityPost>[];
        return ProfilePostsPreviewBlock(
          desktop: true,
          posts: posts,
          isLoading: snapshot.connectionState == ConnectionState.waiting,
          error: snapshot.hasError ? l10n.commonDidNotLoad : null,
          totalCount: ownerPostsTotal(posts.length, profile.knownPostsCount),
          emptyText: l10n.profileNoPostsYetDescription,
          accentColor: themeProvider.accentColor,
          onRetry: () async => setState(() => _postsFuture = _loadUserPosts()),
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

  /// A post's action row reaches past the column's edge, so its icons stand on
  /// it; every other part is set back by the same distance.
  static Widget _onColumn(Widget child) => Padding(
        padding: const EdgeInsets.only(left: CommunityPostCard.flatActionReach),
        child: child,
      );

  static List<Widget> _sectionOnColumn(
    ProfileSection section,
    List<Widget> widgets,
  ) =>
      section == ProfileSection.activity
          ? widgets
          : [for (final widget in widgets) _onColumn(widget)];

  // Helper methods
  Future<void> _handleRefresh() async {
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final taskProvider = context.read<TaskProvider>();
    final wallet = await _resolveCurrentWallet();

    if (!mounted) return;
    setState(() {
      _postsFuture = _loadUserPosts();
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

    if (wallet != null && wallet.isNotEmpty) {
      try {
        await profileProvider.loadProfile(wallet);
      } catch (_) {}
    }
  }

  Future<String?> _resolveCurrentWallet() async {
    if (!AppConfig.web3Enabled) return null;
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final wallet = profileProvider.currentUser?.walletAddress;
    if (wallet != null && wallet.isNotEmpty) return wallet;
    final prefs = await SharedPreferences.getInstance();
    return StoredWalletAddress.read(prefs, const <String>['wallet_address']);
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
      _postsFuture = _loadUserPosts();
    });
  }

  Future<List<CommunityPost>> _loadUserPosts() async {
    final api = BackendApiService();
    final accountId = AppConfig.web3Enabled ? '' : _currentPostsAccountId;
    final scope = _currentPostsScope;
    final epoch = api.authSessionEpoch;
    final wallet = AppConfig.web3Enabled ? await _resolveCurrentWallet() : null;
    bool isCurrentAccount() =>
        epoch == api.authSessionEpoch && scope == _currentPostsScope;
    if (!mounted ||
        !isCurrentAccount() ||
        (AppConfig.web3Enabled
            ? (wallet == null || wallet.isEmpty)
            : accountId.isEmpty)) {
      return [];
    }
    try {
      final savedItemsProvider = context.read<SavedItemsProvider>();
      final posts = AppConfig.web3Enabled
          ? await api.getCommunityPosts(
              page: 1, limit: 50, authorWallet: wallet)
          : await CommunityService.loadAccountPosts(accountId);
      if (!mounted || !isCurrentAccount()) return [];
      await CommunityService.loadSavedInteractions(
        posts,
        savedItemsProvider: savedItemsProvider,
        isCurrentAccount: AppConfig.web3Enabled ? null : isCurrentAccount,
      );
      if (!mounted || !isCurrentAccount()) return [];
      context
          .read<CommunityInteractionsProvider>()
          .hydratePostsFromServer(posts);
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
      generation: generation,
      identity: identity,
      loadEvents: isArtist || isInstitution,
    );
  }

  bool get _hasPublicWork =>
      _artistArtworks.isNotEmpty ||
      _artistDocumentedArtworks.isNotEmpty ||
      _artistCollections.isNotEmpty ||
      _artistAuthorshipUnavailable ||
      _artistDocumentedUnavailable ||
      _artistCollectionsUnavailable;

  Future<void> _loadArtistData(String walletAddress,
      {required String eventsKey,
      String legacyWallet = '',
      String linkedWallet = '',
      String? authorProfileId,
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
          final eventsResponse = await api.listEventsForProfile(limit: 100);
          if (!_isArtistDataCurrent(generation, identity)) return;
          final filteredEvents = eventsResponse
              .where((event) => profileEventBelongsToWallet(event, eventsKey))
              .take(6)
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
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
    if (wallet.isEmpty && profileId.isEmpty) return;
    ShareService().showShareSheet(
      context,
      target: ShareTarget.profile(
        walletAddress: wallet.isEmpty ? null : wallet,
        profileId: wallet.isEmpty ? profileId : null,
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

  String _formatEventDate(DateTime? date) {
    final l10n = AppLocalizations.of(context)!;
    if (date == null) return l10n.commonTba;
    return KubusDateFormat.range(
          date,
          date,
          locale: Localizations.localeOf(context).toLanguageTag(),
        ) ??
        l10n.commonTba;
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
