import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/community/community_search_row.dart';
import 'package:art_kubus/widgets/profile_identity_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final language in ['en', 'sl']) {
    testWidgets('a found tag says what is known about it ($language)',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final l10n = lookupAppLocalizations(Locale(language));
      for (final said in [
        l10n.communitySearchAddNewTag,
        l10n.communitySearchTagUses(3),
      ]) {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: CommunitySearchRow(
              title: const Text('#mural'),
              subtitle: said,
              onTap: () {},
            ),
          ),
        ));
        expect(find.bySemanticsLabel('#mural\n$said'), findsOneWidget);
      }
      semantics.dispose();
    });

    testWidgets('a found person is named with handle and marks ($language)',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final semantics = tester.ensureSemantics();
      final l10n = lookupAppLocalizations(Locale(language));
      var opened = 0;
      await tester.pumpWidget(MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CommunitySearchRow(
            title: ProfileIdentitySummary(
              identity: ProfileIdentityData.fromProfileMap(
                const {
                  'displayName': 'Ana Primer',
                  'username': 'ana.primer',
                  'isArtist': true,
                  'isVerified': true,
                },
                fallbackLabel: 'Unknown',
              ),
              fetchMissingAvatar: false,
            ),
            onTap: () => opened++,
          ),
        ),
      ));
      await tester.pump();
      final row = tester
          .getSemantics(find.byType(CommunitySearchRow))
          .getSemanticsData();
      expect(
          row.label,
          allOf(
              contains('Ana Primer'),
              contains('@ana.primer'),
              contains(l10n.badgeArtistLabel),
              contains(l10n.peopleVerifiedLabel)));
      expect(row.flagsCollection.isButton, isTrue);
      await tester.tap(find.byType(CommunitySearchRow));
      expect(opened, 1);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
