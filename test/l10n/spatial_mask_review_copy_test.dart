import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final en = AppLocalizationsEn();
  final sl = AppLocalizationsSl();

  test('the English notice uses the approved covered wording', () {
    expect(
      en.spatialMaskReviewNotice,
      'A face stays covered unless the person shown gives permission to uncover it.',
    );
  });

  test('the Slovenian notice uses the approved covered wording', () {
    expect(
      sl.spatialMaskReviewNotice,
      'Obraz ostane zakrit, dokler oseba na posnetku ne dovoli, da ga odkrijemo.',
    );
  });

  test('the approved review labels are exact in both languages', () {
    expect(en.spatialMaskReviewOpen, 'Check covered areas');
    expect(en.spatialMaskReviewTitle, 'Check covered areas');
    expect(en.spatialMaskReviewIntro,
        'Open each photo with covered areas and decide what happens to each area.');
    expect(en.spatialMaskReviewChoiceBlur, 'Keep covered');
    expect(en.spatialMaskReviewChoiceBlurFlagged, 'Cover this area');

    expect(sl.spatialMaskReviewOpen, 'Preveri zakrita območja');
    expect(sl.spatialMaskReviewTitle, 'Preveri zakrita območja');
    expect(sl.spatialMaskReviewIntro,
        'Odpri vsako fotografijo z zakritimi območji in se odloči, kaj naj se zgodi z vsakim od njih.');
    expect(sl.spatialMaskReviewChoiceBlur, 'Ohrani zakrito');
    expect(sl.spatialMaskReviewChoiceBlurFlagged, 'Zakrij to območje');
  });

  test('the source and review statuses use the approved covered copy', () {
    expect(en.spatialReconstructionPreparing,
        'Preparing your photos and clips: covering faces and solving camera positions.');
    expect(en.spatialMaskReviewAwaiting,
        'Some covered areas need checking before processing continues.');
    expect(en.spatialMaskReviewExpired,
        'No one checked the covered areas in time, so this attempt was closed. Choose Retry to start a new attempt.');
    expect(en.spatialMaskReviewUnsupported,
        'This kubus Node cannot check covered areas yet. Update it, then try again.');
    expect(en.spatialMaskReviewFailed,
        'Preparing the covered areas for checking did not finish. Your verified files are kept, so you can retry.');
    expect(en.spatialMaskReviewIncomplete,
        'Some covered areas had no decision, so processing stopped. Your verified files are kept, so you can retry.');
    expect(en.spatialMaskReviewInvalid,
        'The decisions on the covered areas could not be applied, so processing stopped. Your verified files are kept, so you can retry.');
    expect(en.spatialMaskReviewTooManyRegions,
        'One photo has more covered areas than can be checked. Replace it with a clearer photo, then retry.');
    expect(en.spatialMaskReviewTooLarge,
        'There are too many photos with covered areas to check in one go. Use fewer photos, then try again.');
    expect(en.spatialFaceMaskingFailed,
        'Covering the faces did not finish on this capture, so processing stopped. Your verified files are kept, so you can retry.');
    expect(en.spatialMaskReviewFaceUnconfirmed,
        'Some faces could not be confirmed as covered, so processing stopped. Your verified files are kept, so you can retry.');

    expect(sl.spatialReconstructionPreparing,
        'Pripravljamo tvoje fotografije in posnetke: zakrivamo obraze in določamo položaje kamere.');
    expect(sl.spatialMaskReviewAwaiting,
        'Preden se obdelava nadaljuje, je treba preveriti zakrita območja.');
    expect(sl.spatialMaskReviewExpired,
        'Zakrita območja niso bila pravočasno pregledana, zato se je ta poskus končal. Za nov poskus izberi možnost Poskusi znova.');
    expect(sl.spatialMaskReviewUnsupported,
        'To vozlišče kubus Node še ne podpira pregleda zakritih območij. Posodobi ga in poskusi znova.');
    expect(sl.spatialMaskReviewFailed,
        'Priprava zakritih območij za pregled ni uspela. Tvoje preverjene datoteke ostanejo shranjene, zato lahko poskusiš znova.');
    expect(sl.spatialMaskReviewIncomplete,
        'Pri nekaterih zakritih območjih ni bilo odločitve, zato se je obdelava ustavila. Tvoje preverjene datoteke ostanejo shranjene, zato lahko poskusiš znova.');
    expect(sl.spatialMaskReviewInvalid,
        'Odločitev o zakritih območjih ni bilo mogoče upoštevati, zato se je obdelava ustavila. Tvoje preverjene datoteke ostanejo shranjene, zato lahko poskusiš znova.');
    expect(sl.spatialMaskReviewTooManyRegions,
        'Ena fotografija ima več zakritih območij, kot jih je mogoče pregledati. Zamenjaj jo z jasnejšo in poskusi znova.');
    expect(sl.spatialMaskReviewTooLarge,
        'Fotografij z zakritimi območji je preveč, da bi jih bilo mogoče pregledati naenkrat. Uporabi manj fotografij in poskusi znova.');
    expect(sl.spatialFaceMaskingFailed,
        'Zakrivanje obrazov na tem zajemu ni uspelo, zato se je obdelava ustavila. Tvoje preverjene datoteke ostanejo shranjene, zato lahko poskusiš znova.');
    expect(sl.spatialMaskReviewFaceUnconfirmed,
        'Pri nekaterih obrazih ni bilo mogoče potrditi, da so zakriti, zato se je obdelava ustavila. Tvoje preverjene datoteke ostanejo shranjene, zato lahko poskusiš znova.');
  });

  test('the remaining review labels use covered wording in both languages', () {
    expect(en.spatialMaskReviewSummaryBlurred(2), 'Areas that stay covered: 2');
    expect(sl.spatialMaskReviewSummaryBlurred(2),
        'Območja, ki ostanejo zakrita: 2');
    expect(en.spatialMaskReviewTileNone, 'No covered areas');
    expect(sl.spatialMaskReviewTileNone, 'Brez zakritih območij');
    expect(en.spatialMaskReviewViewBlurred, 'Covered');
    expect(sl.spatialMaskReviewViewBlurred, 'Zakrito');
    expect(en.spatialMaskReviewNoRegions, 'No covered areas in this image.');
    expect(sl.spatialMaskReviewNoRegions, 'Na tej sliki ni zakritih območij.');
    expect(
      en.spatialMaskReviewChoicesCleared,
      'Photos were prepared again, so your decisions were cleared. Check the covered areas again.',
    );
    expect(
      sl.spatialMaskReviewChoicesCleared,
      'Fotografije so bile znova pripravljene, zato so se tvoje odločitve izbrisale. Zakrita območja preveri še enkrat.',
    );
  });

  test('covered area counts use all Slovenian plural forms', () {
    expect(sl.spatialMaskReviewTileBlurred(1), '1 zakrito območje');
    expect(sl.spatialMaskReviewTileBlurred(2), '2 zakriti območji');
    expect(sl.spatialMaskReviewTileBlurred(3), '3 zakrita območja');
    expect(sl.spatialMaskReviewTileBlurred(4), '4 zakrita območja');
    expect(sl.spatialMaskReviewTileBlurred(5), '5 zakritih območij');
    expect(sl.spatialMaskReviewTileBlurred(0), '0 zakritih območij');
  });

  test('all spatial status wording avoids blur terms in both ARBs', () {
    const prefixes = [
      'spatialMaskReview',
      'spatialFaceMask',
      'spatialReconstruction',
    ];
    final arbs = {
      'English': File('lib/l10n/app_en.arb'),
      'Slovenian': File('lib/l10n/app_sl.arb'),
    };
    final forbidden = RegExp(r'blur\w*|zamegl\w*', caseSensitive: false);

    for (final locale in arbs.entries) {
      final arb =
          jsonDecode(locale.value.readAsStringSync()) as Map<String, dynamic>;
      for (final entry in arb.entries.where(
          (entry) => prefixes.any((prefix) => entry.key.startsWith(prefix)))) {
        expect(entry.value, isA<String>(),
            reason: '${locale.key} ${entry.key}');
        expect(
          forbidden.hasMatch(entry.value as String),
          isFalse,
          reason: '${locale.key} ${entry.key}: ${entry.value}',
        );
      }
    }
  });
}
