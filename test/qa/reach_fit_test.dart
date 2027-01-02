import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/frames.dart';
import '../support/qa_font_loader.dart';
import '../support/reach_harness.dart';

/// Reach lays out in every state and size.
void main() {
  installEmptySecureStorage();
  setUpAll(QaFontLoader.ensureLoaded);

  const views = <(String, Size, Brightness, String, double)>[
    ('390-light', Size(390, 1300), Brightness.light, 'en', 1),
    ('390-dark-sl', Size(390, 1300), Brightness.dark, 'sl', 1),
    ('900-light', Size(900, 1100), Brightness.light, 'en', 1),
    ('1440-light', Size(1440, 1000), Brightness.light, 'en', 1),
    ('1440-dark-sl', Size(1440, 1000), Brightness.dark, 'sl', 1),
    ('320-sl-2x', Size(320, 2600), Brightness.light, 'sl', 2),
  ];

  for (final state in ['full', 'failed', 'zero', 'guest']) {
    for (final (view, size, brightness, locale, scale) in views) {
      testWidgets('$state $view', (tester) async {
        final verification = await reachMember();
        addTearDown(verification.dispose);
        final errors = await mountReach(
          tester,
          size: size,
          brightness: brightness,
          locale: Locale(locale),
          profile: state == 'guest' ? null : reachProfile(),
          verification: verification,
          statsApi: ReachStats(
            failSnapshot: state == 'failed',
            zero: state == 'zero',
            rich: state == 'full',
          ),
          textScale: scale,
        );
        expect(errors, isEmpty);
        expect(tester.takeException(), isNull);
        await saveFrame(tester, 'reach-$state-$view');
      });
    }
  }
}
