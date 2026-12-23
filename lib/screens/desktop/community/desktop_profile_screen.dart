import 'dart:async';

import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import '../../../widgets/common/kubus_screen_header.dart';
import 'package:flutter/material.dart';
import '../../../widgets/profile/profile_identity_hero.dart';
import '../../../widgets/profile/profile_owner_roles.dart';
import '../../../widgets/profile/profile_owner_identity.dart';
import '../../../utils/profile_data_key.dart';
import '../../../widgets/inline_loading.dart';
import 'package:provider/provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../utils/kubus_count_format.dart';
import '../../../utils/kubus_date_format.dart';
import '../../../utils/profile_handle.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../providers/themeprovider.dart';
import '../../../providers/web3provider.dart';
import '../../../providers/profile_provider.dart';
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
import '../../../utils/app_color_utils.dart';
import '../../../widgets/detail/profile_utility_actions.dart';
import '../../../utils/profile_showcase_normalizer.dart';
import '../../../community/community_interactions.dart';
import '../../web3/achievements/achievements_page.dart';
import '../desktop_settings_screen.dart';
import '../../activity/saved_items_screen.dart';
import '../../community/post_detail_screen.dart';
import '../../../models/artwork.dart';
import 'desktop_profile_edit_screen.dart';
import '../../../widgets/avatar_widget.dart';
import '../../../widgets/user_activity_status_line.dart';
import '../../../utils/restoring_scroll_controller.dart';
import '../../../widgets/empty_state_card.dart';
import '../../../widgets/detail/detail_shell_components.dart';
import '../../../utils/kubus_entity_semantics.dart';
import '../../../widgets/common/kubus_entity_card.dart';
import '../../community/profile_screen_methods.dart';
import '../../community/profile_section_order.dart';
import '../../../widgets/email_verification_status_badge.dart';
import '../../../widgets/profile/profile_account_health_section.dart';
import '../../../widgets/profile/profile_achievements_preview_section.dart';
import '../../../widgets/profile/profile_badges_verification_section.dart';
import '../../../utils/app_animations.dart';
import '../../../utils/design_tokens.dart';
import '../../../widgets/common/kubus_action_tile.dart';
import '../../../utils/kubus_brand_colors.dart';
import '../components/desktop_widgets.dart';
import '../desktop_shell.dart';
import '../../art/collection_detail_screen.dart';
import '../../collab/invites_inbox_screen.dart';
import '../../activity/view_history_screen.dart';
import '../../../config/config.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../activity/advanced_analytics_screen.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import '../../../widgets/common/kubus_stat_card.dart';
import '../../../widgets/common/kubus_social_link_chip.dart';
import '../../../widgets/community/community_post_card.dart';
import 'package:url_launcher/url_launcher.dart';

/// Desktop profile screen with clean card-based layout
/// Features: Profile header, stats cards, achievements, posts feed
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

class _ProfileScreenState extends State<ProfileScreen>
    with TickerProviderStateMixin {
  late AnimationController _animationController;
  final _scrollController = RestoringScrollController();
  Future<List<CommunityPost>>? _postsFuture;
  String _postsAccountId = '';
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
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _animationController.forward();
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
      if (!AppConfig.web3Enabled) _postsAccountId = _currentPostsAccountId;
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
    _animationController.dispose();
    super.dispose();
  }

  void _handleAccountIdentityChanged() {
    _reloadStorePostsIfAccountChanged();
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
    });
  }

  @override
  Widget build(BuildContext context) => GalleryHostScope(
        type: GalleryHostType.profile,
        hostId: context.watch<ProfileProvider>().currentUser?.id,
        builder: _buildProfileWithGallery,
      );

  Widget _buildProfileWithGallery(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final profileProvider = Provider.of<ProfileProvider>(context);
    final verification = Provider.of<AccountVerificationProvider>(context);
    final animationTheme = context.animationTheme;
    final hosted = DesktopPagePresentation.maybeOf(context) != null;
    final isEmbeddedSubScreen =
        !hosted && (DesktopShellScope.of(context)?.canPop ?? false);
    final screenWidth = MediaQuery.of(context).size.width;
    final isLarge = screenWidth >= 1200;

    final (:isArtist, :isInstitution) =
        ownerProfileRoles(profileProvider.currentUser, verification);

    final body = Scaffold(
      backgroundColor: Colors.transparent,
      body: CommunityMediaViewport(
          child: AnimatedBuilder(
        animation: _animationController,
        builder: (context, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: _animationController,
              curve: animationTheme.fadeCurve,
            ),
            child: RefreshIndicator(
              onRefresh: _handleRefresh,
              color: KubusColorRoles.of(context).active,
              child: SingleChildScrollView(
                key: const PageStorageKey<String>('own-profile'),
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.symmetric(horizontal: isLarge ? 32 : 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: LayoutBuilder(builder: (context, constraints) {
                      // Leave a reading column between the portrait and
                      // recognition rails before moving content onto the board.
                      final useDesktopBoard =
                          isLarge && constraints.maxWidth >= 960;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: useDesktopBoard && !isEmbeddedSubScreen
                                ? DetailSpacing.xxl + KubusSpacing.sm
                                : DetailSpacing.xl,
                          ),
                          if (!isEmbeddedSubScreen && !useDesktopBoard) ...[
                            if (hosted)
                              Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: _buildUtilityActions())
                            else
                              _buildHeader(),
                            const SizedBox(height: DetailSpacing.xl),
                          ],
                          _buildProfileCard(themeProvider, profileProvider,
                              isArtist, isInstitution,
                              isEmbeddedSubScreen: isEmbeddedSubScreen,
                              useDesktopBoard: useDesktopBoard),
                          const SizedBox(height: DetailSpacing.xl),
                          if (useDesktopBoard) ...[
                            ..._ownerTools(themeProvider,
                                isArtist: isArtist,
                                isInstitution: isInstitution),
                          ] else if (GalleryHostScope.maybeOf(context)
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
                                  const SizedBox(height: DetailSpacing.lg),
                              build: (section) => section ==
                                      ProfileSection.stats
                                  ? [
                                      _buildStatsCards(
                                          themeProvider, profileProvider, false)
                                    ]
                                  : _contentSectionWidgets(
                                      section, themeProvider,
                                      isArtist: isArtist,
                                      isInstitution: isInstitution),
                            ),
                            ..._ownerTools(themeProvider,
                                isArtist: isArtist,
                                isInstitution: isInstitution),
                          ] else
                            _buildSingleColumnContent(
                              themeProvider: themeProvider,
                              profileProvider: profileProvider,
                              isArtist: isArtist,
                              isInstitution: isInstitution,
                            ),
                          const SizedBox(height: DetailSpacing.xl),
                        ],
                      );
                    }),
                  ),
                ),
              ),
            ),
          );
        },
      )),
    );

    // The shell pushes the owner directly. Keep its utilities in the shared
    // Back row and let the identity block carry the name.
    if (isEmbeddedSubScreen) {
      return DesktopSubScreen(
        title: AppLocalizations.of(context)!.navigationScreenProfile,
        actions: [_buildUtilityActions()],
        child: _ProfileBody(child: body),
      );
    }
    return body;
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
    bool boardPortfolio = false,
  }) {
    const gap = SizedBox(height: DetailSpacing.lg);
    switch (section) {
      case ProfileSection.work:
        // Events remain role-gated. Authored works and public collections are
        // profile content, so show their bands to any owner when populated.
        return [
          if (isArtist) ...[
            GalleryPanel(
              fallback:
                  _buildArtistPortfolioSection(boardLayout: boardPortfolio),
            ),
            if (_artistDocumentedArtworks.isNotEmpty) ...[
              gap,
              _buildArtistDocumentedSection(),
            ],
            gap,
            _buildArtistCollectionsSection(themeProvider),
            gap,
            _buildArtistEventsSection(themeProvider),
          ] else if (isInstitution) ...[
            _buildInstitutionEventsSection(themeProvider),
            gap,
            _buildInstitutionCollectionsSection(themeProvider),
          ] else if (_hasPublicWork) ...[
            if (_artistArtworks.isNotEmpty || _artistAuthorshipUnavailable)
              GalleryPanel(
                fallback:
                    _buildArtistPortfolioSection(boardLayout: boardPortfolio),
              ),
            if (_artistDocumentedArtworks.isNotEmpty) ...[
              if (_artistArtworks.isNotEmpty) gap,
              _buildArtistDocumentedSection(),
            ],
            if (_artistCollections.isNotEmpty) ...[
              if (_artistArtworks.isNotEmpty ||
                  _artistDocumentedArtworks.isNotEmpty)
                gap,
              _buildArtistCollectionsSection(themeProvider),
            ],
          ],
        ];
      case ProfileSection.activity:
        return [_buildPostsSection(themeProvider)];
      case ProfileSection.recognition:
        return [
          _buildBadgesVerificationSection(),
          gap,
          _buildAchievementsSection(),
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
    bool boardPortfolio = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: composeProfileSections<Widget>(
        order: sections,
        gap: (previous, next) => const SizedBox(height: DetailSpacing.lg),
        build: (section) => _contentSectionWidgets(
          section,
          themeProvider,
          isArtist: isArtist,
          isInstitution: isInstitution,
          boardPortfolio: boardPortfolio,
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
        _buildStatsCards(themeProvider, profileProvider, false),
        const SizedBox(height: DetailSpacing.xl),
        _contentColumn(
          _narrativeSections,
          themeProvider,
          isArtist: isArtist,
          isInstitution: isInstitution,
        ),
        ..._ownerTools(themeProvider,
            isArtist: isArtist, isInstitution: isInstitution),
      ],
    );
  }

  /// [ProfileSection.ownerTools]: account health, saved items, what the owner
  /// has viewed and performance. After the public-facing sections, as one
  /// clearly separate block, never inside the profile narrative.
  List<Widget> _ownerTools(
    ThemeProvider themeProvider, {
    required bool isArtist,
    required bool isInstitution,
  }) {
    final l10n = AppLocalizations.of(context)!;
    const gap = SizedBox(height: DetailSpacing.lg);
    return [
      const SizedBox(height: DetailSpacing.xxl),
      Divider(
        height: KubusSizes.hairline,
        thickness: KubusSizes.hairline,
      ),
      gap,
      KubusHeaderText(
        title: l10n.settingsGroupAccount,
        kind: KubusHeaderKind.section,
      ),
      const SizedBox(height: DetailSpacing.md),
      const ProfileAccountHealthSection(bottomSpacing: DetailSpacing.lg),
      _buildSavedItemsSection(themeProvider),
      if (!isArtist && !isInstitution) ...[
        gap,
        _buildViewedArtworksSection(themeProvider),
      ],
      gap,
      _buildPerformanceStatsSection(),
    ];
  }

  /// Owner utility actions use the same canonical square controls as the
  /// public profile and the community overlay, so all five profile surfaces
  /// share one action vocabulary, hit area and focus treatment.
  Widget _buildUtilityActions() {
    final l10n = AppLocalizations.of(context)!;
    return ProfileUtilityActions(
      actions: [
        ProfileUtilityAction(
          icon: Icons.share_outlined,
          tooltip: l10n.desktopProfileShareProfileLabel,
          onPressed: _shareProfile,
        ),
        ProfileUtilityAction(
          icon: Icons.inbox_outlined,
          tooltip: l10n.profileInvitesTooltip,
          onPressed: () {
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
              MaterialPageRoute(
                builder: (_) => const InvitesInboxScreen(),
              ),
            );
          },
        ),
        if (AppConfig.isFeatureEnabled('analytics'))
          ProfileUtilityAction(
            icon: Icons.analytics_outlined,
            tooltip: l10n.navigationScreenAnalytics,
            onPressed: () {
              final wallet =
                  context.read<ProfileProvider>().currentUser?.walletAddress ??
                      '';
              if (wallet.trim().isEmpty) return;
              _openAnalyticsDialog(wallet);
            },
          ),
        ProfileUtilityAction(
          icon: Icons.settings_outlined,
          tooltip: l10n.navigationScreenSettings,
          onPressed: () {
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
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.navigationScreenProfile,
              style: DetailTypography.screenTitle(context),
            ),
            const SizedBox(height: DetailSpacing.xs),
            Text(
              l10n.desktopProfileHeaderSubtitle,
              style: DetailTypography.caption(context),
            ),
          ],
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
          IconButton(
            tooltip: l10n.savedItemsClearAllTooltip,
            onPressed: () => showSavedItemsClearAllDialog(context),
            icon: const Icon(Icons.delete_outline),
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

  Widget _buildSavedItemsSection(ThemeProvider themeProvider) {
    return Consumer2<SavedItemsProvider, ArtworkProvider>(
      builder: (context, savedProvider, artworkProvider, _) {
        final l10n = AppLocalizations.of(context)!;
        final savedIds = savedProvider.getSortedSavedIds(type: 'artwork');
        final savedArtworks = savedIds
            .map(artworkProvider.getArtworkById)
            .whereType<Artwork>()
            .take(6)
            .toList(growable: false);

        final subtitle = savedIds.isEmpty
            ? l10n.savedItemsSummarySubtitleEmpty
            : l10n.savedItemsSummaryCount(savedIds.length);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DesktopSectionHeader(
              title: l10n.profileMenuSavedItemsTitle,
              subtitle: subtitle,
              action: TextButton.icon(
                onPressed: () => _navigateToSavedItems(
                  showClearAll: savedProvider.totalSavedCount > 0,
                ),
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: Text(l10n.commonViewAll),
              ),
            ),
            const SizedBox(height: DetailSpacing.md),
            if (savedIds.isEmpty)
              EmptyStateCard(
                icon: Icons.bookmark_border,
                title: l10n.savedItemsEmptySectionTitle(
                  l10n.savedItemsArtworkLabel,
                ),
                description: l10n.savedItemsEmptySectionDescription(
                  l10n.savedItemsArtworkLabel,
                ),
              )
            else if (savedArtworks.isEmpty)
              KubusStatCard(
                title: l10n.savedItemsSectionTitle(l10n.savedItemsArtworkLabel),
                value: l10n.savedItemsSummaryCount(savedIds.length),
                icon: Icons.bookmarks_outlined,
                layout: KubusStatCardLayout.centered,
                onTap: () => _navigateToSavedItems(
                  showClearAll: savedProvider.totalSavedCount > 0,
                ),
                minHeight: 96,
              )
            else
              SizedBox(
                height: 240,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: savedArtworks.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(width: DetailSpacing.lg),
                  itemBuilder: (context, index) {
                    final artwork = savedArtworks[index];
                    return KubusEntityCard(
                      variant: KubusEntityCardVariant.media,
                      kind: KubusEntityKind.artwork,
                      imageUrl: artwork.imageUrl,
                      title: artwork.title,
                      subtitle: artwork.artist,
                      meta: artwork.reportedLikesCount == null
                          ? null
                          : l10n.userProfileLikesLabel(artwork.likesCount),
                      onTap: () => openArtwork(
                        context,
                        artwork.id,
                        source: 'desktop_profile_saved_items',
                      ),
                      width: 190,
                    );
                  },
                ),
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
                style: KubusTypography.inter(
                  fontSize: 13,
                  color: scheme.onSurface.withValues(alpha: 0.75),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: DetailSpacing.md),
              KubusActionTile(
                title: l10n.profileAnalyticsProfileTitle,
                subtitle: l10n.desktopProfileAnalyticsProfileSubtitle,
                icon: Icons.person_outline,
                accent: KubusColorRoles.of(dialogContext).statTeal,
                layout: KubusActionTileLayout.compact,
                onTap: () {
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
              ),
              const SizedBox(height: KubusSpacing.sm),
              KubusActionTile(
                title: l10n.profileAnalyticsCommunityTitle,
                subtitle: l10n.desktopProfileAnalyticsCommunitySubtitle,
                icon: Icons.forum_outlined,
                accent: KubusColorRoles.of(dialogContext).statTeal,
                layout: KubusActionTileLayout.compact,
                onTap: () {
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
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(
                l10n.commonClose,
                style: KubusTypography.inter(color: scheme.primary),
              ),
            ),
          ],
        );
      },
    );
  }

  /// The owner's identity is the public hero and practice block, so "My
  /// profile" is the same profile implementation as the viewed one; only the
  /// actions differ (editing and the owner's utilities).
  Widget _buildProfileCard(
    ThemeProvider themeProvider,
    ProfileProvider profileProvider,
    bool isArtist,
    bool isInstitution, {
    required bool isEmbeddedSubScreen,
    required bool useDesktopBoard,
  }) {
    final user = profileProvider.currentUser;
    final web3Provider = Provider.of<Web3Provider?>(context);
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final media = ProfileCover.owner(user,
        isArtist: isArtist, isInstitution: isInstitution);
    final wallet = user?.walletAddress ?? '';
    const avatarRadius = 104.5;
    final displayName = user?.displayName ?? user?.username ?? 'Art Enthusiast';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ProfileIdentityHero(
          displayName: displayName,
          handle: user?.username,
          isArtist: isArtist,
          isInstitution: isInstitution,
          roleLabel: isInstitution
              ? l10n.settingsRoleInstitutionTitle
              : isArtist
                  ? l10n.settingsRoleArtistTitle
                  : null,
          avatarEditLabel: l10n.profileEditAvatarClickToChange,
          onAvatarEdit: _editProfile,
          avatarRadius: avatarRadius,
          boardLayout: true,
          desktopIdentityGap: 171,
          desktopBoardComposition: useDesktopBoard,
          desktopBoardRowGap: 29,
          desktopBoardHeaderActions: useDesktopBoard && !isEmbeddedSubScreen
              ? _buildUtilityActions()
              : null,
          desktopBoardContent: useDesktopBoard
              ? _buildBoardSections(
                  themeProvider: themeProvider,
                  isArtist: isArtist,
                  isInstitution: isInstitution,
                  cover: ProfileCoverMedia(
                    cover: media,
                    semanticLabel: displayName,
                  ),
                )
              : null,
          actionsUnderAvatar: true,
          details: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ProfileOwnerPracticeBlock(
                  bio: user?.bio ?? '',
                  fieldOfWork: user?.artistInfo?.specialty ?? const <String>[],
                  yearsActive: user?.artistInfo?.yearsActive ?? 0,
                  emptyBioTitle: l10n.profileNoBioYetTitle,
                  editLabel: l10n.settingsEditProfileTileTitle,
                  onEdit: _editProfile,
                  socialLinks: user?.social.isNotEmpty == true
                      ? _buildSocialLinks(user!.social, themeProvider)
                      : null,
                  status: [
                    const EmailVerificationStatusBadge(
                      dense: true,
                      alignment: Alignment.centerLeft,
                      topSpacing: 0,
                    ),
                    UserActivityStatusLine(
                      walletAddress: wallet,
                      textAlign: TextAlign.start,
                      textStyle: KubusTextStyles.detailCaption.copyWith(
                        color: roles.foregroundSubtle,
                      ),
                    ),
                    if (web3Provider?.hasWalletIdentity ?? false)
                      Text(
                        web3Provider!.formatAddress(web3Provider.walletAddress),
                        style: KubusTextStyles.detailCaption.copyWith(
                          fontFamily: 'RobotoMono',
                          color: roles.foregroundSubtle,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 65),
              ProfileIdentityStatsSummary(
                items: [
                  ProfileIdentityStat(
                      value: formatCompactCount(
                        profileProvider.postsCount,
                        locale: Localizations.localeOf(context).toLanguageTag(),
                      ),
                      label: l10n.userProfilePostsStatLabel),
                  ProfileIdentityStat(
                    value: formatCompactCount(
                      profileProvider.followersCount,
                      locale: Localizations.localeOf(context).toLanguageTag(),
                    ),
                    label: l10n.userProfileFollowersStatLabel,
                    onTap: useDesktopBoard
                        ? () => ProfileScreenMethods.showFollowers(context,
                            walletAddress: wallet)
                        : null,
                  ),
                  ProfileIdentityStat(
                    value: formatCompactCount(
                      profileProvider.followingCount,
                      locale: Localizations.localeOf(context).toLanguageTag(),
                    ),
                    label: l10n.userProfileFollowingStatLabel,
                    onTap: useDesktopBoard
                        ? () => ProfileScreenMethods.showFollowing(context,
                            walletAddress: wallet)
                        : null,
                  ),
                  ProfileIdentityStat(
                      value: formatCompactCount(
                        profileProvider.artworksCount,
                        locale: Localizations.localeOf(context).toLanguageTag(),
                      ),
                      label: l10n.userProfileArtworksTitle),
                ],
              ),
              if (ProfileHandle.normalize(user?.username)
                  case final handle?) ...[
                const SizedBox(height: KubusSpacing.xs),
                Text(
                  handle,
                  style: KubusTextStyles.detailCaption.copyWith(
                    color: roles.foregroundMuted,
                  ),
                ),
              ],
            ],
          ),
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
          actions: ProfileOwnerActions(
            editLabel: l10n.settingsEditProfileTileTitle,
            onEdit: _editProfile,
          ),
        ),
        if (!useDesktopBoard && media.hasMedia) ...[
          const SizedBox(height: DetailSpacing.lg),
          ProfileCoverMedia(cover: media, semanticLabel: displayName),
        ],
      ],
    );
  }

  /// Desktop boards keep the owner portrait at the left edge and put the
  /// portfolio and public contributions in a separate reading column. Counts
  /// already sit with the identity above, so full-width dashboard cards would
  /// duplicate them and push the work grid below the board's first row.
  Widget _buildBoardSections({
    required ThemeProvider themeProvider,
    required bool isArtist,
    required bool isInstitution,
    Widget? cover,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (cover != null) cover,
        _contentColumn(
          const <ProfileSection>[ProfileSection.work],
          themeProvider,
          isArtist: isArtist,
          isInstitution: isInstitution,
          boardPortfolio: true,
        ),
        const SizedBox(height: DetailSpacing.lg),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _contentColumn(
                const <ProfileSection>[
                  ProfileSection.publicArt,
                  ProfileSection.activity,
                ],
                themeProvider,
                isArtist: isArtist,
                isInstitution: isInstitution,
              ),
            ),
            const SizedBox(width: DetailSpacing.xl),
            SizedBox(
              width: 360,
              child: _contentColumn(
                const <ProfileSection>[ProfileSection.recognition],
                themeProvider,
                isArtist: isArtist,
                isInstitution: isInstitution,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatsCards(ThemeProvider themeProvider,
      ProfileProvider profileProvider, bool isLarge) {
    final l10n = AppLocalizations.of(context)!;
    final profile = profileProvider.currentUser;
    final wallet = profile?.walletAddress;
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: wallet,
      accountId: profile?.accountId,
      profileId: profile?.id,
    );
    final screenWidth = MediaQuery.of(context).size.width;
    // More columns on wider screens for compact horizontal layout
    final maxCols = screenWidth >= 1400 ? 4 : (isLarge ? 4 : 2);

    // A fixed, text-measured tile height: an aspect ratio shrank these tiles
    // with the narrow side column and clipped the two-line labels.
    return DesktopGrid(
      minCrossAxisCount: 2,
      maxCrossAxisCount: maxCols,
      mainAxisExtent: DesktopStatCard.extentOf(context),
      spacing: 12,
      children: [
        DesktopStatCard(
          label: l10n.userProfilePostsStatLabel,
          value: formatCompactCount(
            profileProvider.postsCount,
            locale: Localizations.localeOf(context).toLanguageTag(),
          ),
          icon: Icons.article_outlined,
          color: _profileStatAccentForIcon(Icons.article_outlined),
        ),
        DesktopStatCard(
          label: l10n.userProfileFollowersStatLabel,
          value: formatCompactCount(
            profileProvider.followersCount,
            locale: Localizations.localeOf(context).toLanguageTag(),
          ),
          icon: Icons.people_outline,
          color: _profileStatAccentForIcon(Icons.people_outline),
          onTap: () => ProfileScreenMethods.showFollowers(context,
              walletAddress: wallet),
        ),
        DesktopStatCard(
          label: l10n.userProfileFollowingStatLabel,
          value: formatCompactCount(
            profileProvider.followingCount,
            locale: Localizations.localeOf(context).toLanguageTag(),
          ),
          icon: Icons.person_add_outlined,
          color: _profileStatAccentForIcon(Icons.person_add_outlined),
          onTap: () => ProfileScreenMethods.showFollowing(context,
              walletAddress: wallet),
        ),
        DesktopStatCard(
          label: l10n.userProfileArtworksTitle,
          // Counters are wallet-keyed; a walletless account uses the
          // account-keyed total of its authored works.
          value: _artistAuthorshipUnavailable
              ? l10n.commonNotAvailable
              : _walletlessAuthoredCount(wallet) != null
                  ? '${_walletlessAuthoredCount(wallet)}'
                  : formatCompactCount(
                      profileProvider.artworksCount,
                      locale: Localizations.localeOf(context).toLanguageTag(),
                    ),
          icon: Icons.palette_outlined,
          color: _profileStatAccentForIcon(Icons.palette_outlined),
          onTap: authorKey == null
              ? null
              : () => ProfileScreenMethods.showArtworks(
                    context,
                    authorKey: authorKey,
                  ),
        ),
      ],
    );
  }

  Widget _buildArtistPortfolioSection({required bool boardLayout}) {
    final l10n = AppLocalizations.of(context)!;
    final profileProvider = context.read<ProfileProvider>();
    final profile = profileProvider.currentUser;
    final wallet = profile?.walletAddress;
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: wallet,
      accountId: profile?.accountId,
      profileId: profile?.id,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!boardLayout)
          DesktopSectionHeader(
            title: l10n.desktopProfilePortfolioTitle,
            subtitle: l10n.desktopProfilePortfolioSubtitle,
            action: _artistArtworks.isNotEmpty
                ? TextButton.icon(
                    onPressed: authorKey == null
                        ? null
                        : () => ProfileScreenMethods.showArtworks(
                              context,
                              authorKey: authorKey,
                            ),
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    label: Text(l10n.commonViewAll),
                  )
                : null,
          )
        else
          const SizedBox(height: 48),
        if (!boardLayout) const SizedBox(height: DetailSpacing.md),
        if (_artistDataLoading && !_artistDataLoaded)
          DesktopCard(
            child: Container(
              height: 200,
              alignment: Alignment.center,
              child: const InlineLoading(width: 40, height: 40),
            ),
          )
        else if (_artistAuthorshipUnavailable)
          DesktopCard(
            child: Column(
              children: [
                Text(l10n.commonNotAvailable),
                TextButton(
                  onPressed: _artistDataLoading
                      ? null
                      : () => _maybeLoadArtistData(force: true),
                  child: Text(l10n.commonRetry),
                ),
              ],
            ),
          )
        else if (_artistArtworks.isEmpty)
          EmptyStateCard(
            icon: Icons.image_outlined,
            title: l10n.artistGalleryEmptyTitle,
            description: l10n.profileArtistArtworksEmptyLabel,
          )
        else if (boardLayout)
          SizedBox(
            height: 320,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var index = 0;
                    index < _artistArtworks.length && index < 4;
                    index++) ...[
                  if (index > 0) const SizedBox(width: KubusSpacing.md),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(top: index * 20),
                      child: _buildArtworkShowcaseCard(
                        _artistArtworks[index],
                        width: 209,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          )
        else
          SizedBox(
            height: 300,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _artistArtworks.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: DetailSpacing.lg),
              itemBuilder: (context, index) =>
                  _buildArtworkShowcaseCard(_artistArtworks[index]),
            ),
          ),
        if (boardLayout && _artistArtworks.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: authorKey == null
                  ? null
                  : () => ProfileScreenMethods.showArtworks(
                        context,
                        authorKey: authorKey,
                      ),
              icon: const Icon(Icons.arrow_forward, size: 18),
              label: Text(l10n.commonViewAll),
            ),
          ),
      ],
    );
  }

  Widget _buildArtistDocumentedSection() {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesktopSectionHeader(
          title: l10n.profilePublicArtAddedTitle,
          subtitle: l10n.profilePublicArtAddedSubtitle,
        ),
        const SizedBox(height: DetailSpacing.md),
        SizedBox(
          height: 300,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _artistDocumentedArtworks.length,
            separatorBuilder: (_, __) =>
                const SizedBox(width: DetailSpacing.lg),
            itemBuilder: (context, index) =>
                _buildArtworkShowcaseCard(_artistDocumentedArtworks[index]),
          ),
        ),
      ],
    );
  }

  Widget _buildArtistCollectionsSection(ThemeProvider themeProvider) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesktopSectionHeader(
          title: l10n.userProfileCollectionsTitle,
          subtitle: l10n.userProfileCollectionsDesktopSubtitle,
          action: _artistCollections.isNotEmpty
              ? TextButton.icon(
                  onPressed: () =>
                      ProfileScreenMethods.showCollections(context),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: Text(l10n.commonViewAll),
                )
              : null,
        ),
        const SizedBox(height: DetailSpacing.md),
        if (_artistDataLoading && !_artistDataLoaded)
          DesktopCard(
            child: Container(
              height: 180,
              alignment: Alignment.center,
              child: const InlineLoading(width: 40, height: 40),
            ),
          )
        else if (_artistCollections.isEmpty)
          EmptyStateCard(
            icon: Icons.collections_outlined,
            title: l10n.userProfileNoCollectionsTitle,
            description: l10n.desktopProfileNoCollectionsDescription,
          )
        else
          SizedBox(
            height: 240,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _artistCollections.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: DetailSpacing.lg),
              itemBuilder: (context, index) =>
                  _buildCollectionShowcaseCard(_artistCollections[index]),
            ),
          ),
      ],
    );
  }

  Widget _buildArtistEventsSection(ThemeProvider themeProvider) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesktopSectionHeader(
          title: l10n.desktopProfileEventsTitle,
          subtitle: l10n.desktopProfileEventsSubtitle,
        ),
        const SizedBox(height: DetailSpacing.md),
        if (_artistDataLoading && !_artistDataLoaded)
          DesktopCard(
            child: Container(
              height: 180,
              alignment: Alignment.center,
              child: const InlineLoading(width: 40, height: 40),
            ),
          )
        else if (_artistEvents.isEmpty)
          EmptyStateCard(
            icon: Icons.event_outlined,
            title: l10n.desktopProfileNoEventsTitle,
            description: l10n.desktopProfileNoEventsDescription,
          )
        else
          SizedBox(
            height: 240,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _artistEvents.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: DetailSpacing.lg),
              itemBuilder: (context, index) =>
                  _buildEventShowcaseCard(_artistEvents[index]),
            ),
          ),
      ],
    );
  }

  Widget _buildInstitutionEventsSection(ThemeProvider themeProvider) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesktopSectionHeader(
          title: l10n.desktopProfileInstitutionProgramsTitle,
          subtitle: l10n.desktopProfileInstitutionProgramsSubtitle,
        ),
        const SizedBox(height: DetailSpacing.md),
        if (_artistDataLoading && !_artistDataLoaded)
          DesktopCard(
            child: Container(
              height: 200,
              alignment: Alignment.center,
              child: const InlineLoading(width: 40, height: 40),
            ),
          )
        else if (_artistEvents.isEmpty)
          EmptyStateCard(
            icon: AppColorUtils.exhibitionIcon,
            title: l10n.desktopProfileNoExhibitionsTitle,
            description: l10n.desktopProfileNoExhibitionsDescription,
          )
        else
          SizedBox(
            height: 280,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _artistEvents.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: DetailSpacing.lg),
              itemBuilder: (context, index) => _buildEventShowcaseCard(
                  _artistEvents[index],
                  isInstitution: true),
            ),
          ),
      ],
    );
  }

  Widget _buildInstitutionCollectionsSection(ThemeProvider themeProvider) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesktopSectionHeader(
          title: l10n.desktopProfilePermanentCollectionTitle,
          subtitle: l10n.desktopProfilePermanentCollectionSubtitle,
          action: _artistCollections.isNotEmpty
              ? TextButton.icon(
                  onPressed: () =>
                      ProfileScreenMethods.showCollections(context),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: Text(l10n.commonViewAll),
                )
              : null,
        ),
        const SizedBox(height: DetailSpacing.md),
        if (_artistDataLoading && !_artistDataLoaded)
          DesktopCard(
            child: Container(
              height: 180,
              alignment: Alignment.center,
              child: const InlineLoading(width: 40, height: 40),
            ),
          )
        else if (_artistCollections.isEmpty)
          EmptyStateCard(
            icon: Icons.collections_outlined,
            title: l10n.userProfileNoCollectionsTitle,
            description: l10n.desktopProfilePermanentCollectionEmptyDescription,
          )
        else
          SizedBox(
            height: 240,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _artistCollections.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: DetailSpacing.lg),
              itemBuilder: (context, index) =>
                  _buildCollectionShowcaseCard(_artistCollections[index]),
            ),
          ),
      ],
    );
  }

  Widget _buildViewedArtworksSection(ThemeProvider themeProvider) {
    return Consumer<ArtworkProvider>(
      builder: (context, artworkProvider, _) {
        final l10n = AppLocalizations.of(context)!;
        final viewHistory =
            artworkProvider.viewHistoryEntries.take(10).toList();

        // Build list of artworks from view history
        final viewedArtworks = <Map<String, dynamic>>[];
        for (final entry in viewHistory) {
          final artwork = artworkProvider.getArtworkById(entry.artworkId);
          if (artwork != null) {
            viewedArtworks.add({
              'id': artwork.id,
              'title': artwork.title,
              'imageUrl': artwork.imageUrl,
              'artist': artwork.artist,
              'category': artwork.category,
            });
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DesktopSectionHeader(
              title: l10n.desktopProfileRecentlyViewedTitle,
              subtitle: l10n.desktopProfileRecentlyViewedSubtitle,
              action: viewHistory.isNotEmpty
                  ? TextButton.icon(
                      onPressed: () {
                        final shellScope = DesktopShellScope.of(context);
                        if (shellScope != null) {
                          shellScope.pushSubScreen(
                            title: l10n.profileMenuViewHistoryTitle,
                            child: const ViewHistoryScreen(embedded: true),
                          );
                          return;
                        }
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ViewHistoryScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.arrow_forward, size: 18),
                      label: Text(l10n.profileMenuViewHistoryTitle),
                    )
                  : null,
            ),
            const SizedBox(height: DetailSpacing.md),
            if (viewedArtworks.isEmpty)
              EmptyStateCard(
                icon: Icons.visibility_outlined,
                title: l10n.desktopProfileNoViewedArtworksTitle,
                description: l10n.desktopProfileNoViewedArtworksDescription,
              )
            else
              SizedBox(
                height: 260,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: viewedArtworks.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(width: DetailSpacing.lg),
                  itemBuilder: (context, index) {
                    final artwork = viewedArtworks[index];
                    return _buildShowcaseCard(
                      imageUrl: artwork['imageUrl']?.toString(),
                      title:
                          artwork['title']?.toString() ?? l10n.commonUntitled,
                      subtitle: artwork['artist']?.toString() ??
                          l10n.commonUnknownArtist,
                      artworkId: artwork['id']?.toString(),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildPerformanceStatsSection() {
    return Consumer3<ProfileProvider, ArtworkProvider, StatsProvider>(
      builder: (context, profileProvider, artworkProvider, statsProvider, _) {
        final l10n = AppLocalizations.of(context)!;
        final wallet =
            (profileProvider.currentUser?.walletAddress ?? '').trim();
        final stats = profileProvider.currentUser?.stats;
        final viewHistory = artworkProvider.viewHistoryEntries;
        final viewedCount = viewHistory.length;

        const publicMetrics = <String>[
          'artworks',
          'nftsMinted',
          'publicStreetArtAdded'
        ];
        const privateMetrics = <String>['artworksDiscovered'];
        // Requested on their own: a backend without the authorship
        // contract rejects unknown metrics, which must not cost the
        // other counters.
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

        final publicCounters =
            publicSnapshot?.counters ?? const <String, int>{};
        final privateCounters =
            privateSnapshot?.counters ?? const <String, int>{};
        final authorshipSnapshot = wallet.isEmpty
            ? null
            : statsProvider.getSnapshot(
                entityType: 'user',
                entityId: wallet,
                metrics: authorshipMetrics,
                scope: 'public',
              );
        final authorshipCounters =
            authorshipSnapshot?.counters ?? const <String, int>{};
        final authorshipLoading = wallet.isNotEmpty &&
            statsProvider.isSnapshotLoading(
              entityType: 'user',
              entityId: wallet,
              metrics: authorshipMetrics,
              scope: 'public',
            ) &&
            authorshipSnapshot == null;

        final publicLoading = wallet.isNotEmpty &&
            statsProvider.isSnapshotLoading(
              entityType: 'user',
              entityId: wallet,
              metrics: publicMetrics,
              scope: 'public',
            ) &&
            publicSnapshot == null;
        final privateLoading = wallet.isNotEmpty &&
            statsProvider.isSnapshotLoading(
              entityType: 'user',
              entityId: wallet,
              metrics: privateMetrics,
              scope: 'private',
            ) &&
            privateSnapshot == null;

        final discoveriesValue =
            privateCounters['artworksDiscovered'] ?? stats?.artworksDiscovered;
        final createdValue = authorshipCounters['authoredArtworks'] ??
            publicCounters['artworks'] ??
            _walletlessAuthoredCount(wallet) ??
            stats?.artworksCreated;
        final nftsOwnedValue = publicCounters['nftsMinted'] ?? stats?.nftsOwned;
        final publicStreetArtAddedValue =
            authorshipCounters['documentedArtworks'] ??
                publicCounters['publicStreetArtAdded'];

        final discoveriesLabel = privateLoading
            ? '\u2026'
            : discoveriesValue == null
                ? '\u2014'
                : _formatStatCount(discoveriesValue);
        final createdLabel = publicLoading || authorshipLoading
            ? '\u2026'
            : createdValue == null
                ? '\u2014'
                : _formatStatCount(createdValue);
        final nftsLabel = publicLoading
            ? '\u2026'
            : nftsOwnedValue == null
                ? '\u2014'
                : _formatStatCount(nftsOwnedValue);
        final publicStreetArtAddedLabel = publicLoading || authorshipLoading
            ? '\u2026'
            : publicStreetArtAddedValue == null
                ? '\u2014'
                : _formatStatCount(publicStreetArtAddedValue);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DesktopSectionHeader(
              title: l10n.profilePerformanceSectionTitle,
              subtitle: l10n.desktopProfilePerformanceSubtitle,
            ),
            const SizedBox(height: DetailSpacing.md),
            DesktopGrid(
              minCrossAxisCount: 2,
              maxCrossAxisCount: 4,
              mainAxisExtent: DesktopStatCard.extentOf(context),
              children: [
                _buildPerformanceStatCard(
                  l10n.profilePerformanceArtworksViewedTitle,
                  _formatStatCount(viewedCount),
                  Icons.visibility_outlined,
                ),
                _buildPerformanceStatCard(
                  l10n.profilePerformanceDiscoveriesTitle,
                  discoveriesLabel,
                  Icons.explore_outlined,
                ),
                _buildPerformanceStatCard(
                  l10n.desktopProfilePerformanceCreatedTitle,
                  createdLabel,
                  Icons.create_outlined,
                ),
                if (AppConfig.allowsDestination('editions'))
                  _buildPerformanceStatCard(
                    l10n.desktopProfilePerformanceNftsOwnedTitle,
                    nftsLabel,
                    Icons.token_outlined,
                  ),
                _buildPerformanceStatCard(
                  l10n.profilePerformancePublicStreetArtAddedTitle,
                  publicStreetArtAddedLabel,
                  AppColorUtils.streetArtIcon,
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildBadgesVerificationSection() {
    final l10n = AppLocalizations.of(context)!;
    return ProfileBadgesVerificationSection(
      title: l10n.profileBadgesVerificationTitle,
      subtitle: l10n.profileBadgesVerificationSubtitle,
      compact: true,
    );
  }

  Widget _buildPerformanceStatCard(String label, String value, IconData icon) {
    return DesktopStatCard(
      label: label,
      value: value,
      icon: icon,
      color: _profileStatAccentForIcon(icon),
    );
  }

  Widget _buildArtworkShowcaseCard(
    Map<String, dynamic> data, {
    double width = 240,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final card = ProfileArtworkShowcaseData.fromMap(
      data,
      fallbackTitle: l10n.commonUntitled,
      fallbackSubtitle: l10n.commonArtwork,
    );

    return KubusEntityCard(
      variant: KubusEntityCardVariant.media,
      kind: KubusEntityKind.artwork,
      imageUrl: card.imageUrl,
      title: card.title,
      subtitle: card.subtitle,
      meta: l10n.userProfileLikesLabel(card.likesCount),
      onTap: card.id != null
          ? () => openArtwork(context, card.id!, source: 'desktop_profile')
          : null,
      width: width,
    );
  }

  Widget _buildCollectionShowcaseCard(Map<String, dynamic> data) {
    final l10n = AppLocalizations.of(context)!;
    final card = ProfileCollectionShowcaseData.fromMap(
      data,
      fallbackTitle: l10n.profileCollectionFallbackTitle,
    );

    return KubusEntityCard(
      variant: KubusEntityCardVariant.media,
      kind: KubusEntityKind.collection,
      imageUrl: card.imageUrl,
      title: card.title,
      subtitle: l10n.userProfileArtworksCountLabel(card.artworkCount),
      meta: card.description,
      onTap: (card.id != null && card.id!.isNotEmpty)
          ? () => _openDesktopShellAwareScreen(
                CollectionDetailScreen(collectionId: card.id!),
              )
          : null,
      width: 220,
    );
  }

  Widget _buildEventShowcaseCard(Map<String, dynamic> data,
      {bool isInstitution = false}) {
    final l10n = AppLocalizations.of(context)!;
    final card = ProfileEventShowcaseData.fromMap(
      data,
      fallbackTitle: l10n.profileEventFallbackTitle,
      fallbackLocation: l10n.profileEventLocationTba,
    );

    return KubusEntityCard(
      variant: KubusEntityCardVariant.media,
      kind: KubusEntityKind.event,
      imageUrl: card.imageUrl,
      title: card.title,
      subtitle: _formatEventDate(card.startDate),
      meta: card.location ?? l10n.profileEventLocationTba,
      onTap: (card.id != null && card.id!.isNotEmpty)
          ? () => unawaited(
                CreatorShellNavigation.openEventDetailWorkspace(
                  context,
                  eventId: card.id!,
                  titleOverride: card.title,
                ),
              )
          : null,
      width: isInstitution ? 280 : 240,
    );
  }

  /// One shared entity preview for the recently-viewed rail too, so this
  /// screen no longer carries a second artwork-card design of its own.
  Widget _buildShowcaseCard({
    String? imageUrl,
    required String title,
    required String subtitle,
    String? artworkId,
  }) {
    return KubusEntityCard(
      variant: KubusEntityCardVariant.media,
      kind: KubusEntityKind.artwork,
      imageUrl: imageUrl,
      title: title,
      subtitle: subtitle,
      onTap: artworkId != null
          ? () => openArtwork(context, artworkId,
              source: 'desktop_profile_showcase')
          : null,
      width: 220,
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

  Color _profileStatAccentForIcon(IconData icon) {
    final roles = KubusColorRoles.of(context);
    final codePoint = icon.codePoint;

    if (codePoint == Icons.palette.codePoint ||
        codePoint == Icons.palette_outlined.codePoint) {
      return roles.web3ArtistStudioAccent;
    }
    if (codePoint == Icons.collections.codePoint ||
        codePoint == Icons.collections_outlined.codePoint) {
      return roles.web3InstitutionAccent;
    }
    if (codePoint == Icons.article.codePoint ||
        codePoint == Icons.article_outlined.codePoint) {
      return roles.statBlue;
    }
    if (codePoint == Icons.visibility.codePoint ||
        codePoint == Icons.visibility_outlined.codePoint) {
      return roles.statTeal;
    }
    if (codePoint == Icons.location_on.codePoint ||
        codePoint == Icons.explore.codePoint ||
        codePoint == Icons.explore_outlined.codePoint) {
      return roles.statBlue;
    }
    if (codePoint == Icons.auto_fix_high.codePoint ||
        codePoint == Icons.create.codePoint ||
        codePoint == Icons.create_outlined.codePoint) {
      return roles.statGreen;
    }
    if (codePoint == Icons.group.codePoint ||
        codePoint == Icons.groups.codePoint ||
        codePoint == Icons.people.codePoint ||
        codePoint == Icons.people_outline.codePoint) {
      return roles.statCoral;
    }
    if (codePoint == Icons.person_add.codePoint ||
        codePoint == Icons.person_add_outlined.codePoint) {
      return roles.statTeal;
    }
    if (codePoint == AppColorUtils.streetArtIcon.codePoint) {
      return roles.statAmber;
    }
    if (codePoint == Icons.token.codePoint ||
        codePoint == Icons.token_outlined.codePoint) {
      return roles.web3MarketplaceAccent;
    }

    return Theme.of(context).colorScheme.primary;
  }

  Widget _buildPostsSection(ThemeProvider themeProvider) {
    final l10n = AppLocalizations.of(context)!;
    final future = _postsFuture ?? _loadUserPosts();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesktopSectionHeader(
          title: l10n.desktopProfileYourPostsTitle,
          subtitle: l10n.desktopProfileYourPostsSubtitle,
        ),
        const SizedBox(height: 16),
        FutureBuilder<List<CommunityPost>>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return DesktopCard(
                child: Container(
                  height: 200,
                  alignment: Alignment.center,
                  child: const InlineLoading(width: 40, height: 40),
                ),
              );
            }

            if (snapshot.hasError) {
              return EmptyStateCard(
                icon: Icons.error_outline,
                title: l10n.userProfilePostsLoadFailedTitle,
                description: l10n.userProfilePostsLoadFailedDescription,
                showAction: true,
                actionLabel: l10n.commonRetry,
                onAction: () => setState(() => _postsFuture = _loadUserPosts()),
              );
            }

            final posts = snapshot.data ?? [];
            if (posts.isEmpty) {
              return EmptyStateCard(
                icon: Icons.article,
                title: l10n.userProfileNoPostsTitle,
                description: l10n.profileNoPostsYetDescription,
              );
            }

            return Column(
              children: posts
                  .map((post) => _buildPostCard(post, themeProvider))
                  .toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _buildPostCard(CommunityPost post, ThemeProvider themeProvider) {
    return CommunityPostCard(
      post: post,
      accentColor: themeProvider.accentColor,
      onOpenPostDetail: (target) {
        _openDesktopShellAwareScreen(PostDetailScreen(post: target));
      },
    );
  }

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

  void _reloadStorePostsIfAccountChanged() {
    if (AppConfig.web3Enabled || !mounted || !_didScheduleDataFetch) return;
    final accountId = _currentPostsAccountId;
    if (_postsAccountId == accountId) return;
    setState(() {
      _postsAccountId = accountId;
      _postsFuture = _loadUserPosts();
    });
  }

  Future<List<CommunityPost>> _loadUserPosts() async {
    final api = BackendApiService();
    final accountId = AppConfig.web3Enabled ? '' : _currentPostsAccountId;
    final epoch = api.authSessionEpoch;
    final wallet = AppConfig.web3Enabled ? await _resolveCurrentWallet() : null;
    bool isCurrentAccount() =>
        AppConfig.web3Enabled ||
        (epoch == api.authSessionEpoch && _currentPostsAccountId == accountId);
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
      force: force,
      loadEvents: isArtist || isInstitution,
    );
  }

  bool get _hasPublicWork =>
      _artistArtworks.isNotEmpty ||
      _artistDocumentedArtworks.isNotEmpty ||
      _artistCollections.isNotEmpty ||
      _artistAuthorshipUnavailable;

  Future<void> _loadArtistData(String walletAddress,
      {required String eventsKey,
      String legacyWallet = '',
      String linkedWallet = '',
      String? authorProfileId,
      required int generation,
      required String identity,
      bool force = false,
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
        _artistArtworks = sections?.authored ?? [];
        _artistAuthoredTotal = sections?.authoredTotal;
        _artistDocumentedArtworks = sections?.documented ?? [];
        _artistDataLoaded = true;
        _artistAuthorshipUnavailable = sections == null;
      });
      try {
        final collections = await api.getCollections(
          walletAddress: walletAddress,
          legacyWalletAddress: legacyWallet,
          limit: 6,
        );
        if (!_isArtistDataCurrent(generation, identity)) return;
        setState(() => _artistCollections = collections);
      } catch (e) {
        debugPrint('Error loading artist collections: $e');
      }
      if (loadEvents) {
        try {
          final eventsResponse = await api.listEvents(limit: 100);
          if (!_isArtistDataCurrent(generation, identity)) return;
          final filteredEvents = eventsResponse
              .where((event) => profileEventBelongsToWallet(event, eventsKey))
              .take(6)
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          setState(() => _artistEvents = filteredEvents);
        } catch (e) {
          debugPrint('Error loading artist events: $e');
        }
      }
    } catch (e) {
      debugPrint('Error loading artist data: $e');
      if (_isArtistDataCurrent(generation, identity)) {
        setState(() => _artistAuthorshipUnavailable = sections == null);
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
    _reloadStorePostsIfAccountChanged();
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

  String _formatStatCount(int count) {
    return formatCompactCount(
      count,
      locale: Localizations.localeOf(context).toLanguageTag(),
    );
  }

  String _formatEventDate(dynamic dateValue) {
    final l10n = AppLocalizations.of(context)!;
    if (dateValue == null) return l10n.commonTba;
    try {
      final date = dateValue is DateTime
          ? dateValue
          : DateTime.parse(dateValue.toString());
      return KubusDateFormat.range(
            date,
            date,
            locale: Localizations.localeOf(context).toLanguageTag(),
          ) ??
          l10n.commonTba;
    } catch (_) {
      return l10n.commonTba;
    }
  }

  Widget _buildSocialLinks(
      Map<String, String> social, ThemeProvider themeProvider) {
    final links = <Widget>[];

    if (social['twitter']?.isNotEmpty == true) {
      final handle = social['twitter']!.trim().replaceFirst('@', '');
      links.add(KubusSocialLinkChip(
        icon: Icons.alternate_email,
        label: '@$handle',
        color: KubusBrandColors.twitterBlue,
        onTap: () => _openSocialUrl('https://x.com/$handle'),
      ));
    }
    if (social['instagram']?.isNotEmpty == true) {
      final handle = social['instagram']!.trim().replaceFirst('@', '');
      links.add(KubusSocialLinkChip(
        icon: Icons.camera_alt_outlined,
        label: '@$handle',
        color: KubusBrandColors.instagramPink,
        onTap: () => _openSocialUrl('https://instagram.com/$handle'),
      ));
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
        links.add(KubusSocialLinkChip(
          icon: Icons.language,
          label: displayUrl,
          color: themeProvider.accentColor,
          onTap: () => _openSocialUrl(url),
        ));
      }
    }

    if (links.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: KubusSpacing.sm + KubusSpacing.xxs,
      runSpacing: KubusSpacing.xs + KubusSpacing.xxs,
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
      messenger.showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.commonActionFailedToast),
        ),
      );
    }
  }
}
