import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';

/// The language the app is shown in, with or without a context.
abstract final class AppLanguage {
  static String _code = 'en';

  /// `en` or `sl`. Only LocaleProvider sets it.
  static String get code => _code;
  static set code(String raw) => _code = resolve(raw);

  static AppLocalizations get texts => lookupAppLocalizations(Locale(_code));

  /// `sl` for any way of writing Slovene (`SL`, `sl-SI`), otherwise `en`.
  static String resolve(String? raw) =>
      raw?.trim().toLowerCase().split(RegExp('[-_]')).first == 'sl'
          ? 'sl'
          : 'en';

  /// The language of the nearest Localizations, English without one.
  static String of(BuildContext context) =>
      resolve(Localizations.maybeLocaleOf(context)?.languageCode);
}
