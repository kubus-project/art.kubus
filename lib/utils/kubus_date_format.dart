import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';

class KubusDateFormat {
  const KubusDateFormat._();

  /// The hour and minute. A browser does not say which clock the visitor
  /// prefers, so it is always 24 hours there; an installed app follows the
  /// phone (R51.6).
  static String clock(BuildContext context, DateTime at) =>
      MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay.fromDateTime(at.toLocal()),
        alwaysUse24HourFormat:
            kIsWeb || MediaQuery.alwaysUse24HourFormatOf(context),
      );

  static String? range(
    DateTime? start,
    DateTime? end, {
    required String locale,
  }) {
    if (start == null && end == null) return null;
    final formatter = DateFormat.yMMMd(locale);
    if (start == null) return formatter.format(end!);
    if (end == null) return formatter.format(start);
    if (start.year == end.year &&
        start.month == end.month &&
        start.day == end.day) {
      return formatter.format(start);
    }
    return '${formatter.format(start)} \u2192 ${formatter.format(end)}';
  }

  /// A day in full: "17 August 2026", "17. avgusta 2026". Slovene names the
  /// month of a date in the genitive, which the platform formatter does not.
  static String long(DateTime date, {required String locale}) {
    if (locale.startsWith('sl')) {
      return '${dayMonth(date, locale: locale)} ${date.year}';
    }
    return DateFormat('d MMMM y', locale).format(date);
  }

  /// A day and its written-out month, as it stands after "do" or "od":
  /// "26. januarja". Elsewhere the platform's own order, "January 26".
  static String dayMonth(DateTime date, {required String locale}) {
    if (locale.startsWith('sl')) {
      const months = <String>[
        'januarja', 'februarja', 'marca', 'aprila', 'maja', 'junija', //
        'julija', 'avgusta', 'septembra', 'oktobra', 'novembra', 'decembra',
      ];
      return '${date.day}. ${months[date.month - 1]}';
    }
    return DateFormat.MMMMd(locale).format(date);
  }

  static String dateTime(DateTime date, {required String locale}) =>
      DateFormat.yMMMd(locale).add_jm().format(date.toLocal());

  static String relative(
    AppLocalizations l10n,
    DateTime timestamp, {
    DateTime? now,
  }) {
    final elapsed = (now ?? DateTime.now()).difference(timestamp);
    if (elapsed.isNegative || elapsed.inMinutes < 1) {
      return l10n.commonTimeAgoJustNow;
    }
    if (elapsed.inHours < 1) {
      return l10n.commonTimeAgoMinutes(elapsed.inMinutes);
    }
    if (elapsed.inDays < 1) {
      return l10n.commonTimeAgoHours(elapsed.inHours);
    }
    if (elapsed.inDays < 7) {
      return l10n.commonTimeAgoDays(elapsed.inDays);
    }
    if (elapsed.inDays < 30) {
      return l10n.commonTimeAgoWeeks(elapsed.inDays ~/ 7);
    }
    if (elapsed.inDays < 365) {
      return l10n.commonTimeAgoMonths(elapsed.inDays ~/ 30);
    }
    return l10n.commonTimeAgoYears(elapsed.inDays ~/ 365);
  }
}
