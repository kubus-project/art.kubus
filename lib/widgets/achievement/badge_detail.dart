import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_tap_area.dart';
import 'badge_board.dart';
import 'badge_cell.dart';
import 'badge_copy.dart';
import 'badge_drawing.dart';
import 'badge_models.dart';

/// The largest size up to [most] at which the drawing of [badge] fits [room].
double badgeUnitFor(AchievementBadge badge, double room, double most) =>
    math.max(
      4,
      math.min(
        most,
        (room - 16) / badgeGeometry(badge.code, badge.steps).bounds.width,
      ),
    );

/// An opened badge: drawn large, its name, what it is for, the date or the way
/// to go, the rarity in words and the next badge of its series.
class BadgeDetail extends StatefulWidget {
  const BadgeDetail({
    super.key,
    required this.badge,
    required this.board,
    required this.onOpen,
    this.centred = false,
    this.unit = 38,
    this.arriving = false,
    this.onArrived,
  });

  final AchievementBadge badge;
  final BadgeBoard board;

  /// Opens another badge of the series.
  final ValueChanged<String> onOpen;

  /// The drawing stands in the middle (phone) or on the column's edge.
  final bool centred;
  final double unit;
  final bool arriving;
  final VoidCallback? onArrived;

  @override
  State<BadgeDetail> createState() => _BadgeDetailState();
}

class _BadgeDetailState extends State<BadgeDetail> {
  int _hop = 0;

  @override
  void initState() {
    super.initState();
    // Opened from further down (Next in series), the badge comes back into
    // view; nothing moves where its top already shows.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(Scrollable.ensureVisible(
        context,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final badge = widget.badge;
    final definition = badge.definition;
    final name = badgeName(l10n, badge);
    final sentence = (badge.earned
            ? badgeEarnedSentence(
                l10n, badge.code, badge.needed, definition.description)
            : badgeDescription(
                l10n, badge.code, badge.needed, definition.description))
        .trim();
    final next = widget.board.nextAfter(badge.code);
    final body = badgeText(context, 17, 21, FontWeight.w400);
    final muted = badgeText(context, 17, 21, FontWeight.w400, muted: true);
    final reward = badgeReward(badge);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) => Align(
            alignment: widget.centred ? Alignment.center : Alignment.centerLeft,
            child: KubusTapArea(
              excludeFromSemantics: true,
              onTap: () => setState(() => _hop++),
              child: BadgeDrawing(
                key: ValueKey('badge_detail_drawing_${badge.code}'),
                code: badge.code,
                category: badge.category,
                steps: badge.steps,
                unit: badgeUnitFor(badge, constraints.maxWidth, widget.unit),
                earned: badge.earned,
                arriving: widget.arriving,
                onArrived: widget.onArrived,
                hop: _hop,
              ),
            ),
          ),
        ),
        const SizedBox(height: KubusSpace.s34),
        Semantics(header: true, child: _Name(name)),
        if (sentence.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s8),
          Text(sentence, style: body),
        ],
        const SizedBox(height: KubusSpace.s8),
        if (badge.earned)
          Text(
            badge.earnedAt == null
                ? l10n.badgesEarned
                : badgeDate(l10n, badge.earnedAt!, long: true),
            style: muted,
          )
        else
          _Progress(badge: badge),
        if (reward != null) Text(reward, style: muted),
        const SizedBox(height: KubusSpace.s21),
        Text.rich(
          TextSpan(children: [
            TextSpan(
              text: badgeRarityName(l10n, badge.steps),
              style: TextStyle(color: colors.ink, fontWeight: FontWeight.w800),
            ),
            const TextSpan(text: ' '),
            TextSpan(
              text: l10n.badgesStandsOnSteps(
                const ['one', 'two', 'three', 'four', 'five'][badge.steps - 1],
              ),
            ),
          ]),
          style: muted,
        ),
        if (next != null) ...[
          const SizedBox(height: KubusSpace.s34),
          Divider(height: 1, thickness: 1, color: colors.offset),
          const SizedBox(height: KubusSpace.s21),
          _Next(
            badge: next,
            series: badgeSeriesName(l10n, badge.category),
            onTap: () => widget.onOpen(next.code),
          ),
        ],
      ],
    );
  }
}

/// The name at 34 px, set smaller where its longest word would not stay whole.
class _Name extends StatelessWidget {
  const _Name(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final style = badgeText(context, 34, 38, FontWeight.w800);
          final painter = TextPainter(
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          );
          var longest = 0.0;
          for (final word in name.split(' ')) {
            painter
              ..text = TextSpan(text: word, style: style)
              ..layout();
            longest = math.max(longest, painter.width);
          }
          painter.dispose();
          final room = constraints.maxWidth - 1;
          return Text(
            name,
            style: longest > room
                ? style.copyWith(fontSize: 34 * room / longest)
                : style,
          );
        },
      );
}

/// "62 of 100" and the short bar under it.
class _Progress extends StatelessWidget {
  const _Progress({required this.badge});

  final AchievementBadge badge;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          badgeStateLine(l10n, badge)!,
          style: badgeText(context, 17, 21, FontWeight.w400),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: KubusSpace.s89,
          height: 3,
          child: ColoredBox(
            color: colors.offset,
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: badge.share,
              child: ColoredBox(color: colors.ink),
            ),
          ),
        ),
      ],
    );
  }
}

class _Next extends StatelessWidget {
  const _Next({
    required this.badge,
    required this.series,
    required this.onTap,
  });

  final AchievementBadge badge;
  final String series;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final name = badgeName(l10n, badge);
    final label = l10n.badgesNextIn(series);
    final drawing = BadgeDrawing(
      code: badge.code,
      category: badge.category,
      steps: badge.steps,
      unit: 15,
      earned: badge.earned,
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: badgeText(context, 17, 21, FontWeight.w400, muted: true)),
        Text(name, style: badgeText(context, 17, 21, FontWeight.w800)),
        if (badge.earned)
          Text(badgeRarityName(l10n, badge.steps),
              style: badgeText(context, 17, 21, FontWeight.w400))
        else
          _Progress(badge: badge),
      ],
    );
    final large = MediaQuery.textScalerOf(context).scale(15) > 20;
    return Semantics(
      key: const Key('badge_next'),
      container: true,
      button: true,
      label: '$label. ${badgeSpoken(l10n, badge, name)}',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        // Large text gives the words the whole line.
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  drawing,
                  const SizedBox(height: KubusSpace.s13),
                  words,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  drawing,
                  const SizedBox(width: KubusSpace.s21),
                  Flexible(child: words),
                ],
              ),
      ),
    );
  }
}
