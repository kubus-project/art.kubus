import 'dart:convert';

import 'package:timezone/timezone.dart' as tz;

import '../models/event.dart';

/// Builds an RFC 5545 calendar containing only facts supplied for an event.
///
/// A date-only end has unclear inclusive/exclusive semantics in the event
/// contract, so such ranges are deliberately not exported. A timed event with
/// no end is valid and stays without DTEND.
class EventCalendarExport {
  const EventCalendarExport._();

  static String? build(KubusEvent event, {DateTime? stamp}) {
    final start = event.startsAt;
    if (start == null || event.id.trim().isEmpty) return null;
    final end = event.endsAt;
    if (event.startsAtHasTime &&
        (start.millisecond != 0 || start.microsecond != 0)) {
      return null;
    }
    if (end != null && !event.endsAtHasTime) return null;
    if (end != null && !event.startsAtHasTime) return null;
    if (end != null && (end.millisecond != 0 || end.microsecond != 0)) {
      return null;
    }
    final zoneName = event.timeZone;
    final zone = event.scheduleLocation;
    final tzid = zone != null &&
            zoneName != null &&
            RegExp(r'^[A-Za-z0-9_+-]+(?:/[A-Za-z0-9_+-]+)*$').hasMatch(zoneName)
        ? zoneName
        : null;
    final resolvedStart = _utcValue(start, zone);
    final resolvedEnd = end == null ? null : _utcValue(end, zone);
    if (zone != null &&
        (!_rawWallTimeMatches(event.startsAtRaw, start) ||
            end != null && !_rawWallTimeMatches(event.endsAtRaw, end))) {
      return null;
    }
    if (zone != null &&
        (!start.isUtc && resolvedStart == null ||
            end != null && !end.isUtc && resolvedEnd == null)) {
      return null;
    }
    final comparableStart = resolvedStart ?? start;
    final comparableEnd = end == null ? null : (resolvedEnd ?? end);
    if (end != null &&
        ((zone == null && start.isUtc != end.isUtc) ||
            !comparableEnd!.isAfter(comparableStart))) {
      return null;
    }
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
      _dateProperty('DTSTART', start,
          hasTime: event.startsAtHasTime, zone: zone),
      if (end != null) _dateProperty('DTEND', end, hasTime: true, zone: zone),
      if (_location(event).isNotEmpty)
        'LOCATION:${_escapeText(_location(event))}',
      if (_httpSource(event) case final source?) 'URL:$source',
      'END:VEVENT',
      'END:VCALENDAR',
    ];
    return '${lines.map(_foldLine).join('\r\n')}\r\n';
  }

  static String _dateProperty(
    String name,
    DateTime value, {
    required bool hasTime,
    required tz.Location? zone,
  }) {
    if (!hasTime) return '$name;VALUE=DATE:${_date(value)}';
    final utc = _utcValue(value, zone);
    if (utc != null) return '$name:${_utc(utc)}';
    // Without a supplied zone, retain a floating local wall clock rather than
    // converting it through this device's unrelated timezone.
    return '$name:${_dateTime(value)}';
  }

  static DateTime? _utcValue(DateTime value, tz.Location? zone) {
    if (value.isUtc) return value;
    if (zone == null) return null;
    // Enumerate the zone's actual offsets, then accept only UTC instants whose
    // offset and local wall-clock roundtrip match. This detects both gaps and
    // folds without assuming offsets are whole hours (or even quarter hours).
    final wallClock = DateTime.utc(
      value.year,
      value.month,
      value.day,
      value.hour,
      value.minute,
      value.second,
    );
    final matches = <int>{};
    for (final offset in zone.zones.map((item) => item.offset).toSet()) {
      final candidate = wallClock.millisecondsSinceEpoch - offset;
      if (zone.timeZone(candidate).offset != offset) continue;
      final local = DateTime.fromMillisecondsSinceEpoch(
        zone.translate(candidate),
        isUtc: true,
      );
      if (local.year == value.year &&
          local.month == value.month &&
          local.day == value.day &&
          local.hour == value.hour &&
          local.minute == value.minute &&
          local.second == value.second) {
        matches.add(candidate);
      }
    }
    return matches.length == 1
        ? DateTime.fromMillisecondsSinceEpoch(matches.single, isUtc: true)
        : null;
  }

  static bool _rawWallTimeMatches(String? raw, DateTime parsed) {
    if (raw == null ||
        RegExp(r'(?:Z|[+-]\d{2}:?\d{2})$', caseSensitive: false)
            .hasMatch(raw)) {
      return true;
    }
    final match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})[Tt ](\d{2}):(\d{2})(?::(\d{2}))?',
    ).firstMatch(raw);
    if (match == null) return true;
    return parsed.year == int.parse(match[1]!) &&
        parsed.month == int.parse(match[2]!) &&
        parsed.day == int.parse(match[3]!) &&
        parsed.hour == int.parse(match[4]!) &&
        parsed.minute == int.parse(match[5]!) &&
        parsed.second == int.parse(match[6] ?? '0');
  }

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
