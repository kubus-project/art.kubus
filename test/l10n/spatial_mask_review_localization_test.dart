import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final en = AppLocalizationsEn();
  final sl = AppLocalizationsSl();

  test('the covered-only notice is exact in English and Slovenian', () {
    expect(en.spatialMaskReviewNotice,
        'Covered areas stay covered during processing.');
    expect(sl.spatialMaskReviewNotice,
        'Zakrita območja med obdelavo ostanejo zakrita.');
  });

  test('review copy describes only masking and image exclusion', () {
    expect(en.spatialMaskReviewIntro,
        'Open each photo with covered areas and choose to keep it or leave it out.');
    expect(sl.spatialMaskReviewIntro,
        'Odpri fotografije z zakritimi območji in jih obdrži ali izpusti.');
    expect(en.spatialMaskReviewChoiceBlurFlagged, 'Cover this area');
    expect(sl.spatialMaskReviewChoiceBlurFlagged, 'Zakrij to območje');
    expect(en.spatialMaskReviewChooseOne, 'Cover this area to continue.');
    expect(sl.spatialMaskReviewChooseOne, 'Za nadaljevanje zakrij to območje.');
  });

  test('review ARBs contain no show, consent or original-image options', () {
    final forbidden = RegExp(
        r'\b(show|shown|original|permission|consent|attest|izvirnik|dovoljen\w*)\b',
        caseSensitive: false);
    for (final entry in {
      'English': File('lib/l10n/app_en.arb'),
      'Slovenian': File('lib/l10n/app_sl.arb'),
    }.entries) {
      final arb = jsonDecode(entry.value.readAsStringSync()) as Map;
      for (final item in arb.entries
          .where((item) => item.key.startsWith('spatialMaskReview'))) {
        expect(forbidden.hasMatch(item.value.toString()), isFalse,
            reason: '${entry.key} ${item.key}: ${item.value}');
      }
    }
  });

  test('covered-area counts retain Slovenian plural forms', () {
    expect(sl.spatialMaskReviewTileBlurred(1), '1 zakrito območje');
    expect(sl.spatialMaskReviewTileBlurred(2), '2 zakriti območji');
    expect(sl.spatialMaskReviewTileBlurred(3), '3 zakrita območja');
    expect(sl.spatialMaskReviewTileBlurred(5), '5 zakritih območij');
  });
}
