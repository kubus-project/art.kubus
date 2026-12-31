import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/events/exhibition_creator_field.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('one-line creator fields are 48 px, with a larger explicit size',
      (tester) async {
    final title = TextEditingController();
    final picked = TextEditingController();
    final claimController = TextEditingController();
    final note = TextEditingController();
    addTearDown(title.dispose);
    addTearDown(picked.dispose);
    addTearDown(claimController.dispose);
    addTearDown(note.dispose);

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CreatorTextBox(
                key: const Key('typed-48'),
                label: 'Typed',
                controller: title,
              ),
              CreatorPickBox<int>(
                key: const Key('picked-48'),
                label: 'Picked',
                value: 1,
                text: 'Artwork',
                onPick: () {},
              ),
              ExhibitionFormField(
                key: const Key('exhibition-typed-48'),
                label: 'Exhibition title',
                controller: picked,
              ),
              ExhibitionFormField(
                key: const Key('exhibition-picked-48'),
                label: 'Starts',
                value: 'Date',
                onTap: () {},
              ),
              CreatorTextBox(
                key: const Key('claim-55'),
                label: 'Claim',
                controller: claimController,
                fieldHeight: 55,
              ),
              CreatorTextBox(
                key: const Key('multiline'),
                label: 'Note',
                controller: note,
                maxLines: 2,
              ),
            ],
          ),
        ),
      ),
    ));

    final typed = tester.getSize(find.descendant(
      of: find.byKey(const Key('typed-48')),
      matching: find.byType(InputDecorator),
    ));
    final pickedSize = tester.getSize(find.descendant(
      of: find.byKey(const Key('picked-48')),
      matching: find.byType(InkWell),
    ));
    final exhibitionTyped = tester.getSize(find.descendant(
      of: find.byKey(const Key('exhibition-typed-48')),
      matching: find.byType(TextField),
    ));
    final exhibitionPicked = tester.getSize(find.descendant(
      of: find.byKey(const Key('exhibition-picked-48')),
      matching: find.byType(InkWell),
    ));
    final claimSize = tester.getSize(find.descendant(
      of: find.byKey(const Key('claim-55')),
      matching: find.byType(InputDecorator),
    ));
    final multiline = tester.getSize(find.descendant(
      of: find.byKey(const Key('multiline')),
      matching: find.byType(InputDecorator),
    ));

    expect(typed.height, closeTo(48, 0.1));
    expect(pickedSize.height, closeTo(48, 0.1));
    expect(exhibitionTyped.height, closeTo(48, 0.1));
    expect(exhibitionPicked.height, closeTo(48, 0.1));
    expect(claimSize.height, closeTo(55, 0.1));
    expect(multiline.height, greaterThan(48));
  });

  testWidgets('creator buttons in one action row are both 55 px',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            CreatorButton(label: 'Discard', onPressed: () {}, filled: false),
            CreatorButton(label: 'Next', onPressed: () {}),
          ],
        ),
      ),
    ));

    final discard = tester.getSize(find.widgetWithText(TextButton, 'Discard'));
    final next = tester.getSize(find.widgetWithText(TextButton, 'Next'));
    expect(discard.height, closeTo(55, 0.1));
    expect(next.height, closeTo(55, 0.1));
  });

  testWidgets('words begin on one line in typed and pressed fields',
      (tester) async {
    final box = TextEditingController(text: 'Box');
    final field = TextEditingController(text: 'Field');
    addTearDown(box.dispose);
    addTearDown(field.dispose);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CreatorTextBox(label: 'Typed', controller: box),
              CreatorPickBox<int>(
                  label: 'Chosen', value: 1, text: 'Pick', onPick: () {}),
              ExhibitionFormField(label: 'Typed there', controller: field),
              ExhibitionFormField(label: 'Day', value: 'Date', onTap: () {}),
            ],
          ),
        ),
      ),
    ));
    double typed(String words) => tester
        .getTopLeft(find.byWidgetPredicate(
            (w) => w is EditableText && w.controller.text == words))
        .dx;
    expect(typed('Box'), 17);
    expect(tester.getTopLeft(find.text('Pick')).dx, 17);
    expect(typed('Field'), 17);
    expect(tester.getTopLeft(find.text('Date')).dx, 17);
  });
}
