import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/widgets/legal_document_link_action.dart';
import 'package:flutter_test/flutter_test.dart';

import 'store_profile_test_helpers.dart';

/// A store build has no wallet and is not sold to reviewers as a test version,
/// so its in-app Terms and Privacy summaries must not say either.
void main() {
  final walletOrTestWording = RegExp(
    'wallet|recovery phrase|prototype|devnet|denarnic|obnovitv|prototip',
    caseSensitive: false,
  );
  final locales = <AppLocalizations>[
    AppLocalizationsEn(),
    AppLocalizationsSl(),
  ];

  storeProfileTest('the legal summaries leave out wallet and prototype wording',
      () {
    for (final l10n in locales) {
      final terms = termsSummaryFor(l10n);
      final privacy = privacySummaryFor(l10n);
      expect(terms, isNot(matches(walletOrTestWording)));
      expect(privacy, isNot(matches(walletOrTestWording)));
      // The takedown route stays in both summaries.
      expect(terms, contains('support@kubus.site'));
    }
  });

  storeProfileTest(
      'the store privacy summary does not call analytics anonymous', () {
    expect(privacySummaryFor(locales[0]), isNot(contains('anonymous')));
    expect(privacySummaryFor(locales[0]), contains('takedown notice'));
    expect(privacySummaryFor(locales[1]), isNot(contains('anonimn')));
    expect(privacySummaryFor(locales[1]), contains('Obvestilo'));
  });

  test('AR copy names no other mobile platform', () {
    final otherPlatform = RegExp('android|arcore', caseSensitive: false);
    for (final l10n in locales) {
      expect(l10n.arNotSupportedMessage, isNot(matches(otherPlatform)));
      expect(l10n.desktopCommunityArAttachmentsBody,
          isNot(matches(otherPlatform)));
    }
  });
}
