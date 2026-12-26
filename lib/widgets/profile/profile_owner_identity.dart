import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/profile_handle.dart';
import '../detail/expandable_detail_text.dart';
import '../kubus_button.dart';
import 'profile_facts.dart';

/// The owner's counterpart of the public hero's Follow + Message: one primary
/// Edit action in the same [ProfileIdentityHero] composition. Owners do not
/// get relationship actions; they get editing here, and everything else about
/// their profile reads like anyone else's.
class ProfileOwnerActions extends StatelessWidget {
  const ProfileOwnerActions({
    super.key,
    required this.editLabel,
    required this.onEdit,
    this.width,
  });

  final String editLabel;
  final VoidCallback onEdit;
  final double? width;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: KubusSpace.s8,
      runSpacing: KubusSpace.s8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: width,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: KubusButton(
              onPressed: onEdit,
              label: editLabel,
              variant: KubusButtonVariant.secondary,
              form: true,
              isFullWidth: width != null,
            ),
          ),
        ),
      ],
    );
  }
}

/// A portrait that opens the existing owner profile editor with one spoken
/// action name and no badge or edit mark painted over the image.
class ProfileOwnerPortrait extends StatelessWidget {
  const ProfileOwnerPortrait({
    super.key,
    required this.avatar,
    required this.label,
    required this.onPressed,
  });

  final Widget avatar;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        // The picture's own description would be read into the action's
        // name, so the action speaks alone.
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          label: label,
          onTap: onPressed,
          excludeSemantics: true,
          child: InkWell(
            onTap: onPressed,
            child: avatar,
          ),
        ),
      );
}

/// The spoken owner identity: under the head on a phone (R73), in the reading
/// column on desktop.
class ProfileOwnerIdentityText extends StatelessWidget {
  const ProfileOwnerIdentityText({
    super.key,
    required this.displayName,
    this.handle,
    this.roleLabel,
    this.desktop = false,
  });

  final String displayName;
  final String? handle;
  final String? roleLabel;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final normalizedHandle = ProfileHandle.normalize(handle);
    final role = (roleLabel ?? '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          displayName,
          key: const ValueKey<String>('profile-owner-display-name'),
          style: KubusTypography.content(
            fontSize: desktop ? 34 : 24,
            fontWeight: FontWeight.w700,
          ).copyWith(height: desktop ? 38 / 34 : 29 / 24),
        ),
        if (normalizedHandle != null) ...[
          const SizedBox(height: KubusSpace.s8),
          Text(normalizedHandle, style: type.small),
        ],
        if (role.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s8),
          Text(role, style: type.small),
        ],
      ],
    );
  }
}

/// The owner uses the visitor profile's numeral layout and touch treatment,
/// adding Collections as its fifth figure.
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
  });

  /// R73: an institution's own figures leave "Works" out.
  final bool includeWorks;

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
            style: KubusTextStyles.lede.copyWith(color: roles.foreground),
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
          const SizedBox(height: KubusSpace.s21),
          Wrap(
            spacing: KubusSpace.s21,
            runSpacing: KubusSpace.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: status,
          ),
        ],
      ],
    );
  }
}
