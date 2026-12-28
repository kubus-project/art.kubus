import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/programme_schedule.dart';
import 'kubus_family_brand.dart';

class ProgrammeRecordName extends StatelessWidget {
  const ProgrammeRecordName(
    this.title, {
    required this.desktop,
    this.textKey,
    this.semanticsKey,
    this.size,
    super.key,
  });

  final String title;

  /// A record page names itself at its own size (R77.4: 44 beside the picture,
  /// 34 on the phone), one step smaller when it takes more than two lines.
  final double? size;
  final bool desktop;
  final Key? textKey;
  final Key? semanticsKey;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          var base = KubusFamilyType.of(context).objectTitle;
          if (size case final double own) {
            base = base.copyWith(
                fontSize: own, height: desktop ? 48 / 44 : 38 / 34);
          }
          final measure = TextPainter(
            text: KubusFamilyBrandText.span(title, style: base),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 2,
          )..layout(maxWidth: constraints.maxWidth);
          var selected = measure.didExceedMaxLines
              ? base.copyWith(
                  fontSize:
                      size == null ? (desktop ? 44 : 34) : (desktop ? 34 : 29),
                  height: size == null
                      ? (desktop ? 48 / 44 : 38 / 34)
                      : (desktop ? 38 / 34 : 1.14),
                  letterSpacing: desktop ? base.letterSpacing : 0,
                )
              : base;
          measure.dispose();

          final smallerSizes = desktop ? <double>[34] : <double>[34, 29, 24];
          for (final word in title.trim().split(RegExp(r'\s+'))) {
            if (word.isEmpty) continue;
            bool fits(TextStyle style) {
              final wordMeasure = TextPainter(
                text: KubusFamilyBrandText.span(word, style: style),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              )..layout(maxWidth: constraints.maxWidth);
              final result = !wordMeasure.didExceedMaxLines;
              wordMeasure.dispose();
              return result;
            }

            if (fits(selected)) continue;
            for (final size in smallerSizes) {
              selected = base.copyWith(
                fontSize: size,
                height: size == 34 ? 38 / 34 : 1.1,
                letterSpacing: 0,
              );
              if (fits(selected)) break;
            }
          }

          return Semantics(
            key: semanticsKey,
            header: true,
            headingLevel: 1,
            label: title,
            child: ExcludeSemantics(
              child: KubusFamilyBrandText(
                title,
                key: textKey,
                softWrap: true,
                style: selected,
              ),
            ),
          );
        },
      );
}

class ProgrammeScheduleHead extends StatelessWidget {
  const ProgrammeScheduleHead({
    super.key,
    required this.projection,
    required this.desktop,
    this.exhibition = false,
  });

  final ProgrammeScheduleProjection projection;
  final bool desktop;
  final bool exhibition;

  /// The one rule for the time zone line, for events and exhibitions alike:
  /// every zone a shown clock time belongs to, named once.
  List<Widget> _zoneLines(BuildContext context, KubusFamilyType type) {
    final l10n = AppLocalizations.of(context)!;
    final zones = <String>{
      for (final point in [projection.start, projection.end])
        if (point != null && point.hasTime && point.zoneName != null)
          point.zoneName!,
    };
    return [
      for (final zone in zones)
        Text(l10n.eventDetailScheduleTimeZone(zone), style: type.small),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final start = projection.start;
    final end = projection.end;
    if (start == null && end == null) return const SizedBox.shrink();
    final type = KubusFamilyType.of(context);
    final twoDays = start != null &&
        end != null &&
        !projection.sameCivilDay &&
        !projection.isOneEvening;
    return Semantics(
      key: const ValueKey<String>('programme-schedule-head'),
      container: true,
      excludeSemantics: true,
      label: projection.spokenRange,
      child: twoDays
          ? _twoDays(context, start, end, type)
          : _oneDay(context, type),
    );
  }

  Widget _twoDays(
    BuildContext context,
    ProgrammeScheduleEndpoint start,
    ProgrammeScheduleEndpoint end,
    KubusFamilyType type,
  ) =>
      LayoutBuilder(builder: (context, constraints) {
        // Each column is as wide as its date or the hour under it.
        double columnWidth(ProgrammeScheduleEndpoint point) => math.max(
              _dateWidth(context, point, type),
              point.timeLabel == null
                  ? 0
                  : _textWidth(context, point.timeLabel!, type.body),
            );
        final startWidth = columnWidth(start);
        final endWidth = columnWidth(end);
        final separatorWidth = _textWidth(context, '\u2013', type.lede);
        final stacked = constraints.maxWidth <
            startWidth + endWidth + separatorWidth + 2 * KubusSpace.s21;
        final first = KeyedSubtree(
          key: const ValueKey<String>('programme-schedule-start'),
          child: _endpoint(context, start, type,
              keyPrefix: 'programme-schedule-start'),
        );
        final last = KeyedSubtree(
          key: const ValueKey<String>('programme-schedule-end'),
          child: _endpoint(context, end, type,
              keyPrefix: 'programme-schedule-end'),
        );
        final days = stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [first, const SizedBox(height: 13), last],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  first,
                  const SizedBox(width: KubusSpace.s21),
                  _between(context, type),
                  const SizedBox(width: KubusSpace.s21),
                  last,
                ],
              );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [days, ..._zoneLines(context, type)],
        );
      });

  /// One large day with what is known about its hours beside it.
  Widget _oneDay(BuildContext context, KubusFamilyType type) {
    final l10n = AppLocalizations.of(context)!;
    final start = projection.start;
    final end = projection.end;
    final date = start ?? end!;
    final from = start?.timeLabel;
    final until = end?.timeLabel;
    final time = start != null && end != null
        ? from != null && until != null
            ? '$from\u2013$until'
            : from ?? (until == null ? null : l10n.programmeUntilTime(until))
        : date.timeLabel;
    final prefix = switch (projection.shape) {
      ProgrammeScheduleShape.from =>
        _wordAlone(l10n.programmeFromDay(date.dateLabel), date.dateLabel),
      ProgrammeScheduleShape.until =>
        _wordAlone(l10n.programmeUntilDay(date.dateLabel), date.dateLabel),
      _ => null,
    };
    final day = _date(
      context,
      date,
      type,
      prefix: prefix,
      keyPrefix: exhibition ? 'programme-schedule-start' : 'public-event',
    );
    if (time == null) return day;
    final beside = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // One line, however large the text.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            time,
            key: const ValueKey<String>('public-event-time-range'),
            softWrap: false,
            style: type.lede,
          ),
        ),
        if (projection.isOneEvening)
          Text(l10n.programmeEndsDay(end!.dateLabel), style: type.small),
        ..._zoneLines(context, type),
      ],
    );
    return LayoutBuilder(builder: (context, constraints) {
      final dateWidth = _dateWidth(context, date, type, prefix: prefix);
      // Under the date as soon as the column beside it would be too narrow.
      if (constraints.maxWidth - dateWidth - 21 < 144) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [day, beside],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          day,
          const SizedBox(width: 21),
          Expanded(child: beside),
        ],
      );
    });
  }

  /// The "From" or "Until" of a localized "From · {day}" without its day.
  static String _wordAlone(String formatted, String day) => formatted
      .replaceFirst(day, '')
      .replaceAll(RegExp(r'[\s\u00b7]+$'), '')
      .trim();

  /// The dash stands level with the middle of the two large days.
  Widget _between(BuildContext context, KubusFamilyType type) => Column(
        key: const ValueKey<String>('programme-schedule-between'),
        children: [
          Text('', style: type.small),
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(desktop ? 89 : 55),
            child: Center(child: Text('\u2013', style: type.lede)),
          ),
        ],
      );

  Widget _endpoint(
    BuildContext context,
    ProgrammeScheduleEndpoint endpoint,
    KubusFamilyType type, {
    String keyPrefix = 'public-event',
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _date(context, endpoint, type, keyPrefix: keyPrefix),
          if (endpoint.timeLabel != null)
            Text(
              endpoint.timeLabel!,
              key: ValueKey<String>('$keyPrefix-time'),
              style: type.body,
            ),
        ],
      );

  Widget _date(
    BuildContext context,
    ProgrammeScheduleEndpoint endpoint,
    KubusFamilyType type, {
    String keyPrefix = 'public-event',
    String? prefix,
  }) {
    final numeral = type.objectTitle.copyWith(
      fontSize: desktop ? 89 : 55,
      height: 1,
      fontWeight: FontWeight.w300,
      letterSpacing: 0,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (prefix != null) Text(prefix, style: type.small),
        Text(
          endpoint.weekdayLabel,
          key: ValueKey<String>('$keyPrefix-weekday'),
          style: type.small,
        ),
        Text(
          endpoint.numericDayLabel,
          key: ValueKey<String>('$keyPrefix-day-number'),
          style: numeral,
        ),
        Text(
          endpoint.monthLabel,
          key: ValueKey<String>('$keyPrefix-month'),
          style: type.small,
        ),
        if (endpoint.yearShown)
          Text(
            '${endpoint.displayValue.year}',
            key: ValueKey<String>('$keyPrefix-year'),
            style: type.small,
          ),
      ],
    );
  }

  double _dateWidth(
    BuildContext context,
    ProgrammeScheduleEndpoint endpoint,
    KubusFamilyType type, {
    String? prefix,
  }) {
    final numeral = type.objectTitle.copyWith(
      fontSize: desktop ? 89 : 55,
      height: 1,
      fontWeight: FontWeight.w300,
      letterSpacing: 0,
    );
    return [
      _textWidth(context, endpoint.weekdayLabel, type.small),
      _textWidth(context, endpoint.numericDayLabel, numeral),
      _textWidth(context, endpoint.monthLabel, type.small),
      if (prefix != null) _textWidth(context, prefix, type.small),
      if (endpoint.yearShown)
        _textWidth(context, '${endpoint.displayValue.year}', type.small),
    ].reduce(math.max);
  }

  double _textWidth(BuildContext context, String value, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}
