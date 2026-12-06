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

  test('the review screen and its entry button have no blur wording', () {
    final screen = File(
      'lib/screens/spatial/artwork_spatial_mask_review_screen.dart',
    ).readAsStringSync();
    final screenKeys = RegExp(r'l10n\.(spatialMaskReview[A-Za-z0-9_]*)')
        .allMatches(screen)
        .map((match) => match.group(1)!)
        .toSet()
      ..add('spatialMaskReviewOpen');
    final english = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync())
        as Map<String, dynamic>;
    final slovene = jsonDecode(File('lib/l10n/app_sl.arb').readAsStringSync())
        as Map<String, dynamic>;
    final forbidden = RegExp(r'blur\w*|zamegl\w*', caseSensitive: false);

    for (final key in screenKeys) {
      for (final value in [english[key] as String, slovene[key] as String]) {
        expect(forbidden.hasMatch(value), isFalse, reason: '$key: $value');
      }
    }
  });
}
