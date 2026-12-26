import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../../models/user.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_count_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../../utils/profile_handle.dart';
import '../avatar_widget.dart';
import '../common/kubus_icon.dart';
import '../home/home_parts.dart';
import '../profile/profile_identity_hero.dart';
import '../user_activity_status_line.dart';

/// Facts used to paint a visitor profile. A missing count means the read did
/// not supply it; it is deliberately different from a recorded zero.
@immutable
class ProfileFacts {
  const ProfileFacts({
    required this.user,
    required this.postsCount,
    required this.followersCount,
    required this.followingCount,
    required this.worksCount,
    this.publicArtCount,
    required this.hasPublicWork,
    this.workAvailabilityKnown = true,
    this.placeLabel,
    this.onFollowers,
    this.onFollowing,
    this.onWorks,
  });

  final User user;
  final int? postsCount;
  final int? followersCount;
  final int? followingCount;
  final int? worksCount;
  final int? publicArtCount;
  final bool hasPublicWork;
  final bool workAvailabilityKnown;
  final String? placeLabel;
  final VoidCallback? onFollowers;
  final VoidCallback? onFollowing;
  final VoidCallback? onWorks;

  ProfileCover get cover => ProfileCover.visitor(user);

  bool get showCover =>
      cover.hasImage ||
      (workAvailabilityKnown && !hasPublicWork && cover.hasDrawing);

  bool get hasStatistics =>
      postsCount != null ||
      followersCount != null ||
      followingCount != null ||
      worksCount != null ||
      (followersCount == null && onFollowers != null) ||
      (followingCount == null && onFollowing != null) ||
      (worksCount == null && onWorks != null);
}

/// Identity, practice and the permitted relationship actions for one profile.
class ProfileFactsIdentity extends StatelessWidget {
  const ProfileFactsIdentity({
    super.key,
    required this.facts,
    required this.relationshipActions,
    this.toolbar,
    this.desktopCover,
    this.wide = false,
    this.titleWidth = 0,
    this.readingGap = KubusSpace.s21,
    this.heroTag,
  });

  final ProfileFacts facts;
  final Widget? relationshipActions;
  final Widget? toolbar;
  final Widget? desktopCover;
  final bool wide;
  final double titleWidth;
  final double readingGap;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final user = facts.user;
    final scaler = MediaQuery.textScalerOf(context);
    // Beside the picture, large type would break a name inside its words.
    final stacked = !wide && scaler.scale(1) >= 1.5;
    final avatarSize = wide
        ? 209.0
        : stacked && MediaQuery.sizeOf(context).width < 360
            ? 89.0
            : 134.0;
    final radius = avatarSize / 2;
    final avatar = AvatarWidget(
      subjectId: facts.cover.subjectId,
      isInstitution: user.isInstitution,
      wallet: user.id,
      displayName: user.name,
      avatarUrl: user.profileImageUrl,
      radius: radius,
      borderWidth: 0,
      borderColor: KubusFamilyColors.of(context).ground,
      enableProfileNavigation: false,
      heroTag: heroTag,
    );

    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: titleWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (toolbar != null) toolbar!,
                const SizedBox(height: KubusSpace.s21),
                avatar,
                if (relationshipActions != null) ...[
                  const SizedBox(height: KubusSpace.s21),
                  SizedBox(width: 209, child: relationshipActions!),
                ],
              ],
            ),
          ),
          SizedBox(width: readingGap),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 669),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _identityHeader(context, desktop: true),
                        _practice(context),
                        if (facts.hasStatistics) ...[
                          const SizedBox(height: KubusSpace.s34),
                          ProfileFactsStatistics(facts: facts),
                        ],
                      ],
                    ),
                  ),
                ),
                if (desktopCover != null) ...[
                  const SizedBox(width: KubusSpace.s55),
                  SizedBox(width: 324, child: desktopCover),
                ],
              ],
            ),
          ),
        ],
      );
    }

    final identity = _identityHeader(context, desktop: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (toolbar != null) ...[
          Align(alignment: AlignmentDirectional.centerEnd, child: toolbar),
          const SizedBox(height: KubusSpace.s21),
        ],
        if (stacked) ...[
          avatar,
          const SizedBox(height: KubusSpace.s13),
          identity,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              avatar,
              const SizedBox(width: KubusSpace.s13),
              Expanded(child: identity),
            ],
          ),
        if (relationshipActions != null) ...[
          const SizedBox(height: KubusSpace.s21),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: relationshipActions!,
          ),
        ],
        _practice(context),
      ],
    );
  }

  Widget _identityHeader(BuildContext context, {required bool desktop}) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final user = facts.user;
    final nameStyle = KubusTypography.content(
      fontSize: desktop ? 34 : 24,
      fontWeight: FontWeight.w700,
    ).copyWith(height: desktop ? 1.12 : 1.21);
    final roleLabels = <String>[
      if (user.isArtist) l10n.peopleRoleArtist,
      if (user.isInstitution) l10n.peopleRoleInstitution,
    ];
    final joinedLabel = _joinedLabel(l10n, user.joinedDate);
    final place = facts.placeLabel?.trim() ?? '';
    // A wallet or provisional identifier is never shown as a handle.
    final handle = ProfileHandle.normalize(user.username);
    // Name, handle and roles are read together.
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: user.name),
                if (user.isVerified) ...[
                  const TextSpan(text: '\u00a0'),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: SizedBox(
                      key: const ValueKey<String>('profile_verified_seal'),
                      width: 20,
                      height: 20,
                      child: KubusIcon(
                        KubusGlyph.verified,
                        size: 20,
                        semanticLabel: l10n.peopleVerifiedLabel,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            key: const ValueKey<String>('profile_display_name'),
            style: nameStyle,
          ),
          if (handle != null) ...[
            const SizedBox(height: KubusSpace.s8),
            Text(handle, style: type.small),
          ],
          if (roleLabels.isNotEmpty || place.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s8),
            Text(
              [
                ...roleLabels,
                if (place.isNotEmpty) place,
              ].join(' \u00b7 '),
              style: type.small,
            ),
          ],
          if (joinedLabel != null) ...[
            const SizedBox(height: KubusSpace.s8),
            Text(joinedLabel, style: type.small),
          ],
        ],
      ),
    );
  }

  String? _joinedLabel(AppLocalizations l10n, String raw) {
    final value = raw.trim().replaceFirst(
          RegExp(r'^Joined\s+', caseSensitive: false),
          '',
        );
    if (value.isEmpty) return null;
    if (value.toLowerCase() == 'recently') {
      return l10n.userProfileJoinedRecentlyLabel;
    }

    DateTime? date = DateTime.tryParse(value);
    final monthAndYear = RegExp(r'^(\d{1,2})/(\d{4})$').firstMatch(value);
    if (date == null && monthAndYear != null) {
      final month = int.tryParse(monthAndYear.group(1)!);
      final year = int.tryParse(monthAndYear.group(2)!);
      if (month != null && year != null && month >= 1 && month <= 12) {
        date = DateTime(year, month);
      }
    }
    if (date == null) {
      try {
        date = DateFormat.yMMMM('en').parseStrict(value);
      } on FormatException {
        return l10n.userProfileJoinedLabel(value);
      }
    }
    return l10n.userProfileJoinedLabel(
      DateFormat.yMMMM(l10n.localeName).format(date),
    );
  }

  Widget _practice(BuildContext context) {
    final user = facts.user;
    final type = KubusFamilyType.of(context);
    final style = ProfilePracticeFacts.style(context);
    final bio = user.bio.trim();
    final hasFields = user.isArtist &&
        ProfilePracticeFacts.hasAny(user.fieldOfWork, user.yearsActive);
    final hasStatus = user.messagingWallet != null;

    final hasWords = bio.isNotEmpty || hasFields;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasWords) const SizedBox(height: KubusSpace.s21),
        if (bio.isNotEmpty) KubusFamilyBrandText(bio, style: type.lede),
        if (hasFields) ...[
          if (bio.isNotEmpty) const SizedBox(height: KubusSpace.s13),
          ProfilePracticeFacts(
            fieldOfWork: user.fieldOfWork,
            yearsActive: user.yearsActive,
          ),
        ],
        if (hasStatus)
          UserActivityStatusLine(
            walletAddress: user.messagingWallet!,
            textStyle: style,
            padding: EdgeInsets.only(
              top: hasWords ? KubusSpace.s13 : KubusSpace.s21,
            ),
          ),
      ],
    );
  }
}

/// What an artist works in and for how long, as plain lines: the same on one's
/// own page and on somebody else's.
class ProfilePracticeFacts extends StatelessWidget {
  const ProfilePracticeFacts({
    super.key,
    required this.fieldOfWork,
    required this.yearsActive,
  });

  final List<String> fieldOfWork;
  final int yearsActive;

  static bool hasAny(List<String> fieldOfWork, int yearsActive) =>
      yearsActive > 0 || fieldOfWork.any((field) => field.trim().isNotEmpty);

  static TextStyle style(BuildContext context) => KubusTypography.content(
        fontSize: 15,
        fontWeight: FontWeight.w400,
      ).copyWith(
        height: 21 / 15,
        color: KubusFamilyColors.of(context).secondary,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = style(context);
    final fields = fieldOfWork
        .map((field) => field.trim())
        .where((field) => field.isNotEmpty)
        .join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (fields.isNotEmpty)
          Text(
            '${l10n.profileFieldOfWorkLabel}: $fields',
            key: const ValueKey<String>('profile-practice-field'),
            style: text,
          ),
        if (fields.isNotEmpty && yearsActive > 0)
          const SizedBox(height: KubusSpace.s8),
        if (yearsActive > 0)
          Text(
            '${l10n.profileYearsActiveLabel}: '
            '${l10n.profileYearsActiveValue(yearsActive)}',
            key: const ValueKey<String>('profile-practice-years'),
            style: text,
          ),
      ],
    );
  }
}

/// A quiet profile figure. Unknown values stay out, and list destinations can
/// remain available as text links while their counts are still unknown.
@immutable
class ProfileFactValue {
  const ProfileFactValue({
    required this.label,
    required this.value,
    this.onTap,
  });

  final String label;
  final int? value;
  final VoidCallback? onTap;
}

/// Profile figures use the same measured, ink-only painter for visitor and
/// owner profiles. The owner form accepts the five facts the public form does
/// not expose, without changing how visitor facts are painted.
class ProfileFactsStatistics extends StatelessWidget {
  const ProfileFactsStatistics({super.key, required ProfileFacts this.facts})
      : items = null;

  const ProfileFactsStatistics.items({
    super.key,
    required List<ProfileFactValue> this.items,
  }) : facts = null;

  final ProfileFacts? facts;
  final List<ProfileFactValue>? items;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final suppliedItems = items;
    final List<ProfileFactValue> source;
    if (suppliedItems != null) {
      source = suppliedItems;
    } else {
      final visitorFacts = facts!;
      source = <ProfileFactValue>[
        ProfileFactValue(
          label: l10n.userProfilePostsStatLabel,
          value: visitorFacts.postsCount,
        ),
        ProfileFactValue(
          label: l10n.userProfileFollowersStatLabel,
          value: visitorFacts.followersCount,
          onTap: visitorFacts.onFollowers,
        ),
        ProfileFactValue(
          label: l10n.profileViewedFollowingCountLabel,
          value: visitorFacts.followingCount,
          onTap: visitorFacts.onFollowing,
        ),
        ProfileFactValue(
          label: l10n.exhibitionCreatorWorksStep,
          value: visitorFacts.worksCount,
          onTap: visitorFacts.onWorks,
        ),
      ];
    }
    final counts = source.where((fact) => fact.value != null).toList();
    final listLinks = source
        .where((fact) => fact.value == null && fact.onTap != null)
        .toList(growable: false);
    if (counts.isEmpty && listLinks.isEmpty) return const SizedBox.shrink();

    final figures = counts.isEmpty
        ? null
        : LayoutBuilder(
            builder: (context, constraints) {
              final scaler = MediaQuery.textScalerOf(context);
              final widths = [
                for (final fact in counts) _measure(context, fact, scaler),
              ];
              final available = constraints.maxWidth;
              double cellOf(int columns) =>
                  (available - KubusSpace.s13 * (columns - 1)) / columns;

              // Even columns while every figure and its label fit in one.
              final even = math.min(cellOf(counts.length), _evenCell);
              if (widths.every((width) => width <= even)) {
                return _row(context, counts, [for (final _ in counts) even]);
              }

              // One long figure: each takes its own width, with one gap between.
              final natural =
                  widths.fold<double>(0, (sum, width) => sum + width);
              final gap = counts.length == 1
                  ? 0.0
                  : (available - natural) / (counts.length - 1);
              if (gap >= KubusSpace.s13) {
                return _row(
                  context,
                  counts,
                  widths,
                  gap: math.min(gap, KubusSpace.s34),
                );
              }

              final half = cellOf(2);
              final columns = widths.every((width) => width <= half) ? 2 : 1;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var start = 0;
                      start < counts.length;
                      start += columns) ...[
                    if (start > 0) const SizedBox(height: KubusSpace.s13),
                    _row(
                      context,
                      counts.sublist(
                        start,
                        math.min(start + columns, counts.length),
                      ),
                      List<double>.filled(columns, cellOf(columns)),
                    ),
                  ],
                ],
              );
            },
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (figures != null) figures,
        if (listLinks.isNotEmpty) ...[
          if (figures != null) const SizedBox(height: KubusSpace.s13),
          Wrap(
            spacing: KubusSpace.s21,
            runSpacing: 0,
            children: [
              for (final fact in listLinks)
                HomeLink(fact.label, fact.onTap!, start: true),
            ],
          ),
        ],
      ],
    );
  }

  /// The widest an even column grows, so the figures of a wide page stay
  /// together instead of spreading over it.
  static const double _evenCell = 110;

  Widget _row(
    BuildContext context,
    List<ProfileFactValue> facts,
    List<double> widths, {
    double gap = KubusSpace.s13,
  }) =>
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var index = 0; index < facts.length; index++) ...[
            if (index > 0) SizedBox(width: gap),
            SizedBox(
              width: widths[index],
              child: _fact(context, facts[index]),
            ),
          ],
        ],
      );

  /// The room one figure needs: its number or its label, whichever is wider.
  double _measure(
    BuildContext context,
    ProfileFactValue fact,
    TextScaler scaler,
  ) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    // As painted: a Text takes what its style leaves open from around it.
    final around = DefaultTextStyle.of(context).style;
    double widthOf(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: around.merge(style)),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final value = widthOf(
      formatCompactCount(fact.value!, locale: locale),
      KubusTypography.content(
        fontSize: 34,
        fontWeight: FontWeight.w700,
      ).copyWith(height: 1.12),
    );
    final label = widthOf(fact.label, KubusFamilyType.of(context).small);
    return math.max(value, label).ceilToDouble();
  }

  Widget _fact(
    BuildContext context,
    ProfileFactValue fact,
  ) {
    final type = KubusFamilyType.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final value = formatCompactCount(fact.value!, locale: locale);
    final colors = KubusFamilyColors.of(context);
    final contents = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          key: const ValueKey<String>('profile-fact-value'),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: KubusTypography.content(
            fontSize: 34,
            fontWeight: FontWeight.w700,
          ).copyWith(height: 1.12, color: colors.ink),
        ),
        Text(fact.label, style: type.small),
      ],
    );
    if (fact.onTap == null) return contents;
    return Semantics(
      button: true,
      label: '$value ${fact.label}',
      child: InkWell(
        onTap: fact.onTap,
        child: ExcludeSemantics(child: contents),
      ),
    );
  }
}
