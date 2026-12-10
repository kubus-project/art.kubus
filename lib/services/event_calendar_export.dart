import 'dart:convert';

import '../models/event.dart';

/// Builds an RFC 5545 calendar containing only facts supplied for an event.
///
/// A date-only end has unclear inclusive/exclusive semantics in the event
/// contract, so such ranges are deliberately not exported. A timed event with
/// no end is valid and stays without DTEND.
class EventCalendarExport {
  const EventCalendarExport._();

  static String? build(KubusEvent event, {DateTime? stamp}) {
    final start = event.startSchedule;
    if (start == null || event.id.trim().isEmpty) return null;
    final end = event.endSchedule;
    if (event.endsAtRaw != null && end == null) return null;
    if (end != null && (!event.startsAtHasTime || !event.endsAtHasTime)) {
      return null;
    }
    final zone = event.scheduleLocation;
    final zoneName = zone?.name;
    final tzid = zoneName != null &&
            RegExp(r'^[A-Za-z0-9_+-]+(?:/[A-Za-z0-9_+-]+)*$').hasMatch(zoneName)
        ? zoneName
        : null;

    // A civil day needs no midnight instant. Timed entries with a supplied
    // venue zone must resolve uniquely, including any independently supplied end.
    final startValue =
        event.startsAtHasTime ? start.resolve(zone) : start.value;
    final endValue = end?.resolve(zone);
    if (startValue == null || (end != null && endValue == null)) return null;
    if ((event.startsAtHasTime &&
            !_wholeSecond(startValue, event.startsAtRaw)) ||
        (endValue != null && !_wholeSecond(endValue, event.endsAtRaw))) {
      return null;
    }
    if (end != null &&
        (zone == null && start.isInstant != end.isInstant ||
            !endValue!.isAfter(startValue))) {
      return null;
    }
    String timed(DateTime value, EventScheduleTime source) =>
        zone != null || source.isInstant ? _utc(value) : _dateTime(value);
    final lines = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//Kubus//art.kubus event//EN',
      'CALSCALE:GREGORIAN',
      'BEGIN:VEVENT',
      'UID:${Uri.encodeComponent(event.id.trim())}@events.art.kubus',
      'DTSTAMP:${_utc(stamp ?? DateTime.now())}',
      'SUMMARY:${_escapeText(event.title)}',
      if (event.description?.trim().isNotEmpty == true)
        'DESCRIPTION:${_escapeText(event.description!.trim())}',
      if (event.timeZone?.trim().isNotEmpty == true && tzid != null)
        'X-WR-TIMEZONE:$tzid',
      if (event.startsAtHasTime)
        'DTSTART:${timed(startValue, start)}'
      else
        'DTSTART;VALUE=DATE:${_date(startValue)}',
      if (end != null) 'DTEND:${timed(endValue!, end)}',
      if (_location(event).isNotEmpty)
        'LOCATION:${_escapeText(_location(event))}',
      if (_httpSource(event) case final source?) 'URL:$source',
      'END:VEVENT',
      'END:VCALENDAR',
    ];
    return '${lines.map(_foldLine).join('\r\n')}\r\n';
  }

  static bool _wholeSecond(DateTime value, String? raw) =>
      value.millisecond == 0 &&
      value.microsecond == 0 &&
      (raw == null || !RegExp(r'[.,]\d*[1-9]').hasMatch(raw));

  static String _location(KubusEvent event) => [
        event.venue?.name ?? event.locationName,
        event.venue?.city ?? event.city,
        event.venue?.country ?? event.country,
      ]
          .whereType<String>()
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty)
          .join(', ');

  static String? _httpSource(KubusEvent event) {
    final source = event.sourceAttribution?.sourceUrl;
    if (source == null ||
        (source.scheme != 'https' && source.scheme != 'http') ||
        source.host.isEmpty) {
      return null;
    }
    return source.toString().replaceAll(RegExp(r'[\r\n]'), '');
  }

  static String _escapeText(String value) => value
      .replaceAll('\\', '\\\\')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll('\n', '\\n')
      .replaceAll(RegExp(r'[\u0000-\u0009\u000B-\u001F\u007F-\u009F]'), '')
      .replaceAll(',', '\\,')
      .replaceAll(';', '\\;');

  static String _foldLine(String value) {
    final output = StringBuffer();
    var lineBytes = 0;
    for (final rune in value.runes) {
      final char = String.fromCharCode(rune);
      final bytes = utf8.encode(char).length;
      if (lineBytes + bytes > 75) {
        output.write('\r\n ');
        lineBytes = 1;
      }
      output.write(char);
      lineBytes += bytes;
    }
    return output.toString();
  }

  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}${value.month.toString().padLeft(2, '0')}${value.day.toString().padLeft(2, '0')}';

  static String _dateTime(DateTime value) =>
      '${_date(value)}T${value.hour.toString().padLeft(2, '0')}${value.minute.toString().padLeft(2, '0')}${value.second.toString().padLeft(2, '0')}';

  static String _utc(DateTime value) => '${_dateTime(value.toUtc())}Z';
}
