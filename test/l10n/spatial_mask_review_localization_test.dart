import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final en = AppLocalizationsEn();
  final sl = AppLocalizationsSl();

  test('the owner notice is the agreed English sentence', () {
    expect(
      en.spatialMaskReviewNotice,
      'Keep all faces blurred unless the person whose face it is has given permission.',
    );
  });

  test('the Slovenian notice keeps the imperative of the English notice', () {
    expect(
      sl.spatialMaskReviewNotice,
      'Vsi obrazi naj ostanejo zamegljeni, razen če je oseba dovolila, da je njen obraz viden.',
    );
  });

  test('Slovenian uses one word for the blur across the attempt and the review',
      () {
    expect(sl.spatialReconstructionPreparing, contains('zamegljujemo obraze'));
    expect(sl.spatialMaskReviewNotice, contains('zamegljeni'));
    expect(sl.spatialMaskReviewTileBlurred(2), contains('zamegljeni'));
    expect(sl.spatialMaskReviewSummaryNotAFace(2),
        'Prikazana območja, ki niso obraz: 2');
    // The summary lines agree with the neuter plural "območja".
    expect(
        sl.spatialMaskReviewSummaryPermission(2), 'Prikazana z dovoljenjem: 2');
  });

  test('the toggle reads Blurred and Original, in the blurred family', () {
    expect(en.spatialMaskReviewViewBlurred, 'Blurred');
    expect(en.spatialMaskReviewViewOriginal, 'Original');
    expect(sl.spatialMaskReviewViewBlurred, 'Zamegljeno');
    expect(sl.spatialMaskReviewViewOriginal, 'Izvirnik');
  });

  test('a review set that is too large says to use fewer photos', () {
    expect(en.spatialMaskReviewTooLarge, contains('Use fewer photos'));
    expect(sl.spatialMaskReviewTooLarge, contains('manj fotografij'));
    expect(sl.spatialMaskReviewTooLarge, contains('zamegljen'));
  });

  test('a submission refused for its variants says to open both again', () {
    expect(en.spatialReviewVariantsNotReviewed, contains('Open both previews'));
    expect(
        sl.spatialReviewVariantsNotReviewed, contains('Odpri obe različici'));
  });

  // Contract 36: the exact wording, in both languages.
  test('a candidate that changed after it was opened says so and asks for both',
      () {
    expect(en.spatialReviewCandidateChanged,
        'This reconstruction changed after you opened it. Open both versions again, then submit.');
    expect(sl.spatialReviewCandidateChanged,
        'Rekonstrukcija se je po odprtju spremenila. Znova odpri obe različici in jo nato oddaj.');
  });

  test('the original view says on purpose why it looks soft, in both languages',
      () {
    expect(en.spatialMaskReviewOriginalLowResolution,
        'The original is shown at low resolution on purpose.');
    expect(sl.spatialMaskReviewOriginalLowResolution,
        'Izvirnik je namenoma prikazan v nizki ločljivosti.');
  });

  // The send bar says this when every photo is left out: it names the one thing
  // the send needs, since no area is left to decide.
  test('a send with every photo left out says one photo or frame must stay in',
      () {
    expect(en.spatialMaskReviewKeepOne,
        'Keep at least one photo or video frame in, so the decisions can be sent.');
    expect(sl.spatialMaskReviewKeepOne,
        'Ohrani vsaj eno fotografijo ali sličico iz videa, da lahko pošlješ odločitve.');
  });

  test('blurred-area counts follow Slovenian plural forms', () {
    expect(sl.spatialMaskReviewTileBlurred(1), '1 zamegljeno območje');
    expect(sl.spatialMaskReviewTileBlurred(2), '2 zamegljeni območji');
    expect(sl.spatialMaskReviewTileBlurred(3), '3 zamegljena območja');
    expect(sl.spatialMaskReviewTileBlurred(4), '4 zamegljena območja');
    expect(sl.spatialMaskReviewTileBlurred(5), '5 zamegljenih območij');
    expect(sl.spatialMaskReviewTileBlurred(0), '0 zamegljenih območij');
  });

  test('blurred-area counts read naturally in English', () {
    expect(en.spatialMaskReviewTileBlurred(1), '1 blurred area');
    expect(en.spatialMaskReviewTileBlurred(0), '0 blurred areas');
    expect(en.spatialMaskReviewTileBlurred(3), '3 blurred areas');
  });

  test('the new strings are translated, not copied from English', () {
    final english = <String>[
      en.spatialMaskReviewAwaiting,
      en.spatialMaskReviewOpen,
      en.spatialMaskReviewExpired,
      en.spatialMaskReviewUnsupported,
      en.spatialMaskReviewFailed,
      en.spatialMaskReviewIncomplete,
      en.spatialMaskReviewInvalid,
      en.spatialMaskReviewTooManyRegions,
      en.spatialFaceMaskingFailed,
      en.spatialMaskReviewTitle,
      en.spatialMaskReviewIntro,
      en.spatialMaskReviewNoticeAccept,
      en.spatialMaskReviewUnfinished,
      en.spatialMaskReviewSubmit,
      en.spatialMaskReviewSummaryTitle,
      en.spatialMaskReviewSummaryBody,
      en.spatialMaskReviewTileLeftOut,
      en.spatialMaskReviewTileNeedsDecision,
      en.spatialMaskReviewTileNone,
      en.spatialMaskReviewViewBlurred,
      en.spatialMaskReviewViewOriginal,
      en.spatialMaskReviewTooLarge,
      en.spatialMaskReviewLeaveOut,
      en.spatialMaskReviewLeaveOutFrame,
      en.spatialMaskReviewNoRegions,
      en.spatialMaskReviewChoiceBlur,
      en.spatialMaskReviewChoiceBlurFlagged,
      en.spatialMaskReviewChoiceNotAFace,
      en.spatialMaskReviewChoicePermission,
      en.spatialMaskReviewAttest,
      en.spatialMaskReviewNote,
      en.spatialMaskReviewChooseOne,
      en.spatialMaskReviewLoadFailed,
      en.spatialMaskReviewClosed,
      en.spatialMaskReviewNoticeChanged,
      en.spatialMaskReviewSubmitFailed,
      en.spatialMaskReviewChoicesCleared,
      en.spatialMaskReviewImageFailed,
      en.spatialMaskReviewFaceUnconfirmed,
      en.spatialMaskReviewOriginalLowResolution,
      en.spatialReviewCandidateChanged,
    ];
    final slovene = <String>[
      sl.spatialMaskReviewAwaiting,
      sl.spatialMaskReviewOpen,
      sl.spatialMaskReviewExpired,
      sl.spatialMaskReviewUnsupported,
      sl.spatialMaskReviewFailed,
      sl.spatialMaskReviewIncomplete,
      sl.spatialMaskReviewInvalid,
      sl.spatialMaskReviewTooManyRegions,
      sl.spatialFaceMaskingFailed,
      sl.spatialMaskReviewTitle,
      sl.spatialMaskReviewIntro,
      sl.spatialMaskReviewNoticeAccept,
      sl.spatialMaskReviewUnfinished,
      sl.spatialMaskReviewSubmit,
      sl.spatialMaskReviewSummaryTitle,
      sl.spatialMaskReviewSummaryBody,
      sl.spatialMaskReviewTileLeftOut,
      sl.spatialMaskReviewTileNeedsDecision,
      sl.spatialMaskReviewTileNone,
      sl.spatialMaskReviewViewBlurred,
      sl.spatialMaskReviewViewOriginal,
      sl.spatialMaskReviewTooLarge,
      sl.spatialMaskReviewLeaveOut,
      sl.spatialMaskReviewLeaveOutFrame,
      sl.spatialMaskReviewNoRegions,
      sl.spatialMaskReviewChoiceBlur,
      sl.spatialMaskReviewChoiceBlurFlagged,
      sl.spatialMaskReviewChoiceNotAFace,
      sl.spatialMaskReviewChoicePermission,
      sl.spatialMaskReviewAttest,
      sl.spatialMaskReviewNote,
      sl.spatialMaskReviewChooseOne,
      sl.spatialMaskReviewLoadFailed,
      sl.spatialMaskReviewClosed,
      sl.spatialMaskReviewNoticeChanged,
      sl.spatialMaskReviewSubmitFailed,
      sl.spatialMaskReviewChoicesCleared,
      sl.spatialMaskReviewImageFailed,
      sl.spatialMaskReviewFaceUnconfirmed,
      sl.spatialMaskReviewOriginalLowResolution,
      sl.spatialReviewCandidateChanged,
    ];
    for (var i = 0; i < english.length; i++) {
      expect(slovene[i], isNotEmpty, reason: 'string $i');
      expect(slovene[i], isNot(english[i]), reason: english[i]);
    }
  });
}
