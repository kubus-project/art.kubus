import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import 'badge_board.dart';
import 'badge_copy.dart';
import 'badge_drawing.dart';
import 'badge_models.dart';

/// The text styles of the Badges drawing.
TextStyle badgeText(
  BuildContext context,
  double size,
  double line,
  FontWeight weight, {
  bool muted = false,
}) {
  final colors = KubusFamilyColors.of(context);
  return KubusTypography.content(
    fontSize: size,
    height: line / size,
    fontWeight: weight,
    letterSpacing: 0,
    color: muted ? colors.secondary : colors.ink,
  );
}

/// The name a badge is shown under.
String badgeName(AppLocalizations l10n, AchievementBadge badge) =>
    badgeTitle(l10n, badge.code, badge.definition.title);

/// The date of an earned badge, or how far the way is walked.
String? badgeStateLine(AppLocalizations l10n, AchievementBadge badge) {
  if (badge.earned) {
    final at = badge.earnedAt;
    return at == null ? null : badgeDate(l10n, at);
  }
  return l10n.badgesOnTheWay(
    badgeNumber(l10n, badge.done),
    badgeNumber(l10n, badge.needed),
  );
}

/// Columns and drawing size for [badges] in [width]: as many as [most] while
/// every word of every label stays whole, and one size for all drawings so the
/// plinths make a true staircase.
({int columns, double unit}) badgeGridFit(
  BuildContext context, {
  required Iterable<AchievementBadge> badges,
  required double width,
  required int most,
  required double unit,
  double gap = KubusSpace.s13,
  Map<String, String> names = const {},
}) {
  final l10n = AppLocalizations.of(context)!;
  final scaler = MediaQuery.textScalerOf(context);
  final name = badgeText(context, 15, 19, FontWeight.w800);
  final plain = badgeText(context, 15, 19, FontWeight.w400);
  final words = <(String, TextStyle)>{};
  var units = 1.0;
  for (final badge in badges) {
    for (final word in (names[badge.code] ?? badgeName(l10n, badge))
        .split(RegExp(r'\s+'))) {
      words.add((word, name));
    }
    for (final word in [
      ...?badgeStateLine(l10n, badge)?.split(' '),
      ...badgeRarityName(l10n, badge.steps).split(' '),
    ]) {
      words.add((word, plain));
    }
    units = math.max(
      units,
      badgeGeometry(badge.code, badge.steps).bounds.width,
    );
  }
  var longest = 0.0;
  final painter = TextPainter(
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
  );
  for (final (word, style) in words) {
    painter
      ..text = TextSpan(text: word, style: style)
      ..layout();
    longest = math.max(longest, painter.width);
  }
  painter.dispose();
  double column(int count) => (width - gap * (count - 1)) / count;
  var columns = math.max(1, most);
  while (columns > 1 && column(columns) < longest + 1) {
    columns--;
  }
  // The pad around a drawing and its offset block take about 10 px.
  final fitted = math.min(unit, (column(columns) - 10) / units);
  return (columns: columns, unit: math.max(4, fitted));
}

/// One badge of a series: the drawing, the name, the date or the way to go and
/// the rarity. One spoken node.
class BadgeCell extends StatelessWidget {
  const BadgeCell({
    super.key,
    required this.badge,
    required this.unit,
    required this.drawingHeight,
    this.name,
    this.onTap,
    this.selected = false,
    this.arriving = false,
    this.onArrived,
    this.hop = 0,
    this.showReward = false,
    this.bare = false,
  });

  final AchievementBadge badge;
  final double unit;

  /// The height of the drawings of this row: they stand on one baseline.
  final double drawingHeight;

  /// Overrides the badge's own name.
  final String? name;
  final VoidCallback? onTap;
  final bool selected;
  final bool arriving;
  final VoidCallback? onArrived;
  final int hop;
  final bool showReward;
  final bool bare;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final title = name ?? badgeName(l10n, badge);
    final plain = badgeText(context, 15, 19, FontWeight.w400, muted: true);
    final state = badgeStateLine(l10n, badge);
    final reward = showReward ? badgeReward(badge) : null;
    final done = badgeNumber(l10n, badge.done);
    return Semantics(
      key: Key('badge_${badge.code}'),
      container: true,
      button: onTap != null,
      selected: selected,
      label: bare
          ? '$title.${badge.earned ? ' ${l10n.badgesEarned}.' : ''}'
          : [badgeSpoken(l10n, badge, title), if (reward != null) reward]
              .join(' '),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: drawingHeight,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: BadgeDrawing(
                  code: badge.code,
                  category: badge.category,
                  steps: badge.steps,
                  unit: unit,
                  earned: badge.earned,
                  arriving: arriving,
                  onArrived: onArrived,
                  hop: hop,
                ),
              ),
            ),
            const SizedBox(height: KubusSpace.s8),
            Text(title, style: badgeText(context, 15, 19, FontWeight.w800)),
            if (state != null && !bare)
              !badge.earned && state.startsWith(done)
                  ? Text.rich(
                      TextSpan(children: [
                        TextSpan(
                          text: done,
                          style: TextStyle(
                              color: KubusFamilyColors.of(context).ink),
                        ),
                        TextSpan(text: state.substring(done.length)),
                      ]),
                      style: plain,
                    )
                  : Text(state, style: plain),
            if (!bare) Text(badgeRarityName(l10n, badge.steps), style: plain),
            if (reward != null) Text(reward, style: plain),
          ],
        ),
      ),
    );
  }
}

/// Badges in rows of [columns], each row on its own baseline.
class BadgeGrid extends StatelessWidget {
  const BadgeGrid({
    super.key,
    required this.badges,
    required this.columns,
    required this.unit,
    required this.cell,
    this.gap = KubusSpace.s13,
    this.minDrawingHeight = 0,
  });

  final List<AchievementBadge> badges;
  final int columns;
  final double unit;
  final double gap;
  final double minDrawingHeight;
  final Widget Function(AchievementBadge badge, double drawingHeight) cell;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < badges.length; i += columns)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : KubusSpace.s21),
              child:
                  _row(badges.sublist(i, math.min(i + columns, badges.length))),
            ),
        ],
      );

  Widget _row(List<AchievementBadge> row) {
    var height = minDrawingHeight;
    for (final badge in row) {
      height = math.max(
        height,
        BadgeDrawing.sizeFor(badge.code, badge.steps, unit, badge.earned)
            .height
            .ceilToDouble(),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < columns; i++) ...[
          if (i > 0) SizedBox(width: gap),
          Expanded(
            child: i < row.length
                ? Align(
                    alignment: Alignment.topLeft,
                    child: cell(row[i], height),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ],
    );
  }
}

/// A few badges in as many columns as their words allow: the preview on a
/// profile and in Settings.
class BadgeShelf extends StatelessWidget {
  const BadgeShelf({
    super.key,
    required this.badges,
    this.showReward = false,
    this.unit = 14.4,
    this.names = const {},
    this.bare = false,
  });

  final List<AchievementBadge> badges;
  final bool showReward;
  final double unit;

  /// Names that replace a badge's own.
  final Map<String, String> names;

  /// Only the drawing and the name: nothing else about these is known.
  final bool bare;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final fit = badgeGridFit(
            context,
            badges: badges,
            width: constraints.maxWidth,
            most: (constraints.maxWidth / 112).floor().clamp(3, 6),
            unit: unit,
            names: names,
          );
          return BadgeGrid(
            badges: badges,
            columns: fit.columns,
            unit: fit.unit,
            cell: (badge, height) => BadgeCell(
              badge: badge,
              unit: fit.unit,
              drawingHeight: height,
              name: names[badge.code],
              showReward: showReward,
              bare: bare,
            ),
          );
        },
      );
}
