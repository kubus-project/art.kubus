import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/street_art_claim.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/map_markers/manage_markers_screen.dart';
import 'package:art_kubus/screens/map_markers/marker_editor_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/map_marker_service.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/profile_image_http_fixture.dart';
import '../support/qa_font_loader.dart';

class _MarkerApi extends Fake implements MarkerBackendApi {
  _MarkerApi({this.markers = const <ArtMarker>[], this.readError});

  final List<ArtMarker> markers;
  Object? readError;

  @override
  String? getAuthToken() => 'visual-test-token';

  @override
  Future<List<ArtMarker>> getMyArtMarkers() async {
    if (readError case final error?) throw error;
    return markers;
  }

  @override
  Future<List<ArtMarker>> getArtMarkersByArtwork(String artworkId) async =>
      const <ArtMarker>[];

  @override
  Future<ArtMarker?> createArtMarkerRecord(
          Map<String, dynamic> payload) async =>
      null;

  @override
  Future<ArtMarker?> updateArtMarkerRecord(
    String markerId,
    Map<String, dynamic> updates,
  ) async =>
      null;

  @override
  Future<bool> deleteArtMarkerRecord(String markerId) async => false;

  @override
  Future<StreetArtClaim> submitStreetArtClaim({
    required String markerId,
    required String reason,
    String? evidenceUrl,
    String? claimantProfileName,
  }) async =>
      throw UnimplementedError();

  @override
  Future<List<StreetArtClaim>> getStreetArtClaims(String markerId) async =>
      const <StreetArtClaim>[];

  @override
  Future<StreetArtClaim?> reviewStreetArtClaim({
    required String markerId,
    required String claimId,
    required StreetArtClaimReviewAction action,
    String? note,
  }) async =>
      null;
}

class _VisualSignerWallet extends WalletProvider {
  _VisualSignerWallet() : super(deferInit: true);

  @override
  String? get currentWalletAddress => '11111111111111111111111111111111';

  @override
  bool get hasWalletIdentity => true;

  @override
  bool get canTransact => true;

  /// The account's own wallet, as its server profile names it.
  @override
  Future<String?> readAccountWallet() async => currentWalletAddress;

  @override
  Future<bool> ensureBackendSessionForActiveSigner({
    String? walletAddress,
    int? expectedAuthEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) async =>
      true;
}

ArtMarker _marker(
  String id,
  String name, {
  ArtMarkerType type = ArtMarkerType.artwork,
  String? linkedRecord,
  String? cover,
  String? variant,
  bool active = true,
}) =>
    ArtMarker(
      id: id,
      name: name,
      description: 'A marker used for visual review.',
      position: const LatLng(46.0569, 14.5058),
      type: type,
      metadata: <String, dynamic>{
        if (linkedRecord != null) 'subjectTitle': linkedRecord,
        if (cover != null) 'coverImageUrl': cover,
        if (variant != null) 'markerVariant': variant,
      },
      createdAt: DateTime.utc(2026, 12, 12),
      updatedAt: DateTime.utc(2026, 12, 20),
      createdBy: 'marker-editor-visual-test',
      isActive: active,
    );

final _ownMarkers = <ArtMarker>[
  _marker(
    'covered-artwork',
    'River stairs',
    cover: 'https://marker-editor.test/cover.png',
    linkedRecord: 'Riverside mural',
  ),
  _marker(
    'institution-marker',
    'Galerija ob mostu',
    type: ArtMarkerType.institution,
    linkedRecord: 'Galerija ob mostu',
    variant: 'institution-2',
  ),
  _marker(
    'slovene-long-marker',
    'Dolgo ime ozna\u010devalnika za poslikano pro\u010delje ob Ljubljanici',
    type: ArtMarkerType.streetArt,
    linkedRecord: 'Uli\u010dna umetnost',
  ),
  _marker(
    'draft-marker',
    'Temporary mural',
    type: ArtMarkerType.streetArt,
    active: false,
  ),
  _marker(
    'event-marker',
    'Saturday workshop',
    type: ArtMarkerType.event,
    linkedRecord: 'Open studio',
    cover: 'http://localhost/failure.png',
  ),
];

Widget _desktopHost(Widget child) => DesktopShellFrame(
      island: KubusUprightIslands(
        selected: const <KubusPlace>{KubusPlace.profile},
        onBack: () {},
        onPressed: (_) {},
        onOpen: () {},
      ),
      child: Builder(
        builder: (context) => KubusIslandScope(
          uprightInset:
              KubusIslandMetrics.uprightInset(MediaQuery.sizeOf(context).width),
          railHasBack: true,
          openPlaces: () {},
          child: DesktopSubScreen(
            title: AppLocalizations.of(context)!.manageMarkersTitle,
            child: child,
          ),
        ),
      ),
    );

Widget _wrapped({
  required Widget child,
  required MarkerManagementProvider markers,
  required ThemeProvider themes,
  required Size size,
  required Brightness brightness,
  required String locale,
  required double textScale,
}) =>
    MultiProvider(
      providers: [
        ChangeNotifierProvider<MarkerManagementProvider>.value(value: markers),
        ChangeNotifierProvider<ThemeProvider>.value(value: themes),
        ChangeNotifierProvider<ExhibitionsProvider>(
          create: (_) => ExhibitionsProvider(),
        ),
        ChangeNotifierProvider<ProfileProvider>(
          create: (_) => ProfileProvider(),
        ),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider(),
        ),
        ChangeNotifierProvider<CollabProvider>(
          create: (_) => CollabProvider(),
        ),
        ChangeNotifierProvider<ArtworkProvider>(
          create: (_) => ArtworkProvider(),
        ),
        ChangeNotifierProvider<WalletProvider>(
          create: (_) => _VisualSignerWallet(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: brightness == Brightness.dark
            ? themes.darkTheme
            : themes.lightTheme,
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, page) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            size: size,
            disableAnimations: true,
            textScaler: TextScaler.linear(textScale),
          ),
          child: page!,
        ),
        home: child,
      ),
    );

/// Brings [finder] to the middle of the page, clear of the island, once a
/// focused field or an arriving page has stopped moving it.
Future<void> _bring(WidgetTester tester, Finder finder) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
  await tester.pump();
}

Future<void> _shot(
  WidgetTester tester, {
  required String name,
  required String folder,
  required Size size,
  required Brightness brightness,
  required String locale,
  required Widget child,
  List<ArtMarker> markers = const <ArtMarker>[],
  Object? readError,
  bool read = false,
  bool refreshFailure = false,
  double textScale = 1,
  Future<void> Function(WidgetTester tester)? arrange,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  final api = _MarkerApi(markers: markers, readError: readError);
  final provider = MarkerManagementProvider(
    api: api,
    mapMarkerService: MapMarkerService(),
  );
  if (read) await provider.refresh(force: true);
  if (refreshFailure) api.readError = StateError('private refresh detail');
  final themes = ThemeProvider();
  final key = ValueKey<String>('marker-editor-frame-$name');
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: _wrapped(
        child: child,
        markers: provider,
        themes: themes,
        size: size,
        brightness: brightness,
        locale: locale,
        textScale: textScale,
      ),
    ),
  );
  for (var index = 0; index < 5; index++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  if (arrange != null) await arrange(tester);
  for (var index = 0; index < 5; index++) {
    await tester.pump(const Duration(milliseconds: 200));
  }

  expect(tester.takeException(), isNull, reason: name);
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(folder).createSync(recursive: true);
    File('$folder/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 200));
  provider.dispose();
  themes.dispose();
  tester.view.reset();
}

void main() {
  final folder = Platform.environment['KUBUS_MARKER_EDITOR_FRAMES'];

  testWidgets(
    'own marker and editor frames',
    (tester) async {
      final frameFolder = folder!;
      await tester.runAsync(QaFontLoader.ensureLoaded);
      final imageFixture = ProfileImageHttpFixture();
      late final Uint8List coverBytes;
      await tester.runAsync(() async {
        await imageFixture.prepare();
        coverBytes = await imageFixture.imageBytes(width: 720, height: 540);
        imageFixture.registerImage('cover.png', coverBytes);
        imageFixture.registerImage('proxy', coverBytes);
      });
      final previousImageClient = debugNetworkImageHttpClientProvider;
      debugNetworkImageHttpClientProvider =
          () => imageFixture.createHttpClient(null);

      Widget desktop(Widget child) => _desktopHost(child);

      await _shot(
        tester,
        name: 'own-phone-light-en',
        folder: frameFolder,
        size: const Size(390, 844),
        brightness: Brightness.light,
        locale: 'en',
        child: const ManageMarkersScreen(),
        markers: _ownMarkers,
        read: true,
      );
      await _shot(
        tester,
        name: 'own-phone-dark-sl',
        folder: frameFolder,
        size: const Size(390, 844),
        brightness: Brightness.dark,
        locale: 'sl',
        child: const ManageMarkersScreen(),
        markers: _ownMarkers,
        read: true,
      );
      await _shot(
        tester,
        name: 'own-phone-2x-sl',
        folder: frameFolder,
        size: const Size(390, 844),
        brightness: Brightness.light,
        locale: 'sl',
        textScale: 2,
        child: const ManageMarkersScreen(),
        markers: _ownMarkers,
        read: true,
      );
      await _shot(
        tester,
        name: 'own-desktop-light-en',
        folder: frameFolder,
        size: const Size(1440, 900),
        brightness: Brightness.light,
        locale: 'en',
        child: desktop(const ManageMarkersScreen(embedded: true)),
        markers: _ownMarkers,
        read: true,
        arrange: (tester) async {
          await tester.tap(find.text('Galerija ob mostu').first);
        },
      );
      await _shot(
        tester,
        name: 'own-desktop-dark-sl',
        folder: frameFolder,
        size: const Size(1440, 900),
        brightness: Brightness.dark,
        locale: 'sl',
        child: desktop(const ManageMarkersScreen(embedded: true)),
        markers: _ownMarkers,
        read: true,
        arrange: (tester) async {
          await tester.tap(find.text('Galerija ob mostu').first);
        },
      );
      await _shot(
        tester,
        name: 'own-tablet-light-en',
        folder: frameFolder,
        size: const Size(900, 1200),
        brightness: Brightness.light,
        locale: 'en',
        child: const ManageMarkersScreen(),
        markers: _ownMarkers,
        read: true,
      );
      await _shot(
        tester,
        name: 'empty-phone-light-en',
        folder: frameFolder,
        size: const Size(390, 844),
        brightness: Brightness.light,
        locale: 'en',
        child: const ManageMarkersScreen(),
        read: true,
      );
      await _shot(
        tester,
        name: 'empty-desktop-dark-sl',
        folder: frameFolder,
        size: const Size(1440, 900),
        brightness: Brightness.dark,
        locale: 'sl',
        child: desktop(const ManageMarkersScreen(embedded: true)),
        read: true,
      );
      await _shot(
        tester,
        name: 'failed-phone-dark-en',
        folder: frameFolder,
        size: const Size(390, 844),
        brightness: Brightness.dark,
        locale: 'en',
        child: const ManageMarkersScreen(),
        readError: StateError('private read detail'),
        read: true,
      );
      await _shot(
        tester,
        name: 'failed-desktop-light-sl',
        folder: frameFolder,
        size: const Size(1440, 900),
        brightness: Brightness.light,
        locale: 'sl',
        child: desktop(const ManageMarkersScreen(embedded: true)),
        readError: StateError('private read detail'),
        read: true,
      );
      await _shot(
        tester,
        name: 'refresh-failed-phone-light-sl',
        folder: frameFolder,
        size: const Size(390, 844),
        brightness: Brightness.light,
        locale: 'sl',
        child: const ManageMarkersScreen(),
        markers: _ownMarkers,
        read: true,
        refreshFailure: true,
        arrange: (tester) async {
          final l10n = AppLocalizations.of(
              tester.element(find.byType(ManageMarkersScreen)))!;
          await tester.tap(find.byTooltip(l10n.manageMarkersRefreshTooltip));
          await tester.pump(const Duration(milliseconds: 300));
        },
      );
      await _shot(
        tester,
        name: 'institution-editor-phone-light-sl',
        folder: frameFolder,
        size: const Size(390, 844),
        brightness: Brightness.light,
        locale: 'sl',
        child: MarkerEditorScreen(
          marker: _ownMarkers[1],
          isNew: false,
        ),
        arrange: (tester) async {
          await _bring(
            tester,
            find.byKey(const Key('marker_variant_drawing_2')),
          );
          await tester.tap(find.byKey(const Key('marker_variant_drawing_2')));
          await tester.pump(const Duration(milliseconds: 300));
        },
      );
      await _shot(
        tester,
        name: 'institution-editor-desktop-dark-en',
        folder: frameFolder,
        size: const Size(1440, 900),
        brightness: Brightness.dark,
        locale: 'en',
        child: desktop(const ManageMarkersScreen(embedded: true)),
        markers: <ArtMarker>[_ownMarkers[1]],
        read: true,
        arrange: (tester) async {
          await tester.tap(find.text('Galerija ob mostu').first);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          await _bring(
            tester,
            find.byKey(const Key('marker_variant_drawing_2')),
          );
          await tester.tap(find.byKey(const Key('marker_variant_drawing_2')));
          await tester.pump(const Duration(milliseconds: 300));
        },
      );
      await _shot(
        tester,
        name: 'new-marker-phone-light-en-top',
        folder: frameFolder,
        size: const Size(390, 844),
        brightness: Brightness.light,
        locale: 'en',
        child: const ManageMarkersScreen(),
        read: true,
        arrange: (tester) async {
          final l10n = AppLocalizations.of(
              tester.element(find.byType(ManageMarkersScreen)))!;
          await tester.tap(find.text(l10n.manageMarkersNewButton).first);
        },
      );
      await _shot(
        tester,
        name: 'new-marker-phone-2x-sl-top',
        folder: frameFolder,
        size: const Size(390, 844),
        brightness: Brightness.light,
        locale: 'sl',
        textScale: 2,
        child: const MarkerEditorScreen(marker: null, isNew: true),
      );
      await _shot(
        tester,
        name: 'new-marker-phone-2x-sl-footer',
        folder: frameFolder,
        size: const Size(390, 844),
        brightness: Brightness.light,
        locale: 'sl',
        textScale: 2,
        child: const MarkerEditorScreen(marker: null, isNew: true),
        arrange: (tester) async {
          final l10n = AppLocalizations.of(
              tester.element(find.byType(MarkerEditorScreen)))!;
          await tester.ensureVisible(find.text(l10n.mapMarkerAdd));
          await tester.pump();
        },
      );
      await _shot(
        tester,
        name: 'new-marker-phone-light-en-footer',
        folder: frameFolder,
        size: const Size(390, 844),
        brightness: Brightness.light,
        locale: 'en',
        child: const MarkerEditorScreen(marker: null, isNew: true),
        arrange: (tester) async {
          final l10n = AppLocalizations.of(
              tester.element(find.byType(MarkerEditorScreen)))!;
          await tester.ensureVisible(find.text(l10n.mapMarkerAdd));
          await tester.pump();
        },
      );
      await _shot(
        tester,
        name: 'new-marker-desktop-light-sl',
        folder: frameFolder,
        size: const Size(1440, 900),
        brightness: Brightness.light,
        locale: 'sl',
        child: desktop(const ManageMarkersScreen(embedded: true)),
        read: true,
        arrange: (tester) async {
          final l10n = AppLocalizations.of(
              tester.element(find.byType(ManageMarkersScreen)))!;
          await tester.tap(find.text(l10n.manageMarkersNewButton).first);
        },
      );
      await _shot(
        tester,
        name: 'failed-save-phone-dark-sl',
        folder: frameFolder,
        size: const Size(390, 844),
        brightness: Brightness.dark,
        locale: 'sl',
        child: const MarkerEditorScreen(marker: null, isNew: true),
        arrange: (tester) async {
          final screen = find.byType(MarkerEditorScreen);
          final l10n = AppLocalizations.of(tester.element(screen))!;
          await tester.ensureVisible(find.text(l10n.mapMarkerGroupOther));
          await tester.pump();
          await tester.tap(find.text(l10n.mapMarkerGroupOther));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.ensureVisible(
            find.text(l10n.mapMarkerSubjectTypeMisc),
          );
          await tester.pump();
          await tester.tap(find.text(l10n.mapMarkerSubjectTypeMisc));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          final titleBox = find.ancestor(
            of: find.text(l10n.commonTitle),
            matching: find.byType(CreatorTextBox),
          );
          final titleField = find.descendant(
            of: titleBox,
            matching: find.byType(TextFormField),
          );
          final descriptionBox = find.ancestor(
            of: find.text(l10n.communityArtFeedAboutButton),
            matching: find.byType(CreatorTextBox),
          );
          final descriptionField = find.descendant(
            of: descriptionBox,
            matching: find.byType(TextFormField),
          );
          await tester.ensureVisible(titleField);
          await tester.pump();
          await tester.enterText(titleField, 'Shrine by the river');
          await tester.ensureVisible(descriptionField);
          await tester.pump();
          await tester.enterText(
              descriptionField, 'A draft for a failed save.');
          await _bring(tester, find.text(l10n.mapMarkerAdd));
          await tester.tap(find.text(l10n.mapMarkerAdd));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          expect(find.text(l10n.manageMarkersSaveFailed), findsOneWidget);
        },
      );
      debugNetworkImageHttpClientProvider = previousImageClient;
    },
    skip: folder == null,
  );
}
