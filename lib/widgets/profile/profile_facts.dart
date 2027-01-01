import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../home/home_parts.dart';
import '../../models/user.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_count_format.dart';
import '../../utils/kubus_family_tokens.dart';
import 'profile_cover_field.dart';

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
    this.isOwn = false,
  });

  final User user;

  /// The reader's own page, seen as everybody sees it.
  final bool isOwn;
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

  bool get hasStatistics =>
      postsCount != null ||
      followersCount != null ||
      followingCount != null ||
      worksCount != null ||
      (followersCount == null && onFollowers != null) ||
      (followingCount == null && onFollowing != null) ||
      (worksCount == null && onWorks != null);
}

/// One account age line shared by owner and visitor profile openings.
abstract final class ProfileJoinedDateLabel {
  static String? format(BuildContext context, String? raw) {
    final l10n = AppLocalizations.of(context)!;
    final value = (raw ?? '').trim().replaceFirst(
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
    if (l10n.localeName.startsWith('sl')) {
      const month = <String>[
        'januarja',
        'februarja',
        'marca',
        'aprila',
        'maja',
        'junija',
        'julija',
        'avgusta',
        'septembra',
        'oktobra',
        'novembra',
        'decembra',
      ];
      return 'Tu od ${month[date.month - 1]} ${date.year}';
    }
    if (l10n.localeName.startsWith('en')) {
      return 'Here since ${DateFormat.yMMMM('en').format(date)}';
    }
    return l10n.userProfileJoinedLabel(
      DateFormat.yMMMM(l10n.localeName).format(date),
    );
  }
}

/// The biography on a profile page, in the drawn size: 21/28 on a wide
/// window, 17/24 on a phone.
TextStyle profileBioStyle(BuildContext context) {
  final type = KubusFamilyType.of(context);
  return MediaQuery.sizeOf(context).width >= 1024
      ? type.lede.copyWith(height: 28 / 21)
      : type.body.copyWith(height: 24 / 17);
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
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final fields = fieldOfWork
        .map((field) => field.trim())
        .where((field) => field.isNotEmpty)
        .join(', ');
    final rows = <(String, String, Key)>[
      if (fields.isNotEmpty)
        (
          l10n.profileFieldOfWorkLabel,
          fields,
          const ValueKey<String>('profile-practice-field'),
        ),
      if (yearsActive > 0)
        (
          l10n.profileYearsActiveLabel,
          l10n.profileYearsActiveValue(yearsActive),
          const ValueKey<String>('profile-practice-years'),
        ),
    ];
    final labelStyle = type.small.copyWith(color: colors.secondary);
    final valueStyle = type.small.copyWith(
      color: colors.ink,
      fontWeight: FontWeight.w500,
    );
    // Large text leaves no room for two columns.
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var index = 0; index < rows.length; index++) ...[
            if (index > 0) const SizedBox(height: KubusSpace.s8),
            Text(rows[index].$1, style: labelStyle),
            Text(rows[index].$2, key: rows[index].$3, style: valueStyle),
          ],
        ],
      );
    }
    return Table(
      columnWidths: const <int, TableColumnWidth>{
        0: IntrinsicColumnWidth(),
        1: FlexColumnWidth(),
      },
      children: [
        for (final row in rows)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: KubusSpace.s13),
                child: Text(row.$1, style: labelStyle),
              ),
              Text(row.$2, key: row.$3, style: valueStyle),
            ],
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
  const ProfileFactsStatistics({
    super.key,
    required ProfileFacts this.facts,
    this.desktop,
  }) : items = null;

  const ProfileFactsStatistics.items({
    super.key,
    required List<ProfileFactValue> this.items,
    this.desktop,
  }) : facts = null;

  final ProfileFacts? facts;
  final List<ProfileFactValue>? items;
  final bool? desktop;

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
          label: visitorFacts.isOwn
              ? l10n.userProfileFollowingStatLabel
              : l10n.profileViewedFollowingCountLabel,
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
              final useDesktopStyle =
                  desktop ?? (MediaQuery.sizeOf(context).width >= 1024);
              final naturalWidths = [
                for (final fact in counts)
                  _naturalWidth(context, fact, scaler, useDesktopStyle),
              ];
              final widths = [
                for (final fact in counts)
                  _measure(context, fact, scaler, useDesktopStyle),
              ];
              final available = constraints.maxWidth;
              double cellOf(int columns) =>
                  (available - KubusSpace.s13 * (columns - 1)) / columns;
              final natural =
                  naturalWidths.fold<double>(0, (sum, width) => sum + width);
              final measured =
                  widths.fold<double>(0, (sum, width) => sum + width);
              if (measured + KubusSpace.s13 * (counts.length - 1) <=
                  available) {
                final spareGap = counts.length > 1
                    ? (available - natural) / (counts.length - 1)
                    : 55.0;
                final gap =
                    counts.length >= 4 ? spareGap : math.min(55.0, spareGap);
                return _row(
                  context,
                  counts,
                  widths,
                  naturalWidths: naturalWidths,
                  gap: math.max(KubusSpace.s13, gap),
                );
              }
              // Four figures stand two and two; five as three and two. One
              // column only when a figure or its word needs the whole line.
              final columns = <int>[if (counts.length != 4) 3, 2].firstWhere(
                (columns) => widths.every((width) => width <= cellOf(columns)),
                orElse: () => 1,
              );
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
                      equalCells: true,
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

  Widget _row(
    BuildContext context,
    List<ProfileFactValue> facts,
    List<double> widths, {
    List<double>? naturalWidths,
    double gap = KubusSpace.s13,
    bool equalCells = false,
  }) {
    final lastIndex = facts.length - 1;
    final lastFact = facts.last;
    final natural = naturalWidths ?? widths;
    final targetExtras = [
      for (var index = 0; index < facts.length; index++)
        equalCells || facts[index].onTap == null
            ? 0.0
            : math.max(0, widths[index] - natural[index]),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < facts.length; index++) ...[
          if (index > 0)
            SizedBox(
              width: math.max(
                0,
                gap -
                    targetExtras[index - 1] -
                    (index == lastIndex ? targetExtras[index] : 0),
              ),
            ),
          SizedBox(
            width: widths[index],
            child: _fact(
              context,
              facts[index],
              alignContentEnd:
                  index == lastIndex && !equalCells && lastFact.onTap != null,
              contentWidth:
                  index == lastIndex && !equalCells ? natural[index] : null,
            ),
          ),
        ],
      ],
    );
  }

  /// The room one figure needs: its number or its label, whichever is wider.
  double _measure(
    BuildContext context,
    ProfileFactValue fact,
    TextScaler scaler,
    bool desktop,
  ) {
    final natural = _naturalWidth(context, fact, scaler, desktop);
    return fact.onTap == null ? natural : math.max(44.0, natural);
  }

  double _naturalWidth(
    BuildContext context,
    ProfileFactValue fact,
    TextScaler scaler,
    bool desktop,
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
      _valueStyle(context, desktop),
    );
    final label = widthOf(fact.label, KubusFamilyType.of(context).small);
    return math.max(value, label).ceilToDouble();
  }

  Widget _fact(
    BuildContext context,
    ProfileFactValue fact, {
    bool alignContentEnd = false,
    double? contentWidth,
  }) {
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
          style: _valueStyle(
            context,
            desktop ?? (MediaQuery.sizeOf(context).width >= 1024),
          ).copyWith(color: colors.ink),
        ),
        Text(fact.label, style: type.small),
      ],
    );
    if (fact.onTap == null) return contents;
    final hitContents = alignContentEnd && contentWidth != null
        ? Align(
            alignment: AlignmentDirectional.centerEnd,
            child: SizedBox(width: contentWidth, child: contents),
          )
        : contents;
    return Semantics(
      button: true,
      label: '$value ${fact.label}',
      child: InkWell(
        onTap: fact.onTap,
        child: ExcludeSemantics(child: hitContents),
      ),
    );
  }

  TextStyle _valueStyle(BuildContext context, bool desktop) {
    final size = desktop ? 44.0 : 34.0;
    return KubusTypography.content(
      fontSize: size,
      fontWeight: desktop ? FontWeight.w300 : FontWeight.w400,
    ).copyWith(height: (desktop ? 48.0 : 38.0) / size);
  }
}
