import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/community/community_search_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
              label: '#mural',
              title: const Text('#mural'),
              subtitle: said,
              onTap: () {},
            ),
          ),
        ));
        expect(find.bySemanticsLabel('#mural, $said'), findsOneWidget);
      }
      semantics.dispose();
    });
  }
}
