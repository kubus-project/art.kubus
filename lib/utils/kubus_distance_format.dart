import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';

String formatDistanceMeters(
  AppLocalizations l10n,
  double meters, {
  bool away = false,
}) {
  if (!meters.isFinite || meters < 0) return '';
  if (meters < 1) return l10n.mapDistanceHere;

  final distance = meters >= 1000
      ? l10n.commonDistanceKm(
          NumberFormat('0.0', l10n.localeName).format(meters / 1000),
        )
      : l10n.commonDistanceM(meters.round());
  return away ? '$distance${l10n.mapDistanceAwaySuffix}' : distance;
}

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
