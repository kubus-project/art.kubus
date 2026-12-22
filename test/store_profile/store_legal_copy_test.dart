import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/screens/support_center_screen.dart';
import 'package:art_kubus/widgets/legal_document_link_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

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

  storeProfileTest('the store privacy summary names the error reports', () {
    expect(privacySummaryFor(locales[0]), contains('error report'));
    expect(privacySummaryFor(locales[1]), contains('poročilo o napaki'));
  });

  test('Settings shows the summaries through the profile-aware helpers', () {
    final settings =
        File('lib/screens/settings_screen_parts/settings_screen_p3.dart')
            .readAsStringSync();
    expect(settings, contains('termsSummaryFor(l10n)'));
    expect(settings, contains('privacySummaryFor(l10n)'));
    expect(settings, isNot(contains('settingsTermsDialogBody')));
    expect(settings, isNot(contains('settingsPrivacyPolicyDialogBody')));
  });

  storeProfileWidgetTest('the Support FAQ has no wallet entry', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<SupportCenterProvider>(
        create: (_) => SupportCenterProvider(supportEnabled: true),
        child: const MaterialApp(
          locale: Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: SupportCenterScreen(initialSection: SupportSection.faq),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(locales[0].supportFaqQuestion1), findsOneWidget);
    expect(find.textContaining('wallet'), findsNothing);

    // The takedown answer keeps its link to the Terms.
    await tester.tap(find.text(locales[0].supportFaqQuestion6));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(LegalDocumentLinkAction), findsOneWidget);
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
