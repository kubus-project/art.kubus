import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/artwork_gallery_view.dart';
import 'package:art_kubus/widgets/detail/artwork_provenance_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets('a promoted gallery image never inherits stale cover metadata',
      (tester) async {
    const url = 'https://example.test/side.jpg';
    final artwork = _artwork(metadata: const {
      'imageAuthor': 'Old photographer',
      'imageLicense': 'Old licence',
      'imageAttribution': 'Old credit',
      'imageSourceUrl': 'https://source.test/old',
    }).copyWith(
      galleryUrls: const [url],
      galleryMeta: const [
        {'url': url, 'author': 'Side photographer'}
      ],
    );
    await tester.pumpWidget(_app(ArtworkProvenanceSection(
      artwork: artwork,
      galleryIndex: 0,
      compact: true,
    )));
    expect(find.text('Photo by Side photographer'), findsOneWidget);
    expect(find.textContaining('Old'), findsNothing);
    expect(find.text('https://source.test/old'), findsNothing);
  });

  testWidgets(
      'swiping matches photo credits by full URL and never borrows the cover credit',
      (tester) async {
    const first = 'https://example.test/photo.jpg?v=1';
    const second = 'https://example.test/photo.jpg?v=2';
    final artwork =
        _artwork(metadata: const {'imageAuthor': 'Cover only'}).copyWith(
      galleryMeta: const [
        {'url': second, 'author': 'Second'},
        {'url': first, 'author': 'First'},
      ],
    );
    await tester.pumpWidget(_app(ArtworkGalleryView(
      imageUrls: const [first, second, 'https://example.test/upload.jpg'],
      creditArtwork: artwork,
    )));
    expect(find.text('First'), findsOneWidget);
    for (final expected in ['Second', null]) {
      await tester.drag(find.byType(PageView), const Offset(-650, 0));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Cover only'), findsNothing);
      expect(find.text('First'), findsNothing);
      expect(find.text('Second'),
          expected == null ? findsNothing : findsOneWidget);
    }
  });

  testWidgets('the large photo keeps its credit on the page\'s reading line',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const url = 'https://example.test/cover.jpg';
    const longCredit =
        'Ana Novak photographed this work beside the river in Ljubljana and '
        'recorded the full source details for the exhibition archive';
    final artwork = _artwork(metadata: const {
      'imageAuthor': longCredit,
      'imageLicense': 'CC BY 4.0',
    }).copyWith(imageUrl: url);
    Rect? initialClose;
    Rect? initialCredit;
    for (final width in <double>[1440, 2560]) {
      tester.view.physicalSize = Size(width, 1000);
      await tester.pumpWidget(_app(Builder(
        builder: (context) => TextButton(
          onPressed: () => ArtworkGalleryView.openLightbox(context,
              urls: const [url],
              semanticLabel: 'Work',
              creditArtwork: artwork,
              includesCover: true),
          child: const Text('open'),
        ),
      )));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final credit = find.byType(ArtworkProvenanceSection);
      final close = tester.getRect(find.byTooltip('Close'));
      expect(tester.getTopLeft(credit).dx,
          KubusGrid.outside(width) + KubusGrid.forWidth(width).readingX,
          reason: '$width');
      expect(tester.getRect(credit).right,
          closeTo(width - KubusGrid.outside(width) - 40, .6),
          reason: '$width');
      expect(close.right, closeTo(width - KubusGrid.outside(width) - 40, .6),
          reason: '$width');
      final longText = find.textContaining(longCredit);
      expect(longText, findsOneWidget);
      expect(tester.getSize(longText).height, greaterThan(30));
      if (width == 1440) {
        initialClose = close;
        initialCredit = tester.getRect(credit);
      } else {
        expect(
          tester.getRect(credit).width,
          closeTo(initialCredit!.width, .6),
        );
        expect(close.center.dx, closeTo(initialClose!.center.dx + 560, .6));
      }
      Navigator.of(tester.element(credit)).pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
  });

  testWidgets('keeps image authorship and source separate from artwork artist',
      (tester) async {
    final artwork = _artwork(metadata: const {
      'imageAuthor': 'Commons photographer',
      'imageLicense': 'CC BY-SA 4.0',
      'imageAttribution': 'Wikimedia Commons credit line',
      'imageSourceUrl': 'https://commons.wikimedia.org/wiki/File:Example.jpg',
    }).copyWith(imageUrl: 'https://example.test/cover.jpg');
    await tester.pumpWidget(_app(ArtworkProvenanceSection(artwork: artwork)));

    expect(find.text('Commons photographer'), findsOneWidget);
    expect(find.text('CC BY-SA 4.0'), findsOneWidget);
    expect(find.text('Wikimedia Commons credit line'), findsOneWidget);
    expect(
      find.text('https://commons.wikimedia.org/wiki/File:Example.jpg'),
      findsOneWidget,
    );
    expect(find.text('Artist of record'), findsNothing);
  });

  testWidgets('cover and gallery resolve an identical credit exactly once',
      (tester) async {
    const url = 'https://example.test/credited-cover.jpg';
    const rawAuthor = 'Darij &amp;amp; Ana';
    final artwork = _artwork(metadata: const {
      'imageAuthor': rawAuthor,
      'imageLicense': 'CC BY 4.0',
      'imageAttribution': rawAuthor,
      'imageSourceUrl': 'https://source.example/credited-cover',
    }).copyWith(
      imageUrl: url,
      galleryUrls: const [url],
      galleryMeta: const [
        {
          'url': url,
          'author': rawAuthor,
          'license': 'CC BY 4.0',
          'creditText': rawAuthor,
          'sourceUrl': 'https://source.example/credited-cover',
        }
      ],
    );
    final cover = ArtworkProvenanceSection(artwork: artwork);
    expect(cover.repeatsCoverCredit(0, coverIndex: null), isTrue);

    await tester.pumpWidget(_app(cover));
    expect(find.text('Darij &amp; Ana'), findsOneWidget);
    expect(find.text('Darij & Ana'), findsNothing);

    await tester.pumpWidget(_app(ArtworkProvenanceSection(
      artwork: artwork,
      galleryIndex: 0,
    )));
    expect(find.text('Darij &amp; Ana'), findsOneWidget);
    expect(find.text('Darij & Ana'), findsNothing);
  });

  testWidgets('combines matching photo credit formats and keeps source/licence',
      (tester) async {
    for (final attribution in const [
      'Photo by Damjan Stevović',
      'Credit Fotografija: Damjan Stevović',
    ]) {
      final artwork = _artwork(metadata: {
        'imageAuthor': 'Damjan Stevović',
        'imageLicense': 'CC BY 4.0',
        'imageAttribution': attribution,
        'imageSourceUrl': 'https://photos.example/damjan',
        'attributionNote': 'These credits apply to the photograph.',
      }).copyWith(imageUrl: 'https://photos.example/cover.jpg');
      await tester.pumpWidget(_app(ArtworkProvenanceSection(
        artwork: artwork,
        compact: true,
      )));

      expect(find.text('Photo by Damjan Stevović'), findsOneWidget);
      expect(find.textContaining('Credit'), findsNothing);
      // A licence is shown, so is what it covers, once: the recorded note that
      // repeats the sentence is not written again.
      expect(
          find.text('These credits apply to the photograph.'), findsOneWidget);
      expect(find.textContaining('CC BY 4.0'), findsOneWidget);
      // The site is named; the address stays with the link.
      expect(find.textContaining('https://'), findsNothing);
      final source = find.textContaining('photos.example');
      expect(source, findsOneWidget);
      final sourceTarget = find.ancestor(
        of: source,
        matching: find.byType(InkWell),
      );
      expect(
          tester.getSize(sourceTarget.first).height, greaterThanOrEqualTo(44));
    }
  });

  testWidgets('beside the picture the credit is one line and a named link',
      (tester) async {
    final artwork = _artwork(metadata: {
      'imageAuthor': 'Charlie from UK',
      'imageLicense': 'CC BY 2.0',
      'imageAttribution': 'Charlie from UK / CC BY 2.0 (Wikimedia Commons)',
      'imageSourceUrl': 'https://www.wikidata.org/wiki/Q1',
    }).copyWith(imageUrl: 'https://photos.example/cover.jpg');
    await tester.pumpWidget(_app(ArtworkProvenanceSection(
      artwork: artwork,
      compact: true,
      runOn: true,
    )));

    expect(
        find.text(
            'Charlie from UK\u00a0\u00b7 CC BY 2.0\u00a0\u00b7 Wikimedia Commons'),
        findsOneWidget);
    // A source is named, not done: the line's own weight, underlined.
    final source = tester.widget<Text>(find.text('wikidata.org')).style!;
    final words =
        tester.widget<Text>(find.textContaining('Charlie from UK')).style!;
    expect(source.fontWeight, words.fontWeight);
    expect(source.fontSize, words.fontSize);
    expect(source.decoration, TextDecoration.underline);
    expect(find.textContaining('https://'), findsNothing);
    expect(find.text('These credits apply to the photograph.'), findsNothing);
  });

  testWidgets('a shortened credit keeps its words and its brackets whole',
      (tester) async {
    for (final (credit, license, shown) in const [
      (
        'Wikimedia Commons (Ana Novak, CC BY 2.0)',
        'CC BY 2.0',
        'Ana Novak\u00a0\u00b7 CC BY 2.0\u00a0\u00b7 Wikimedia Commons'
      ),
      (
        'Ana Novak (Mestni muzej (MGML))',
        null,
        'Ana Novak\u00a0\u00b7 (Mestni muzej (MGML))'
      ),
      (
        'Ana Novakovi\u0107, CC BY-SA 4.0',
        'CC BY',
        'Ana Novak\u00a0\u00b7 CC BY\u00a0\u00b7 Ana Novakovi\u0107, CC BY-SA 4.0'
      ),
    ]) {
      await tester.pumpWidget(_app(ArtworkProvenanceSection(
        key: ValueKey(credit),
        artwork: _artwork(metadata: {
          'imageAuthor': 'Ana Novak',
          if (license != null) 'imageLicense': license,
          'imageAttribution': credit,
        }).copyWith(imageUrl: 'https://photos.example/cover.jpg'),
        compact: true,
        runOn: true,
      )));

      expect(find.text(shown), findsOneWidget, reason: credit);
    }
  });

  testWidgets('8 the note is hidden only when it repeats the app or credit',
      (tester) async {
    for (final (note, shown) in const [
      ('Ti podatki se nana\u0161ajo na fotografijo', false),
      ('these credits apply to the photograph', false),
      ('WIKIMEDIA COMMONS CREDIT LINE.', false),
      ('The mural was repainted in 2024.', true),
    ]) {
      final artwork = _artwork(metadata: {
        'imageAuthor': 'Damjan',
        'imageLicense': 'CC BY 4.0',
        'imageAttribution': note.startsWith('WIKI')
            ? 'Wikimedia Commons credit line'
            : 'Damjan',
        'attributionNote': note,
      }).copyWith(imageUrl: 'https://photos.example/cover.jpg');
      await tester.pumpWidget(
          _app(ArtworkProvenanceSection(artwork: artwork, compact: true)));
      final noteText =
          note.startsWith('WIKI') ? find.text(note) : find.textContaining(note);
      expect(noteText, shown ? findsOneWidget : findsNothing, reason: note);
    }
  });

  testWidgets(
      'a plain credit of the same person without a licence needs no '
      'scope sentence', (tester) async {
    final artwork = _artwork(metadata: const {
      'imageAuthor': 'Damjan',
      'imageAttribution': 'Photo by Damjan',
    }).copyWith(imageUrl: 'https://photos.example/cover.jpg');
    await tester.pumpWidget(
        _app(ArtworkProvenanceSection(artwork: artwork, compact: true)));
    expect(find.text('Photo by Damjan'), findsOneWidget);
    expect(find.text('These credits apply to the photograph.'), findsNothing);
  });

  testWidgets('omits empty provenance section', (tester) async {
    await tester.pumpWidget(
      _app(ArtworkProvenanceSection(artwork: _artwork())),
    );
    expect(find.text('Provenance'), findsNothing);
  });
}

Artwork _artwork({Map<String, dynamic>? metadata}) => Artwork(
      id: 'public-artwork',
      title: 'A public artwork',
      artist: 'Artist of record',
      description: '',
      position: const LatLng(46.05, 14.5),
      rewards: 10,
      createdAt: DateTime.utc(2026, 1, 1),
      metadata: metadata,
    );

Widget _app(Widget child) => MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: child),
    );
