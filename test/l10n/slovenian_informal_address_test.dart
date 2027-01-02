import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:flutter_test/flutter_test.dart';

const _ownerReviewKeys = <String>{
  'accountClosureReceiptPrivacy',
  'accountClosureStatusUnavailable',
  'analyticsConsentPromptBody',
  'analyticsConsentPromptTitle',
  'arErrorCameraPermissionRequired',
  'artistGalleryDeleteConfirmBody',
  'artistPortfolioPublicArtEmptyDescription',
  'artworkPrivatePreviewDenied',
  'collabPanelRemoveConfirmBody',
  'collectionSettingsDeleteDialogContent',
  'daoNotEligibleBody',
  'eventManagerDeleteBody',
  'galleryPublishNotAllowed',
  'institutionClaimSheetIntro',
  'kubusAddNodeGrants',
  'kubusAddNodeIntro',
  'kubusAddNodeReview',
  'kubusComputeAuthorizationRequired',
  'kubusNetworkStagingExplanation',
  'kubusPermissionUpdateBody',
  'moderationNoteRequired',
  'passkeyProtectionSignInOnlyMessage',
  'promotionBuilderConnectWalletForKub8',
  'promotionCheckoutReturnCancelledBody',
  'reportContentAccountNote',
  'reportContentDetailsRequired',
  'reportContentRightsNote',
  'settingsDeleteAccountBackendFailedToast',
  'settingsDeleteAccountFinalConfirmationBody',
  'settingsDeleteAccountPendingToast',
  'settingsDeleteAccountRefusedToast',
  'settingsEmailGroupEssentialNote',
  'settingsExportDataDialogBody',
  'settingsExportRecoveryPhraseDialogConfirm',
  'settingsShareLastVisitedLocationSubtitle',
  'spatialArchiveConfirmBody',
  'spatialArchiveConfirmBodyUnknownSize',
  'spatialArchiveConsentBody',
  'spatialArtworkDraftsSubtitle',
  'spatialCaptureNodeRequired',
  'spatialFullConsentBody',
  'statePermissionDescription',
  'statePermissionTitle',
  'supportClosedHint',
  'supportFaqAnswer2',
  'supportFaqAnswer6',
  'supportSignInBody',
  'supportSignInRequired',
  'walkingNavigationPreviewNotice',
  'walletBackupConfirmAction',
  'walletBackupProtectionWalletlessBody',
  'walletHomeAccountShellDescription',
};

const _formalAuxiliaryAndPronouns = <String>{
  'vi',
  'vas',
  'vam',
  'vami',
  'ste',
  'niste',
  'imate',
  'morate',
  'morete',
};

const _knownFormalVerbFormsOutsidePluralImperativeEndings = <String>{
  'dokumentirate',
  'urejate',
  'uporabljate',
  'spreminjate',
};

// These words share a plural-verb ending but are nouns, adjectives, or a domain
// component in the current Slovenian copy. Keep the scan focused on verbs;
// exemptions remain lexical rather than allowing entire localization rows.
const _nonVerbPluralEndingHomographs = <String>{
  'zaščite',
  'odkrite',
  'site',
  'identitete',
  'prioritete',
  'predmete',
  'klepete',
  'pripete',
  'kontinuitete',
  'entitete',
  'neprekrite',
  'skrite',
};

final _wordSeparators = RegExp(r'[^\p{L}]+', unicode: true);
final _formalPossessivePronoun = RegExp(r'^vaš\p{L}*$', unicode: true);
final _formalPluralVerbEnding = RegExp(r'(?:ite|ete|ajte|ujte|ejte)$');

bool _hasFormalPluralAddress(String text) {
  return _formalPluralAddressWords(text).isNotEmpty;
}

List<String> _formalPluralAddressWords(String text) {
  final words = text.toLowerCase().split(_wordSeparators);
  return words
      .where(
        (word) =>
            _formalAuxiliaryAndPronouns.contains(word) ||
            _knownFormalVerbFormsOutsidePluralImperativeEndings.contains(
              word,
            ) ||
            _formalPossessivePronoun.hasMatch(word) ||
            (_formalPluralVerbEnding.hasMatch(word) &&
                !_nonVerbPluralEndingHomographs.contains(word)),
      )
      .toList();
}

void main() {
  test('account-session Slovene labels do not use slash-gender forms',
      () async {
    final arb = jsonDecode(await File('lib/l10n/app_sl.arb').readAsString())
        as Map<String, dynamic>;
    expect(arb['walletSessionAccountSignedIn'], 'Prijava je aktivna');
    expect(arb['walletSecuritySignInMethodUnknown'], 'Prijava je aktivna');
    expect(arb['walletSetupSignedInAs'], 'Račun: {name}');
  });

  test('nobody is invited as a man: no "prvi, ki" in Slovene', () async {
    final arb = jsonDecode(await File('lib/l10n/app_sl.arb').readAsString())
        as Map<String, dynamic>;
    final gendered = RegExp(r'\bprv[ia], ki\b', caseSensitive: false);
    expect([
      for (final entry in arb.entries)
        if (entry.value is String && gendered.hasMatch(entry.value as String))
          entry.key,
    ], isEmpty);
    expect(arb['postDetailNoCommentsDescription'], 'Začni pogovor.');
  });

  test('unknown short numbers use a dash in both app languages', () async {
    final en = jsonDecode(await File('lib/l10n/app_en.arb').readAsString())
        as Map<String, dynamic>;
    final sl = jsonDecode(await File('lib/l10n/app_sl.arb').readAsString())
        as Map<String, dynamic>;
    expect(en['commonNotAvailableShort'], '–');
    expect(sl['commonNotAvailableShort'], '–');
  });

  test('Settings privacy and password subtitles describe their actual action',
      () {
    final en = AppLocalizationsEn();
    final sl = AppLocalizationsSl();

    expect(
      en.settingsPasswordResetTileSubtitle,
      'Opens a form. Send your email address there to get a password reset link.',
    );
    expect(
      sl.settingsPasswordResetTileSubtitle,
      'Odpre obrazec, kamor vpišeš svoj e-poštni naslov, da prejmeš povezavo '
      'za ponastavitev gesla.',
    );
    expect(
      en.settingsEmailPreferencesLoadFailed,
      'Your email settings could not be loaded.',
    );
    expect(
      sl.settingsEmailPreferencesLoadFailed,
      'Nastavitev e-pošte ni bilo mogoče naložiti.',
    );
    expect(
      en.settingsPrivacySettingsTileSubtitle,
      'Choose what appears on your profile and who can contact you.',
    );
    expect(
      sl.settingsPrivacySettingsTileSubtitle,
      'Izberi, kaj je vidno na profilu in kdo ti lahko piše.',
    );
    expect(
      en.settingsLegacyPrivateProfileRowSubtitle,
      'Review the private profile choice you made earlier on this device.',
    );
    expect(
      sl.settingsLegacyPrivateProfileRowSubtitle,
      'Preveri prejšnjo izbiro zasebnega profila na tej napravi.',
    );
    expect(sl.settingsPushNotificationsTitle, 'Obvestila na tej napravi');
  });

  test(
    'direct localization constructors trim and fall back to supported locales',
    () {
      expect(AppLocalizationsEn(' en ').localeName, 'en');
      expect(AppLocalizationsSl(' SL ').localeName, 'sl');
      expect(AppLocalizationsEn('fr').localeName, 'sl');
      expect(AppLocalizationsEn(' ').localeName, 'sl');
    },
  );

  test('formal plural scanner recognizes verb endings and pronouns', () {
    for (final sample in <String>[
      'Izberite možnost.',
      'Ko preberete obvestilo, odgovorite.',
      'Poglejte in vprašajte.',
      'Povejte nam, kaj se je zgodilo.',
      'Nadaljujte z urejanjem.',
      'Vi lahko preverite svoje podatke.',
      'Vaš profil je pripravljen.',
      'Imate nov zahtevek.',
    ]) {
      expect(_hasFormalPluralAddress(sample), isTrue, reason: sample);
    }
    for (final sample in <String>[
      'Izberi možnost.',
      'Tvoj profil je pripravljen.',
    ]) {
      expect(_hasFormalPluralAddress(sample), isFalse, reason: sample);
    }
  });

  test('map prompts are full sentences for each marker subject kind', () async {
    final en = jsonDecode(await File('lib/l10n/app_en.arb').readAsString())
        as Map<String, dynamic>;
    final sl = jsonDecode(await File('lib/l10n/app_sl.arb').readAsString())
        as Map<String, dynamic>;
    const copy = <String, (String, String)>{
      'manageMarkersPickArtworkSentence': (
        'Choose an artwork.',
        'Izberi umetnino.'
      ),
      'manageMarkersPickStreetArtSentence': (
        'Choose a street artwork.',
        'Izberi ulično umetnino.'
      ),
      'manageMarkersPickExhibitionSentence': (
        'Choose an exhibition.',
        'Izberi razstavo.'
      ),
      'manageMarkersPickInstitutionSentence': (
        'Choose an institution.',
        'Izberi institucijo.'
      ),
      'manageMarkersPickEventSentence': ('Choose an event.', 'Izberi dogodek.'),
      'manageMarkersPickGroupSentence': ('Choose a group.', 'Izberi skupino.'),
      'manageMarkersPickMiscSentence': (
        'Choose another place.',
        'Izberi drugo lokacijo.'
      ),
    };
    for (final entry in copy.entries) {
      expect(en[entry.key], entry.value.$1, reason: entry.key);
      expect(sl[entry.key], entry.value.$2, reason: entry.key);
      expect(_hasFormalPluralAddress(entry.value.$2), isFalse,
          reason: entry.key);
    }
  });

  test('location failures tell people how to continue in both languages',
      () async {
    final en = jsonDecode(await File('lib/l10n/app_en.arb').readAsString())
        as Map<String, dynamic>;
    final sl = jsonDecode(await File('lib/l10n/app_sl.arb').readAsString())
        as Map<String, dynamic>;
    // The map can search for a place; the post composer cannot.
    const copy = <String, (String, String)>{
      'mapLocationUnavailableToast': (
        'Unable to determine your location. Turn on location or search for a place.',
        'Lokacije ni mogoče določiti. Vklopi lokacijo ali poišči kraj.',
      ),
      'communityLocationUnableToDetermineToast': (
        'Unable to determine your location. Turn on location and try again.',
        'Lokacije ni mogoče določiti. Vklopi lokacijo in poskusi znova.',
      ),
    };
    for (final entry in copy.entries) {
      expect(en[entry.key], entry.value.$1, reason: entry.key);
      expect(sl[entry.key], entry.value.$2, reason: entry.key);
    }
  });

  test('the full profile posts empty state is one sentence in both languages',
      () async {
    final en = jsonDecode(await File('lib/l10n/app_en.arb').readAsString())
        as Map<String, dynamic>;
    final sl = jsonDecode(await File('lib/l10n/app_sl.arb').readAsString())
        as Map<String, dynamic>;
    expect(en['profilePostsEmptySentence'], 'No posts yet.');
    expect(sl['profilePostsEmptySentence'], 'Objav še ni.');
  });

  test(
    'Slovenian direct address is informal outside owner-review copy',
    () async {
      final arb = jsonDecode(await File('lib/l10n/app_sl.arb').readAsString())
          as Map<String, dynamic>;
      final matches = <String>{
        for (final entry in arb.entries)
          if (!entry.key.startsWith('@') &&
              entry.value is String &&
              _hasFormalPluralAddress(entry.value as String))
            entry.key,
      };

      expect(
        matches.difference(_ownerReviewKeys),
        isEmpty,
        reason: {
          for (final key in matches.difference(_ownerReviewKeys))
            key: _formalPluralAddressWords(arb[key] as String),
        }.toString(),
      );
      expect(arb['supportSenderYou'], 'Ti');
    },
  );
}
