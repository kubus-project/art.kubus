import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/map_marker_subject.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/screens/art/ar_marker_form.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/product_surface_harness.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';

const _markerLocation = LatLng(46.05, 14.5);
final _modelBytes = Uint8List.fromList(<int>[0x67, 0x6c, 0x62, 0]);

class _MarkerArtworks extends ArtworkProvider {
  final artwork = Artwork(
    id: 'art-1',
    title: 'Garden on the wall',
    artist: 'Miron',
    description: 'A forest grows out of the plaster.',
    position: _markerLocation,
    category: 'Mural',
    tags: const <String>['garden'],
    rewards: 0,
    createdAt: DateTime(2026, 12, 1),
  );

  @override
  List<Artwork> get artworks => <Artwork>[artwork];
}

class _RenderableArtwork extends ArtworkProvider {
  @override
  List<Artwork> get artworks => <Artwork>[
        Artwork(
          id: 'ar-ready',
          title: 'Ready for AR',
          artist: 'Maja',
          description: 'A renderable work.',
          position: _markerLocation,
          arEnabled: true,
          model3DURL: 'https://models.example/ar-ready.glb',
          rewards: 0,
          createdAt: DateTime(2026, 12, 1),
        ),
      ];
}

class _PickedModel extends FilePicker {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      FilePickerResult(<PlatformFile>[
        PlatformFile(
          name: 'garden.glb',
          size: _modelBytes.length,
          bytes: _modelBytes,
        ),
      ]);
}

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: const <String, String>{'content-type': 'application/json'},
    );

Future<void> _frames(WidgetTester tester, [int count = 12]) async {
  for (var i = 0; i < count; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 80));
  }
}

class _RefusedLocation extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.denied;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.denied;
}

Future<AppLocalizations> _openForm(
  WidgetTester tester, {
  LatLng? location = _markerLocation,
}) async {
  FilePicker.platform = _PickedModel();
  tester.binding.defaultBinaryMessenger.setMockMessageHandler(
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
    (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
  );
  final profile = ProfileProvider();
  final previousOnError = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: const ARScreen(
      platformOverride: PlatformType.android,
      supportsArOverride: false,
    ),
    size: const Size(1100, 1600),
    profileProvider: profile,
    extraProviders: <SingleChildWidget>[
      ChangeNotifierProvider<ArtworkProvider>.value(value: _MarkerArtworks()),
      ChangeNotifierProvider<PlatformProvider>.value(value: PlatformProvider()),
      ChangeNotifierProvider<SpatialCaptureProvider>.value(
        value: SpatialCaptureProvider(),
      ),
    ],
  );
  FlutterError.onError = previousOnError;
  expect(errors, isEmpty);
  final screen = tester.state(find.byType(ARScreen));
  // The shared test seam opens the same form action without requiring camera
  // hardware or a location permission prompt.
  (screen as dynamic).createMarkerForTesting(location);
  await _frames(tester, 8);
  return AppLocalizations.of(tester.element(find.byType(ARScreen)))!;
}

Future<void> _pickModel(WidgetTester tester, AppLocalizations l10n) async {
  final pick = find.text(l10n.arCreateSelectModelButton);
  await tester.ensureVisible(pick.first);
  await tester.tap(pick.first);
  await _frames(tester, 3);
}

Future<void> _submit(WidgetTester tester, AppLocalizations l10n) async {
  final submit = find.text(l10n.arCreateUploadAndCreateButton);
  await tester.ensureVisible(submit.first);
  await tester.tap(submit.first);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().resetCredentialStoreForTesting();
    AccountSessionFixture.start(accountId: 'user-1', wallet: 'wallet-user-1');
    FilePicker.platform = _PickedModel();
  });

  tearDown(() {
    AccountSessionFixture.end();
    BackendApiService().setHttpClient(http.Client());
    BackendApiService().resetCredentialStoreForTesting();
  });

  // This is intentionally first: the old form reports this with a snackbar
  // and its Material button has no creator busy state.
  testWidgets(
    'a refused save has one inline problem, stays busy once, and keeps input',
    (tester) async {
      final refusal = Completer<http.Response>();
      var markerWrites = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path.contains('/api/art-markers') &&
            request.method != 'GET') {
          markerWrites++;
          return refusal.future;
        }
        if (request.method == 'POST') {
          return _json(<String, Object>{
            'data': <String, String>{
              'url': 'https://files.example/garden.glb',
            },
          });
        }
        return _json(<String, Object>{}, 404);
      }));

      final l10n = await _openForm(tester);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'A typed marker title');
      await tester.enterText(
        fields.at(1),
        'A new description for this marker.',
      );
      await _pickModel(tester, l10n);
      await _submit(tester, l10n);
      await _frames(tester, 5);

      final submit = find.byType(CreatorButton).last;
      expect(tester.widget<CreatorButton>(submit).busy, isTrue);
      expect(markerWrites, 1);
      await tester.tap(submit);
      await _frames(tester, 2);
      expect(markerWrites, 1,
          reason: 'a save in progress cannot be sent twice');

      refusal.complete(_json(<String, Object>{'error': 'forbidden'}, 403));
      await _frames(tester, 16);

      expect(find.byType(KubusProblemLine), findsOneWidget);
      expect(find.text(l10n.arCreateMarkerFailedToast), findsOneWidget);
      expect(l10n.arCreateMarkerFailedToast, isNot(contains('server')),
          reason: 'a refusal and a lost connection read the same here');
      expect(find.byType(SnackBar), findsNothing);
      expect(
        tester.getRect(find.byType(KubusProblemLine)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(CreatorButton).last).top),
      );
      expect(
        tester.widget<TextFormField>(fields.at(0)).controller!.text,
        'A typed marker title',
      );
      expect(
        tester.widget<TextFormField>(fields.at(1)).controller!.text,
        'A new description for this marker.',
      );
      expect(find.text('garden.glb'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a refused location says why and offers to allow it',
      (tester) async {
    final real = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _RefusedLocation();
    addTearDown(() => GeolocatorPlatform.instance = real);

    final l10n = await _openForm(tester, location: null);

    expect(find.text(l10n.communityLocationPermissionRequiredToast),
        findsOneWidget);
    expect(find.text(l10n.walkingNavigationAllowLocation), findsOneWidget);
  });

  testWidgets('typed input asks once before the form is left', (tester) async {
    BackendApiService().setHttpClient(
      MockClient(
        (_) async => _json(<String, Object>{
          'data': <String, String>{
            'url': 'https://files.example/garden.glb',
          },
        }),
      ),
    );
    final l10n = await _openForm(tester);
    final title = find.byType(TextFormField).first;
    await tester.enterText(title, 'Keep this typed title');
    await tester.pump();

    final pageContext = tester.element(find.byType(ARScreen));
    unawaited(Navigator.of(pageContext, rootNavigator: true).maybePop());
    await _frames(tester, 5);

    expect(find.text(l10n.creatorLeaveTitle), findsOneWidget);
    await tester.tap(find.text(l10n.creatorKeepEditing));
    await _frames(tester, 5);
    expect(find.text(l10n.creatorLeaveTitle), findsNothing);
    expect(
      tester.widget<TextFormField>(title).controller!.text,
      'Keep this typed title',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('prefilled defaults do not count as typed input', (tester) async {
    final l10n = await _openForm(tester);
    final pageContext = tester.element(find.byType(ARScreen));
    unawaited(Navigator.of(pageContext, rootNavigator: true).maybePop());
    await _frames(tester, 5);

    expect(find.text(l10n.creatorLeaveTitle), findsNothing);
    expect(find.byType(ArArtworkLocationMarkerForm), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nearby marker offers View only for a renderable loaded artwork',
      (tester) async {
    final previousOnError = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: const ARScreen(
        platformOverride: PlatformType.android,
        supportsArOverride: false,
      ),
      size: const Size(390, 844),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<ArtworkProvider>.value(
            value: _RenderableArtwork()),
        ChangeNotifierProvider<PlatformProvider>.value(
            value: PlatformProvider()),
        ChangeNotifierProvider<SpatialCaptureProvider>.value(
          value: SpatialCaptureProvider(),
        ),
      ],
    );
    FlutterError.onError = previousOnError;
    expect(errors, isEmpty);
    final l10n = AppLocalizations.of(tester.element(find.byType(ARScreen)))!;
    final screen = tester.state(find.byType(ARScreen)) as dynamic;
    ArtMarker marker(String? artworkId) => ArtMarker(
          id: 'nearby-marker',
          name: 'Nearby work',
          description: '',
          position: _markerLocation,
          artworkId: artworkId,
          type: ArtMarkerType.artwork,
          createdAt: DateTime(2026, 12, 1),
          createdBy: 'artist-1',
        );
    final messenger = tester.state<ScaffoldMessengerState>(
      find.byType(ScaffoldMessenger).first,
    );

    // The family notice draws its action as its own button.
    final view = find.widgetWithText(TextButton, l10n.commonView);
    screen.showNearbyMarkerForTesting(marker(null));
    await tester.pump();
    expect(view, findsNothing);
    messenger.hideCurrentSnackBar();
    await tester.pumpAndSettle();

    screen.showNearbyMarkerForTesting(marker('not-loaded'));
    await tester.pump();
    expect(view, findsNothing);
    messenger.hideCurrentSnackBar();
    await tester.pumpAndSettle();

    screen.showNearbyMarkerForTesting(marker('ar-ready'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(view, findsOneWidget);
    await tester.tap(view);
    await tester.pump();
    expect(screen.selectedArtworkIdForTesting, 'ar-ready');
    expect(screen.requestedModeForTesting, 'view');
  });

  testWidgets('marker defaults and both field validation thresholds stay',
      (tester) async {
    final l10n = await _openForm(tester);
    final fields = find.byType(TextFormField);
    expect(find.byType(CreatorTextBox), findsNWidgets(2));
    expect(find.byType(CreatorPickBox<MarkerSubjectOption>), findsOneWidget);
    // One kind only and a category that was never sent: neither is asked for.
    expect(find.byType(CreatorChoice<MarkerSubjectType>), findsNothing);
    expect(find.text(l10n.arCreateCategoryLabel), findsNothing);
    expect(tester.widget<TextFormField>(fields.at(0)).controller!.text,
        'Garden on the wall');
    expect(
      tester.widget<TextFormField>(fields.at(1)).controller!.text,
      'A forest grows out of the plaster.',
    );
    expect(tester.widget<Slider>(find.byType(Slider)).value, 1.0);
    expect(
      tester
          .widget<CreatorChoice<bool>>(find.byType(CreatorChoice<bool>))
          .selected,
      isTrue,
    );

    await tester.enterText(fields.at(0), '');
    await tester.enterText(fields.at(1), '');
    await _submit(tester, l10n);
    await _frames(tester, 2);
    expect(find.text(l10n.arCreateTitleRequiredError), findsOneWidget);
    expect(find.text(l10n.arCreateDescriptionRequiredError), findsOneWidget);

    await tester.enterText(fields.at(0), 'Hi');
    await tester.enterText(fields.at(1), 'Short');
    await _submit(tester, l10n);
    await _frames(tester, 2);
    expect(find.text(l10n.arCreateTitleMinLengthError), findsOneWidget);
    expect(find.text(l10n.arCreateDescriptionMinLengthError), findsOneWidget);
    expect(find.text(l10n.arAttach3dModelError), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the complete marker request payload stays unchanged',
      (tester) async {
    Map<String, dynamic>? sentPayload;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path.contains('/api/art-markers') &&
          request.method != 'GET') {
        sentPayload = jsonDecode(request.body) as Map<String, dynamic>;
        return _json(<String, Object>{'error': 'stop after capture'}, 403);
      }
      if (request.method == 'POST') {
        return _json(<String, Object>{
          'data': <String, String>{
            'url': 'https://files.example/garden.glb',
          },
        });
      }
      return _json(<String, Object>{}, 404);
    }));

    final l10n = await _openForm(tester);
    await _pickModel(tester, l10n);
    await _submit(tester, l10n);
    await _frames(tester, 16);

    expect(sentPayload, isNotNull);
    final metadata = Map<String, dynamic>.from(sentPayload!['metadata'] as Map);
    final timestamp = metadata['uploadTimestamp'] as String;
    expect(DateTime.tryParse(timestamp), isNotNull);
    expect(
      sentPayload,
      <String, dynamic>{
        'name': 'Garden on the wall',
        'description': 'A forest grows out of the plaster.',
        'category': 'Mural',
        'markerType': 'artwork',
        'type': 'geolocation',
        'latitude': 46.05,
        'longitude': 14.5,
        'artworkId': 'art-1',
        'modelURL': 'https://files.example/garden.glb',
        'storageProvider': 'http',
        'scale': 1.0,
        'rotation': <String, int>{'x': 0, 'y': 0, 'z': 0},
        'enableAnimation': false,
        'enableInteraction': true,
        'metadata': <String, dynamic>{
          'source': 'ar_marker_service',
          'subjectType': 'artwork',
          'artworkId': 'art-1',
          'artworkTitle': 'Garden on the wall',
          'artist': 'Miron',
          'category': 'Mural',
          'createdFrom': 'ar_screen_create_mode',
          'subjectLabel': 'Artwork',
          'subjectId': 'art-1',
          'subjectTitle': 'Garden on the wall',
          'subjectSubtitle': 'A forest grows out of the plaster.',
          'visibility': 'public',
          'uploadTimestamp': timestamp,
          'arEnabled': false,
        },
        'tags': <String>['garden', 'Artwork', '#AR', '#art.kubus'],
        'activationRadius': 50.0,
        'requiresProximity': true,
        'isPublic': true,
        'isActive': true,
      },
    );
    expect(tester.takeException(), isNull);
  });
}
