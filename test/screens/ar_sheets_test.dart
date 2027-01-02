import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/screens/art/ar_sheets.dart';
import 'package:art_kubus/widgets/common/artwork_cover_fallback.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shared sheet renders the counted title content', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showKubusSheet<void>(
              context: context,
              title: 'Placed artworks (1)',
              titleContent: const ArCountedSheetTitle(
                title: 'Placed artworks',
                count: 1,
              ),
              builder: (_) => const SizedBox.shrink(),
            ),
            child: const Text('Open placed'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open placed'));
    await tester.pumpAndSettle();

    expect(find.text('Placed artworks'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('(1)')).style?.fontWeight,
      FontWeight.w400,
    );
    expect(tester.widget<Text>(find.text('(1)')).style?.fontSize, 24);
  });

  testWidgets('work rows use a 55px family picture and a full 72px action',
      (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: ArArtworkChoiceSheet(
            works: [
              ArArtworkChoice(
                id: 'work-1',
                title: 'The quiet square',
                artist: 'Nina Artist',
                coverUrl: null,
                onPressed: () => opened++,
              ),
            ],
            byArtist: (artist) => artist,
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(KubusCachedImage)), const Size(55, 55));
    expect(find.byType(ArtworkCoverFallback), findsOneWidget);
    final row = find
        .ancestor(
          of: find.text('The quiet square'),
          matching: find.byType(KubusPressable),
        )
        .first;
    expect(tester.getSize(row).height, greaterThanOrEqualTo(72));
    expect(
      tester.widget<Text>(find.text('The quiet square')).style?.fontWeight,
      FontWeight.w800,
    );

    await tester.tap(find.text('Nina Artist'));
    expect(opened, 1);
  });

  testWidgets('a failed read has a text-only Retry under its sentence',
      (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: ArArtworkChoiceSheet(
            works: const [],
            emptyLabel: 'This did not load.',
            didNotLoad: true,
            retryLabel: 'Retry',
            onRetry: () => retries++,
            byArtist: _byArtist,
          ),
        ),
      ),
    );

    final sentence = tester.getRect(find.text('This did not load.'));
    final retry = find.byType(HomeLink);
    expect(retry, findsOneWidget);
    expect(
        tester.getTopLeft(find.text('Retry')).dx, closeTo(sentence.left, 0.5),
        reason: 'the link starts where its sentence starts');
    expect(tester.getTopLeft(retry).dy, greaterThanOrEqualTo(sentence.bottom));
    expect(
      find.descendant(of: retry, matching: find.byType(Icon)),
      findsNothing,
    );
    final retryText = tester.widget<Text>(find.text('Retry'));
    expect(retryText.style?.decoration, TextDecoration.underline);
    expect(
      retryText.style?.color,
      KubusFamilyColors.of(tester.element(find.text('Retry'))).active,
    );
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  testWidgets('sheet actions use the closest existing family glyphs',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: ArMoreActionsSheet(
            libraryLabel: 'Open library',
            onOpenLibrary: () {},
            settingsLabel: 'AR settings',
            onOpenSettings: () {},
          ),
        ),
      ),
    );
    expect(
      tester
          .widgetList<KubusIcon>(find.byType(KubusIcon))
          .map((icon) => icon.glyph),
      unorderedEquals([KubusGlyph.folder, KubusGlyph.settings]),
    );
    expect(find.byType(Icon), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: ArSettingsSheet(
            flashLabel: 'Flash control',
            flash: ValueNotifier<bool>(true),
            onToggleFlash: () {},
            clearAllLabel: 'Clear all artworks',
            onClearAll: () {},
            resetLabel: 'Reset AR session',
            onReset: () {},
          ),
        ),
      ),
    );
    expect(
      tester
          .widgetList<KubusIcon>(find.byType(KubusIcon))
          .map((icon) => icon.glyph),
      unorderedEquals([KubusGlyph.check, KubusGlyph.trash, KubusGlyph.refresh]),
    );
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets(
      'placed rows use family glyphs and counted headings keep the count regular',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Column(
            children: [
              const ArCountedSheetTitle(title: 'Placed artworks', count: 1),
              ArPlacedArtworkRow(
                title: 'The quiet square',
                artist: 'Nina Artist',
                coverUrl: null,
                onOpen: () {},
                onRemove: () {},
                removeLabel: 'Remove',
              ),
            ],
          ),
        ),
      ),
    );

    expect(
      tester.widget<Text>(find.text('Placed artworks')).style?.fontWeight,
      FontWeight.w800,
    );
    expect(
      tester.widget<Text>(find.text('Placed artworks')).style?.fontSize,
      24,
    );
    expect(
      tester.widget<Text>(find.text('(1)')).style?.fontWeight,
      FontWeight.w400,
    );
    expect(tester.getSize(find.byType(KubusCachedImage)), const Size(55, 55));
    expect(find.byType(ArtworkCoverFallback), findsOneWidget);
    expect(
      tester.widgetList<KubusIcon>(find.byType(KubusIcon)).single.glyph,
      KubusGlyph.trash,
    );
  });

  testWidgets(
      'details facts have separate labels and values without a model fact',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: ArArtworkDetailsSheet(
            artist: 'by Nina Artist',
            scaleLabel: 'Scale',
            placedLabel: 'Placed',
            scale: '100%',
            placed: 'just now',
            shareLabel: 'Share',
            likeLabel: 'Like',
            saveLabel: 'Save',
            liked: true,
            saved: true,
            onShare: () {},
            onLike: () {},
            onSave: () {},
          ),
        ),
      ),
    );

    expect(find.text('Scale'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Scale: 100%'), findsNothing);
    expect(find.text('Model'), findsNothing);
    expect(
      tester
          .widgetList<KubusIcon>(find.byType(KubusIcon))
          .map((icon) => icon.glyph),
      unorderedEquals([KubusGlyph.share, KubusGlyph.liked, KubusGlyph.saved]),
    );
    expect(find.byType(Icon), findsNothing);
  });
}

String _byArtist(String artist) => artist;
