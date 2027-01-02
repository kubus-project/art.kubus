import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The text of each child span that is bold italic, in reading order.
List<String> _emphasised(TextSpan root) {
  return [
    for (final child in root.children ?? const <InlineSpan>[])
      if (child is TextSpan &&
          child.style?.fontStyle == FontStyle.italic &&
          child.style?.fontWeight == FontWeight.w800)
        child.text ?? '',
  ];
}

void main() {
  test('the English sentence keeps its words, with kubus in bold italic', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final span = PublicEntityNotFoundWords.messageSpan(
      l10n.publicEntityNotFoundMessage,
      const TextStyle(),
    );

    expect(
      span.toPlainText(),
      'Oops, this is no longer on kubus. But there is a lot of art that is. Come and find some.',
    );
    expect(_emphasised(span), ['kubus']);
  });

  test('the Slovene sentence keeps its words, with kubusu in bold italic', () {
    final l10n = lookupAppLocalizations(const Locale('sl'));
    final span = PublicEntityNotFoundWords.messageSpan(
      l10n.publicEntityNotFoundMessage,
      const TextStyle(),
    );

    expect(
      span.toPlainText(),
      'Ups, tega na kubusu ni več. Je pa tu še veliko umetnosti. Pridi in jo razišči.',
    );
    expect(
      _emphasised(span),
      ['kubusu'],
      reason: 'the locative of kubus is the brand word too (contract 1.10)',
    );
  });

  testWidgets('the body shows the copy and offers no retry', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: Center(child: PublicEntityNotFoundBody()),
        ),
      ),
    );

    // Lead ruling on S17: the approved page of art.kubus.site. The word in
    // squares, the sentence's two halves as heading and text, and the map.
    expect(find.byType(Icon), findsNothing);
    expect(find.byType(KubusSquareTitle), findsOneWidget);
    final said = tester
        .widgetList<Text>(find.byType(Text))
        .map((text) => text.textSpan?.toPlainText())
        .whereType<String>()
        .join(' ');
    expect(said, l10n.publicEntityNotFoundMessage);
    expect(find.text(l10n.commonOpenMap), findsOneWidget);
    expect(find.text(l10n.commonBack), findsNothing);
    expect(find.text(l10n.commonRetry), findsNothing);
    expect(find.byIcon(Icons.refresh), findsNothing);
  });

  testWidgets('a very wide window shows the 1440 page, centred',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<(Rect, Rect)> at(double width) async {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: PublicEntityNotFoundBody()),
        ),
      );
      return (
        tester.getRect(find.byType(KubusSquareTitle)),
        tester.getRect(find
            .text(lookupAppLocalizations(const Locale('en')).commonOpenMap)),
      );
    }

    final drawn = await at(1440);
    final wide = await at(2560);
    expect(wide.$1.left, closeTo(drawn.$1.left + 560, .6));
    expect(wide.$1.width, closeTo(drawn.$1.width, .6));
    expect(wide.$2.left, closeTo(drawn.$2.left + 560, .6));
  });
}
