import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/ar_config.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/providers/artwork_ar_config_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/screens/art/artwork_edit_screen.dart';
import 'package:art_kubus/screens/web3/artist/artwork_ar_manager_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/widgets/creator/flat/creator_frame.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart';
import '../support/profile_image_http_fixture.dart';
import '../support/qa_font_loader.dart';

const _artworkId = 'artwork-editor-visual';
const _captureKey = ValueKey<String>('artwork-editor-visual-capture');

typedef _ArtworkRead = Future<Artwork?> Function(String id);

class _VisualArtworkProvider extends ArtworkProvider {
  _VisualArtworkProvider(this.read);

  final _ArtworkRead read;

  @override
  Future<Artwork?> fetchArtworkIfNeeded(String artworkId) async {
    final artwork = await read(artworkId);
    if (artwork != null) addOrUpdateArtwork(artwork);
    return artwork;
  }
}

class _NoArtworkCollaborators extends CollabProvider {
  @override
  Future<List<CollabMember>> loadCollaborators(
    String entityType,
    String entityId, {
    bool refresh = true,
    bool showLoadingIndicator = true,
  }) async =>
      const <CollabMember>[];
}

class _VisualArApi implements BackendApiService {
  _VisualArApi(this.updateResponse);

  final Map<String, dynamic>? updateResponse;

  @override
  Future<Map<String, dynamic>?> updateArConfig({
    required String arConfigId,
    required String? walletAddress,
    String? status,
    Map<String, dynamic>? markerMeta,
  }) async =>
      updateResponse;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used');
}

Artwork _artwork({bool viewerIsOwner = true}) => Artwork(
      id: _artworkId,
      walletAddress: qaOwner().walletAddress,
      title: 'Light across the studio',
      artist: 'Recorded artist',
      description: 'A quiet work made in the north room.',
      position: const LatLng(46.05, 14.5),
      viewerIsOwner: viewerIsOwner,
      rewards: 0,
      createdAt: DateTime(2026, 1, 1),
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _pumpScene(
  WidgetTester tester, {
  required Widget page,
  required _VisualArtworkProvider artworks,
  required Size size,
  required bool dark,
  required String language,
  double textScale = 1,
  ArtworkArConfigProvider? arConfigs,
  bool signedInAsNonOwner = false,
  bool noArtworkCollaborators = false,
}) async {
  final previousImageClient = debugNetworkImageHttpClientProvider;
  final previousFlutterErrorHandler = FlutterError.onError;
  try {
    debugNetworkImageHttpClientProvider =
        () => _imageFixture.createHttpClient(null);
    final errors = await pumpProductSurface(
      tester,
      child: RepaintBoundary(key: _captureKey, child: page),
      size: size,
      brightness: dark ? Brightness.dark : Brightness.light,
      locale: Locale(language),
      textScale: textScale,
      signedInProfile: signedInAsNonOwner
          ? qaOwner().copyWith(
              id: 'editor-visitor-profile',
              userId: 'editor-visitor-account',
              walletAddress: 'editor-visitor-wallet',
              username: 'editor_visitor',
              displayName: 'Editor visitor',
            )
          : qaOwner(),
      extraProviders: [
        ChangeNotifierProvider<ArtworkProvider>.value(value: artworks),
        if (arConfigs != null)
          ChangeNotifierProvider<ArtworkArConfigProvider>.value(
            value: arConfigs,
          ),
        if (noArtworkCollaborators)
          ChangeNotifierProvider<CollabProvider>.value(
            value: _NoArtworkCollaborators(),
          ),
      ],
    );
    expect(errors, isEmpty, reason: 'scene $language/$size/$dark');
  } finally {
    debugNetworkImageHttpClientProvider = previousImageClient;
    FlutterError.onError = previousFlutterErrorHandler;
  }
}

Future<void> _capture(WidgetTester tester, String name) async {
  final folder = Platform.environment['KUBUS_ARTWORK_EDITOR_FRAMES']!;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final directory = Directory(folder)..createSync(recursive: true);
    File('${directory.path}/$name.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Finder _field(String label) => find.descendant(
      of: find.byWidgetPredicate(
          (widget) => widget is CreatorTextBox && widget.label == label),
      matching: find.byType(TextField),
    );

Finder _saveButton(String label) => find.widgetWithText(CreatorButton, label);

Future<void> _showEditorStep(
  WidgetTester tester,
  int step,
  AppLocalizations l10n,
  Size size,
) async {
  for (var current = 0; current < step; current++) {
    final next = size.width >= 900
        ? find.byKey(Key('creator_step_${current + 1}'))
        : find.text(l10n.commonContinue);
    await tester.ensureVisible(next);
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
  }
}

_VisualArtworkProvider _readArtwork(_ArtworkRead read) =>
    _VisualArtworkProvider(read);

ArtworkArConfigProvider _arProvider({
  Map<String, dynamic>? response,
  bool withMarker = false,
}) {
  final provider = ArtworkArConfigProvider(api: _VisualArApi(response));
  if (withMarker) {
    final state = provider.stateFor(_artworkId);
    state.markerMode = ArMarkerMode.userUploaded;
    state.config = const ArConfig(
      id: 'ar-config-visual',
      artworkId: _artworkId,
      markerMode: ArMarkerMode.userUploaded,
      markerAssetUrl: 'https://fixture.invalid/marker.png',
    );
  }
  return provider;
}

late ProfileImageHttpFixture _imageFixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final frames = Platform.environment['KUBUS_ARTWORK_EDITOR_FRAMES'];
  if (frames == null || frames.trim().isEmpty) {
    test('artwork editor picture QA is opt-in', () {},
        skip: 'Set KUBUS_ARTWORK_EDITOR_FRAMES to a folder for PNG frames.');
    return;
  }

  _imageFixture = ProfileImageHttpFixture();
  _imageFixture.registerImage(
    'marker.png',
    Uint8List.fromList(
      File('test/fixtures/community/photo-0.png').readAsBytesSync(),
    ),
  );
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  final editorScenes = <({
    String name,
    Size size,
    bool dark,
    String language,
    int step,
    bool locked,
  })>[
    (
      name: 'editor-step-1-phone-light-en-locked-artist',
      size: const Size(390, 844),
      dark: false,
      language: 'en',
      step: 0,
      locked: true,
    ),
    (
      name: 'editor-step-2-phone-dark-sl',
      size: const Size(390, 844),
      dark: true,
      language: 'sl',
      step: 1,
      locked: false,
    ),
    (
      name: 'editor-step-3-desktop-light-sl',
      size: const Size(1440, 900),
      dark: false,
      language: 'sl',
      step: 2,
      locked: false,
    ),
    (
      name: 'editor-step-3-phone-light-en',
      size: const Size(390, 844),
      dark: false,
      language: 'en',
      step: 2,
      locked: false,
    ),
  ];
  for (final scene in editorScenes) {
    testWidgets('capture ${scene.name}', (tester) async {
      final l10n = await AppLocalizations.delegate.load(Locale(scene.language));
      await _pumpScene(
        tester,
        page: const ArtworkEditScreen(artworkId: _artworkId),
        artworks: _readArtwork((_) async => _artwork()),
        size: scene.size,
        dark: scene.dark,
        language: scene.language,
      );
      await _settle(tester);
      await _showEditorStep(tester, scene.step, l10n, scene.size);
      if (scene.locked) {
        final check = find.byType(KubusCheckRow).first;
        await tester.ensureVisible(check);
        await tester.pump();
        await tester.tap(check);
        await tester.pump(const Duration(milliseconds: 300));
        final artist = tester.widget<CreatorTextBox>(find.byWidgetPredicate(
            (widget) =>
                widget is CreatorTextBox &&
                widget.label == l10n.artworkEditArtistLabel));
        expect(artist.readOnly, isTrue);
      }
      // The head leaves the tree once the page is scrolled past it.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 4000));
      await tester.pump(const Duration(milliseconds: 600));
      await _capture(tester, scene.name);
      final footerAction = scene.step == 2
          ? _saveButton(l10n.commonSave)
          : find.text(l10n.commonContinue);
      await tester.ensureVisible(footerAction);
      await tester.pump();
      if (scene.size.width >= 900 && scene.step == 2) {
        final reviewField = _field(l10n.mapMarkerDialogCategoryLabel);
        final footer = find.ancestor(
          of: _saveButton(l10n.commonSave),
          matching: find.byType(Wrap),
        );
        expect(
          tester.getTopLeft(footer).dx,
          tester.getTopLeft(reviewField).dx,
        );
        expect(
          tester.getSize(footer).width,
          tester.getSize(reviewField).width,
        );
      }
      await _capture(tester, '${scene.name}-footer');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('capture unchanged editor save', (tester) async {
    const size = Size(390, 844);
    const locale = Locale('en');
    final l10n = await AppLocalizations.delegate.load(locale);
    await _pumpScene(
      tester,
      page: const ArtworkEditScreen(artworkId: _artworkId),
      artworks: _readArtwork((_) async => _artwork()),
      size: size,
      dark: true,
      language: locale.languageCode,
    );
    await _settle(tester);
    final save = _saveButton(l10n.commonSave);
    await tester.ensureVisible(save);
    await tester.pump();
    await tester.tap(save);
    await tester.pump();
    expect(find.text(l10n.artworkEditNoChanges), findsOneWidget);
    await _capture(tester, 'editor-nothing-changed-phone-dark-en');
  });

  testWidgets('capture refused save at Place with 2x phone text',
      (tester) async {
    const size = Size(390, 844);
    const locale = Locale('sl');
    final l10n = await AppLocalizations.delegate.load(locale);
    await _pumpScene(
      tester,
      page: const ArtworkEditScreen(artworkId: _artworkId),
      artworks: _readArtwork((_) async => _artwork()),
      size: size,
      dark: false,
      language: locale.languageCode,
      textScale: 2,
    );
    await _settle(tester);
    await _showEditorStep(tester, 1, l10n, size);
    final latitude = _field(l10n.mapMarkerDialogLatitudeLabel);
    await tester.ensureVisible(latitude);
    await tester.pump();
    await tester.enterText(latitude, '91');
    final longitude = _field(l10n.mapMarkerDialogLongitudeLabel);
    await tester.ensureVisible(longitude);
    await tester.pump();
    await tester.enterText(longitude, '14.5');
    final save = _saveButton(l10n.commonSave);
    await tester.ensureVisible(save);
    await tester.pump();
    await tester.tap(save);
    await _settle(tester);
    expect(tester.widget<CreatorFrame>(find.byType(CreatorFrame)).current, 1);
    expect(
        find.text(l10n.artistCreatorInvalidCoordinatesToast), findsOneWidget);
    await _capture(tester, 'editor-refused-save-phone-2x-sl');
  });

  testWidgets('capture failed editor first read', (tester) async {
    const size = Size(1440, 900);
    const locale = Locale('sl');
    final l10n = await AppLocalizations.delegate.load(locale);
    await _pumpScene(
      tester,
      page: const ArtworkEditScreen(artworkId: _artworkId),
      artworks:
          _readArtwork((_) async => throw const BackendApiRequestException(
                statusCode: 503,
                path: '/api/artworks/visual',
              )),
      size: size,
      dark: true,
      language: locale.languageCode,
    );
    await _settle(tester);
    expect(find.byType(HomeMessage), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    await _capture(tester, 'editor-failed-first-read-desktop-dark-sl');
  });

  testWidgets('capture editor gone and not-allowed states', (tester) async {
    const size = Size(390, 844);
    const locale = Locale('en');
    final l10n = await AppLocalizations.delegate.load(locale);
    await _pumpScene(
      tester,
      page: const ArtworkEditScreen(artworkId: _artworkId),
      artworks: _readArtwork((_) async => null),
      size: size,
      dark: false,
      language: locale.languageCode,
    );
    await _settle(tester);
    expect(find.byType(PublicEntityNotFoundBody), findsOneWidget);
    await _capture(tester, 'editor-record-gone-phone-light-en');
    expect(tester.takeException(), isNull);
    // Not allowed has its own existing shared permission page in the Back tests.
    expect(l10n.statePermissionTitle, isNotEmpty);
  });

  testWidgets('capture editor permission state', (tester) async {
    const size = Size(1440, 900);
    const locale = Locale('sl');
    final l10n = await AppLocalizations.delegate.load(locale);
    await _pumpScene(
      tester,
      page: const ArtworkEditScreen(artworkId: _artworkId),
      artworks: _readArtwork((_) async => _artwork(viewerIsOwner: false)),
      size: size,
      dark: false,
      language: locale.languageCode,
      signedInAsNonOwner: true,
      noArtworkCollaborators: true,
    );
    await _settle(tester);
    expect(find.byType(KubusStateBody), findsOneWidget);
    expect(find.text(l10n.statePermissionTitle), findsOneWidget);
    await _capture(tester, 'editor-not-allowed-desktop-light-sl');
  });

  testWidgets('capture AR manager failed first read', (tester) async {
    const size = Size(390, 844);
    const locale = Locale('en');
    final l10n = await AppLocalizations.delegate.load(locale);
    await _pumpScene(
      tester,
      page: const ArtworkArManagerScreen(artworkId: _artworkId),
      artworks:
          _readArtwork((_) async => throw const BackendApiRequestException(
                statusCode: 503,
                path: '/api/artworks/visual',
              )),
      arConfigs: _arProvider(),
      size: size,
      dark: true,
      language: locale.languageCode,
    );
    await _settle(tester);
    expect(find.byType(HomeMessage), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    await _capture(tester, 'ar-manager-failed-first-read-phone-dark-en');
  });

  testWidgets('capture AR manager gone', (tester) async {
    const size = Size(1440, 900);
    const locale = Locale('sl');
    await _pumpScene(
      tester,
      page: const ArtworkArManagerScreen(artworkId: _artworkId),
      artworks: _readArtwork((_) async => null),
      arConfigs: _arProvider(),
      size: size,
      dark: true,
      language: locale.languageCode,
    );
    await _settle(tester);
    expect(find.byType(PublicEntityNotFoundBody), findsOneWidget);
    await _capture(tester, 'ar-manager-record-gone-desktop-dark-sl');
  });

  testWidgets('capture AR manager permission state without creator frame',
      (tester) async {
    const size = Size(390, 844);
    const locale = Locale('en');
    final l10n = await AppLocalizations.delegate.load(locale);
    await _pumpScene(
      tester,
      page: const ArtworkArManagerScreen(artworkId: _artworkId),
      artworks: _readArtwork((_) async => _artwork(viewerIsOwner: false)),
      arConfigs: _arProvider(),
      size: size,
      dark: false,
      language: locale.languageCode,
      signedInAsNonOwner: true,
      noArtworkCollaborators: true,
    );
    await _settle(tester);
    expect(find.byType(KubusStateBody), findsOneWidget);
    expect(find.text(l10n.statePermissionTitle), findsOneWidget);
    expect(find.byType(CreatorFrame), findsNothing);
    await _capture(tester, 'ar-manager-not-allowed-phone-light-en');
  });

  for (final scene in const [
    (
      name: 'ar-manager-no-marker-phone-light-en',
      size: Size(390, 844),
      dark: false,
      language: 'en',
    ),
    (
      name: 'ar-manager-no-marker-desktop-dark-sl',
      size: Size(1440, 900),
      dark: true,
      language: 'sl',
    ),
    (
      name: 'ar-manager-marker-phone-dark-sl',
      size: Size(390, 844),
      dark: true,
      language: 'sl',
    ),
    (
      name: 'ar-manager-marker-desktop-light-en',
      size: Size(1440, 900),
      dark: false,
      language: 'en',
    ),
    (
      name: 'ar-manager-failed-save-phone-light-sl',
      size: Size(390, 844),
      dark: false,
      language: 'sl',
    ),
    (
      name: 'ar-manager-failed-save-desktop-dark-en',
      size: Size(1440, 900),
      dark: true,
      language: 'en',
    ),
  ]) {
    testWidgets('capture ${scene.name}', (tester) async {
      final locale = Locale(scene.language);
      final l10n = await AppLocalizations.delegate.load(locale);
      final hasMarker = scene.name.contains('ar-manager-marker-') ||
          scene.name.contains('failed-save');
      final failedSave = scene.name.contains('failed-save');
      final arConfigs = _arProvider(
        response: failedSave
            ? null
            : <String, dynamic>{
                'id': 'ar-config-visual',
                'artworkId': _artworkId,
                'markerMode': 'USER_UPLOADED',
                'markerAssetUrl': 'https://fixture.invalid/marker.png',
                'status': 'READY',
              },
        withMarker: hasMarker,
      );
      await _pumpScene(
        tester,
        page: const ArtworkArManagerScreen(artworkId: _artworkId),
        artworks: _readArtwork((_) async => _artwork()),
        arConfigs: arConfigs,
        size: scene.size,
        dark: scene.dark,
        language: scene.language,
      );
      await _settle(tester);
      if (hasMarker) {
        expect(find.byType(KubusCachedImage), findsWidgets);
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pump();
        expect(
          find.descendant(
            of: find.byType(KubusCachedImage),
            matching: find.byType(RawImage),
          ),
          findsOneWidget,
        );
      }
      if (failedSave) {
        final save = _saveButton(l10n.commonSave);
        await tester.ensureVisible(save);
        await tester.pump();
        await tester.tap(save);
        await _settle(tester);
        final failure = find.text(l10n.arMarkerManagerSaveFailedToast);
        await tester.ensureVisible(failure);
        await tester.pump(const Duration(milliseconds: 300));
        expect(failure, findsOneWidget);
      }
      await _capture(tester, scene.name);
      expect(tester.takeException(), isNull);
    });
  }
}
