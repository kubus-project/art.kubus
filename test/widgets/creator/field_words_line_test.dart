import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/events/exhibition_creator_field.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
