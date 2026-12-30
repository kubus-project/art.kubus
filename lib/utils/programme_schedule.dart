import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../l10n/app_localizations.dart';
import '../models/event.dart';
import '../models/exhibition.dart';
import '../models/programme_flags.dart';
import 'kubus_date_format.dart';

typedef ProgrammeTimeFormatter = String Function(DateTime value,
    {required bool use24HourFormat});

typedef ProgrammeZoneFormatter = String Function(String zoneName);

/// The localized words a spoken range needs, so that a lone endpoint is never
/// heard as the other one.
class ProgrammeRangeWords {
  const ProgrammeRangeWords({
    required this.fromDay,
    required this.untilDay,
    required this.untilTime,
  });

  ProgrammeRangeWords.of(AppLocalizations l10n)
      : fromDay = l10n.programmeFromDay,
        untilDay = l10n.programmeUntilDay,
        untilTime = l10n.programmeUntilTime;

  final String Function(String day) fromDay;
  final String Function(String day) untilDay;
  final String Function(String time) untilTime;
}

enum ProgrammeScheduleShape { none, singleDay, twoEndpoints, from, until }

class ProgrammeScheduleEndpoint {
  const ProgrammeScheduleEndpoint({
    required this.displayValue,
    required this.hasTime,
    required this.isInstant,
    required this.zoneName,
    required this.weekdayLabel,
    required this.numericDayLabel,
    required this.monthLabel,
    required this.yearShown,
    this.yearFar = false,
    required this.dateLabel,
    required this.spokenDateLabel,
    required this.timeLabel,
  });

  final DateTime displayValue;
  final bool hasTime;
  final bool isInstant;
  final String? zoneName;
  final String weekdayLabel;
  final String numericDayLabel;
  final String monthLabel;
  final bool yearShown;

  /// Neither this year nor the next: the only case in which a record's date
  /// square writes the year (R77).
  final bool yearFar;
  final String dateLabel;
  final String spokenDateLabel;
  final String? timeLabel;
}

/// A context-free schedule projection shared by detail, card, tooltip and list
/// renderers. It keeps endpoint values separate so callers can place time next
/// to or below a date without parsing formatted text.
class ProgrammeScheduleProjection {
  @visibleForTesting
  static Duration Function(int millisecondsSinceEpoch)?
      deviceOffsetAtForTesting;

  const ProgrammeScheduleProjection._({
    required this.start,
    required this.end,
    required this.shape,
    required this.sameCivilDay,
    required this.sameTimeZone,
    required this.preferTimesBesideDay,
    required this.endTimeUsesUntil,
    required this.hasContradictoryEndpoints,
    required this.hasReliableEnd,
    required this.hasStarted,
    required this.isEnded,
    required this.isCancelled,
    required this.spokenRange,
    required this.isOneEvening,
  });

  factory ProgrammeScheduleProjection.forEvent(
    KubusEvent event, {
    required String locale,
    required DateTime now,
    required bool use24HourFormat,
    required ProgrammeTimeFormatter formatTime,
    required ProgrammeRangeWords words,
    ProgrammeZoneFormatter? formatZone,
    Duration Function(int millisecondsSinceEpoch)? deviceOffsetAt,
  }) =>
      ProgrammeScheduleProjection._create(
        start: event.startSchedule,
        end: event.endSchedule,
        startWall: event.startWall,
        endWall: event.endWall,
        startZone: event.scheduleLocation,
        endZone: event.scheduleLocation,
        isExhibition: false,
        isCancelled: _isCancelled(event.scheduleStatus),
        locale: locale,
        now: now,
        use24HourFormat: use24HourFormat,
        formatTime: formatTime,
        words: words,
        formatZone: formatZone ?? (zoneName) => zoneName,
        deviceOffsetAt: deviceOffsetAt,
      );

  factory ProgrammeScheduleProjection.forExhibition(
    Exhibition exhibition, {
    required String locale,
    required DateTime now,
    required bool use24HourFormat,
    required ProgrammeTimeFormatter formatTime,
    required ProgrammeRangeWords words,
    ProgrammeZoneFormatter? formatZone,
    Duration Function(int millisecondsSinceEpoch)? deviceOffsetAt,
  }) =>
      ProgrammeScheduleProjection._create(
        start: exhibition.startSchedule,
        end: exhibition.endSchedule,
        startWall: exhibition.startWall,
        endWall: exhibition.endWall,
        startZone: exhibition.startScheduleLocation,
        endZone: exhibition.endScheduleLocation,
        isExhibition: true,
        isCancelled: false,
        locale: locale,
        now: now,
        use24HourFormat: use24HourFormat,
        formatTime: formatTime,
        words: words,
        formatZone: formatZone ?? (zoneName) => zoneName,
        deviceOffsetAt: deviceOffsetAt,
      );

  final ProgrammeScheduleEndpoint? start;
  final ProgrammeScheduleEndpoint? end;
  final ProgrammeScheduleShape shape;
  final bool sameCivilDay;
  final bool sameTimeZone;
  final bool preferTimesBesideDay;
  final bool endTimeUsesUntil;
  final bool hasContradictoryEndpoints;
  final bool hasReliableEnd;

  /// The first day, or the hour where one is known, has come.
  final bool hasStarted;
  final bool isEnded;
  final bool isCancelled;
  final String? spokenRange;

  /// An event that runs past midnight and ends at most 12 hours after its
  /// start reads as one evening, not as two days.
  final bool isOneEvening;

  bool get statusPrecedesSchedule => isCancelled;

  /// The one rule for "ended", shared by the head and everything that offers
  /// something only while the event is still ahead.
  ///
  /// An event that states no end is over [kProgrammeEventAssumedDuration] after
  /// its start, or with its day when it states no time.
  static bool eventHasEnded(KubusEvent event, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final start = event.startSchedule;
    final startWall = event.startWall;
    final noEnd = event.endSchedule == null;
    if (noEnd && start != null && start.hasTime && startWall != null) {
      final instant = event.startInstant;
      if (instant != null) {
        return !at
            .toUtc()
            .isBefore(instant.toUtc().add(kProgrammeEventAssumedDuration));
      }
      // A clock time in no known zone is held against the reader's own clock.
      final clock = DateTime(startWall.year, startWall.month, startWall.day,
          startWall.hour, startWall.minute, startWall.second);
      return !at.toLocal().isBefore(clock.add(kProgrammeEventAssumedDuration));
    }
    return ProgrammeScheduleProjection._create(
      start: start,
      end: noEnd ? start : event.endSchedule,
      startWall: startWall,
      endWall: noEnd ? startWall : event.endWall,
      startZone: event.scheduleLocation,
      endZone: event.scheduleLocation,
      isExhibition: false,
      isCancelled: false,
      locale: 'en',
      now: at,
      use24HourFormat: true,
      formatTime: (value, {required use24HourFormat}) => '',
      words: const ProgrammeRangeWords(
        fromDay: _same,
        untilDay: _same,
        untilTime: _same,
      ),
      formatZone: _same,
    ).isEnded;
  }

  /// The same question for an exhibition; one without an end is never over.
  static bool exhibitionHasEnded(Exhibition exhibition, {DateTime? now}) =>
      exhibition.endSchedule != null &&
      ProgrammeScheduleProjection.forExhibition(
        exhibition,
        locale: 'en',
        now: now ?? DateTime.now(),
        use24HourFormat: true,
        formatTime: (value, {required use24HourFormat}) => '',
        words: const ProgrammeRangeWords(
          fromDay: _same,
          untilDay: _same,
          untilTime: _same,
        ),
        formatZone: _same,
      ).isEnded;

  static String _same(String value) => value;

  static ProgrammeScheduleProjection _create({
    required EventScheduleTime? start,
    required EventScheduleTime? end,
    required DateTime? startWall,
    required DateTime? endWall,
    required tz.Location? startZone,
    required tz.Location? endZone,
    required bool isExhibition,
    required bool isCancelled,
    required String locale,
    required DateTime now,
    required bool use24HourFormat,
    required ProgrammeTimeFormatter formatTime,
    required ProgrammeRangeWords words,
    required ProgrammeZoneFormatter formatZone,
    Duration Function(int millisecondsSinceEpoch)? deviceOffsetAt,
  }) {
    final startValue = startWall ?? start?.forDisplay(startZone);
    final endValue = endWall ?? end?.forDisplay(endZone);
    final sameDay = start != null &&
        end != null &&
        !_placeUnknownBesideMoment(start, end, startZone, endZone) &&
        // A moment has no day of its own: it takes the day of the place beside it.
        _sameCivilDay(
          startZone == null && endZone != null
              ? start.forDisplay(endZone)
              : startValue!,
          endZone == null && startZone != null
              ? end.forDisplay(startZone)
              : endValue!,
        );
    final sameZone = start != null &&
        end != null &&
        startZone?.name == endZone?.name &&
        !_placeUnknownBesideMoment(start, end, startZone, endZone);
    final contradictory = start != null &&
        end != null &&
        _isContradictory(start, end, startZone, endZone);

    final startPoint = start == null
        ? null
        : _endpoint(
            start,
            startZone,
            startValue!,
            endValue,
            locale,
            now,
            use24HourFormat,
            formatTime,
            deviceOffsetAt,
          );
    final endPoint = end == null
        ? null
        : _endpoint(
            end,
            endZone,
            endValue!,
            startValue,
            locale,
            now,
            use24HourFormat,
            formatTime,
            deviceOffsetAt,
          );

    final ProgrammeScheduleShape shape;
    if (startPoint == null && endPoint == null) {
      shape = ProgrammeScheduleShape.none;
    } else if (startPoint != null && endPoint == null) {
      shape = isExhibition
          ? ProgrammeScheduleShape.from
          : ProgrammeScheduleShape.singleDay;
    } else if (startPoint == null) {
      shape = ProgrammeScheduleShape.until;
    } else {
      shape = sameDay && sameZone
          ? ProgrammeScheduleShape.singleDay
          : ProgrammeScheduleShape.twoEndpoints;
    }

    final reliableEnd = end != null &&
        !contradictory &&
        !(end.hasTime &&
            !end.isInstant &&
            endZone != null &&
            end.resolve(endZone) == null);
    final ended = reliableEnd && _hasEnded(end, endZone, endValue!, now);

    final oneEvening = !isExhibition &&
        sameZone &&
        !contradictory &&
        startPoint?.hasTime == true &&
        endPoint?.hasTime == true &&
        _sameCivilDay(
          DateTime.utc(startValue!.year, startValue.month, startValue.day + 1),
          endValue!,
        ) &&
        endValue.difference(startValue) <= const Duration(hours: 12);

    return ProgrammeScheduleProjection._(
      isOneEvening: oneEvening,
      start: startPoint,
      end: endPoint,
      shape: shape,
      sameCivilDay: sameDay,
      sameTimeZone: sameZone,
      preferTimesBesideDay: sameDay &&
          sameZone &&
          (startPoint?.hasTime == true || endPoint?.hasTime == true),
      endTimeUsesUntil: sameDay &&
          sameZone &&
          startPoint?.hasTime == false &&
          endPoint?.hasTime == true,
      hasContradictoryEndpoints: contradictory,
      hasReliableEnd: reliableEnd,
      hasStarted: start != null &&
          !contradictory &&
          _hasStarted(start, startZone, startValue!, now),
      isEnded: ended,
      isCancelled: isCancelled,
      spokenRange: _spokenRange(
        startPoint,
        endPoint,
        sameDay: sameDay,
        sameZone: sameZone,
        shape: shape,
        words: words,
        formatZone: formatZone,
      ),
    );
  }

  static ProgrammeScheduleEndpoint _endpoint(
    EventScheduleTime schedule,
    tz.Location? zone,
    DateTime displayValue,
    DateTime? otherValue,
    String locale,
    DateTime now,
    bool use24HourFormat,
    ProgrammeTimeFormatter formatTime,
    Duration Function(int millisecondsSinceEpoch)? deviceOffsetAt,
  ) {
    final yearInZone =
        zone == null ? now.toLocal().year : tz.TZDateTime.from(now, zone).year;
    final crossingYears =
        otherValue != null && otherValue.year != displayValue.year;
    final yearShown = displayValue.year != yearInZone || crossingYears;
    final dateLabel = yearShown
        ? KubusDateFormat.dMMMy(locale).format(displayValue)
        : KubusDateFormat.dMMM(locale).format(displayValue);
    final numericDay = DateFormat.d(locale).format(displayValue);
    final numericDayLabel = locale.toLowerCase().startsWith('sl')
        ? (numericDay.endsWith('.') ? numericDay : '$numericDay.')
        : numericDay;
    var zoneName = zone?.name;
    if (zone != null && schedule.hasTime) {
      final instant = schedule.resolve(zone);
      if (instant != null) {
        final eventOffset = tz.TZDateTime.from(instant, zone).timeZoneOffset;
        final deviceOffset = deviceOffsetAt?.call(
              instant.millisecondsSinceEpoch,
            ) ??
            deviceOffsetAtForTesting?.call(instant.millisecondsSinceEpoch) ??
            DateTime.fromMillisecondsSinceEpoch(
              instant.millisecondsSinceEpoch,
            ).timeZoneOffset;
        if (eventOffset == deviceOffset) zoneName = null;
      }
    }

    return ProgrammeScheduleEndpoint(
      displayValue: displayValue,
      hasTime: schedule.hasTime,
      isInstant: schedule.isInstant,
      zoneName: zoneName,
      weekdayLabel: DateFormat.E(locale).format(displayValue),
      numericDayLabel: numericDayLabel,
      monthLabel: DateFormat.MMMM(locale).format(displayValue),
      yearShown: yearShown,
      yearFar: displayValue.year != yearInZone &&
          displayValue.year != yearInZone + 1,
      dateLabel: dateLabel,
      spokenDateLabel: KubusDateFormat.range(
        displayValue,
        displayValue,
        locale: locale,
      )!,
      timeLabel: schedule.hasTime
          ? formatTime(displayValue, use24HourFormat: use24HourFormat)
          : null,
    );
  }

  static String? _spokenRange(
    ProgrammeScheduleEndpoint? start,
    ProgrammeScheduleEndpoint? end, {
    required bool sameDay,
    required bool sameZone,
    required ProgrammeScheduleShape shape,
    required ProgrammeRangeWords words,
    required ProgrammeZoneFormatter formatZone,
  }) {
    if (start == null && end == null) return null;

    String endpointText(
      ProgrammeScheduleEndpoint point, {
      bool includeZone = true,
    }) {
      var text = point.hasTime
          ? '${point.spokenDateLabel}, ${point.timeLabel}'
          : point.spokenDateLabel;
      if (includeZone && point.hasTime && point.zoneName != null) {
        text = '$text ${formatZone(point.zoneName!)}';
      }
      return text;
    }

    late String value;
    if (start != null && end != null && sameDay && sameZone) {
      final date = start.spokenDateLabel;
      if (start.hasTime && end.hasTime) {
        value = '$date, ${start.timeLabel}\u2013${end.timeLabel}';
      } else if (start.hasTime) {
        value = '$date, ${start.timeLabel}';
      } else if (end.hasTime) {
        value = '$date, ${words.untilTime(end.timeLabel!)}';
      } else {
        value = date;
      }
      final zone = start.zoneName ?? end.zoneName;
      if ((start.hasTime || end.hasTime) && zone != null) {
        value = '$value ${formatZone(zone)}';
      }
    } else if (start != null && end != null) {
      final sharedZone = start.hasTime &&
              end.hasTime &&
              start.zoneName != null &&
              start.zoneName == end.zoneName
          ? start.zoneName
          : null;
      value = sharedZone == null
          ? '${endpointText(start)} \u2013 ${endpointText(end)}'
          : '${endpointText(start, includeZone: false)} \u2013 '
              '${endpointText(end, includeZone: false)} '
              '${formatZone(sharedZone)}';
    } else {
      value = endpointText(start ?? end!);
      if (shape == ProgrammeScheduleShape.from) value = words.fromDay(value);
      if (shape == ProgrammeScheduleShape.until) value = words.untilDay(value);
    }
    return value;
  }

  static bool _isContradictory(
    EventScheduleTime start,
    EventScheduleTime end,
    tz.Location? startZone,
    tz.Location? endZone,
  ) {
    if (start.hasTime && end.hasTime) {
      final startInstant = _comparableInstant(start, startZone);
      final endInstant = _comparableInstant(end, endZone);
      if (startInstant != null && endInstant != null) {
        return endInstant.isBefore(startInstant);
      }
    }
    // A moment against a clock time whose place is unknown: the order is wrong
    // only when it is wrong in every time zone, whatever the device says.
    if (start.isInstant && !end.isInstant && endZone == null) {
      return _latestMoment(end).isBefore(start.value.toUtc());
    }
    if (end.isInstant && !start.isInstant && startZone == null) {
      return end.value.toUtc().isBefore(
            start.value.subtract(_earliestZoneAheadOfUtc),
          );
    }
    // Days on two calendars are compared as the stretches of time they are:
    // 7 June in one place can still be running when 8 June begins in another.
    if (startZone != null && endZone != null) {
      final first = start.hasTime
          ? _comparableInstant(start, startZone)
          : _midnight(start.forDisplay(startZone), startZone);
      final last = end.hasTime
          ? _comparableInstant(end, endZone)
          : _midnight(end.forDisplay(endZone), endZone, daysLater: 1);
      if (first != null && last != null) return !last.isAfter(first);
    }
    final startDisplay = start.forDisplay(startZone ?? endZone);
    final endDisplay = end.forDisplay(endZone ?? startZone);
    final days = _compareCivil(startDisplay, endDisplay, includeTime: false);
    if (days != 0) return days > 0;
    return start.hasTime &&
        end.hasTime &&
        _compareCivil(startDisplay, endDisplay, includeTime: true) > 0;
  }

  static DateTime _midnight(
    DateTime day,
    tz.Location zone, {
    int daysLater = 0,
  }) =>
      tz.TZDateTime(zone, day.year, day.month, day.day + daysLater).toUtc();

  static DateTime? _comparableInstant(
    EventScheduleTime value,
    tz.Location? zone,
  ) {
    if (value.isInstant) return value.value.toUtc();
    if (zone == null) return null;
    return value.resolve(zone)?.toUtc();
  }

  /// A moment beside a clock time or day whose place is unknown: the two share
  /// no calendar, so nothing about a common day or zone can be said.
  static bool _placeUnknownBesideMoment(
    EventScheduleTime start,
    EventScheduleTime end,
    tz.Location? startZone,
    tz.Location? endZone,
  ) =>
      (start.isInstant && !end.isInstant && endZone == null) ||
      (end.isInstant && !start.isInstant && startZone == null);

  /// Whether the end has passed. An end whose place on earth is unknown counts
  /// as past only once it is past in every time zone, whatever the device says.
  static bool _hasStarted(
    EventScheduleTime start,
    tz.Location? zone,
    DateTime displayValue,
    DateTime now,
  ) {
    if (start.hasTime) {
      final instant = _comparableInstant(start, zone);
      if (instant != null) return !now.toUtc().isBefore(instant);
    }
    // Without a zone the reader's own clock and day decide.
    return _compareCivil(
          displayValue,
          zone == null ? now.toLocal() : tz.TZDateTime.from(now, zone),
          includeTime: start.hasTime,
        ) <=
        0;
  }

  static bool _hasEnded(
    EventScheduleTime end,
    tz.Location? zone,
    DateTime displayValue,
    DateTime now,
  ) {
    if (end.hasTime) {
      final instant = _comparableInstant(end, zone);
      if (instant != null) return now.toUtc().isAfter(instant);
    } else if (zone != null) {
      return _compareCivil(
            displayValue,
            tz.TZDateTime.from(now, zone),
            includeTime: false,
          ) <
          0;
    }
    return now.toUtc().isAfter(_latestMoment(end));
  }

  /// The last moment on earth at which a clock time or day without a zone ends.
  static DateTime _latestMoment(EventScheduleTime end) =>
      (end.hasTime ? end.value : end.value.add(const Duration(days: 1))).add(
        _latestZoneBehindUtc,
      );

  /// UTC−12, where every civil day ends last.
  static const _latestZoneBehindUtc = Duration(hours: 12);

  /// UTC+14, where every civil day begins first.
  static const _earliestZoneAheadOfUtc = Duration(hours: 14);

  static bool _sameCivilDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  static int _compareCivil(
    DateTime first,
    DateTime second, {
    required bool includeTime,
  }) {
    final a = DateTime.utc(
      first.year,
      first.month,
      first.day,
      includeTime ? first.hour : 0,
      includeTime ? first.minute : 0,
      includeTime ? first.second : 0,
      includeTime ? first.millisecond : 0,
      includeTime ? first.microsecond : 0,
    );
    final b = DateTime.utc(
      second.year,
      second.month,
      second.day,
      includeTime ? second.hour : 0,
      includeTime ? second.minute : 0,
      includeTime ? second.second : 0,
      includeTime ? second.millisecond : 0,
      includeTime ? second.microsecond : 0,
    );
    return a.compareTo(b);
  }

  static bool _isCancelled(String? status) {
    final normalized = (status ?? '').trim().toLowerCase();
    return normalized == 'cancelled' || normalized == 'canceled';
  }
}
