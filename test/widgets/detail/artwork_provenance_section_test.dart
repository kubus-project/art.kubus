import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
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
