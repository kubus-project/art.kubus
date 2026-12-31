import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/widgets/security/two_step_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a locked PIN says its wait in seconds, minutes or hours', () {
    final en = AppLocalizationsEn();
    final sl = AppLocalizationsSl();
    expect(pinLockedMessage(en, 30), 'PIN locked for 30 seconds');
    expect(pinLockedMessage(en, 119), 'PIN locked for 119 seconds');
    expect(
        pinLockedMessage(en, 300), 'Too many tries. Try again in 5 minutes.');
    expect(pinLockedMessage(en, 3600), 'Too many tries. Try again in 1 hour.');
    expect(pinLockedMessage(sl, 899),
        'Preveč poskusov. Poskusi znova čez 15 minut.');
  });
}
