import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import 'kubus_date_format.dart';

/// The app's languages, with the platform's own dates and calendars in English
/// written day first and weeks from Monday, as [KubusDateFormat] writes them.
/// The clock stays the platform's: an installed app follows the phone.
const List<LocalizationsDelegate<dynamic>> kubusLocalizationsDelegates =
    <LocalizationsDelegate<dynamic>>[
  DayFirstMaterialDelegate(),
  ...AppLocalizations.localizationsDelegates,
];

class DayFirstMaterialDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const DayFirstMaterialDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'en';

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture<MaterialLocalizations>(_DayFirstEnglish());

  @override
  bool shouldReload(DayFirstMaterialDelegate old) => false;
}

class _DayFirstEnglish extends MaterialLocalizationEn {
  _DayFirstEnglish()
      : super(
          fullYearFormat: DateFormat.y('en'),
          compactDateFormat: DateFormat('dd/MM/y', 'en'),
          shortDateFormat: KubusDateFormat.dMMMy('en'),
          mediumDateFormat: KubusDateFormat.eDMMM('en'),
          longDateFormat: DateFormat('EEEE, d MMMM y', 'en'),
          yearMonthFormat: DateFormat.yMMMM('en'),
          shortMonthDayFormat: KubusDateFormat.dMMM('en'),
          decimalFormat: NumberFormat.decimalPattern('en'),
          twoDigitZeroPaddedFormat: NumberFormat('00', 'en'),
        );

  @override
  String get dateHelpText => 'dd/mm/yyyy';

  @override
  int get firstDayOfWeekIndex => 1;
}
