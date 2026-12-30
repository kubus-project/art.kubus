import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../features/map/nearby/public_programme_flags.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/event.dart';
import '../../../models/public_venue_projection.dart';
import '../../../providers/events_provider.dart';
import '../../../services/backend_api_service.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../../utils/kubus_entity_semantics.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/programme_clock.dart';
import '../../../utils/programme_schedule.dart';
import '../../../widgets/common/kubus_square_title.dart';
import '../../../widgets/detail/record_columns.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_ink_numeral.dart';
import '../../../widgets/common/programme_cover_fallback.dart';
import '../../../widgets/common/programme_load_failure.dart';
import '../../../widgets/common/programme_relation_row.dart';
import '../../../widgets/common/programme_source_credit.dart';
import '../../../widgets/institution/venue_opening.dart';
import '../../../widgets/inline_loading.dart';
import '../../../utils/kubus_date_format.dart';

/// The venue's programme: what is on now, and what is coming up. Shows come
/// from the public venue read, events from the venue's paged list; a part with
/// nothing to say takes no room, and a failed read says so once.
class VenueProgramme extends StatefulWidget {
  const VenueProgramme({
    super.key,
    required this.institutionId,
    this.venueName,
    this.shows = true,
    this.events = true,
  });

  final String institutionId;

  /// The page's own name: a row does not repeat it.
  final String? venueName;
  final bool shows;
  final bool events;

  @override
  State<VenueProgramme> createState() => _VenueProgrammeState();
}

class _VenueProgrammeState extends State<VenueProgramme> {
  List<PublicVenueItemProjection> _shows = const [];
  bool _showsFailed = false;
  bool _showsLoading = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _loadShows();
    _loadEvents();
  }

  @override
  void didUpdateWidget(VenueProgramme oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.institutionId == oldWidget.institutionId) return;
    _shows = const [];
    _showsFailed = false;
    _loadShows();
    _loadEvents();
  }

  void _loadShows() {
    if (!widget.shows) return;
    final revision = ++_revision;
    final id = widget.institutionId;
    _showsLoading = true;
    _showsFailed = false;
    unawaited(() async {
      try {
        final venue = await BackendApiService()
            .getPublicVenueProjection(id, throwOnFailure: true);
        if (!mounted || revision != _revision) return;
        setState(() {
          _showsLoading = false;
          _shows = venue == null || venue.institutionId != id
              ? const []
              : venue.items;
        });
      } catch (_) {
        if (!mounted || revision != _revision) return;
        setState(() {
          _showsLoading = false;
          _showsFailed = true;
        });
      }
    }());
  }

  void _loadEvents() {
    if (!widget.events) return;
    final id = widget.institutionId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.institutionId == id) {
        context.read<EventsProvider>().loadInstitutionProgramme(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final institutionId = widget.institutionId;
    final provider = widget.events ? context.watch<EventsProvider>() : null;
    final programme = provider?.institutionProgramme(institutionId);
    if (provider != null && programme == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            widget.institutionId == institutionId &&
            identical(context.read<EventsProvider>(), provider) &&
            provider.institutionProgramme(institutionId) == null) {
          provider.loadInstitutionProgramme(institutionId);
        }
      });
    }
    final state = programme?.state;
    final eventsShown =
        provider != null && state != ProgrammeLoadState.unavailable;
    final events = eventsShown
        ? programme?.events ?? const <KubusEvent>[]
        : const <KubusEvent>[];
    final now = DateTime.now();
    final listed = _shows.where((item) => _isListed(item, now)).toList();
    final onNow = listed.where((item) => _hasOpened(item, now)).toList();
    final later = listed.where((item) => !_hasOpened(item, now)).toList();
    final l10n = AppLocalizations.of(context)!;
    final eventsFailed = eventsShown && state == ProgrammeLoadState.failed;
    final failed = _showsFailed || eventsFailed;
    final failureMessage = _showsFailed && eventsFailed
        ? l10n.venueProgrammeBothDidNotLoad
        : _showsFailed
            ? l10n.venueProgrammeExhibitionsDidNotLoad
            : l10n.venueProgrammeEventsDidNotLoad;
    final loading = _showsLoading ||
        eventsShown &&
            (programme == null || state == ProgrammeLoadState.loading);
    final nextOffset = eventsShown ? programme?.nextOffset : null;
    final more = nextOffset != null &&
        state != ProgrammeLoadState.loading &&
        !eventsFailed;
    final liveEvents = <KubusEvent>[];
    final nextEvents = <KubusEvent>[];
    for (final event in events) {
      final on = _eventIsOn(event, now);
      if (on != null) (on ? liveEvents : nextEvents).add(event);
    }
    final current = [
      for (final show in onNow)
        _showRow(context, show, showKind: liveEvents.isNotEmpty),
      for (final event in liveEvents)
        _eventRow(context, event, showKind: onNow.isNotEmpty, onNow: true),
    ];
    final coming = [
      for (final show in later)
        _showRow(context, show, showKind: nextEvents.isNotEmpty),
      for (final event in nextEvents)
        _eventRow(context, event, showKind: later.isNotEmpty),
      if (more)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            style: _textEdge(context),
            onPressed: () => provider!
                .loadInstitutionProgramme(institutionId, offset: nextOffset),
            child: Text(l10n.savedItemsLoadMoreButton),
          ),
        ),
    ];
    if (current.isEmpty && coming.isEmpty && !failed && !loading) {
      return const SizedBox.shrink();
    }

    final record = RecordColumns.isRecordPage(context);
    // Beside the rows the word says what is coming; with something on now the
    // two headings stay with their rows.
    final soon = record && current.isEmpty && coming.isNotEmpty;
    final groups = <Widget>[
      if (current.isNotEmpty) _group(context, l10n.homeBoardNow, current),
      if (coming.isNotEmpty)
        _group(context, soon ? null : l10n.desktopCommunityComingUp, coming),
    ];

    void retry() {
      if (_showsFailed) setState(_loadShows);
      if (eventsFailed) {
        unawaited(provider.loadInstitutionProgramme(institutionId,
            offset: programme?.nextOffset ?? 0));
      }
    }

    return Padding(
      key: const ValueKey<String>('venue-programme'),
      padding: const EdgeInsets.only(top: KubusSpace.s55),
      child: RecordChapter(
          head: soon
              ? KubusSquareTitle(
                  title: l10n.recordSoonTitle,
                  headingLevel: 2,
                  slant: KubusSlant.falling,
                )
              : failed
                  ? KubusSquareTitle(
                      title: l10n.institutionNotionProgramme,
                      headingLevel: 2,
                    )
                  : const SizedBox.shrink(),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (groups.isNotEmpty)
                LayoutBuilder(builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(1);
                  final beside =
                      groups.length == 2 && constraints.maxWidth >= 720 * scale;
                  if (!beside) {
                    final rows = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < groups.length; i++) ...[
                          if (i > 0) const SizedBox(height: KubusSpace.s34),
                          groups[i],
                        ],
                      ],
                    );
                    // Rows of words keep a comfortable measure.
                    if (!record) return rows;
                    return ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: rows,
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: groups[0]),
                      const SizedBox(width: KubusSpace.s21),
                      Expanded(child: groups[1]),
                    ],
                  );
                }),
              if (loading) ...[
                const SizedBox(height: KubusSpace.s13),
                const InlineLoading(expand: false),
              ],
              if (failed)
                Semantics(
                  liveRegion: true,
                  child: ProgrammeLoadFailure(
                    message: failureMessage,
                    onRetry: retry,
                  ),
                ),
            ],
          )),
    );
  }

  Widget _group(BuildContext context, String? title, List<Widget> rows) {
    final type = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          Semantics(
            header: true,
            headingLevel: 2,
            child: Text(title, style: type.subheading),
          ),
          const SizedBox(height: KubusSpace.s13),
        ],
        for (final row in rows)
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: KubusFamilyColors.of(context).offset),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
              child: row,
            ),
          ),
      ],
    );
  }

  Widget _showRow(
    BuildContext context,
    PublicVenueItemProjection show, {
    bool showKind = false,
  }) {
    final dates = MaterialLocalizations.of(context);
    final start = show.startsOn ??
        EventScheduleTime.wall(show.startsAt, timeZone: show.timeZone)!;
    final end = show.endsOn ??
        EventScheduleTime.wall(show.endsAt, timeZone: show.timeZone);
    final range = [
      dates.formatShortDate(start),
      if (end != null && !DateUtils.isSameDay(start, end))
        dates.formatShortDate(end),
    ].join(' \u2013 ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProgrammeRelationRow(
          leading: SizedBox.square(
            dimension: ProgrammeRelationRow.leadingWidth,
            child: ProgrammeCoverFallback(
              kind: ProgrammeCoverKind.exhibition,
              recordId: show.id,
            ),
          ),
          title: show.title,
          kind: KubusEntityKind.exhibition,
          lines: [range],
          showKind: showKind,
          onOpen: () => CreatorShellNavigation.openExhibitionDetailWorkspace(
            context,
            exhibitionId: show.id,
            titleOverride: show.title,
          ),
        ),
        ProgrammeSourceCredit(credit: show.sourceAttribution),
      ],
    );
  }

  bool _isThisVenue(KubusEvent event, String name) =>
      event.venue?.id == widget.institutionId && name == event.venue?.name ||
      name.toLowerCase() == widget.venueName?.trim().toLowerCase();

  Widget _eventRow(
    BuildContext context,
    KubusEvent event, {
    bool showKind = false,
    bool onNow = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final localeName = Localizations.localeOf(context).toString();
    final type = KubusFamilyType.of(context);
    final material = MaterialLocalizations.of(context);
    final use24Hours = programmeUses24HourClock(
      isBrowser: kIsWeb,
      devicePreference: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final schedule = ProgrammeScheduleProjection.forEvent(
      event,
      locale: l10n.localeName,
      now: DateTime.now(),
      use24HourFormat: use24Hours,
      formatTime: (value, {required use24HourFormat}) =>
          material.formatTimeOfDay(
        TimeOfDay.fromDateTime(value),
        alwaysUse24HourFormat: use24HourFormat,
      ),
      words: ProgrammeRangeWords.of(l10n),
      formatZone: l10n.eventDetailScheduleTimeZone,
    );
    final start = schedule.start;
    final date = start?.displayValue;
    final time = start?.hasTime == true && !onNow ? start?.timeLabel : null;
    final named = [event.venue?.name, event.locationName]
        .map((name) => name?.trim() ?? '')
        .firstWhere((name) => name.isNotEmpty && !_isThisVenue(event, name),
            orElse: () => '');
    // R48.5: nothing is written for an ordinary future event.
    final status = event.scheduleStatus == 'scheduled'
        ? ''
        : l10n.eventScheduleStatus(event.scheduleStatus ?? '');
    // The day column shows the number and the month; the weekday belongs to
    // the hour.
    final weekday =
        date == null || onNow ? null : DateFormat.E(localeName).format(date);
    List<String> facts({required bool written}) {
      final at = [
        if (written && weekday != null) weekday,
        if (time != null) time,
      ].join(' ');
      return [
        if (showKind && named.isEmpty) l10n.mapMarkerSubjectTypeEvent,
        if (at.isNotEmpty || named.isNotEmpty)
          [if (at.isNotEmpty) at, if (named.isNotEmpty) named].join(' \u00b7 '),
        if (status.isNotEmpty) status,
      ];
    }

    final lines = facts(written: true);
    return ProgrammeRelationRow(
      key: ValueKey('institution-programme-event-${event.id}'),
      leading: date == null
          ? const KubusIcon(KubusGlyph.event)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KubusInkNumeral(
                  start!.numericDayLabel,
                  style: type.numeral.copyWith(
                    height: 1,
                    fontWeight: FontWeight.w200,
                  ),
                ),
                Text(DateFormat.MMM(localeName).format(date),
                    style: type.small),
              ],
            ),
      title: event.title,
      spokenDate: date == null
          ? null
          : '${DateFormat.E(localeName).format(date)} '
              '${KubusDateFormat.dMMM(localeName).format(date)}',
      kind: KubusEntityKind.event,
      lines: lines.isEmpty ? [l10n.mapMarkerSubjectTypeEvent] : lines,
      spokenLines: facts(written: false),
      showKind: showKind,
      onOpen: () => unawaited(
        CreatorShellNavigation.openEventDetailWorkspace(
          context,
          eventId: event.id,
          initialEvent: event,
          programmePresentation: true,
        ),
      ),
    );
  }
}

/// A text action whose words start where the page's text starts.
ButtonStyle _textEdge(BuildContext context) => TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(48, 48),
      alignment: AlignmentDirectional.centerStart,
      textStyle: venueCreditStyle(context)
          .copyWith(decoration: TextDecoration.underline),
      foregroundColor: KubusFamilyColors.of(context).active,
    );

/// Whether an event is on now (true), still to come (false) or over (null).
/// Without an end it is over three hours after its start (R70); that assumed
/// end decides the group and is never shown. A date without a clock time keeps
/// its whole day.
bool? _eventIsOn(KubusEvent event, DateTime now) {
  final start = event.startSchedule;
  if (start == null) return false;
  final status = event.scheduleStatus;
  final going = status == null || kProgrammeCountableStatuses.contains(status);
  // A postponed event's old date no longer says when it is.
  if (!going && status != 'cancelled') return false;
  final end = event.endSchedule;
  final from = _instantOf(event, start);
  final DateTime? until;
  if (end != null && end.hasTime) {
    until = _instantOf(event, end);
  } else if (end != null || !start.hasTime) {
    final next = (end ?? start).value.add(const Duration(days: 1));
    until =
        _instantOf(event, EventScheduleTime.civil(next, hour: 0, minute: 0));
  } else {
    until = from?.add(kProgrammeEventAssumedDuration);
  }
  if (from == null || until == null) return false;
  if (!until.isAfter(now)) return null;
  return going && !from.isAfter(now);
}

/// A schedule value as a moment: in the event's zone, else on this device's
/// clock.
DateTime? _instantOf(KubusEvent event, EventScheduleTime time) {
  if (time.isInstant) return time.value;
  final zone = event.scheduleLocation;
  if (zone != null) return time.resolve(zone);
  final at = time.value;
  return DateTime(at.year, at.month, at.day, at.hour, at.minute, at.second);
}

/// The events part of the programme alone.
class InstitutionProgramme extends StatelessWidget {
  const InstitutionProgramme({super.key, required this.institutionId});

  final String institutionId;

  @override
  Widget build(BuildContext context) =>
      VenueProgramme(institutionId: institutionId, shows: false);
}

bool _isListed(PublicVenueItemProjection item, DateTime now) {
  if (item.type != 'exhibition' ||
      !kProgrammeCountableStatuses.contains(item.scheduleStatus)) {
    return false;
  }
  final start = item.startsOn ?? item.startsAt;
  if (start == null) return false;
  final end = item.endsOn ?? item.endsAt ?? start;
  if (end.isBefore(start)) return false;
  // An official closing day includes the whole day in the venue's time zone.
  if (item.endsOn != null || (item.endsAt == null && item.startsOn != null)) {
    return !end.isBefore(_today(item, now));
  }
  return !end.isBefore(now);
}

/// Whether a listed show has opened, in the venue's own day.
bool _hasOpened(PublicVenueItemProjection item, DateTime now) {
  final day = item.startsOn;
  if (day != null) return !day.isAfter(_today(item, now));
  return !item.startsAt!.isAfter(now);
}

DateTime _today(PublicVenueItemProjection item, DateTime now) {
  final zone = EventScheduleTime.location(item.timeZone);
  final today = zone == null ? now : tz.TZDateTime.from(now, zone);
  return DateTime.utc(today.year, today.month, today.day);
}
