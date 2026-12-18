import 'dart:io';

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

  test('the English lock description is exact and wallet-free', () {
    expect(en.lockAppLockedDescription, "Confirm it's you to continue.");
    expect(
        en.lockAppLockedDescription.toLowerCase(), isNot(contains('wallet')));
    expect(en.lockAppLockedTitle, isNot(en.lockAppLockedDescription));
  });

  test('the Slovenian lock description is exact and wallet-free', () {
    expect(sl.lockAppLockedDescription, 'Za nadaljevanje potrdi, da si to ti.');
    expect(
        sl.lockAppLockedDescription.toLowerCase(), isNot(contains('denarn')));
    expect(sl.lockAppLockedTitle, isNot(sl.lockAppLockedDescription));
  });

  test('the iOS Face ID usage description is exact', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(
      plist,
      contains(
        "Use Face ID to unlock the app and confirm it's you when changing security settings or using recovery options.",
      ),
    );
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

  test('provider copy separates requester originals from the masked set', () {
    expect(en.spatialSourceProviderDisclosure,
        'The requesting kubus Node can read your original files. The GPU provider can decrypt only the prepared, masked set and can access its results.');
    expect(sl.spatialSourceProviderDisclosure,
        'Vozlišče kubus Node, ki je zahtevalo obdelavo, lahko bere izvirne datoteke. Ponudnik GPU lahko dešifrira samo pripravljen, zakrit nabor in dostopa do rezultatov.');
    expect(en.spatialReviewProcessingConsent,
        contains('The GPU provider can decrypt only the prepared, masked set'));
    expect(
        sl.spatialReviewProcessingConsent,
        contains(
            'Ponudnik GPU lahko dešifrira samo pripravljen, zakrit nabor'));
    expect(en.spatialSourceRetention,
        contains('on the requesting kubus Node for up to seven days'));
    expect(sl.spatialSourceRetention, contains('do sedem dni'));
    expect(sl.spatialSourceRetention, contains('vozlišču kubus Node'));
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
