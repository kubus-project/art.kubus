import 'package:art_kubus/models/artwork_comment.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/detail/close_by_row.dart';
import 'package:art_kubus/widgets/detail/record_opening.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:art_kubus/models/art_marker.dart';

import '../../support/artwork_page_fixture.dart';
import '../../support/qa_font_loader.dart';

class _NoModelRead extends SampleProvider {
  @override
  String? spatialHistoryErrorFor(String artworkId) => 'unavailable';
}

/// R77, round 2: the parts under the artwork's opening, as drawn.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  Finder part(String id) => find.byKey(Key('work-$id'), skipOffstage: false);
  Finder words(String text) => find.text(text, skipOffstage: false);

  List<ArtworkComment> thread(int count) => [
        for (var i = 0; i < count; i++)
          ArtworkComment(
              id: 'c$i',
              artworkId: artworkKey,
              userId: '',
              userName: 'Person $i',
              content: 'Words $i',
              createdAt: DateTime.now().subtract(Duration(days: count - i))),
      ];

  List<ArtMarker> near() => [
        ArtMarker(
            id: 'near-1',
            artworkId: 'near-work-1',
            name: 'Small dragon',
            description: '',
            position: const LatLng(46.0521, 14.5088),
            type: ArtMarkerType.artwork,
            category: 'Mosaic',
            createdAt: DateTime(2026),
            createdBy: 'someone'),
      ];

  late WidgetTester current;
  double ruleTop(String id) => current
      .getRect(find
          .ancestor(
              of: part('root-$id'),
              matching: find.byType(Container, skipOffstage: false))
          .first)
      .top;

  Future<void> pressIcon(WidgetTester tester) async {
    await Scrollable.ensureVisible(tester.element(part('comments')),
        alignment: .5);
    await tester.pump();
    await tester.tap(part('comments'));
    await tester.pumpAndSettle();
  }

  for (final size in [const Size(390, 844), const Size(1440, 900)]) {
    final desktop = size.width >= 1024;

    testWidgets('comments stand open, the newest two first $size',
        (tester) async {
      await showWork(tester, size, thread: thread(3));
      await tester.pumpAndSettle();
      for (final id in ['disclosure', 'refresh', 'total']) {
        expect(part(id), findsNothing, reason: id);
      }
      expect(words('Words 2'), findsOneWidget);
      expect(words('Words 1'), findsOneWidget);
      expect(words('Words 0'), findsNothing);
      expect(tester.getTopLeft(words('Words 2')).dy,
          lessThan(tester.getTopLeft(words('Words 1')).dy));
      expect(words('Show all 3 comments'), findsOneWidget);
      expect(words('Sign in to comment'), findsNothing);
      expect(words('Write a comment'), findsOneWidget);
      await Scrollable.ensureVisible(tester.element(part('all')),
          alignment: .5);
      await tester.pump();
      await tester.tap(part('all'));
      await tester.pumpAndSettle();
      expect(words('Words 0'), findsOneWidget);
      expect(part('all'), findsNothing);
    });

    testWidgets('the chapter word, the rules and the list $size',
        (tester) async {
      await showWork(tester, size, thread: thread(2));
      await tester.pumpAndSettle();
      expect(part('all'), findsNothing);
      final title = tester.renderObject<RenderKubusSquareTitle>(
          find.byType(KubusSquareTitle, skipOffstage: false));
      expect(title.ramp!.square, 8);
      current = tester;
      final row = tester.getRect(part('root-c1'));
      if (desktop) {
        expect(row.left, closeTo(419, 1));
        expect(row.right, closeTo(899, 1));
      } else {
        expect(row.left, closeTo(21, 1));
        expect(row.right, closeTo(369, 1));
        // As drawn: 47 from the lowest square, whose tip reaches 4 below the
        // heading box, to the first rule.
        final word = tester.getRect(find.descendant(
            of: find.byType(KubusSquareTitle, skipOffstage: false),
            matching: find.byWidgetPredicate(
                (w) => w is SizedBox && w.width == double.infinity,
                skipOffstage: false),
            skipOffstage: false));
        expect(ruleTop('c1') - word.bottom, closeTo(42, 1));
      }
    });

    testWidgets('a name that opens a profile keeps the drawn spacing $size',
        (tester) async {
      await showWork(tester, size, thread: [
        ArtworkComment(
            id: 'linked',
            artworkId: artworkKey,
            userId: 'person-1',
            userName: 'Ana',
            content: 'Words linked',
            createdAt: DateTime.now().subtract(const Duration(days: 1))),
      ]);
      await tester.pumpAndSettle();
      current = tester;
      final top = ruleTop('linked') + 2;
      final name = tester.getRect(part('author-linked'));
      // Under the 2 px rule: 13, the name, then the words.
      expect(name.top - top, closeTo(13, 1));
      expect(tester.getRect(part('message-linked')).top - name.bottom,
          lessThanOrEqualTo(12));
      expect(tester.getSize(part('person-linked')).height,
          greaterThanOrEqualTo(44));
    });

    testWidgets('the icon goes to Talk and the thread is read once $size',
        (tester) async {
      // A short phone, so the chapter starts more than a screen below.
      final view = desktop ? size : const Size(390, 500);
      final p = await showWork(tester, view, thread: thread(2), nearby: near());
      await tester.pumpAndSettle();
      // A wide window reads on opening, as before; a phone waits until the
      // chapter comes near.
      expect(p.calls.where((c) => c == 'read'), hasLength(desktop ? 1 : 0));
      await pressIcon(tester);
      expect(p.calls.where((c) => c == 'read'), hasLength(1));
      final heading = tester.getRect(find.byKey(
          const Key('art-detail-comments-heading'),
          skipOffstage: false));
      expect(heading.top, lessThan(view.height));
      expect(heading.bottom, greaterThan(0));
      await pressIcon(tester);
      expect(p.calls.where((c) => c == 'read'), hasLength(1));
    });

    testWidgets('a dropped answer is asked for again, never called empty $size',
        (tester) async {
      final p = await showWork(tester, size, thread: thread(2));
      await tester.pumpAndSettle();
      await pressIcon(tester);
      expect(p.calls.where((c) => c == 'read'), hasLength(1));

      p.droppedReads = 1;
      p.notifyListeners();
      await tester.pump();
      expect(part('empty'), findsNothing);
      await tester.pump(const Duration(milliseconds: 5));
      await tester.pumpAndSettle();
      expect(p.calls.where((c) => c == 'read'), hasLength(2));
      expect(part('empty'), findsNothing);
      expect(part('message-c0'), findsOneWidget);
    });

    testWidgets('one quiet table after Talk, unknown facts left out $size',
        (tester) async {
      await showWork(tester, size, thread: thread(2));
      await tester.pumpAndSettle();
      final table = part('figures');
      expect(tester.widget(table), isA<RecordFactTable>());
      for (final label in [
        'Views',
        'Discoveries',
        'Added',
        'Rating',
        'Tags',
        'Coordinates'
      ]) {
        expect(
            find.descendant(of: table, matching: words(label)), findsOneWidget,
            reason: label);
      }
      expect(tester.widget<Text>(part('views')).data, '412');
      expect(tester.widget<Text>(part('views')).style?.fontSize, lessThan(20));
      expect(
          tester.getRect(table).top,
          greaterThan(tester
              .getRect(find.byKey(const Key('art-detail-comments-heading'),
                  skipOffstage: false))
              .bottom));
    });

    testWidgets('unknown facts are not written $size', (tester) async {
      await showWork(tester, size, unknownFacts: true);
      await tester.pumpAndSettle();
      for (final id in ['views', 'discoveries', 'date', 'rating']) {
        expect(part(id), findsNothing, reason: id);
      }
    });

    testWidgets('the year stands with the maker, the kind alone $size',
        (tester) async {
      await showWork(tester, size, category: 'Mural', year: '2017');
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: part('maker'),
              matching: find.textContaining('Miron Milić, 2017',
                  findRichText: true, skipOffstage: false)),
          findsOneWidget);
      expect(find.descendant(of: part('kind'), matching: words('Mural')),
          findsOneWidget);
    });

    testWidgets('a ready AR layer says only what the button does not $size',
        (tester) async {
      await showWork(tester, size);
      await tester.pumpAndSettle();
      expect(words('AR is ready'), findsNothing);
      expect(part('cue'), findsOneWidget);
    });

    testWidgets('a failed model read is a sentence and a text link $size',
        (tester) async {
      await showWork(tester, size, sample: _NoModelRead());
      await tester.pumpAndSettle();
      expect(words('This did not load.'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Retry', skipOffstage: false),
          findsOneWidget);
    });

    testWidgets('failed thumbnails use the shared words $size', (tester) async {
      await showWork(tester, size, fail: true);
      await tester.pumpAndSettle();
      expect(words('The photo didn’t load.'), findsNothing);
      expect(words('This did not load.'), findsAtLeast(2));
    });

    testWidgets('Open on map is the drawn link $size', (tester) async {
      await showWork(tester, size);
      await tester.pumpAndSettle();
      final style = tester.renderObject<RenderParagraph>(find.descendant(
          of: desktop ? part('map') : part('open-map'),
          matching: find.byWidgetPredicate(
              (w) => w is RichText && w.text.toPlainText() == 'Open on map',
              skipOffstage: false)));
      final text = style.text.style!;
      expect(text.fontSize, 15);
      expect(text.fontWeight, FontWeight.w800);
      expect(text.decoration, TextDecoration.underline);
    });

    testWidgets('Close by is set as drawn $size', (tester) async {
      await showWork(tester, size, nearby: near());
      await tester.pumpAndSettle();
      final row = find.byType(CloseByRow, skipOffstage: false);
      Text text(String value) =>
          tester.widget<Text>(find.descendant(of: row, matching: words(value)));
      expect(text('Close by').style!.fontSize, 21);
      expect(text('Close by').style!.fontWeight, FontWeight.w600);
      expect(text('Small dragon').style!.fontSize, 17);
      expect(text('Small dragon').style!.fontWeight, FontWeight.w800);
      final meta = text('Mosaic · 122 m');
      expect(meta.style!.fontSize, 15);
      expect(meta.style!.letterSpacing ?? 0, 0);
    });
  }
}
