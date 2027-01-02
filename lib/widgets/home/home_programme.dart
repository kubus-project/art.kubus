import 'package:flutter/material.dart';
import '../../features/map/nearby/public_programme_flags.dart'
    show kProgrammeEventAssumedDuration;
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';

import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;
import '../../models/event.dart';
import '../../models/programme_flags.dart';
import '../../utils/home_day_clock.dart';
import '../../utils/programme_schedule.dart';
import 'home_parts.dart';
import '../../utils/kubus_date_format.dart';

enum HomeGroup { week, opening, closing, now, past }

bool homeScheduled(KubusEvent event) =>
    event.isPublished &&
    event.id.trim().isNotEmpty &&
    event.title.trim().isNotEmpty &&
    (event.scheduleStatus ?? 'scheduled') == 'scheduled' &&
    event.startSchedule != null;

/// [EventScheduleTime.wall] for one end of [event]'s schedule.
DateTime homeScheduleDate(KubusEvent event, EventScheduleTime schedule,
        {bool end = false}) =>
    EventScheduleTime.shown(
        schedule, end ? event.endsAtRaw : event.startsAtRaw, event.timeZone)!;

/// The day it is for the reader of an event that names no zone.
DateTime _readerDay(DateTime instant) =>
    civilDay(EventScheduleTime.wall(instant.toUtc())!);

DateTime _homeScheduleEndDate(
  KubusEvent event,
  EventScheduleTime startSchedule,
  EventScheduleTime? endSchedule,
) {
  final start = civilDay(homeScheduleDate(event, startSchedule));
  if (endSchedule == null) return start;
  final end = homeScheduleDate(event, endSchedule, end: true);
  var endDate = civilDay(end);
  if (endSchedule.hasTime &&
      endDate.isAfter(start) &&
      end.hour == 0 &&
      end.minute == 0 &&
      end.second == 0 &&
      end.millisecond == 0 &&
      end.microsecond == 0) {
    endDate = endDate.subtract(const Duration(days: 1));
  }
  return endDate.isBefore(start) ? start : endDate;
}

/// Local calendar dates, never elapsed 24-hour periods across a DST boundary.
Set<HomeGroup> homeEventGroups(KubusEvent event, DateTime instant) {
  final zone = event.scheduleLocation;
  final start = event.startSchedule;
  if (!homeScheduled(event) || start == null) return {};
  // R70: an event without an end is over three hours after its start. The
  // assumed end only decides the group; it is never shown.
  final withoutEnd = event.endSchedule == null && event.startsAtHasTime;
  final startInstant = withoutEnd ? event.startInstant : null;
  // A stated clock time in a zone nobody can resolve: the wall clock decides.
  final floatingWallStart = withoutEnd && startInstant == null && zone == null
      ? homeScheduleDate(event, start)
      : null;
  final startAt = startInstant ?? floatingWallStart;
  final localNow = instant.toLocal();
  final comparisonNow = floatingWallStart == null
      ? instant.toUtc()
      : DateTime.utc(
          localNow.year,
          localNow.month,
          localNow.day,
          localNow.hour,
          localNow.minute,
          localNow.second,
          localNow.millisecond,
          localNow.microsecond,
        );
  final over = startAt != null &&
      !comparisonNow.isBefore(startAt.add(kProgrammeEventAssumedDuration));
  // Without a resolved event zone, compare the stated wall date with the
  // viewer's local calendar date.
  if (zone == null) {
    final today = _readerDay(instant);
    final statedStart = civilDay(homeScheduleDate(event, start));
    final statedEnd = _homeScheduleEndDate(event, start, event.endSchedule);
    if (over) {
      return {if (statedStart == today) HomeGroup.week, HomeGroup.past};
    }
    if (startInstant != null && !comparisonNow.isBefore(startInstant)) {
      return {HomeGroup.week, HomeGroup.now};
    }
    if (statedEnd.isBefore(today)) {
      if (statedEnd == today.subtract(const Duration(days: 1))) return {};
      return {HomeGroup.past};
    }
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final sunday = monday.add(const Duration(days: 6));
    if (statedStart.isAfter(sunday)) return {};
    return {
      HomeGroup.week,
      if (homeEventIncludesInstant(event, instant)) HomeGroup.now,
      if (statedEnd.isAfter(statedStart)) ...[
        if (!statedStart.isBefore(monday)) HomeGroup.opening,
        if (!statedEnd.isAfter(sunday)) HomeGroup.closing,
      ],
    };
  }
  final today = civilDay(tz.TZDateTime.from(instant, zone));
  final monday = today.subtract(Duration(days: today.weekday - 1));
  final sunday = monday.add(const Duration(days: 6));
  final s = civilDay(homeScheduleDate(event, start));
  final e = _homeScheduleEndDate(event, start, event.endSchedule);
  // As on the server, one that ran today stays in this week beside Past.
  if (over) return {if (s == today) HomeGroup.week, HomeGroup.past};
  // Still running, also over midnight.
  if (startAt != null && !comparisonNow.isBefore(startAt)) {
    return {HomeGroup.week, HomeGroup.now};
  }
  if (e.isBefore(today)) return {HomeGroup.past};
  if (s.isAfter(sunday)) return {};
  final onNow = _eventIncludesInstant(event, instant, zone);
  return {
    HomeGroup.week,
    if (onNow) HomeGroup.now,
    if (e.isAfter(s)) ...[
      if (!s.isBefore(monday)) HomeGroup.opening,
      if (!e.isAfter(sunday)) HomeGroup.closing,
    ]
  };
}

/// Whether [event] includes [instant], using the same schedule rules as the
/// home programme for events with and without a named time zone.
bool homeEventIncludesInstant(KubusEvent event, DateTime instant) {
  final zone = event.scheduleLocation;
  if (zone != null) return _eventIncludesInstant(event, instant, zone);

  final startSchedule = event.startSchedule;
  final startWall = event.startWall;
  if (startSchedule == null || startWall == null) return false;
  final today = _localDay(instant.toLocal());
  final startDay = _localDay(startWall);
  if (today.isBefore(startDay)) return false;
  // A clock time in no known zone is not an instant: the reader's own clock is
  // held against the clock the event states.
  final knownStart = event.startInstant;
  final start = knownStart ?? _localClock(startWall);
  final now = knownStart == null ? instant.toLocal() : instant.toUtc();

  final endSchedule = event.endSchedule;
  final endWall = event.endWall;
  if (endSchedule == null || endWall == null) {
    if (!startSchedule.hasTime) return today.isAtSameMomentAs(startDay);
    return !now.isBefore(start) &&
        now.isBefore(start.add(kProgrammeEventAssumedDuration));
  }
  if (startSchedule.hasTime && now.isBefore(start)) return false;

  final endDay = _localDay(endWall);
  if (today.isAfter(endDay)) return false;
  if (endSchedule.hasTime && today.isAtSameMomentAs(endDay)) {
    return instant.toLocal().isBefore(_localClock(endWall));
  }
  return true;
}

DateTime _localDay(DateTime value) =>
    DateTime(value.year, value.month, value.day);

DateTime _localClock(DateTime wall) => DateTime(
    wall.year, wall.month, wall.day, wall.hour, wall.minute, wall.second);

bool _eventIncludesInstant(
    KubusEvent event, DateTime instant, tz.Location zone) {
  final startSchedule = event.startSchedule;
  final endSchedule = event.endSchedule;
  if (startSchedule == null) return false;
  final start = event.startInstant ?? startSchedule.resolve(zone);
  if (endSchedule == null) {
    if (start == null) return false;
    final at = instant.toUtc();
    if (!startSchedule.hasTime) {
      final today = civilDay(tz.TZDateTime.from(at, zone));
      final startDay = civilDay(homeScheduleDate(event, startSchedule));
      return today == startDay;
    }
    return !at.isBefore(start) &&
        at.isBefore(start.add(kProgrammeEventAssumedDuration));
  }
  var end = event.endInstant ?? endSchedule.resolve(zone);
  if (start == null || end == null) return false;

  // A date-only end includes its whole stated civil day.
  if (!endSchedule.hasTime) {
    end = EventScheduleTime.civil(
            endSchedule.value.add(const Duration(days: 1)),
            hour: 0,
            minute: 0)
        .resolve(zone);
    if (end == null) return false;
  }
  final at = instant.toUtc();
  return !at.isBefore(start) && at.isBefore(end);
}

/// Sort by local wall time, so travel between time zones cannot move an
/// event to a different day in the programme. In this week, what runs since
/// before it comes after its own days, and what is over comes last.
List<KubusEvent> homeEventsFor(
    Iterable<KubusEvent> events, HomeGroup group, DateTime now) {
  final rows = <({KubusEvent event, int rank, DateTime key})>[];
  for (final event in events) {
    if (!homeEventGroups(event, now).contains(group)) continue;
    final zone = event.scheduleLocation;
    final today = zone == null
        ? _readerDay(now)
        : civilDay(tz.TZDateTime.from(now, zone));
    final start = homeScheduleDate(event, event.startSchedule!);
    final endSchedule = event.endSchedule;
    final end = endSchedule == null
        ? start
        : homeScheduleDate(event, endSchedule, end: true);
    final ongoing = zone != null &&
        group == HomeGroup.week &&
        civilDay(start)
            .isBefore(today.subtract(Duration(days: today.weekday - 1)));
    final byEnd = ongoing ||
        group == HomeGroup.closing ||
        group == HomeGroup.now ||
        group == HomeGroup.past;
    final date =
        byEnd && !civilDay(end).isBefore(civilDay(start)) ? end : start;
    final key = civilDay(date).add(
        Duration(hours: date.hour, minutes: date.minute, seconds: date.second));
    final over = group == HomeGroup.week &&
        ProgrammeScheduleProjection.eventHasEnded(event, now: now);
    rows.add((event: event, rank: over ? 2 : (ongoing ? 1 : 0), key: key));
  }
  rows.sort((a, b) {
    if (a.rank != b.rank) return a.rank.compareTo(b.rank);
    final byTime = group == HomeGroup.past
        ? b.key.compareTo(a.key)
        : a.key.compareTo(b.key);
    if (byTime != 0) return byTime;
    final byName = a.event.title.compareTo(b.event.title);
    return byName != 0 ? byName : a.event.id.compareTo(b.event.id);
  });
  return [for (final row in rows) row.event];
}

class HomeProgramme extends StatefulWidget {
  const HomeProgramme(this.events, this.open,
      {super.key,
      this.now,
      this.more,
      this.save,
      this.hasMore = false,
      this.elsewhere = const <String>{}});
  final Widget Function(KubusEvent)? save;

  /// Events the page shows in another place too. They stand here only where
  /// the choice would otherwise say that there are none.
  final Set<String> elsewhere;
  final List<KubusEvent> events;
  final ValueChanged<KubusEvent> open;
  final DateTime? now;
  final VoidCallback? more;
  final bool hasMore;
  @override
  State<HomeProgramme> createState() => _HomeProgrammeState();
}

class _HomeProgrammeState extends State<HomeProgramme> {
  int tab = 0;
  bool all = false;
  HomeDayClock? _dayClock;

  @override
  void initState() {
    super.initState();
    _bindDayClock();
  }

  void _bindDayClock() {
    _dayClock?.removeListener(_onDayChanged);
    _dayClock?.dispose();
    _dayClock = widget.now == null
        ? HomeDayClock(eventZones: _eventZones(widget.events))
        : null;
    _dayClock?.addListener(_onDayChanged);
  }

  Set<tz.Location> _eventZones(Iterable<KubusEvent> events) => {
        for (final event in events)
          if (event.scheduleLocation case final zone?) zone,
      };

  void _onDayChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant HomeProgramme oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.now != widget.now) {
      _bindDayClock();
    } else {
      _dayClock?.updateEventZones(_eventZones(widget.events));
    }
  }

  @override
  void dispose() {
    _dayClock?.removeListener(_onDayChanged);
    _dayClock?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final now = widget.now ?? DateTime.now();
    final chosen = homeEventsFor(widget.events, HomeGroup.values[tab], now);
    final first = chosen
        .where((event) => !widget.elsewhere.contains(event.id))
        .toList(growable: false);
    final matches = first.isEmpty ? chosen : first;
    final wide = KubusGrid.of(context).isDesktop;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      HomeChoices(
          [
            l.homeBoardWeek,
            l.eventRelationTypeOpening,
            l.homeBoardClosing,
            l.homeBoardNow,
            l.homeBoardPast
          ],
          tab,
          (i) => setState(() {
                tab = i;
                all = false;
              })),
      const SizedBox(height: KubusSpace.s34),
      if (matches.isEmpty)
        HomeMessage(l.homeBoardNoEvents)
      else
        HomeGrid(count: wide ? 2 : 1, minimum: 255, gap: KubusSpace.s21, [
          for (final event in matches.take(all ? matches.length : 6))
            Builder(
                key: ValueKey<String>('programme:${event.id}'),
                builder: (_) {
                  final closing = tab == HomeGroup.closing.index;
                  final clock =
                      (closing ? event.endSchedule : event.startSchedule) ??
                          event.startSchedule!;
                  final date = homeScheduleDate(event, clock,
                      end: closing && event.endSchedule != null);
                  final weekday = closing
                      ? l.homeBoardLastDay
                      : DateFormat.E(l.localeName).format(date);
                  final midnight = closing &&
                      date.hour == 0 &&
                      date.minute == 0 &&
                      date.second == 0 &&
                      date.millisecond == 0 &&
                      date.microsecond == 0;
                  final day = midnight
                      ? civilDay(date).subtract(const Duration(days: 1))
                      : civilDay(date);
                  final detail = [
                    event.venue?.name ?? event.locationName ?? event.city,
                    if (clock.hasTime && !midnight)
                      KubusDateFormat.wallClock(context, date)
                  ].whereType<String>().join(' · ');
                  return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: HomeRow.programme(
                            HomeEntry(
                              event.title,
                              () => widget.open(event),
                              id: event.id,
                              detail: [
                                KubusDateFormat.dMMMy(l.localeName).format(day),
                                detail,
                              ].join(', '),
                            ),
                            programme: (
                              caption: weekday,
                              day: KubusDateFormat.dayNumber(day, l.localeName),
                              year: null,
                              line: KubusDateFormat.eDMMM(l.localeName)
                                  .format(day),
                              detail: detail,
                            ),
                            arrow: widget.save == null,
                          ),
                        ),
                        if (widget.save != null) widget.save!(event)
                      ]);
                })
        ]),
      if (matches.length > 6)
        HomeLink(
            all
                ? l.commonClose
                : tab == 0 && matches.length > 6
                    ? l.homeBoardAllWeek(matches.length)
                    : l.mapFilterAll,
            () => setState(() => all = !all),
            start: true),
      if (widget.more != null)
        HomeLink(l.homeBoardOnMap, widget.more!, start: true)
    ]);
  }
}
