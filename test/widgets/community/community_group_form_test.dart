import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/community/community_group_form.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('changing visibility leaves submit disabled until a name exists',
      (tester) async {
    final name = TextEditingController();
    final description = TextEditingController();
    var submitted = false;
    var isPublic = true;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Center(
          child: SizedBox(
              width: 390,
              child: CommunityGroupForm(
                name: name,
                description: description,
                creating: false,
                isPublic: isPublic,
                onPublicChanged: (value) => isPublic = value,
                onSubmit: () => submitted = true,
              )),
        ),
      ),
    ));

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    expect(find.text(l10n.communityCreateGroupNameLabel), findsOneWidget);
    expect(
        find.text(l10n.communityCreateGroupDescriptionLabel), findsOneWidget);
    expect(find.text(l10n.communityCreateGroupPublicHint), findsOneWidget);
    await tester.tap(find.byType(KubusCheckSquare));
    await tester.pumpAndSettle();
    expect(isPublic, isFalse);
    await tester.enterText(
        find.byKey(const ValueKey('community_group_name')), '   ');
    await tester.pump();
    expect(
        tester.widget<KubusButton>(find.byType(KubusButton)).onPressed, isNull);
    await tester.enterText(
        find.byKey(const ValueKey('community_group_name')), 'Makers');
    await tester.pump();
    await tester.tap(find.text(l10n.communityCreateGroupButton));
    await tester.pump();
    expect(submitted, isTrue);
    name.dispose();
    description.dispose();
  });

  testWidgets('disables actions and fields while creating', (tester) async {
    final name = TextEditingController();
    final description = TextEditingController();
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 420,
            child: CommunityGroupForm(
              name: name,
              description: description,
              creating: true,
              isPublic: true,
              onPublicChanged: (_) {},
              onSubmit: () {},
            ),
          ),
        ),
      ),
    ));

    expect(tester.widget<TextField>(find.byType(TextField).first).enabled,
        isFalse);
    expect(
        tester.widget<KubusButton>(find.byType(KubusButton)).onPressed, isNull);
    expect(
        tester.widget<KubusCheckSquare>(find.byType(KubusCheckSquare)).enabled,
        isFalse);
    expect(find.byType(InlineLoading), findsOneWidget);
    name.dispose();
    description.dispose();
  });

  for (final locale in <Locale>[const Locale('en'), const Locale('sl')]) {
    testWidgets(
        'requires three trimmed name characters in ${locale.languageCode}',
        (tester) async {
      final name = TextEditingController();
      final description = TextEditingController();
      var submitted = false;
      addTearDown(name.dispose);
      addTearDown(description.dispose);
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 390,
              child: CommunityGroupForm(
                name: name,
                description: description,
                creating: false,
                isPublic: true,
                onPublicChanged: (_) {},
                onSubmit: () => submitted = true,
              ),
            ),
          ),
        ),
      ));

      final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
      final field = find.byKey(const ValueKey('community_group_name'));
      final submit = find.text(l10n.communityCreateGroupButton);
      await tester.ensureVisible(field);
      await tester.enterText(field, '  AB  ');
      await tester.pumpAndSettle();
      expect(find.text(l10n.communityCreateGroupNameMinLengthError),
          findsOneWidget);
      expect(tester.widget<KubusButton>(find.byType(KubusButton)).onPressed,
          isNull);

      await tester.enterText(field, ' ABC ');
      await tester.pumpAndSettle();
      expect(
          find.text(l10n.communityCreateGroupNameMinLengthError), findsNothing);
      expect(tester.widget<KubusButton>(find.byType(KubusButton)).onPressed,
          isNotNull);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      expect(submitted, isTrue);
    });
  }
}
