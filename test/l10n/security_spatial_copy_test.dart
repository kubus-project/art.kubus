import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final en = AppLocalizationsEn();
  final sl = AppLocalizationsSl();

  test('the app unlock biometric reason is exact in both languages', () {
    expect(en.lockBiometricUnlockReason, 'Use biometrics to unlock the app.');
    expect(sl.lockBiometricUnlockReason,
        'Za odklepanje aplikacije uporabi biometrično preverjanje.');
  });

  test('the pilot price label is exact in English', () {
    expect(en.spatialReconstructionFree, 'Free during the pilot');
  });

  test('the pilot price label is exact in Slovenian', () {
    expect(sl.spatialReconstructionFree, 'Med pilotnim preizkusom brezplačno');
  });

  test('the pilot price detail is exact in both languages', () {
    expect(en.spatialReconstructionFreeDetail,
        'Processing needs only your kubus account: no wallet, no payment.');
    expect(sl.spatialReconstructionFreeDetail,
        'Za obdelavo potrebuješ le račun kubus: brez denarnice in brez plačila.');
  });

  test('the other approved copy remains exact in both languages', () {
    expect(en.kubusNodePairGuideAction, 'Pair a Node');
    expect(sl.kubusNodePairGuideAction, 'Poveži vozlišče');
    expect(en.walkingNavigationOutOfCoverage,
        "Walking directions aren't available in this area yet.");
    expect(sl.walkingNavigationOutOfCoverage,
        'Navodila za hojo na tem območju še niso na voljo.');
    expect(en.walkingNavigationOpenInMapsApp,
        'Open the destination in another maps app');
    expect(sl.walkingNavigationOpenInMapsApp,
        'Odpri cilj v drugi aplikaciji za zemljevide');
  });
}
