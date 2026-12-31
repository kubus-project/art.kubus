import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../community/community_interactions.dart';
import '../../l10n/app_localizations.dart';
import '../../models/art_marker.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/backend_api_service.dart'
    show parseArtworkFromBackendJson;
import '../../screens/community/profile_section_order.dart';
import '../../utils/app_color_utils.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_entity_semantics.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/profile_showcase_normalizer.dart';
import '../common/artwork_wall.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_kind_square.dart';
import '../common/kubus_square_button.dart';
import '../common/kubus_square_title.dart';
import '../common/kubus_offset_block.dart';
import '../common/programme_cover_fallback.dart';
import '../common/programme_load_failure.dart';
import '../detail/gallery_presentation.dart';
import '../common/kubus_sheet.dart';
import '../home/home_parts.dart';
import '../navigation/kubus_island.dart';
import '../navigation/kubus_rail_ground.dart';
import '../states/kubus_product_states.dart';
import '../community/community_post_card.dart';
import 'profile_section_heading.dart';
import 'profile_posts_preview_section.dart';
import 'profile_desktop_board.dart';
import 'family_page_measure.dart';
import 'profile_facts.dart';
import 'profile_opening.dart';
import 'profile_opening_geometry.dart';
import '../user_activity_status_line.dart';
import '../avatar_widget.dart';
import '../../utils/kubus_date_format.dart';

@immutable
class ProfileHeadAction {
  const ProfileHeadAction({
    required this.glyph,
    required this.tooltip,
    required this.onPressed,
    this.key,
  });

  final KubusGlyph glyph;
  final String tooltip;
  final VoidCallback onPressed;
  final Key? key;
}

/// Shared visitor-profile composition for phone, desktop and direct public
/// entry. Hosts keep identity state and callbacks; this widget owns the reading
/// measure, section order, gaps and painting.
class ProfilePageBody extends StatelessWidget {
  const ProfilePageBody({
    super.key,
    required this.facts,
    required this.sectionOrder,
    required this.sectionWidgets,
    required this.scrollController,
    required this.onRefresh,
    required this.refreshColor,
    required this.desktopSurface,
    required this.railOwnsBack,
    required this.viewerIsSubject,
    required this.isFollowing,
    required this.isFollowLoading,
    required this.isFollowPending,
    required this.showFollow,
    required this.showMessage,
    this.publicPreview = false,
    required this.onFollow,
    required this.onMessage,
    required this.toolbarActions,
    this.onBack,
    this.heroTag,
  });

  final ProfileFacts facts;
  final List<ProfileSection> sectionOrder;
  final Map<ProfileSection, List<Widget>> sectionWidgets;
  final ScrollController scrollController;
  final Future<void> Function() onRefresh;
  final Color refreshColor;
  final bool desktopSurface;
  final bool railOwnsBack;
  final bool viewerIsSubject;
  final bool isFollowing;
  final bool isFollowLoading;
  final bool isFollowPending;
  final bool showFollow;
  final bool showMessage;
  final bool publicPreview;
  final VoidCallback onFollow;
  final VoidCallback onMessage;
  final List<ProfileHeadAction> toolbarActions;
  final VoidCallback? onBack;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final relationshipActions =
        (viewerIsSubject && !publicPreview) || (!showFollow && !showMessage)
            ? null
            : _ProfileRelationshipButtons(
                isFollowing: isFollowing,
                isFollowLoading: isFollowLoading,
                isFollowPending: isFollowPending,
                onFollow: onFollow,
                onMessage: onMessage,
                followLabel: l10n.userProfileFollowButton,
                followingLabel: l10n.userProfileFollowingButton,
                messageLabel: l10n.userProfileMessageButtonLabel,
                showFollow: showFollow,
                showMessage: showMessage,
                disabled: publicPreview,
              );

    final body = LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final wide = desktopSurface && width >= 1024;
        final content = _orderedSections(
          context,
          facts: facts,
          order: sectionOrder,
          sectionWidgets: sectionWidgets,
          relationshipActions: relationshipActions,
          wide: wide,
          pageWidth: wide
              ? math.min(width, ProfileOpeningGeometry.maxPageWidth)
              : desktopSurface
                  ? math.min(width, 534)
                  : width,
        );
        final page = SingleChildScrollView(
          key: ValueKey<String>('profile:${facts.user.id}'),
          controller: scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            0,
            0,
            0,
            math
                .max(
                  KubusSpace.s89,
                  KubusIslandMetrics.contentClearance(context),
                )
                .toDouble(),
          ),
          child: Align(
            alignment: wide || desktopSurface
                ? AlignmentDirectional.topCenter
                : AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: wide
                    ? ProfileOpeningGeometry.maxPageWidth
                    : desktopSurface
                        ? 534
                        : double.infinity,
              ),
              child: content,
            ),
          ),
        );
        return ContentRise(
          child: KubusStatusGround(
            child: RefreshIndicator(
              onRefresh: onRefresh,
              color: refreshColor,
              child: page,
            ),
          ),
        );
      },
    );
    return desktopSurface ? FamilyPageMeasure(child: body) : body;
  }

  Widget _orderedSections(
    BuildContext context, {
    required ProfileFacts facts,
    required List<ProfileSection> order,
    required Map<ProfileSection, List<Widget>> sectionWidgets,
    required Widget? relationshipActions,
    required bool wide,
    required double pageWidth,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final workItems = sectionWidgets[ProfileSection.work] ?? const <Widget>[];
    ProfileArtworkWallSection? gallery;
    Widget? worksWidget;
    for (final item in workItems) {
      if (item is ProfileArtworkWallSection && item.slantedTitle) {
        gallery = item;
        worksWidget = item;
        break;
      }
      if (item is GalleryPanel && worksWidget == null) {
        worksWidget = item;
      }
    }
    final hasWorks = gallery?.hasContent ?? (worksWidget != null);
    final publicArt =
        (sectionWidgets[ProfileSection.publicArt] ?? const <Widget>[])
            .skipWhile((item) => item is SizedBox)
            .toList(growable: false);
    final workLists = workItems
        .where((item) => !identical(item, worksWidget))
        .toList(growable: false);
    final recognition =
        sectionWidgets[ProfileSection.recognition] ?? const <Widget>[];
    final activityItems =
        sectionWidgets[ProfileSection.activity] ?? const <Widget>[];
    final listParts = <Widget>[
      // What a host says in place of posts, such as a read that failed for
      // the whole page, keeps a place.
      for (final item in activityItems)
        if (item is! ProfilePostsPreviewBlock) item,
      if (publicArt.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: publicArt,
        ),
      if (workLists.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: workLists,
        ),
    ];
    final columnListParts = <Widget>[...listParts, ...recognition];
    final lists = columnListParts.isEmpty
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < columnListParts.length; index++) ...[
                if (index > 0) const SizedBox(height: KubusSpace.s55),
                columnListParts[index],
              ],
            ],
          );
    ProfilePostsPreviewBlock? activity;
    for (final item in activityItems) {
      if (item is ProfilePostsPreviewBlock) {
        activity = item;
        break;
      }
    }

    final presenceWallet = facts.user.walletAddress?.trim();
    final opening = ProfileOpening(
      desktop: wide,
      coverImageUrl: facts.cover.imageUrl,
      portraitBuilder: (side, {required onCover}) => AvatarWidget(
        subjectId: facts.cover.subjectId,
        isInstitution: facts.user.isInstitution,
        wallet: presenceWallet == null || presenceWallet.isEmpty
            ? facts.user.id
            : presenceWallet,
        displayName: facts.user.name,
        avatarUrl: facts.user.profileImageUrl,
        radius: side / 2,
        margin: onCover ? 2 : 0,
        borderWidth: 0,
        borderColor: Colors.transparent,
        enableProfileNavigation: false,
        showStatusIndicator: true,
        heroTag: heroTag,
      ),
      identity: ProfileOpeningIdentity(
        name: facts.user.name,
        handle: facts.user.username,
        roles: <String>[
          if (facts.user.isArtist) l10n.peopleRoleArtist,
          if (facts.user.isInstitution) l10n.peopleRoleInstitution,
          if (facts.placeLabel?.trim().isNotEmpty == true)
            facts.placeLabel!.trim(),
        ],
        joinedDate: facts.user.joinedDate,
        verified: facts.user.isVerified,
        isPageTitle: true,
      ),
      actions: relationshipActions,
      bio: _profilePractice(context, facts),
      figures: facts.hasStatistics
          ? ProfileFactsStatistics(facts: facts, desktop: wide)
          : const SizedBox.shrink(),
      tools: ({required onCover}) => _profileTools(context, onCover: onCover),
      back: !railOwnsBack && onBack != null
          ? ({required onCover}) => _profileBack(context, onCover: onCover)
          : null,
      below: wide
          ? (context, overhang) => ProfileDesktopBoard(
                overhang: overhang,
                hasWorks: hasWorks,
                works: gallery?.withoutHeading() ??
                    (worksWidget is GalleryPanel
                        ? worksWidget.withoutWorksHeading(
                            fallbackOverride: worksWidget.fallback
                                    is ProfileArtworkWallSection
                                ? (worksWidget.fallback
                                        as ProfileArtworkWallSection)
                                    .withoutHeading()
                                : null,
                          )
                        : worksWidget),
                posts: activity?.hasContent == true &&
                        activity?.successfulEmpty != true
                    ? activity!.withoutHeading(
                        desktop: true,
                      )
                    : null,
                emptyPosts: activity?.successfulEmpty == true &&
                        activity?.emptyText != null
                    ? activity!.withoutHeading(desktop: true)
                    : null,
                lists: lists,
              )
          : null,
    );
    if (wide) return opening;

    // The opening's margin: the sections below share its edges.
    final margin = KubusGrid.forWidth(pageWidth).gutter;
    final inset = EdgeInsets.symmetric(horizontal: margin);
    final phoneParts = <Widget>[opening];
    if (hasWorks && worksWidget != null) {
      phoneParts.add(
        Padding(
          padding: inset,
          child: worksWidget,
        ),
      );
    }
    if (listParts.isNotEmpty) {
      if (phoneParts.length > 1) {
        phoneParts.add(const SizedBox(height: KubusSpace.s55));
      }
      for (var index = 0; index < listParts.length; index++) {
        if (index > 0) phoneParts.add(const SizedBox(height: KubusSpace.s55));
        phoneParts.add(
          Padding(
            padding: inset,
            child: listParts[index],
          ),
        );
      }
    }
    if (activity != null) {
      if (phoneParts.length > 1) {
        phoneParts.add(const SizedBox(height: KubusSpace.s55));
      }
      final width = math.max(
        0.0,
        pageWidth - 2 * margin,
      );
      phoneParts.add(
        Padding(
          padding: inset,
          child: ProfilePostsReach(
            width: width,
            child: activity.withLayout(
              desktop: false,
              showHeading: true,
            ),
          ),
        ),
      );
    }
    if (recognition.isNotEmpty) {
      if (phoneParts.length > 1) {
        phoneParts.add(const SizedBox(height: KubusSpace.s55));
      }
      for (var index = 0; index < recognition.length; index++) {
        if (index > 0) {
          phoneParts.add(const SizedBox(height: KubusSpace.s55));
        }
        phoneParts.add(
          Padding(
            padding: inset,
            child: recognition[index],
          ),
        );
      }
    }
    final ownerTools =
        sectionWidgets[ProfileSection.ownerTools] ?? const <Widget>[];
    final remaining = <Widget>[
      ...ownerTools,
    ];
    for (final block in remaining) {
      phoneParts.add(const SizedBox(height: KubusSpace.s34));
      phoneParts.add(
        Padding(
          padding: inset,
          child: block,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: phoneParts,
    );
  }

  Widget? _profileTools(BuildContext context, {required bool onCover}) {
    if (toolbarActions.isEmpty) return null;
    return Wrap(
      spacing: onCover ? KubusSpace.s21 : KubusSpace.s8,
      runSpacing: onCover ? KubusSpace.s21 : KubusSpace.s8,
      children: [
        for (final action in toolbarActions)
          onCover
              ? KubusOffsetBlock(
                  child: HomeSquare(
                    action.glyph,
                    action.tooltip,
                    action.onPressed,
                    key: action.key,
                  ),
                )
              : HomeSquare(
                  action.glyph,
                  action.tooltip,
                  action.onPressed,
                  key: action.key,
                ),
      ],
    );
  }

  Widget _profileBack(BuildContext context, {required bool onCover}) {
    final action = HomeSquare(
      KubusGlyph.back,
      AppLocalizations.of(context)!.commonBack,
      onBack!,
      key: const Key('page_back'),
    );
    return onCover ? KubusOffsetBlock(child: action) : action;
  }

  Widget _profilePractice(BuildContext context, ProfileFacts facts) {
    final user = facts.user;
    final trimmedBio = user.bio.trim();
    final hasFields = user.isArtist &&
        ProfilePracticeFacts.hasAny(user.fieldOfWork, user.yearsActive);
    final hasStatus = user.messagingWallet != null;
    if (trimmedBio.isEmpty && !hasFields && !hasStatus) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (trimmedBio.isNotEmpty)
          KubusFamilyBrandText(
            trimmedBio,
            style: profileBioStyle(context),
          ),
        if (hasFields) ...[
          if (trimmedBio.isNotEmpty) const SizedBox(height: KubusSpace.s13),
          ProfilePracticeFacts(
            fieldOfWork: user.fieldOfWork,
            yearsActive: user.yearsActive,
          ),
        ],
        if (hasStatus)
          UserActivityStatusLine(
            walletAddress: user.messagingWallet!,
            textStyle: ProfilePracticeFacts.style(context),
            padding: EdgeInsets.only(
              top: trimmedBio.isNotEmpty || hasFields ? KubusSpace.s13 : 0,
            ),
          ),
      ],
    );
  }
}

class _ProfileRelationshipButtons extends StatelessWidget {
  const _ProfileRelationshipButtons({
    required this.isFollowing,
    required this.isFollowLoading,
    required this.isFollowPending,
    required this.onFollow,
    required this.onMessage,
    required this.followLabel,
    required this.followingLabel,
    required this.messageLabel,
    required this.showFollow,
    required this.showMessage,
    required this.disabled,
  });

  final bool isFollowing;
  final bool isFollowLoading;
  final bool isFollowPending;
  final VoidCallback onFollow;
  final VoidCallback onMessage;
  final String followLabel;
  final String followingLabel;
  final String messageLabel;
  final bool showFollow;
  final bool showMessage;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    if (!showFollow && !showMessage) return const SizedBox.shrink();
    final disabledLabel = AppLocalizations.of(context)!.commonDisabled;
    final follow = Semantics(
        enabled: !disabled,
        label: disabled ? '$followLabel, $disabledLabel' : null,
        child: KubusSquareButton(
          key: const ValueKey<String>('profile-follow-button'),
          label: isFollowing ? followingLabel : followLabel,
          onPressed:
              disabled || isFollowLoading || isFollowPending ? null : onFollow,
          outlined: isFollowing,
          isLoading: isFollowLoading,
          icon: isFollowing ? KubusGlyph.check : KubusGlyph.add,
          minHeight: 55,
        ));
    final message = Semantics(
        enabled: !disabled,
        label: disabled ? '$messageLabel, $disabledLabel' : null,
        child: KubusSquareButton(
          key: const ValueKey<String>('profile-message-button'),
          label: messageLabel,
          onPressed: disabled || isFollowLoading ? null : onMessage,
          outlined: true,
          icon: KubusGlyph.comment,
          minHeight: 55,
        ));

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (!showMessage) return SizedBox(width: width, child: follow);
        if (!showFollow) return SizedBox(width: width, child: message);
        if (width < 254 * MediaQuery.textScalerOf(context).scale(1)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              follow,
              const SizedBox(height: KubusSpace.s13),
              message,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: follow),
            const SizedBox(width: KubusSpace.s13),
            Expanded(child: message),
          ],
        );
      },
    );
  }
}

/// A profile's authored or documented work, rendered through the family wall.
/// A work without a picture shows its drawing.
class ProfileArtworkWallSection extends StatelessWidget {
  const ProfileArtworkWallSection({
    super.key,
    required this.items,
    required this.onOpen,
    this.title,
    this.subtitle,
    this.countLabel,
    this.totalCount,
    this.slantedTitle = true,
    this.isLoading = false,
    this.loadFailed = false,
    this.onRetry,
    this.showHeading = true,
    this.onViewAll,
    this.ownWorks,
  });

  final List<Map<String, dynamic>> items;
  final void Function(String artworkId) onOpen;
  final String? title;
  final String? subtitle;

  /// Known number of works. A slanted heading leaves it to the figures above.
  final String? countLabel;
  final int? totalCount;
  final bool slantedTitle;
  final bool isLoading;
  final bool loadFailed;
  final VoidCallback? onRetry;
  final bool showHeading;
  final VoidCallback? onViewAll;

  /// The works are the page's own person's: a caption says the kind and the
  /// year, not the maker again. Not given: the authored wall of the signed-in
  /// person's page (slanted word, no institution).
  final bool? ownWorks;

  bool get hasContent => isLoading || loadFailed || items.isNotEmpty;

  ProfileArtworkWallSection withoutHeading() => ProfileArtworkWallSection(
        items: items,
        onOpen: onOpen,
        title: title,
        subtitle: subtitle,
        countLabel: countLabel,
        totalCount: totalCount,
        slantedTitle: slantedTitle,
        isLoading: isLoading,
        loadFailed: loadFailed,
        onRetry: onRetry,
        showHeading: false,
        onViewAll: onViewAll,
        ownWorks: ownWorks,
      );

  static String _kindYear(AppLocalizations l10n, Map<String, dynamic> item) {
    try {
      return artworkKindYear(l10n, parseArtworkFromBackendJson(item));
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final own = ownWorks ??
        (slantedTitle &&
            !(context.watch<ProfileProvider?>()?.currentUser?.isInstitution ??
                false));
    final wallItems = <ArtworkWallItem>[];
    final publicRows = <Widget>[];
    for (final item in items) {
      final work = ProfileArtworkShowcaseData.fromMap(
        item,
        fallbackTitle: l10n.commonUntitled,
        fallbackSubtitle: l10n.commonDigital,
      );
      final id = work.id;
      if (id == null || id.trim().isEmpty) continue;
      if (!slantedTitle) {
        final row = buildProfilePublicArtworkRelationRow(
          context,
          item,
          onOpen: onOpen,
        );
        if (row != null) publicRows.add(row);
      }
      wallItems.add(
        ArtworkWallItem(
          id: id,
          title: work.title,
          credit: own ? _kindYear(l10n, item) : work.maker,
          imageUrl: work.imageUrl,
          onOpen: () => onOpen(id),
        ),
      );
    }

    final heading = title ?? l10n.exhibitionCreatorWorksStep;
    if (!isLoading &&
        !loadFailed &&
        items.isEmpty &&
        countLabel == null &&
        (totalCount == null || totalCount == 0)) {
      return const SizedBox.shrink();
    }

    if (!slantedTitle) {
      final rows = publicRows.take(3).toList(growable: false);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ProfileSectionHeading(
            heading,
            action: (publicRows.length > 3 || (totalCount ?? 0) > 3) &&
                    onViewAll != null
                ? l10n.commonViewAll
                : null,
            onAction: (publicRows.length > 3 || (totalCount ?? 0) > 3)
                ? onViewAll
                : null,
          ),
          const SizedBox(height: KubusSpace.s13),
          if (isLoading)
            const KubusSectionLoading(rows: 2, rowHeight: 55)
          else if (loadFailed) ...[
            ProgrammeLoadFailure(
              message: l10n.commonDidNotLoad,
              onRetry: onRetry,
            ),
            if (rows.isNotEmpty) ...[
              const SizedBox(height: KubusSpace.s13),
              for (var index = 0; index < rows.length; index++) ...[
                if (index > 0) const SizedBox(height: KubusSpace.s13),
                rows[index],
              ],
            ],
          ] else
            for (var index = 0; index < rows.length; index++) ...[
              if (index > 0) const SizedBox(height: KubusSpace.s13),
              rows[index],
            ],
        ],
      );
    }

    final children = <Widget>[
      if (showHeading)
        KubusSquareTitle(
          title: heading,
          slant: KubusSlant.falling,
          headingLevel: 2,
          square: 8,
        ),
      if (subtitle != null) ...[
        const SizedBox(height: KubusSpace.s8),
        Text(subtitle!, style: KubusFamilyType.of(context).small),
      ],
      if (isLoading) ...[
        const SizedBox(height: KubusSpace.s21),
        const KubusSectionLoading(rows: 2, rowHeight: 55),
      ] else if (loadFailed) ...[
        const SizedBox(height: KubusSpace.s21),
        ProgrammeLoadFailure(
          message: l10n.commonDidNotLoad,
          onRetry: onRetry,
        ),
      ],
      if (wallItems.isNotEmpty) ...[
        if (showHeading) const SizedBox(height: KubusSpace.s34),
        ArtworkWall(items: wallItems, profileLayout: true),
      ],
      // More works than are drawn here: the count stands in the way to them.
      if (onViewAll != null &&
          wallItems.isNotEmpty &&
          (totalCount ?? 0) > wallItems.length) ...[
        const SizedBox(height: KubusSpace.s21),
        HomeLink(
          '${l10n.commonViewAll} ($totalCount)',
          onViewAll!,
          start: true,
        ),
      ],
    ];
    return Column(
      key: const ValueKey<String>('profile-opening-works'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

ProfilePublicArtworkRelationRow? buildProfilePublicArtworkRelationRow(
  BuildContext context,
  Map<String, dynamic> item, {
  required void Function(String artworkId) onOpen,
}) {
  final l10n = AppLocalizations.of(context)!;
  final work = ProfileArtworkShowcaseData.fromMap(
    item,
    fallbackTitle: l10n.commonUntitled,
    fallbackSubtitle: l10n.commonDigital,
  );
  final id = work.id;
  if (id == null || id.trim().isEmpty) return null;
  final markerType =
      (item['markerType'] ?? item['marker_type'] ?? item['type'] ?? '')
          .toString();
  final markerKind = ArtMarker.parseMarkerType(markerType, item);
  final kind = switch (markerKind) {
    ArtMarkerType.artwork => l10n.mapMarkerSubjectTypeArtwork,
    ArtMarkerType.streetArt => l10n.mapMarkerSubjectTypeStreetArt,
    ArtMarkerType.institution => l10n.mapMarkerSubjectTypeInstitution,
    ArtMarkerType.event => l10n.mapMarkerSubjectTypeEvent,
    ArtMarkerType.exhibition => l10n.mapMarkerSubjectTypeExhibition,
    ArtMarkerType.residency ||
    ArtMarkerType.drop ||
    ArtMarkerType.experience ||
    ArtMarkerType.other =>
      l10n.mapMarkerSubjectTypeMisc,
  };
  return ProfilePublicArtworkRelationRow(
    title: work.title,
    kind: kind,
    detail: work.maker?.trim().isNotEmpty == true
        ? work.maker!.trim()
        : l10n.commonUnknownArtist,
    imageUrl: work.imageUrl,
    recordId: id,
    kindColor: AppColorUtils.markerSubjectColor(
      markerType: markerType,
      metadata: item,
      scheme: Theme.of(context).colorScheme,
      roles: KubusColorRoles.of(context),
    ),
    onOpen: () => onOpen(id),
  );
}

/// A public contribution row keeps its marker kind beside the picture and its
/// credited artist on the last line.
class ProfilePublicArtworkRelationRow extends StatelessWidget {
  const ProfilePublicArtworkRelationRow({
    super.key,
    required this.title,
    required this.kind,
    required this.detail,
    required this.imageUrl,
    required this.recordId,
    required this.kindColor,
    required this.onOpen,
  });

  final String title;
  final String kind;
  final String detail;
  final String? imageUrl;
  final String recordId;
  final Color kindColor;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return KubusPressable(
      label: '$kind, $title, $detail',
      onPressed: onOpen,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox.square(
            dimension: KubusSpace.s55,
            child: _ProfileRelationPicture(
              imageUrl: imageUrl,
              fallback: (_) => ArtworkWallDrawing(
                recordId: recordId,
                width: KubusSpace.s55,
                height: KubusSpace.s55,
              ),
            ),
          ),
          const SizedBox(width: KubusSpace.s13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(
                        // The middle of the first line, however large.
                        top: KubusKindSquare.topBeside(context, type.small),
                      ),
                      child: ColoredBox(
                        color: kindColor,
                        child: const SizedBox.square(dimension: 13),
                      ),
                    ),
                    const SizedBox(width: KubusSpace.s8),
                    Expanded(child: Text(kind, style: type.small)),
                  ],
                ),
                Text(title, style: type.rowTitle),
                Text(detail, style: type.small),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A public collection row with a square family drawing, title and known count.
/// It has no card surface and never turns a missing count into zero.
class ProfileCollectionRelationRow extends StatelessWidget {
  const ProfileCollectionRelationRow({
    super.key,
    required this.title,
    required this.count,
    this.recordId,
    this.description,
    this.imageUrl,
    required this.onOpen,
  });

  final String title;

  /// Null while the number of works is not known; it is never shown as zero.
  final int? count;

  /// Seeds the drawing that stands for a collection without a picture.
  final String? recordId;
  final String? description;
  final String? imageUrl;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final l10n = AppLocalizations.of(context)!;
    final kindLine = count == null
        ? l10n.commonCollection
        : l10n.profileCollectionKindLine(count!);
    final label = [
      title,
      kindLine,
      if (description?.trim().isNotEmpty == true) description!.trim(),
    ].join(', ');
    return KubusPressable(
      label: label,
      onPressed: onOpen,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox.square(
            dimension: 55,
            child: _ProfileRelationPicture(
              imageUrl: imageUrl,
              fallback: (_) => ArtworkWallDrawing(
                recordId: recordId?.isNotEmpty == true ? recordId! : title,
                width: 55,
                height: 55,
              ),
            ),
          ),
          const SizedBox(width: KubusSpace.s13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(kindLine, style: type.small),
                Text(title, style: type.rowTitle),
                if (description?.trim().isNotEmpty == true)
                  Text(description!.trim(), style: type.small),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The day of an event on a profile row: "27 December", with the year only
/// where it is not this one.
String profileEventDayLabel(DateTime day, String locale) =>
    (day.year == DateTime.now().year
            ? KubusDateFormat.dMMMM(locale)
            : KubusDateFormat.dMMMMy(locale))
        .format(day);

/// A profile event uses the same relation row as a venue programme.
class ProfileEventRelationRow extends StatelessWidget {
  const ProfileEventRelationRow({
    super.key,
    required this.title,
    required this.dateLabel,
    required this.location,
    this.recordId,
    this.imageUrl,
    required this.onOpen,
  });

  final String title;
  final String? dateLabel;
  final String? location;
  final String? recordId;
  final String? imageUrl;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final place = location?.trim() ?? '';
    final date = dateLabel?.trim() ?? '';
    final kindLine = date.isEmpty
        ? l10n.mapMarkerSubjectTypeEvent
        : '${l10n.mapMarkerSubjectTypeEvent} \u00b7 $date';
    return KubusPressable(
      label: [kindLine, title, if (place.isNotEmpty) place].join(', '),
      onPressed: onOpen,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox.square(
            dimension: KubusSpace.s55,
            child: _ProfileRelationPicture(
              imageUrl: imageUrl,
              fallback: (context) => ProgrammeCoverFallback(
                kind: ProgrammeCoverKind.event,
                recordId: recordId,
              ),
            ),
          ),
          const SizedBox(width: KubusSpace.s13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(
                        // The middle of the first line, however large.
                        top: KubusKindSquare.topBeside(context, type.small),
                      ),
                      child: const KubusKindSquare(kind: KubusEntityKind.event),
                    ),
                    const SizedBox(width: KubusSpace.s8),
                    Expanded(child: Text(kindLine, style: type.small)),
                  ],
                ),
                Text(title, style: type.rowTitle),
                if (place.isNotEmpty) Text(place, style: type.small),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileRelationPicture extends StatelessWidget {
  const _ProfileRelationPicture({
    required this.imageUrl,
    required this.fallback,
  });

  final String? imageUrl;
  final WidgetBuilder fallback;

  @override
  Widget build(BuildContext context) {
    if (imageUrl?.trim().isNotEmpty != true) return fallback(context);
    return KubusCachedImage(
      imageUrl: imageUrl,
      width: 55,
      height: 55,
      fit: BoxFit.cover,
      placeholderBuilder: fallback,
      errorBuilder: (context, error, stackTrace) => fallback(context),
    );
  }
}

/// A flat group of profile relationships; empty groups are absent.
class ProfileRelationSection extends StatelessWidget {
  const ProfileRelationSection({
    super.key,
    required this.title,
    required this.rows,
    this.isLoading = false,
    this.loadFailed = false,
    this.onRetry,
    this.onViewAll,
  });

  final String title;
  final List<Widget> rows;
  final bool isLoading;
  final bool loadFailed;
  final VoidCallback? onRetry;

  /// Opens the whole list, at the end of the heading's line.
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    if (!isLoading && !loadFailed && rows.isEmpty) {
      return const SizedBox.shrink();
    }
    final canViewAll = rows.length > 3 && onViewAll != null;
    final children = <Widget>[
      ProfileSectionHeading(
        title,
        action: canViewAll ? AppLocalizations.of(context)!.commonViewAll : null,
        onAction: canViewAll ? onViewAll : null,
      ),
      const SizedBox(height: KubusSpace.s13),
      if (isLoading)
        const KubusSectionLoading(rows: 2, rowHeight: 55)
      else if (loadFailed) ...[
        ProgrammeLoadFailure(
          message: AppLocalizations.of(context)!.commonDidNotLoad,
          onRetry: onRetry,
        ),
        if (rows.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s13),
          for (var index = 0; index < math.min(3, rows.length); index++) ...[
            if (index > 0) const SizedBox(height: KubusSpace.s13),
            rows[index],
          ],
        ],
      ] else
        for (var index = 0; index < math.min(3, rows.length); index++) ...[
          if (index > 0) const SizedBox(height: KubusSpace.s13),
          rows[index],
        ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

/// A bounded, rising profile posts section. A successful empty read contributes
/// no section; an unanswered read gets one failure line and Retry.
///
/// It is given [CommunityPostCard.flatActionReach] more room on the left than
/// the column it stands in, and sets everything but the posts back by it.
class ProfilePostsPreviewBlock extends StatelessWidget {
  const ProfilePostsPreviewBlock({
    super.key,
    required this.posts,
    required this.isLoading,
    required this.error,
    required this.totalCount,
    required this.accentColor,
    required this.onRetry,
    required this.onOpenPost,
    required this.onViewAll,
    this.desktop = false,
    this.showHeading = true,
    this.emptyText,
  });

  /// Desktop uses the board's type scale and spacing for a post.
  final bool desktop;
  final bool showHeading;

  /// One short line for the owner, who is told that nothing is posted yet. A
  /// visitor gets no section instead.
  final String? emptyText;
  final List<CommunityPost> posts;
  final bool isLoading;
  final String? error;
  final int? totalCount;
  final Color accentColor;
  final Future<void> Function() onRetry;
  final void Function(CommunityPost post) onOpenPost;
  final VoidCallback onViewAll;

  bool get hasContent =>
      isLoading ||
      error != null ||
      posts.isNotEmpty ||
      (totalCount ?? 0) > 0 ||
      emptyText != null;

  bool get successfulEmpty =>
      !isLoading && error == null && posts.isEmpty && (totalCount ?? 0) <= 0;

  ProfilePostsPreviewBlock withoutHeading({required bool desktop}) =>
      withLayout(
        desktop: desktop,
        showHeading: false,
      );

  ProfilePostsPreviewBlock withLayout({
    required bool desktop,
    required bool showHeading,
  }) =>
      ProfilePostsPreviewBlock(
        posts: posts,
        isLoading: isLoading,
        error: error,
        totalCount: totalCount,
        accentColor: accentColor,
        onRetry: onRetry,
        onOpenPost: onOpenPost,
        onViewAll: onViewAll,
        desktop: desktop,
        showHeading: showHeading,
        emptyText: emptyText,
      );

  @override
  Widget build(BuildContext context) {
    final visiblePosts = context
            .watch<CommunityInteractionsProvider?>()
            ?.withoutDeletedPosts(posts) ??
        posts;
    final allLoadedPostsRemoved =
        !isLoading && error == null && posts.isNotEmpty && visiblePosts.isEmpty;
    final visibleCount = allLoadedPostsRemoved ? 0 : totalCount;
    final empty = !isLoading &&
        error == null &&
        visiblePosts.isEmpty &&
        (visibleCount ?? 0) <= 0;
    if (empty && emptyText == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeading) ...[
          Padding(
            padding: const EdgeInsets.only(
              left: CommunityPostCard.flatActionReach,
            ),
            child: KubusSquareTitle(
              title: l10n.userProfilePostsTitle,
              slant: KubusSlant.falling,
              headingLevel: 2,
              square: 8,
            ),
          ),
          const SizedBox(height: KubusSpace.s34),
        ],
        if (empty)
          Padding(
            padding: const EdgeInsets.only(
              left: CommunityPostCard.flatActionReach,
            ),
            child: Text(emptyText!, style: KubusFamilyType.of(context).small),
          )
        else
          ProfilePostsPreviewSection(
            desktop: desktop,
            posts: visiblePosts,
            isLoading: isLoading,
            error: error,
            onRetry: onRetry,
            totalCount: visibleCount,
            accentColor: accentColor,
            onOpenPost: onOpenPost,
            onViewAll: onViewAll,
          ),
      ],
    );
  }
}

/// How many posts a profile has: the server's figure where it is larger than
/// what was read. No post read is no post, whatever a count says. A page that
/// may have more behind it is not a total: without a figure that covers it
/// there is none.
int? ownerPostsTotal(int read, int? known, {required bool complete}) {
  if (read == 0) return 0;
  if (known != null && known >= read) return known;
  return complete ? read : null;
}

/// The owner's pages read their posts in one page of this many.
const int ownerPostsPageSize = 50;

/// The content of the shared More sheet; the screen keeps authorization and
/// the actions and supplies only callbacks.
class ProfileMoreActionsSheet extends StatelessWidget {
  const ProfileMoreActionsSheet({
    super.key,
    required this.onBlock,
    required this.onReport,
    this.onUnblock,
    this.onCopyLink,
  });

  final VoidCallback onBlock;

  /// Given for a person who is blocked already: it stands in Block's place.
  final VoidCallback? onUnblock;
  final VoidCallback onReport;
  final VoidCallback? onCopyLink;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onCopyLink != null)
          KubusOptionRow(
              label: l10n.userProfileMoreOptionsCopyLink, onTap: onCopyLink),
        KubusOptionRow(
            label: l10n.userProfileMoreOptionsReportUser, onTap: onReport),
        if (onUnblock != null)
          KubusOptionRow(
              label: l10n.userProfileMoreOptionsUnblockUser, onTap: onUnblock)
        else
          KubusOptionRow(
              label: l10n.userProfileMoreOptionsBlockUser,
              destructive: true,
              onTap: onBlock),
      ],
    );
  }
}
