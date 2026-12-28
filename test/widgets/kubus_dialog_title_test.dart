import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/settings_confirmation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// In a dialog title no word is cut: the last sign stays with its word, also
/// on a narrow phone with large text.
const _titles = ['Zapreš brez shranjevanja?', 'Leave without saving?'];

Future<BuildContext> _page(WidgetTester tester) async {
  tester.view.physicalSize = const Size(320, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late BuildContext page;
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(2)),
      child: child!,
    ),
    home: Builder(builder: (context) {
      page = context;
      return const Scaffold();
    }),
  ));
  return page;
}

void _expectWholeWords(WidgetTester tester, String title) {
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
  expect(tester.getRect(find.text(title)).right, lessThanOrEqualTo(320));
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('a question keeps its button lines on a dense desktop browser',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(visualDensity: VisualDensity.compact),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
            body: SettingsConfirmation(
                title: 'Delete your account?',
                body: 'body',
                confirm: 'Continue',
                onConfirm: () {}))));
    final button = find.widgetWithText(TextButton, 'Continue');
    expect(tester.getSize(button).height, 48);
    final face = tester.widget<Material>(
        find.descendant(of: button, matching: find.byType(Material)).first);
    final side = (face.shape! as OutlinedBorder).side;
    expect(side.width, 2);
    expect(side.color, isNot(face.color));
  });

  testWidgets('the title of a family dialog names it for a screen reader',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final page = await _page(tester);
    showKubusDialog<void>(
        context: page,
        builder: (_) =>
            const KubusAlertDialog(title: Text('Delete this work?')));
    await tester.pumpAndSettle();
    final title = tester.getSemantics(find.text('Delete this work?'));
    final flags = title.flagsCollection;
    // Read before the handle goes, so a failure does not leave it open.
    final named = flags.namesRoute;
    final label = title.label;
    var scoped = false;
    for (var node = title.parent; node != null; node = node.parent) {
      scoped = scoped || node.flagsCollection.scopesRoute;
    }
    semantics.dispose();
    expect(label, 'Delete this work?');
    expect(named, isTrue);
    expect(scoped, isTrue);
  });

  for (final title in _titles) {
    testWidgets('family dialog: $title', (tester) async {
      final page = await _page(tester);
      showKubusDialog<void>(
          context: page, builder: (_) => KubusAlertDialog(title: Text(title)));
      await tester.pumpAndSettle();
      _expectWholeWords(tester, title);
    });

    testWidgets('sheet: $title', (tester) async {
      final page = await _page(tester);
      showKubusSheet<void>(
          context: page, title: title, builder: (_) => const Text('body'));
      await tester.pumpAndSettle();
      _expectWholeWords(tester, title);
    });

    testWidgets('settings confirmation: $title', (tester) async {
      final page = await _page(tester);
      showSettingsConfirmation<void>(
          page,
          (_) => SettingsConfirmation(
              title: title,
              body: 'body',
              confirm: 'yes',
              onConfirm: () async => true));
      await tester.pumpAndSettle();
      _expectWholeWords(tester, title);
    });
  }
}
