import 'package:art_kubus/l10n/app_localizations.dart';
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
    await tester.tap(find.byType(Checkbox));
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
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).onChanged, isNull);
    expect(find.byType(InlineLoading), findsOneWidget);
    name.dispose();
    description.dispose();
  });
}
