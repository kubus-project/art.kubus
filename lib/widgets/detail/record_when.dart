import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/event.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/programme_schedule.dart';
import 'record_opening.dart';

String programmeStatusLabel(AppLocalizations l10n, String? raw) {
  final value = (raw ?? '').trim().toLowerCase();
  if (value.isEmpty) return l10n.commonUnknown;
  if (value == 'published') return l10n.commonPublished;
  if (value == 'draft') return l10n.commonDraft;
  return value;
}

/// The kind of an event in words; another code reads [fallback], or "Event".
String eventTypeLabel(AppLocalizations l10n, String? raw, {String? fallback}) =>
    switch (raw?.trim().toLowerCase()) {
      'workshop' => l10n.eventCreatorEventTypeWorkshop,
      'talk' => l10n.eventCreatorEventTypeTalk,
      'performance' => l10n.eventCreatorEventTypePerformance,
      'conference' => l10n.eventCreatorEventTypeConference,
      'gallery_opening' => l10n.eventCreatorEventTypeGalleryOpening,
      'auction' => l10n.eventCreatorEventTypeAuction,
      _ => fallback ?? l10n.mapMarkerSubjectTypeEvent,
    };

/// What the date square does not say about a record's time: the hours, the day
/// it ends when that is another one, and the time zone of a foreign place.
class RecordWhen {
  const RecordWhen(this.projection, this.l10n, {required this.exhibition});

  final ProgrammeScheduleProjection projection;
  final AppLocalizations l10n;
  final bool exhibition;

  static ProgrammeScheduleProjection eventForContext(
    BuildContext context,
    KubusEvent event,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return ProgrammeScheduleProjection.forEvent(
      event,
      locale: l10n.localeName,
      now: DateTime.now(),
      formatTime: (value) => KubusDateFormat.wallClock(context, value),
      words: ProgrammeRangeWords.of(l10n),
      formatZone: l10n.eventDetailScheduleTimeZone,
    );
  }

  /// An exhibition over several days: its hours are an opening evening and a
  /// last evening, never the hours of one day.
  bool get _showing => exhibition && _twoDays;

  ProgrammeScheduleEndpoint? get _start => projection.start;
  ProgrammeScheduleEndpoint? get _end => projection.end;

  /// Start and end stand on two different days.
  bool get _twoDays =>
      _start != null &&
      _end != null &&
      !projection.sameCivilDay &&
      !projection.isOneEvening;

  /// The first line beside the square on the phone.
  String? get timeLine {
    final start = _start?.timeLabel;
    final end = _end?.timeLabel;
    if (_showing) {
      if (projection.isEnded) return null;
      if (projection.hasStarted) return l10n.recordOnView;
      return start == null ? null : l10n.recordOpensAt(start);
    }
    if (_twoDays) return start;
    if (start != null && end != null) return '$start\u2013$end';
    if (start != null) return start;
    return end == null ? null : l10n.programmeUntilTime(end);
  }

  /// "ends {day}" for an evening past midnight.
  List<String> get _eveningNote => projection.isOneEvening && _end != null
      ? [l10n.programmeEndsDay(_end!.dateLabel)]
      : const [];

  /// The last day of something that runs over several days. An exhibition
  /// without hours has said it in the square already.
  List<String> get _lastDayNote {
    if (!_twoDays) return const [];
    final time = _end!.timeLabel;
    if (time == null && exhibition) return const [];
    return [
      l10n.programmeEndsDay(
        time == null ? _end!.dateLabel : '${_end!.dateLabel}, $time',
      ),
    ];
  }

  /// Every zone a shown clock time belongs to, named once.
  List<String> get _zones => <String>{
        for (final point in [_start, _end])
          if (point != null && point.hasTime && point.zoneName != null)
            l10n.eventDetailScheduleTimeZone(point.zoneName!),
      }.toList();

  List<String> get phoneNotes => [..._eveningNote, ..._lastDayNote, ..._zones];

  /// Beside the picture the end is a fact of its own, with its day.
  List<String> get desktopNotes => _zones;

  List<RecordFact> get facts {
    final start = _start?.timeLabel;
    final end = _end?.timeLabel;
    // The square has said both days of an exhibition: only the hour that is
    // still ahead is worth a line.
    final startValue = start == null || _showing && projection.hasStarted
        ? null
        : _showing
            ? '${_start!.dateLabel}, $start'
            : start;
    final endValue = _twoDays
        ? end != null
            ? _showing && (startValue != null || projection.isEnded)
                ? null
                : '${_end!.dateLabel}, $end'
            : exhibition
                ? null
                : _end!.dateLabel
        : end != null && projection.isOneEvening
            ? '${_end!.dateLabel}, $end'
            : end;
    return [
      if (startValue != null)
        RecordFact(label: l10n.recordFactStarts, value: Text(startValue)),
      if (endValue != null)
        RecordFact(label: l10n.recordFactEnds, value: Text(endValue)),
    ];
  }

  /// The time beside the square, or nothing when no hour is known.
  List<Widget> phoneLines(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final line = timeLine;
    return [
      if (line != null)
        // One line, however large the text.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            line,
            key: const ValueKey<String>('public-event-time-range'),
            softWrap: false,
            style: type.body.copyWith(
              fontWeight: FontWeight.w700,
              color: KubusFamilyColors.of(context).ink,
            ),
          ),
        ),
      for (final note in phoneNotes) Text(note, style: type.small),
    ];
  }

  Widget? desktopNoteLines(BuildContext context) {
    final notes = desktopNotes;
    if (notes.isEmpty) return null;
    final style = KubusFamilyType.of(context).small;
    return Padding(
      padding: const EdgeInsets.only(top: KubusSpace.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final note in notes) Text(note, style: style)],
      ),
    );
  }
}
