import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/programme_schedule.dart';
import '../common/kubus_ink_numeral.dart';
import 'record_opening.dart';

/// A date or range of dates drawn in the record's square. It speaks the days it
/// draws as one sentence; the hours, and the last day of an event, are said by
/// the words beside it.
class RecordDateSquare extends StatelessWidget {
  const RecordDateSquare({
    super.key,
    required this.projection,
    required this.exhibition,
  });

  final ProgrammeScheduleProjection projection;
  final bool exhibition;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        excludeSemantics: true,
        label: _spokenDays(context),
        child: LayoutBuilder(builder: (context, constraints) {
          final width =
              constraints.maxWidth.isFinite ? constraints.maxWidth : 254.0;
          final scale = width / 254;
          final type = KubusFamilyType.of(context);
          final start = projection.start;
          final end = projection.end;
          // Alone on the page the square has no edge to stand off from.
          final inset =
              RecordSquareBare.of(context) ? 0.0 : (_twoDays ? 13 : 21) * scale;
          final child = _twoDays
              ? _range(context, start!, end!, scale, width - 2 * inset)
              : _single(context, start ?? end, scale);
          return DefaultTextStyle(
            style: type.body,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: inset,
                vertical: KubusSpace.s8 * scale,
              ),
              // The whole column is one piece: large text or a small square
              // shrinks all of it together, and nothing is cut or left out.
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: child,
                ),
              ),
            ),
          );
        }),
      );

  /// The two days stand in the square.
  bool get _twoDays =>
      exhibition &&
      projection.start != null &&
      projection.end != null &&
      !projection.sameCivilDay &&
      !projection.isOneEvening;

  String _spokenDays(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final first = projection.start ?? projection.end;
    if (first == null) return '';
    if (_twoDays) {
      return '${first.spokenDateLabel} \u2013 '
          '${projection.end!.spokenDateLabel}';
    }
    final day = first.spokenDateLabel;
    return switch (projection.shape) {
      ProgrammeScheduleShape.from =>
        '${_wordAlone(l10n.programmeFromDay(day), day)} $day',
      ProgrammeScheduleShape.until =>
        '${_wordAlone(l10n.programmeUntilDay(day), day)} $day',
      _ => day,
    };
  }

  Widget _single(
    BuildContext context,
    ProgrammeScheduleEndpoint? endpoint,
    double scale,
  ) {
    if (endpoint == null) return const SizedBox.shrink();
    final type = KubusFamilyType.of(context);
    final l10n = AppLocalizations.of(context)!;
    // The word alone: the day it belongs to is drawn large under it.
    final prefix = switch (projection.shape) {
      ProgrammeScheduleShape.from => _wordAlone(
          l10n.programmeFromDay(endpoint.dateLabel), endpoint.dateLabel),
      ProgrammeScheduleShape.until => _wordAlone(
          l10n.programmeUntilDay(endpoint.dateLabel), endpoint.dateLabel),
      _ => null,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (prefix != null) _line(prefix, type.small.copyWith(height: 1.4)),
        // One exhibition day is drawn as an event is (R77).
        _line(
          _weekday(context, endpoint),
          type.lede,
          key: const ValueKey<String>('public-event-weekday'),
        ),
        KubusInkNumeral(
          endpoint.numericDayLabel,
          key: const ValueKey<String>('public-event-day-number'),
          style: type.objectTitle.copyWith(
            fontSize: 144 * scale,
            height: 134 / 144,
            fontWeight: FontWeight.w200,
            letterSpacing: -.03 * 144 * scale,
          ),
        ),
        _line(
          endpoint.monthLabel,
          type.lede,
          key: const ValueKey<String>('public-event-month'),
        ),
        if (endpoint.yearFar)
          _line(
            '${endpoint.displayValue.year}',
            type.small,
            key: const ValueKey<String>('public-event-year'),
          ),
      ],
    );
  }

  Widget _range(
    BuildContext context,
    ProgrammeScheduleEndpoint start,
    ProgrammeScheduleEndpoint end,
    double scale,
    double width,
  ) {
    final type = KubusFamilyType.of(context);
    TextStyle figure(double size) => type.objectTitle.copyWith(
          fontSize: size,
          height: 1,
          fontWeight: FontWeight.w200,
          letterSpacing: -.03 * size,
        );
    // The small square of a phone says its months small, as drawn.
    final month = scale < .8
        ? type.small.copyWith(color: KubusFamilyColors.of(context).ink)
        : type.lede;
    final days = [start, end];
    List<String> monthsAs(DateFormat format) =>
        [for (final day in days) format.format(day.displayValue)];
    final locale = Localizations.localeOf(context).toString();
    var months = [for (final day in days) day.monthLabel];
    var number = figure(89 * scale);
    final figures = [
      for (final day in days) _widthOf(context, day.numericDayLabel, number)
    ];
    double needed(List<String> months, double share) => [
          for (var i = 0; i < days.length; i++)
            math.max(figures[i] * share, _widthOf(context, months[i], month))
        ].fold((21 + 2 * 8) * scale, (sum, part) => sum + part);
    // Shrunk together with its days, the month would fall under the smallest
    // letters of the app: the days give way first, then the month is short.
    final whole = needed(months, 1);
    if (whole > width &&
        month.fontSize! * width / whole < KubusTypography.smallest) {
      search:
      for (final (words, least) in [
        (months, .88),
        (monthsAs(DateFormat.MMM(locale)), .76),
      ]) {
        for (var share = 1.0; share >= least; share -= .02) {
          if (needed(words, share) > width) continue;
          months = words;
          number = figure(89 * scale * share);
          break search;
        }
      }
    }
    // A month wider than its day pushes the second day away; the rule stands
    // in the middle of the room between the two days all the same.
    final overhang = math.max(
      0.0,
      _widthOf(context, months.first, month) -
          _widthOf(context, start.numericDayLabel, number),
    );
    final size = MediaQuery.textScalerOf(context).scale(number.fontSize!);
    final inkLead = days.fold<double>(
        0,
        (sum, day) =>
            sum +
            KubusInkNumeral.lead(day.numericDayLabel, size,
                spacing: number.letterSpacing!));
    Widget endpoint(
            ProgrammeScheduleEndpoint value, String monthName, String key) =>
        KeyedSubtree(
          key: ValueKey<String>(key),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KubusInkNumeral(
                value.numericDayLabel,
                key: ValueKey<String>('$key-day-number'),
                style: number,
              ),
              _line(monthName, month),
              if (value.yearFar)
                _line('${value.displayValue.year}', type.small),
            ],
          ),
        );
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: width),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          endpoint(start, months.first, 'programme-schedule-start'),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8 * scale),
            // A thin rule at the middle of the digits.
            child: SizedBox(
              key: const ValueKey<String>('programme-schedule-between'),
              width: 21 * scale,
              height: size,
              child: Transform.translate(
                // The figures' ink moved left by their own margin; the rule
                // keeps the middle between them.
                offset: Offset(-(overhang + inkLead) / 2, 0),
                child: Center(
                  child: SizedBox(
                    key: const ValueKey<String>('programme-schedule-rule'),
                    width: 21 * scale,
                    height: math.max(1, 1.5 * scale),
                    child: ColoredBox(
                      color: KubusFamilyColors.of(context).secondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
          endpoint(end, months.last, 'programme-schedule-end'),
        ],
      ),
    );
  }

  double _widthOf(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  Widget _line(String text, TextStyle style, {Key? key}) => Text(
        text,
        key: key,
        style: style,
        maxLines: 1,
        softWrap: false,
      );

  /// The whole word: the square has room for it, the lists use the short one.
  String _weekday(BuildContext context, ProgrammeScheduleEndpoint endpoint) =>
      DateFormat.EEEE(Localizations.localeOf(context).toString())
          .format(endpoint.displayValue);

  /// The "From" or "Until" of a localized "From · {day}" without its day.
  static String _wordAlone(String formatted, String day) => formatted
      .replaceFirst(day, '')
      .replaceAll(RegExp(r'[\s\u00b7]+$'), '')
      .trim();
}
