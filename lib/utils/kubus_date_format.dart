import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';

class KubusDateFormat {
  const KubusDateFormat._();

  /// English dates stand day, month, year, as on the pages Google shows and as
  /// Slovene has them; the platform would write them the American way. Each
  /// is named after the pattern it writes.
  static DateFormat _day(
    String english,
    String? locale,
    DateFormat Function([dynamic]) platform,
  ) =>
      (locale ?? Intl.getCurrentLocale()).startsWith('en')
          ? DateFormat(english, 'en')
          : platform(locale);

  /// 2 Jan 2027
  static DateFormat dMMMy([String? locale]) =>
      _day('d MMM y', locale, DateFormat.yMMMd);

  /// 2 January 2027
  static DateFormat dMMMMy([String? locale]) =>
      _day('d MMMM y', locale, DateFormat.yMMMMd);

  /// 2 Jan
  static DateFormat dMMM([String? locale]) =>
      _day('d MMM', locale, DateFormat.MMMd);

  /// 2 January
  static DateFormat dMMMM([String? locale]) =>
      _day('d MMMM', locale, DateFormat.MMMMd);

  /// Sat 2 Jan
  static DateFormat eDMMM([String? locale]) =>
      _day('EEE d MMM', locale, DateFormat.MMMEd);

  /// Saturday, 2 January
  static DateFormat eeeeDMMMM([String? locale]) =>
      _day('EEEE, d MMMM', locale, DateFormat.MMMMEEEEd);

  /// The day alone, as a large numeral: "2", in Slovene "2.".
  static String dayNumber(DateTime date, String locale) {
    final day = DateFormat.d(locale).format(date);
    return locale.toLowerCase().startsWith('sl') && !day.endsWith('.')
        ? '$day.'
        : day;
  }

  /// 2/1
  static DateFormat dM([String? locale]) => _day('d/M', locale, DateFormat.Md);

  /// The hour and minute. A browser does not say which clock the visitor
  /// prefers, so it is always 24 hours there; an installed app follows the
  /// phone (R51.6).
  static String clock(BuildContext context, DateTime at) =>
      wallClock(context, at.toLocal());

  /// The same for a value whose fields already are the hour to show.
  static String wallClock(BuildContext context, DateTime at) =>
      MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay.fromDateTime(at),
        alwaysUse24HourFormat:
            kIsWeb || MediaQuery.alwaysUse24HourFormatOf(context),
      );

  static String? range(
    DateTime? start,
    DateTime? end, {
    required String locale,
    String separator = ' \u2192 ',
  }) {
    if (start == null && end == null) return null;
    final formatter = dMMMy(locale);
    if (start == null) return formatter.format(end!);
    if (end == null) return formatter.format(start);
    if (start.year == end.year &&
        start.month == end.month &&
        start.day == end.day) {
      return formatter.format(start);
    }
    return '${formatter.format(start)}$separator${formatter.format(end)}';
  }

  /// A day in full: "17 August 2026", "17. avgusta 2026". Slovene names the
  /// month of a date in the genitive, which the platform formatter does not.
  static String long(DateTime date, {required String locale}) {
    if (locale.startsWith('sl')) {
      return '${dayMonth(date, locale: locale)} ${date.year}';
    }
    return dMMMMy(locale).format(date);
  }

  /// A day and its written-out month, as it stands after "do" or "od":
  /// "26. januarja". Elsewhere "26 January".
  static String dayMonth(DateTime date, {required String locale}) {
    return locale.startsWith('sl')
        ? '${date.day}. ${monthGenitive(date.month)}'
        : dMMMM(locale).format(date);
  }

  /// The Slovene month as a date names it: "januarja".
  static String monthGenitive(int month) => const <String>[
        'januarja', 'februarja', 'marca', 'aprila', 'maja', 'junija', //
        'julija', 'avgusta', 'septembra', 'oktobra', 'novembra', 'decembra',
      ][month - 1];

  static String dateTime(BuildContext context, DateTime date) {
    final local = date.toLocal();
    final locale = AppLocalizations.of(context)!.localeName;
    return '${dMMMy(locale).format(local)} ${wallClock(context, local)}';
  }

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
