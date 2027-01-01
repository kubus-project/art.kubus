import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/community/community_place_name_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the place name window keeps its own seeded field through exits',
      (tester) async {
    String? result;

    Future<void> open(BuildContext context) async {
      result = null;
      result = await showCommunityPlaceNameDialog(
        context,
        title: 'Name this place',
        hintText: 'Place name',
        initialValue: 'Existing shared name',
      );
    }

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => open(context),
            child: const Text('Open name window'),
          ),
        ),
      ),
    ));

    Future<void> tapOpen() async {
      await tester.tap(find.text('Open name window'));
      await tester.pumpAndSettle();
      expect(find.byType(CommunityPlaceNameDialog), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Existing shared name',
      );
    }

    await tapOpen();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isNull);

    await tapOpen();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(result, isNull);

    await tapOpen();
    await tester.enterText(find.byType(TextField), 'Renamed place');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(result, 'Renamed place');
    expect(tester.takeException(), isNull);
  });

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets('N24 place name needs words and keeps its field name $locale',
        (tester) async {
      String? result;

      Future<void> open(BuildContext context) async {
        result = null;
        result = await showCommunityPlaceNameDialog(
          context,
          title: AppLocalizations.of(context)!.communityNameThisPlaceTitle,
          hintText: AppLocalizations.of(context)!.communityNamePlaceHint,
          initialValue: 'Existing shared name',
        );
      }

      await tester.pumpWidget(MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => open(context),
              child: const Text('Open name window'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Open name window'));
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(
        tester.element(find.byType(CommunityPlaceNameDialog)),
      )!;
      final field = find.byType(TextField);
      final save = find.widgetWithText(FilledButton, l10n.commonSave);
      expect(find.text(l10n.communityNameThisPlaceTitle), findsOneWidget,
          reason: 'N24 all callers use the same title');
      expect(
          tester.getSemantics(field).getSemanticsData(),
          isSemantics(
              label: l10n.communityNameThisPlaceTitle, isTextField: true),
          reason: 'N24 the field keeps its name');

      await tester.enterText(field, '');
      await tester.pump();
      expect(find.text(l10n.communityPlaceNameWriteHint), findsOneWidget,
          reason: 'N24 empty field instruction');
      expect(find.bySemanticsLabel(l10n.communityPlaceNameWriteHint),
          findsOneWidget,
          reason: 'N24 the instruction is spoken');
      expect(tester.widget<FilledButton>(save).onPressed, isNull,
          reason: 'N24 empty name cannot be saved');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.byType(CommunityPlaceNameDialog), findsOneWidget,
          reason: 'N24 Enter leaves the empty dialog open');
      expect(result, isNull, reason: 'N24 Enter does not rename');

      await tester.enterText(field, '   ');
      await tester.pump();
      expect(tester.widget<FilledButton>(save).onPressed, isNull,
          reason: 'N24 whitespace cannot be saved');
      expect(find.text(l10n.communityPlaceNameWriteHint), findsOneWidget,
          reason: 'N24 whitespace instruction');

      await tester.enterText(field, 'New shared name');
      await tester.pump();
      expect(find.text(l10n.communityPlaceNameWriteHint), findsNothing,
          reason: 'N24 instruction clears after typing');
      expect(
          tester.getSemantics(field).getSemanticsData(),
          isSemantics(
              label: l10n.communityNameThisPlaceTitle, isTextField: true),
          reason: 'N24 field name remains while it has text');
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull,
          reason: 'N24 typing enables Save');

      await tester.tap(find.text(l10n.commonCancel));
      await tester.pumpAndSettle();
      expect(result, isNull, reason: 'N24 Cancel keeps the old name');

      await tester.tap(find.text('Open name window'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Final place name');
      await tester.tap(find.text(l10n.commonSave));
      await tester.pumpAndSettle();
      expect(result, 'Final place name', reason: 'N24 a real name is saved');
    });
  }
}
