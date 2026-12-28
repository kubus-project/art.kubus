import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../detail/expandable_detail_text.dart';
import '../common/kubus_square_button.dart';
import 'profile_facts.dart';

/// The two owner actions keep a 55 px face and the same measured wrap rule on
/// phone and desktop.
class ProfileOwnerPrimaryActions extends StatelessWidget {
  const ProfileOwnerPrimaryActions({
    super.key,
    required this.editLabel,
    required this.publicViewLabel,
    required this.onEdit,
    required this.onPublicView,
  });

  final String editLabel;
  final String publicViewLabel;
  final VoidCallback onEdit;
  final VoidCallback onPublicView;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final edit = KubusSquareButton(
            key: const ValueKey<String>('profile-edit-button'),
            label: editLabel,
            onPressed: onEdit,
            minHeight: 55,
          );
          final publicView = KubusSquareButton(
            key: const ValueKey<String>('profile-public-view-button'),
            label: publicViewLabel,
            onPressed: onPublicView,
            outlined: true,
            minHeight: 55,
          );
          final scale = MediaQuery.textScalerOf(context).scale(1);
          if (constraints.maxWidth < 254 * scale) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                edit,
                const SizedBox(height: KubusSpace.s13),
                publicView,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: edit),
              const SizedBox(width: KubusSpace.s13),
              Expanded(child: publicView),
            ],
          );
        },
      );
}

/// The owner's figures use the visitor profile's measured numeral layout.
class ProfileOwnerStatistics extends StatelessWidget {
  const ProfileOwnerStatistics({
    super.key,
    required this.postsCount,
    required this.followersCount,
    required this.followingCount,
    required this.worksCount,
    required this.collectionsCount,
    required this.onFollowers,
    required this.onFollowing,
    required this.onWorks,
    required this.onCollections,
    this.includeWorks = true,
    this.desktop,
  });

  /// R73: an institution's own figures leave "Works" out.
  final bool includeWorks;
  final bool? desktop;

  final int? postsCount;
  final int? followersCount;
  final int? followingCount;
  final int? worksCount;
  final int? collectionsCount;

  /// Null while the lists cannot be read for this account (no wallet yet).
  final VoidCallback? onFollowers;
  final VoidCallback? onFollowing;
  final VoidCallback? onWorks;
  final VoidCallback onCollections;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ProfileFactsStatistics.items(
      desktop: desktop,
      items: [
        ProfileFactValue(
          label: l10n.userProfilePostsStatLabel,
          value: postsCount,
        ),
        ProfileFactValue(
          label: l10n.userProfileFollowersStatLabel,
          value: followersCount,
          onTap: onFollowers,
        ),
        ProfileFactValue(
          label: l10n.userProfileFollowingStatLabel,
          value: followingCount,
          onTap: onFollowing,
        ),
        if (includeWorks)
          ProfileFactValue(
            label: l10n.exhibitionCreatorWorksStep,
            value: worksCount,
            onTap: onWorks,
          ),
        ProfileFactValue(
          label: l10n.userProfileCollectionsTitle,
          value: collectionsCount,
          onTap: onCollections,
        ),
      ],
    );
  }
}

@immutable
class ProfileOwnerMetric {
  const ProfileOwnerMetric({required this.label, required this.value});

  final String label;
  final int value;
}

/// A compact owner-only performance list with numerals and no tile treatment.
class ProfileOwnerPerformance extends StatelessWidget {
  const ProfileOwnerPerformance({
    super.key,
    required this.items,
  });

  final List<ProfileOwnerMetric> items;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 72,
                  child: Text(
                    '${item.value}',
                    style: KubusTypography.content(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                    ).copyWith(height: 26 / 21),
                  ),
                ),
                const SizedBox(width: KubusSpace.s13),
                Expanded(child: Text(item.label, style: type.small)),
              ],
            ),
          ),
      ],
    );
  }
}

/// The practice block under the hero, shared by "My profile" on mobile and
/// desktop and composed exactly like the viewed profile's: the biography
/// carries the weight, the practice fields support it, links follow, and the
/// owner-only status (email verification, activity, wallet) is the quiet last
/// line instead of a framed card of its own.
class ProfileOwnerPracticeBlock extends StatelessWidget {
  const ProfileOwnerPracticeBlock({
    super.key,
    required this.bio,
    required this.fieldOfWork,
    required this.yearsActive,
    required this.emptyBioTitle,
    this.socialLinks,
    this.status = const <Widget>[],
  });

  final String bio;
  final List<String> fieldOfWork;
  final int yearsActive;
  final String emptyBioTitle;
  final Widget? socialLinks;

  /// The room after a status that may have nothing to say; it goes with it.
  static const EdgeInsets statusGap = EdgeInsets.only(right: KubusSpace.s21);

  /// Owner-only status widgets (email badge, activity line, wallet address),
  /// shown as one quiet wrapped line.
  final List<Widget> status;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final type = KubusFamilyType.of(context);
    final trimmedBio = bio.trim();
    final hasPractice = ProfilePracticeFacts.hasAny(fieldOfWork, yearsActive);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (trimmedBio.isNotEmpty)
          ExpandableDetailText(
            text: trimmedBio,
            collapsedMaxLines: 5,
            textAlign: TextAlign.start,
            alignment: CrossAxisAlignment.start,
            style: profileBioStyle(context).copyWith(color: roles.foreground),
          )
        else
          Text(
            emptyBioTitle,
            style: type.small.copyWith(
              color: roles.foregroundMuted,
            ),
          ),
        if (hasPractice) ...[
          const SizedBox(height: KubusSpace.s13),
          ProfilePracticeFacts(
            fieldOfWork: fieldOfWork,
            yearsActive: yearsActive,
          ),
        ],
        if (socialLinks != null) ...[
          const SizedBox(height: KubusSpace.s8),
          socialLinks!,
        ],
        if (status.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s13),
          Wrap(
            runSpacing: KubusSpace.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: status,
          ),
        ],
      ],
    );
  }
}
