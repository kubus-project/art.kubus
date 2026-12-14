import 'dart:convert';
import 'dart:io';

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
  'onboardingFlowAccountVerifyHint',
  'passkeyProtectionSignInOnlyMessage',
  'promotionBuilderConnectWalletForKub8',
  'promotionCheckoutReturnCancelledBody',
  'reportContentAccountNote',
  'reportContentDetailsRequired',
  'reportContentRightsNote',
  'settingsDeactivateAccountDialogBodyTitle',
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

void main() {
  test('Slovenian direct address is informal outside owner-review copy',
      () async {
    final arb = jsonDecode(
      await File('lib/l10n/app_sl.arb').readAsString(),
    ) as Map<String, dynamic>;
    final formalAddress = RegExp(
      r'(?:^|[^\p{L}])(?:vaš[\p{L}]*|vas|vam|vi|niste|ste|želite|'
      r'imate|potrebujete|'
      r'preverite|poskusite|dovolite|odjavite|odprete|omogočite|pišete|'
      r'preberete|prijavite|spremenite|središčite|uporabljate|vklopite|'
      r'nadaljujte|uporabite|izberite|vnesite|napišite|povejte|pojasnite|'
      r'odprite|navedite|hranite|shranite|dokumentirate|urejate|morete|'
      r'nadaljujete|naložite|spreminjate|objavite|vidite|začnete|zavrzite|'
      r'potrdite)(?=$|[^\p{L}])',
      caseSensitive: false,
      unicode: true,
    );
    final matches = <String>{
      for (final entry in arb.entries)
        if (!entry.key.startsWith('@') &&
            entry.value is String &&
            formalAddress.hasMatch(entry.value as String))
          entry.key,
    };

    expect(matches.difference(_ownerReviewKeys), isEmpty);
    expect(arb['supportSenderYou'], 'Ti');
  });
}
