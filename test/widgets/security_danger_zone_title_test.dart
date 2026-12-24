import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/security/security_danger_zone.dart';
import 'package:art_kubus/widgets/security/security_method_row.dart';
import 'package:art_kubus/widgets/security/security_state_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// On a narrow phone with large text the state pill goes under the heading; it
/// does not squeeze the heading into one letter a line.
void main() {
  testWidgets('the danger zone heading keeps its words whole', (tester) async {
    tester.view.physicalSize = const Size(320, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('sl'),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
      home: const Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(21),
          child: SecurityDangerZone(rows: [
            SecurityMethodRow(
              title: 'row',
              description: 'row',
              icon: Icons.delete_forever_outlined,
              status: SecurityHubStatus.destructive,
            ),
          ]),
        ),
      ),
    ));
    final context = tester.element(find.byType(SecurityDangerZone));
    final title = AppLocalizations.of(context)!.settingsDangerZoneSectionTitle;
    final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(title), matching: find.byType(RichText)));
    var start = 0;
    for (final word in title.split(' ')) {
      final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: start + word.length));
      expect(boxes.map((box) => box.top.round()).toSet(), hasLength(1),
          reason: '"$word" is cut across lines');
      start += word.length + 1;
    }
  });
}
