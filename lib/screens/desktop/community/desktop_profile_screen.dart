import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../../widgets/profile/absent_own_profile.dart';
import '../../../widgets/profile/profile_owner_roles.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/common/kubus_icon.dart';
import 'package:provider/provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/themeprovider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/saved_items_provider.dart';
import '../../../providers/account_verification_provider.dart';
import '../../../community/community_interactions.dart';
import '../../web3/achievements/achievements_page.dart';
import '../desktop_settings_screen.dart';
import '../../activity/saved_items_screen.dart';
import '../../community/post_detail_screen.dart';
import 'desktop_profile_edit_screen.dart';
import '../../../utils/restoring_scroll_controller.dart';
import '../../community/owner_profile_base.dart';
import '../../../widgets/profile/profile_achievements_preview_section.dart';
import '../../../widgets/profile/profile_badges_verification_section.dart';
import '../../../widgets/profile/profile_page_body.dart';
import '../../../widgets/profile/profile_desktop_board.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/profile/family_page_measure.dart';
import '../components/desktop_widgets.dart';
import '../desktop_shell.dart';
import '../../collab/invites_inbox_screen.dart';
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

class _ProfileScreenState extends State<ProfileScreen>
    with OwnerProfileBase<ProfileScreen> {
  final _scrollController = RestoringScrollController('own-profile');

  @override
  String get shareSource => 'desktop_profile';

  @override
  String get artworkSource => 'desktop_profile';

  @override
  bool get desktopLayout => true;

  @override
  void openPage(Widget page) {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(page);
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
  }

  @override
  Widget figuresHeading(String title) => DesktopSectionHeader(title: title);

  @override
  void editProfile() async {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(
        ProfileEditScreen(onSaved: refreshProfileAfterEdit),
      );
      return;
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileEditScreen()),
    );

    if (result == true && mounted) await refreshProfileAfterEdit();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget buildProfile(BuildContext context) {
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
                onRefresh: handleRefresh,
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
                            ownerOpening(
                              desktop: useDesktopBoard,
                              isArtist: isArtist,
                              isInstitution: isInstitution,
                              tools: _buildUtilityActions,
                              below: useDesktopBoard
                                  ? (context, overhang) =>
                                      FutureBuilder<List<CommunityPost>>(
                                        future: posts,
                                        builder: (context, postsSnapshot) =>
                                            _buildBoardSections(
                                          themeProvider: themeProvider,
                                          isArtist: isArtist,
                                          isInstitution: isInstitution,
                                          overhang: overhang,
                                          postsSnapshot: postsSnapshot,
                                        ),
                                      )
                                  : null,
                            ),
                            if (!useDesktopBoard)
                              _buildOwnerPhoneSections(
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

  /// Owner utility actions use the same canonical square controls as the
  /// public profile and the community overlay, so all five profile surfaces
  /// share one action vocabulary, hit area and focus treatment.
  Widget _buildUtilityActions({required bool onCover}) {
    final squares = utilitySquares();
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

  @override
  void openInvites() {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushSubScreen(
        title: AppLocalizations.of(context)!.profileInvitesTooltip,
        child: const InvitesInboxScreen(embedded: true),
      );
      return;
    }
    openPage(const InvitesInboxScreen());
  }

  @override
  void openSettings() => openPage(
        DesktopSettingsScreen(
          embeddedInShell: DesktopShellScope.of(context) != null,
        ),
      );

  @override
  void openSaved() {
    final showClearAll = context.read<SavedItemsProvider>().totalSavedCount > 0;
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

    openPage(const SavedItemsScreen());
  }

  @override
  void openAnalytics(String wallet) {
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
                  openPage(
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
                  openPage(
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

  @override
  void openPreview(String targetId, String? username) => openPage(
        desktop_public.UserProfileScreen(
          userId: targetId,
          username: username,
          publicPreview: true,
        ),
      );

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
    final documentedIsVisible = ownerData.documentedArtworks.isNotEmpty ||
        ownerData.documentedArtworksUnavailable ||
        relationsLoading;
    final authoredIsVisible = hasOwnWorks || relationsLoading;
    final (
      achievements: showAchievements,
      badges: showAttestations,
    ) = watchRecognition();
    final showRecognition = showAchievements || showAttestations;
    final works =
        (isArtist || authoredIsVisible) ? worksWall(showHeading: false) : null;
    final listParts = _buildOwnerLists(
      isArtist: isArtist,
      isInstitution: isInstitution,
      documentedIsVisible: documentedIsVisible,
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
    final hasWorks =
        hasOwnWorks || ((isArtist || isInstitution) && relationsLoading);
    return ProfileDesktopBoard(
      overhang: overhang,
      hasWorks: hasWorks,
      works: works,
      posts: successfulEmptyPosts ? null : postsSection(board: true),
      emptyPosts: successfulEmptyPosts
          ? ProfilePostsPreviewBlock(
              posts: const <CommunityPost>[],
              isLoading: false,
              error: null,
              totalCount: 0,
              emptyText: l10n.profileNoPostsYetDescription,
              accentColor: themeProvider.accentColor,
              onRetry: () async => retryPosts(),
              onOpenPost: (post) => openPage(PostDetailScreen(post: post)),
              onViewAll: () {},
              desktop: true,
              showHeading: false,
            )
          : null,
      lists: lists,
      badges: badges,
      account: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [accountPart()],
      ),
    );
  }

  List<Widget> _buildOwnerLists({
    required bool isArtist,
    required bool isInstitution,
    required bool documentedIsVisible,
  }) {
    final parts = <Widget>[];
    if (documentedIsVisible) parts.add(documentedWall());
    if (collectionsVisible) {
      final l10n = AppLocalizations.of(context)!;
      parts.add(
        collectionsSection(
          isArtist
              ? l10n.userProfileCollectionsTitle
              : isInstitution
                  ? l10n.desktopProfilePermanentCollectionTitle
                  : l10n.userProfileCollectionsTitle,
        ),
      );
    }
    if ((isArtist || isInstitution) && eventsVisible) {
      parts.add(
        eventsSection(
          isInstitution
              ? AppLocalizations.of(context)!
                  .desktopProfileInstitutionProgramsTitle
              : AppLocalizations.of(context)!.desktopProfileEventsTitle,
        ),
      );
    }
    return parts;
  }

  Widget _buildOwnerPhoneSections({
    required bool isArtist,
    required bool isInstitution,
  }) {
    final documentedIsVisible = ownerData.documentedArtworks.isNotEmpty ||
        ownerData.documentedArtworksUnavailable ||
        relationsLoading;
    final authoredIsVisible =
        hasOwnWorks || ((isArtist || isInstitution) && relationsLoading);
    final (
      achievements: showAchievements,
      badges: showAttestations,
    ) = watchRecognition();
    // A part that shows nothing takes no distance either.
    final work = authoredIsVisible ? worksWall() : null;
    final listParts = _buildOwnerLists(
      isArtist: isArtist,
      isInstitution: isInstitution,
      documentedIsVisible: documentedIsVisible,
    );
    final activity = postsSection();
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
              child: ProfilePostsReach(width: contentWidth, child: activity),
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
                children: [accountPart()],
              ),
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
    );
  }

  Widget _buildAchievementsSection() {
    return ProfileAchievementsPreviewSection(
      mode: ProfileAchievementsPreviewMode.ownProfile,
      compact: true,
      onViewAll: () {
        openPage(const AchievementsPage());
      },
    );
  }
}
