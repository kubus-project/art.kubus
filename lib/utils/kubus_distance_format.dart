import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';

String formatDistanceMeters(
  AppLocalizations l10n,
  double meters, {
  bool away = false,
  bool samePlace = false,
}) {
  if (!meters.isFinite || meters < 0) return '';
  if (meters < 1) {
    return samePlace ? l10n.detailSamePlace : l10n.mapDistanceHere;
  }

  final roundedMeters = meters.round();
  final distance = roundedMeters >= 1000
      ? l10n.commonDistanceKm(
          NumberFormat('0.0', l10n.localeName).format(roundedMeters / 1000),
        )
      : l10n.commonDistanceM(roundedMeters);
  return away ? '$distance${l10n.mapDistanceAwaySuffix}' : distance;
}

/// A chosen radius: "5" or, with a half step, "2.5" ("2,5" in Slovene).
String formatRadiusNumber(AppLocalizations l10n, double km) =>
    NumberFormat('0.#', l10n.localeName).format(km);

String? formatOptionalDistanceKm(
  AppLocalizations l10n,
  double? km, {
  bool away = false,
}) {
  if (km == null || !km.isFinite || km < 0) {
    return null;
  }

  final distance = formatDistanceMeters(l10n, km * 1000, away: away);
  return distance.isEmpty ? null : distance;
}
