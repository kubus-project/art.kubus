import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../desktop/desktop_shell_scope.dart';
import '../../widgets/profile/absent_own_profile.dart';
import '../../widgets/profile/profile_owner_roles.dart';
import '../../widgets/common/kubus_offset_block.dart';
import '../../widgets/community/community_post_media_carousel.dart';
import 'package:provider/provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../providers/profile_provider.dart';
import '../../providers/account_verification_provider.dart';
import '../settings_screen.dart';
import '../activity/saved_items_screen.dart';
import 'owner_profile_base.dart';
import 'profile_section_order.dart';
import '../collab/invites_inbox_screen.dart';
import 'profile_edit_screen.dart';
import '../../widgets/common/kubus_screen_header.dart';
import '../../widgets/profile/profile_achievements_preview_section.dart';
import '../../widgets/profile/profile_badges_verification_section.dart';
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

class _ProfileScreenState extends State<ProfileScreen>
    with OwnerProfileBase<ProfileScreen> {
  @override
  String get shareSource => 'profile';

  @override
  String get artworkSource => 'profile_showcase';

  @override
  bool get desktopLayout => false;

  @override
  void openPage(Widget page) => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => page),
      );

  @override
  void openInvites() => openPage(const InvitesInboxScreen());

  @override
  void openSettings() => openPage(const SettingsScreen());

  @override
  void openSaved() => openPage(const SavedItemsScreen());

  @override
  Widget figuresHeading(String title) => KubusHeaderText(title: title);

  @override
  void openAnalytics(String wallet) => Navigator.push(
        context,
        MaterialPageRoute<void>(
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

  @override
  void openPreview(String targetId, String? username) => openPage(
        KubusOpenedPage(
          place: KubusPlace.profile,
          // A phone's profile stays one when its tablet is turned.
          aware: false,
          builder: (_) => mobile_public.UserProfileScreen(
            userId: targetId,
            username: username,
            publicPreview: true,
          ),
        ),
      );

  @override
  void editProfile() async {
    final result = await Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const ProfileEditScreen()),
    );
    if (result == true && mounted) await refreshProfileAfterEdit();
  }

  @override
  Widget buildProfile(BuildContext context) {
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
              child: ownerOpening(
                desktop: false,
                isArtist: isArtist,
                isInstitution: isInstitution,
                tools: _buildUtilityActions,
              ),
            ),
            ..._profileSlivers(
              isArtist: isArtist,
              isInstitution: isInstitution,
            ),
          ],
          onRefresh: handleRefresh,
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
        return [SliverToBoxAdapter(child: postsSection())];
      case ProfileSection.recognition:
        final (
          achievements: showAchievements,
          badges: showAttestations,
        ) = watchRecognition();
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
          SliverToBoxAdapter(child: accountPart()),
        ];
    }
  }

  /// The four owner utilities are offset plates only while a cover supports
  /// them. A no-cover profile keeps the same actions in the reading flow.
  Widget _buildUtilityActions({required bool onCover}) => Wrap(
        spacing: onCover ? KubusSpace.s21 : KubusSpace.s8,
        runSpacing: onCover ? KubusSpace.s21 : KubusSpace.s8,
        children: [
          for (final action in utilitySquares())
            onCover ? KubusOffsetBlock(child: action) : action,
        ],
      );

  bool get _hasPublicWork =>
      hasOwnWorks ||
      ownerData.documentedArtworks.isNotEmpty ||
      ownerData.artistCollections.isNotEmpty ||
      ownerData.documentedArtworksUnavailable ||
      ownerData.artistCollectionsUnavailable;

  /// The parts of the work section, in their order. A part that shows nothing
  /// is left out, so it takes no distance either.
  List<Widget> _workParts({
    required bool isArtist,
    required bool isInstitution,
  }) {
    final works = isArtist || !isInstitution && _hasPublicWork;
    final l10n = AppLocalizations.of(context)!;
    final collections = collectionsVisible
        ? collectionsSection(l10n.userProfileCollectionsTitle)
        : null;
    final events =
        eventsVisible ? eventsSection(l10n.userProfileEventsTitle) : null;
    return <Widget>[
      if (works && (hasOwnWorks || relationsLoading)) worksWall(),
      if (works &&
          (ownerData.documentedArtworks.isNotEmpty ||
              (ownerData.documentedArtworksTotal ?? 0) > 0 ||
              ownerData.documentedArtworksUnavailable ||
              relationsLoading))
        documentedWall(),
      // An institution's programme stands before its collections.
      if (works && !isInstitution && collections != null) collections,
      if ((isArtist || isInstitution) && events != null) events,
      if (isInstitution && collections != null) collections,
    ];
  }
}
