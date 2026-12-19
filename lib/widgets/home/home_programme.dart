import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';

import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;
import '../../models/event.dart';
import '../../utils/home_day_clock.dart';
import 'home_parts.dart';
import '../../utils/kubus_color_roles.dart';

enum HomeGroup { week, opening, closing, now, past }

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

bool homeScheduled(KubusEvent event) =>
    event.isPublished &&
    event.title.trim().isNotEmpty &&
    (event.scheduleStatus ?? 'scheduled') == 'scheduled' &&
    event.startSchedule != null;

/// Keeps a published event whose configured IANA zone is unavailable on its
/// stated wall date. This is intentionally not converted through UTC or the
/// viewer's zone; a canonical city/country resolver is absent in this checkout.
DateTime homeScheduleDate(KubusEvent event, EventScheduleTime schedule,
    {bool end = false}) {
  final zone = event.scheduleLocation;
  if (zone != null) return schedule.forDisplay(zone);
  final raw = end ? event.endsAtRaw : event.startsAtRaw;
  final match = RegExp(
    r'^([+-]?\d{4,6})-?(\d{2})-?(\d{2})(?:[Tt ](\d{2})(?::?(\d{2}))?(?::?(\d{2})(?:[.,](\d+))?)?)?',
  ).firstMatch(raw ?? '');
  if (match != null) {
    return DateTime.utc(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
      int.parse(match[4] ?? '0'),
      int.parse(match[5] ?? '0'),
      int.parse(match[6] ?? '0'),
      int.tryParse((match[7] ?? '').padRight(3, '0').substring(0, 3)) ?? 0,
    );
  }
  final value = schedule.value;
  return DateTime.utc(value.year, value.month, value.day, value.hour,
      value.minute, value.second, value.millisecond);
}

DateTime _homeScheduleEndDate(
  KubusEvent event,
  EventScheduleTime startSchedule,
  EventScheduleTime? endSchedule,
) {
  final start = _day(homeScheduleDate(event, startSchedule));
  if (endSchedule == null) return start;
  final end = homeScheduleDate(event, endSchedule, end: true);
  var endDate = _day(end);
  if (endDate.isAfter(start) &&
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
  // Without a resolved event zone, compare the stated wall date with the
  // viewer's local calendar date. This date-only path never implies On now.
  if (zone == null) {
    final today = _day(instant.toLocal());
    final statedStart = _day(homeScheduleDate(event, start));
    final statedEnd = _homeScheduleEndDate(event, start, event.endSchedule);
    if (statedEnd.isBefore(today)) {
      if (statedEnd == today.subtract(const Duration(days: 1))) return {};
      return {HomeGroup.past};
    }
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final sunday = monday.add(const Duration(days: 6));
    if (statedStart.isAfter(sunday)) return {};
    return {
      HomeGroup.week,
      if (statedEnd.isAfter(statedStart)) ...[
        if (!statedStart.isBefore(monday)) HomeGroup.opening,
        if (!statedEnd.isAfter(sunday)) HomeGroup.closing,
      ],
    };
  }
  final today = _day(tz.TZDateTime.from(instant, zone));
  final monday = today.subtract(Duration(days: today.weekday - 1));
  final sunday = monday.add(const Duration(days: 6));
  final s = _day(homeScheduleDate(event, start));
  final e = _homeScheduleEndDate(event, start, event.endSchedule);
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

bool _eventIncludesInstant(
    KubusEvent event, DateTime instant, tz.Location zone) {
  final startSchedule = event.startSchedule;
  final endSchedule = event.endSchedule;
  if (startSchedule == null || endSchedule == null) return false;
  final start = event.startInstant ?? startSchedule.resolve(zone);
  var end = event.endInstant ?? endSchedule.resolve(zone);
  if (start == null || end == null) return false;

  // A date-only event ending on its start date covers that local calendar day.
  // For a later end date, midnight remains the exclusive boundary.
  if (!endSchedule.hasTime &&
      _day(homeScheduleDate(event, endSchedule, end: true)) ==
          _day(homeScheduleDate(event, startSchedule))) {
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
/// event to a different day in the programme.
List<KubusEvent> homeEventsFor(
    Iterable<KubusEvent> events, HomeGroup group, DateTime now) {
  final rows = <({KubusEvent event, bool ongoing, DateTime key})>[];
  for (final event in events) {
    if (!homeEventGroups(event, now).contains(group)) continue;
    final zone = event.scheduleLocation;
    final today =
        _day(zone == null ? now.toLocal() : tz.TZDateTime.from(now, zone));
    final start = homeScheduleDate(event, event.startSchedule!);
    final endSchedule = event.endSchedule;
    final end = endSchedule == null
        ? start
        : homeScheduleDate(event, endSchedule, end: true);
    final ongoing = zone != null &&
        group == HomeGroup.week &&
        _day(start).isBefore(today.subtract(Duration(days: today.weekday - 1)));
    final byEnd = ongoing ||
        group == HomeGroup.closing ||
        group == HomeGroup.now ||
        group == HomeGroup.past;
    final date = byEnd && !_day(end).isBefore(_day(start)) ? end : start;
    final key = _day(date).add(
        Duration(hours: date.hour, minutes: date.minute, seconds: date.second));
    rows.add((event: event, ongoing: ongoing, key: key));
  }
  rows.sort((a, b) {
    if (a.ongoing != b.ongoing) return a.ongoing ? 1 : -1;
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
      {super.key, this.now, this.more, this.save, this.hasMore = false});
  final Widget Function(KubusEvent)? save;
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
    final type = KubusFamilyType.of(context);
    final now = widget.now ?? DateTime.now();
    final matches = homeEventsFor(widget.events, HomeGroup.values[tab], now);
    final visible = matches.take(all ? matches.length : 6).toList();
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
          for (final indexed in visible.indexed)
            Builder(
                key: ValueKey<String>(
                    'programme:${indexed.$2.id.trim().isEmpty ? 'row-${indexed.$1}' : indexed.$2.id}'),
                builder: (_) {
                  final event = indexed.$2;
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
                      ? _day(date).subtract(const Duration(days: 1))
                      : _day(date);
                  final detail = [
                    event.venue?.name ?? event.locationName ?? event.city,
                    if (clock.hasTime && !midnight)
                      DateFormat.Hm(l.localeName).format(date)
                  ].whereType<String>().join(' · ');
                  final stacked =
                      MediaQuery.textScalerOf(context).scale(17) > 22;
                  return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child: KubusPressable(
                                label: [
                                  event.title,
                                  DateFormat.yMMMd(l.localeName).format(day),
                                  detail
                                ].join(', '),
                                onPressed: () => widget.open(event),
                                child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(minHeight: 76),
                                    child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (!stacked) ...[
                                            SizedBox(
                                                width: MediaQuery.textScalerOf(
                                                        context)
                                                    .scale(KubusSpace.s55),
                                                child: Column(children: [
                                                  Text(weekday,
                                                      style: type.smallStrong),
                                                  Text(day.day.toString(),
                                                      style: type.numeral)
                                                ])),
                                            const SizedBox(
                                                width: KubusSpace.s13)
                                          ],
                                          Expanded(
                                              child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                if (stacked)
                                                  Text(
                                                      [weekday, day.day]
                                                          .join(' '),
                                                      style: type.smallStrong),
                                                Text(event.title,
                                                    style: type.rowTitle),
                                                Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      if (detail
                                                          .isNotEmpty) ...[
                                                        Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .only(
                                                                    top: KubusSpace
                                                                        .s8),
                                                            child: ColoredBox(
                                                                color: KubusColorRoles.of(
                                                                        context)
                                                                    .statCoral,
                                                                child: const SizedBox
                                                                    .square(
                                                                    dimension:
                                                                        13))),
                                                        const SizedBox(
                                                            width:
                                                                KubusSpace.s8)
                                                      ],
                                                      Expanded(
                                                          child: Text(detail,
                                                              style:
                                                                  type.small))
                                                    ])
                                              ])),
                                          const SizedBox(width: KubusSpace.s13),
                                          if (widget.save == null)
                                            const KubusIcon(KubusGlyph.chevron,
                                                size: 16, quarterTurns: 3)
                                        ])))),
                        if (widget.save != null) widget.save!(event)
                      ]);
                })
        ]),
      if (matches.length > 6 || widget.more != null)
        HomeLink(
            all
                ? l.commonClose
                : tab == 0 && matches.length > 6
                    ? l.homeBoardAllWeek(matches.length)
                    : l.mapFilterAll,
            matches.length > 6
                ? () => setState(() => all = !all)
                : widget.more!),
      if (widget.hasMore && widget.more != null)
        HomeLink(l.mapFilterAll, widget.more!)
    ]);
  }
}
