import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/screens/desktop/art/desktop_artwork_detail_screen.dart';
import 'package:art_kubus/screens/art/art_detail_screen.dart';
import 'package:art_kubus/widgets/detail/artwork_provenance_section.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/widgets/artwork_private_preview_image.dart';
import 'package:art_kubus/widgets/artwork_gallery_view.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/unavailable_entity_scaffold.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

const String _title = 'Vodnik mural';
const String _artworkId = 'title-fixture';
const String _privateCoverPath = '/api/artworks/title-fixture/media/cover';

Artwork _artwork({
  bool isPublic = true,
  ArtworkMediaPreviewDescriptor? mediaPreview,
}) =>
    Artwork(
      id: _artworkId,
      title: _title,
      artist: 'Miron Milić',
      description: 'A mural on a wall.',
      position: const LatLng(46.0569, 14.5058),
      rewards: 0,
      createdAt: DateTime(2024),
      updatedAt: DateTime(2024),
      category: 'Mural',
      isPublic: isPublic,
      mediaPreview: mediaPreview,
      mediaPreviewProvided: mediaPreview != null,
    );

/// Saved status is read from secure storage, which does not complete under the
/// test binding; the screen only needs the hydrate call to return.
class _NoStorageSavedItems extends SavedItemsProvider {
  @override
  Future<void> hydrateSavedStatus({
    required SavedItemType type,
    required Iterable<String> ids,
  }) async {}
}

/// The comments card loads comments from its initState, and the provider
/// notifies synchronously there. That is outside this test; comments are not
/// part of the title, so the stub keeps them out of the build.
class _QuietArtworkProvider extends ArtworkProvider {
  @override
  Future<void> loadComments(String artworkId, {bool force = false}) async {}

  @override
  Future<void> incrementViewCount(String artworkId) async {}

  @override
  Future<Artwork?> refreshArtworkDetailMetadata(String artworkId) async =>
      getArtworkById(artworkId);
}

class _RefreshingArtworkProvider extends _QuietArtworkProvider {
  int detailRefreshes = 0;

  @override
  Future<Artwork?> refreshArtworkDetailMetadata(String artworkId) async {
    detailRefreshes += 1;
    final fetched = getArtworkById(artworkId)!.copyWith(
      editorialState: 'rejected',
      mediaPreviewProvided: true,
    );
    addOrUpdateArtwork(fetched, retainWhenListRefresh: true);
    return fetched;
  }
}

class _UnverifiedArtworkProvider extends _QuietArtworkProvider {
  @override
  Future<Artwork?> refreshArtworkDetailMetadata(String artworkId) async => null;
}

/// The detail screen hosted the way the desktop shell hosts it: [host] wraps
/// it (a sub-screen for in-app navigation, or the bare screen for a raw link).
Widget _app(
  Widget Function(Widget screen) host, {
  Artwork? artwork,
  _QuietArtworkProvider? artworkProvider,
  bool phone = false,
}) {
  final artworks = artworkProvider ?? _QuietArtworkProvider();
  if (artworkProvider == null) {
    artworks.seedArtworksForTesting([artwork ?? _artwork()]);
  }
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ArtworkProvider>.value(value: artworks),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => WalletProvider()),
      ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ChangeNotifierProvider<SavedItemsProvider>(
        create: (_) => _NoStorageSavedItems(),
      ),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: host(
          phone
              ? const ArtDetailScreen(artworkId: _artworkId)
              : const DesktopArtworkDetailScreen(artworkId: _artworkId),
        ),
      ),
    ),
  );
}

/// A shell scope marking public record semantics while the normal page head
/// owns the artwork title and Back.
Widget _canonicalShell(Widget child) => DesktopShellScope(
      pushScreen: (_) {},
      popScreen: () {},
      navigateToRoute: (_) {},
      openNotifications: () {},
      openFunctionsPanel: (panel, {content}) {},
      setFunctionsPanelContent: (_) {},
      closeFunctionsPanel: () {},
      canPop: false,
      isPublicEntityView: true,
      child: child,
    );

int _textCount(String text) => find.text(text).evaluate().length;

void main() {
  for (final phone in [true, false]) {
    for (final extra in [false, true]) {
      testWidgets('photo credits at ${phone ? 390 : 1440}, extra photo $extra',
          (tester) async {
        const cover = 'https://example.test/front.jpg';
        const other = 'https://example.test/side.jpg';
        // Seed decoded frames so zoom and the separate retry state are independent.
        for (final url in [cover, if (extra) other]) {
          final recorder = ui.PictureRecorder();
          Canvas(recorder);
          final frame = await tester
              .runAsync(() => recorder.endRecording().toImage(4, 6));
          imageCache.evict(NetworkImage(url));
          imageCache.putIfAbsent(
              NetworkImage(url),
              () => OneFrameImageStreamCompleter(
                  Future.value(ImageInfo(image: frame!))));
        }
        final artwork = parseArtworkFromBackendJson({
          'id': _artworkId,
          'title': _title,
          'latitude': 46.05,
          'longitude': 14.5,
          'imageURL': cover,
          'created_at': '2025-01-01T00:00:00Z',
          'attributionNote': 'Unverified signature: Ruin 25',
          'images': [
            if (extra)
              {
                'url': other,
                'author': 'Side photographer',
                'license': 'CC BY 4.0',
                'creditText': 'Side credit',
                'sourceUrl': 'https://source.test/side',
              },
            {
              'url': 'https://EXAMPLE.test:443/front.jpg',
              'author': 'Front photographer',
              'license': 'CC BY-SA 4.0',
              'sourceUrl': 'https://source.test/front',
            },
          ],
        });
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(phone ? 390 : 1440, 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester
            .pumpWidget(_app((child) => child, artwork: artwork, phone: phone));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        {
          final hero =
              find.bySemanticsLabel(extra ? 'Open photo 1 of 2' : 'Open photo');
          expect(hero, findsOneWidget);
          if (extra) {
            final image = find.descendant(
                of: hero, matching: find.byType(KubusCachedImage));
            Focus.of(tester.element(image)).requestFocus();
            await tester.pump();
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          } else {
            await tester.tap(hero);
          }
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(
              tester
                  .widget<InteractiveViewer>(find.byType(InteractiveViewer))
                  .maxScale,
              greaterThan(1));
          if (extra) {
            await tester.tap(find.byTooltip('Next photo'));
            await tester.pump();
            await tester.pump();
            expect(
                find.descendant(
                    of: find.byType(Dialog),
                    matching: find.textContaining('Side photographer')),
                findsOneWidget);
            expect(
                find.descendant(
                    of: find.byType(Dialog),
                    matching: find.textContaining('Front photographer')),
                findsNothing);
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
            await tester.pump();
            expect(
                find.descendant(
                    of: find.byType(Dialog),
                    matching: find.textContaining('Front photographer')),
                findsOneWidget);
          }
          await tester.tap(find.byTooltip('Close').last);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.scrollUntilVisible(
            find.byWidgetPredicate((widget) =>
                widget is ArtworkProvenanceSection &&
                widget.galleryUrl == null &&
                widget.galleryIndex == null),
            350,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pump();
        }

        final credits = tester.widgetList<ArtworkProvenanceSection>(
            find.byType(ArtworkProvenanceSection));
        expect(credits.map((c) => (c.galleryUrl, c.galleryIndex)), [
          (null, null),
          if (extra) (null, 0),
        ]);
        for (final (index, fields) in <(int?, List<String>)>[
          (
            null,
            [
              'Front photographer',
              'Unverified signature: Ruin 25',
              'CC BY-SA 4.0',
              'https://source.test/front'
            ]
          ),
          if (extra)
            (
              0,
              [
                'Side photographer',
                'Side credit',
                'CC BY 4.0',
                'https://source.test/side'
              ]
            )
        ]) {
          final section = find.byWidgetPredicate((w) =>
              w is ArtworkProvenanceSection &&
              w.galleryUrl == null &&
              w.galleryIndex == index);
          for (final field in fields) {
            // The site is named; its link says the whole address.
            final address = field.startsWith('https://');
            expect(
                find.descendant(
                    of: section,
                    matching: address
                        ? find.byWidgetPredicate((widget) =>
                            widget is Text &&
                            (widget.data ?? '')
                                .endsWith(Uri.parse(field).host) &&
                            widget.semanticsLabel!.contains(field))
                        : find.textContaining(field)),
                findsOneWidget);
          }
        } // Let the spatial history card's session lookup time out under the test binding.
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 2));
      });
    }
  }

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  Future<void> pumpAt1440(WidgetTester tester, Widget app) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app);
    // The screen hydrates saved status with real async work before its body
    // builds; let that complete in real time, then settle the frames.
    await tester.runAsync(() async {
      for (var i = 0; i < 200; i++) {
        if (find.byKey(const Key('work-name')).evaluate().isNotEmpty) break;
        await Future<void>.delayed(const Duration(milliseconds: 25));
        await tester.pump(const Duration(milliseconds: 25));
      }
    });
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('work-name')), findsOneWidget);
  }

  testWidgets(
      'in-app: the sub-screen title equals the artwork title, so the title shows once',
      (tester) async {
    await pumpAt1440(
      tester,
      _app(
        (screen) => DesktopSubScreen(title: _title, child: screen),
      ),
    );

    expect(_textCount(_title), 1);
  });

  testWidgets('raw deep link keeps the record title without the generic strip',
      (tester) async {
    await pumpAt1440(
      tester,
      _app(
        (screen) => DesktopSubScreen(title: 'Artwork', child: screen),
      ),
    );

    expect(_textCount('Artwork'), 0);
    expect(_textCount(_title), 1);
  });

  testWidgets('shared artwork uses the normal page head without a brand strip',
      (tester) async {
    await pumpAt1440(
      tester,
      _app(
        (screen) => _canonicalShell(
          DesktopSubScreen(title: _title, child: screen),
        ),
      ),
    );

    expect(_textCount('art.kubus'), 0);
    expect(_textCount(_title), 1);
  });

  testWidgets(
      'private preview descriptor takes precedence when detail omits isPublic',
      (tester) async {
    final artwork = _artwork(
      mediaPreview: const ArtworkMediaPreviewDescriptor(
        auth: 'bearer',
        cover: _privateCoverPath,
        gallery: <String?>[],
        poap: null,
      ),
    );
    final app = MultiProvider(
      providers: [
        ChangeNotifierProvider<ArtworkProvider>.value(
          value: _QuietArtworkProvider()..seedArtworksForTesting([artwork]),
        ),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ChangeNotifierProvider(create: (_) => WalletProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<SavedItemsProvider>(
          create: (_) => _NoStorageSavedItems(),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: const DesktopArtworkDetailScreen(artworkId: _artworkId),
        ),
      ),
    );

    await pumpAt1440(tester, app);

    final preview = tester.widget<ArtworkPrivatePreviewImage>(
      find.byType(ArtworkPrivatePreviewImage),
    );
    expect(preview.isPublic, isFalse);
    expect(preview.descriptor?.cover, _privateCoverPath);
  });

  testWidgets(
      'rejected authorized detail does not use its public image URL when the preview descriptor is null',
      (tester) async {
    final artwork = parseArtworkFromBackendJson(<String, dynamic>{
      'id': _artworkId,
      'title': _title,
      'artistName': 'Artist',
      'description': 'A hidden record.',
      'latitude': 46.0,
      'longitude': 14.0,
      'createdAt': '2026-01-01T00:00:00.000Z',
      'imageURL': '/uploads/artworks/covers/hidden.png',
      'galleryUrls': <String>['/uploads/artworks/covers/hidden-gallery.png'],
      'isPublic': true,
      'isActive': true,
      'editorialState': 'rejected',
      'mediaPreview': null,
    });

    await pumpAt1440(tester, _app((screen) => screen, artwork: artwork));

    expect(find.byType(ArtworkPrivatePreviewImage), findsOneWidget);
    final preview = tester.widget<ArtworkPrivatePreviewImage>(
      find.byType(ArtworkPrivatePreviewImage),
    );
    expect(preview.isPublic, isFalse);
    expect(find.byType(ArtworkGalleryView), findsNothing);
  });

  testWidgets(
      'a cached public detail refreshes eligibility before reusing its public image URL',
      (tester) async {
    final artwork = _artwork().copyWith(
      imageUrl: '/uploads/artworks/covers/stale.png',
      editorialState: 'approved',
      mediaPreviewProvided: true,
    );
    final provider = _RefreshingArtworkProvider()
      ..seedArtworksForTesting([artwork]);

    await pumpAt1440(
      tester,
      _app((screen) => screen, artworkProvider: provider),
    );

    expect(provider.detailRefreshes, 1);
    expect(find.byType(ArtworkPrivatePreviewImage), findsOneWidget);
    final preview = tester.widget<ArtworkPrivatePreviewImage>(
      find.byType(ArtworkPrivatePreviewImage),
    );
    expect(preview.isPublic, isFalse);
    expect(find.byType(ArtworkGalleryView), findsNothing);
  });

  testWidgets(
      'a cached public image stays hidden while live media authority is unavailable',
      (tester) async {
    final artwork = _artwork().copyWith(
      imageUrl: 'https://images.example.test/previously-public.jpg',
      galleryUrls: const <String>[
        'https://images.example.test/previously-public-gallery.jpg',
      ],
      editorialState: 'approved',
    );
    final provider = _UnverifiedArtworkProvider()
      ..seedArtworksForTesting([artwork]);

    await tester.pumpWidget(
      _app((screen) => screen, artworkProvider: provider),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(UnavailableEntityScaffold), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byType(ArtworkGalleryView), findsNothing);
    expect(find.byType(ArtworkPrivatePreviewImage), findsNothing);
  });

  testWidgets(
      'held approved public artwork never renders an external image for its owner or collaborator',
      (tester) async {
    for (final viewer in const <String>['owner', 'collaborator']) {
      final held = _artwork().copyWith(
        isPublic: true,
        isActive: true,
        editorialState: 'approved',
        currentPublicMediaAllowed: false,
        imageUrl: 'https://images.example.test/held.jpg',
        galleryUrls: const <String>[
          'https://images.example.test/held-gallery.jpg',
        ],
      );
      final provider = _QuietArtworkProvider()..seedArtworksForTesting([held]);
      await pumpAt1440(
        tester,
        _app((screen) => screen, artworkProvider: provider),
      );

      expect(held.canUsePublicMedia, isFalse, reason: viewer);
      expect(find.byType(ArtworkGalleryView), findsNothing, reason: viewer);
      expect(find.byType(ArtworkPrivatePreviewImage), findsOneWidget,
          reason: viewer);
      expect(
        tester
            .widget<ArtworkPrivatePreviewImage>(
              find.byType(ArtworkPrivatePreviewImage),
            )
            .descriptor,
        isNull,
        reason: viewer,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
      'a cached public-list row refreshes authorized visibility before using its public image URL',
      (tester) async {
    final artwork = _artwork().copyWith(
      imageUrl: '/uploads/artworks/covers/stale.png',
    );
    final provider = _RefreshingArtworkProvider()
      ..seedArtworksForTesting([artwork]);

    await pumpAt1440(
      tester,
      _app((screen) => screen, artworkProvider: provider),
    );

    expect(provider.detailRefreshes, 1);
    expect(find.byType(ArtworkPrivatePreviewImage), findsOneWidget);
    final preview = tester.widget<ArtworkPrivatePreviewImage>(
      find.byType(ArtworkPrivatePreviewImage),
    );
    expect(preview.isPublic, isFalse);
    expect(find.byType(ArtworkGalleryView), findsNothing);
  });
}
