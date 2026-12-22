import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/utils/kubus_distance_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l10n = AppLocalizationsEn();

  group('formatOptionalDistanceKm', () {
    test('returns null for absent and invalid distances', () {
      expect(formatOptionalDistanceKm(l10n, null), isNull);
      expect(formatOptionalDistanceKm(l10n, double.nan), isNull);
      expect(formatOptionalDistanceKm(l10n, double.infinity), isNull);
      expect(formatOptionalDistanceKm(l10n, double.negativeInfinity), isNull);
      expect(formatOptionalDistanceKm(l10n, -0.1), isNull);
      expect(formatOptionalDistanceKm(l10n, double.maxFinite), isNull);
    });

    test('uses the existing meter formatter for valid distances', () {
      expect(formatOptionalDistanceKm(l10n, 0), l10n.mapDistanceHere);
      expect(
        formatOptionalDistanceKm(l10n, 0.0004),
        l10n.mapDistanceHere,
      );
      expect(
        formatOptionalDistanceKm(l10n, 0.28),
        l10n.commonDistanceM(280),
      );
      expect(
        formatOptionalDistanceKm(l10n, 1.26),
        l10n.commonDistanceKm('1.3'),
      );
    });

    test('adds the away suffix only when requested', () {
      expect(
        formatOptionalDistanceKm(l10n, 1.26, away: true),
        '${l10n.commonDistanceKm('1.3')}${l10n.mapDistanceAwaySuffix}',
      );
    });
  });
}
