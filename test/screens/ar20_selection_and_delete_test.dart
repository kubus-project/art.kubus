import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/services/ar_placement_controller.dart';
import 'package:art_kubus/services/camera_permission_coordinator.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vector_math/vector_math_64.dart' as vector;

import '../support/account_session_fixture.dart';
import '../support/fake_spatial_tracking_adapter.dart';
import '../support/product_surface_harness.dart';

const _scanPosition = LatLng(46.05, 14.5);

class _HeldScanArtworkProvider extends ArtworkProvider {
  final artwork = Artwork(
    id: 'scan-art',
    title: 'Scan artwork',
    artist: 'Artist',
    description: 'A scan without a model.',
    position: _scanPosition,
    spatialCaptureCount: 1,
    rewards: 0,
    createdAt: DateTime(2026, 12, 1),
  );
  final modelArtwork = Artwork(
    id: 'list-choice',
    title: 'List model choice',
    artist: 'Artist',
    description: 'A model listed while a scan lookup is pending.',
    position: _scanPosition,
    arEnabled: true,
    rewards: 0,
    createdAt: DateTime(2026, 12, 2),
    model3DURL: 'https://models.example.test/list-choice.glb',
  );

  final historyRequested = Completer<void>();
  final history = Completer<ArtworkSpatialHistory>();

  @override
  List<Artwork> get artworks => <Artwork>[artwork, modelArtwork];

  @override
  Future<ArtworkSpatialHistory> loadSpatialHistory(
    String artworkId, {
    bool refresh = false,
  }) {
    if (!historyRequested.isCompleted) historyRequested.complete();
    return history.future;
  }
}

class _RefreshingScanArtworkProvider extends _HeldScanArtworkProvider {
  List<Artwork> current = const <Artwork>[];
  bool readFailed = true;
  bool loaded = false;
  int reads = 0;

  @override
  List<Artwork> get artworks => current;

  @override
  bool get artworksReadFailed => readFailed;

  @override
  bool get hasLoadedArtworks => loaded;

  @override
  Future<void> loadArtworks({bool refresh = false}) async {
    current = reads == 0
        ? <Artwork>[artwork]
        : <Artwork>[
            Artwork(
              id: artwork.id,
              title: artwork.title,
              artist: artwork.artist,
              description: artwork.description,
              position: artwork.position,
              arEnabled: true,
              rewards: 0,
              createdAt: DateTime(2026, 12, 1),
              model3DURL: 'https://models.example.test/scan-art.glb',
            ),
          ];
    reads++;
    readFailed = false;
    loaded = true;
    notifyListeners();
  }
}

Future<
    ({
      FakeSpatialTrackingAdapter tracking,
      _HeldScanArtworkProvider provider
    })> _mount(
  WidgetTester tester, {
  bool supportsAr = false,
  _HeldScanArtworkProvider? artworkProvider,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  AccountSessionFixture.start(accountId: 'ar20-user');
  tester.binding.defaultBinaryMessenger.setMockMessageHandler(
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
    (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
  );
  final tracking = FakeSpatialTrackingAdapter(
    initialState: FakeArSessionState.tracking,
  );
  final provider = artworkProvider ?? _HeldScanArtworkProvider();
  final profile = ProfileProvider();
  // One shared object for the whole app: it is never disposed here.
  final platform = PlatformProvider();
  final capture = SpatialCaptureProvider();
  addTearDown(profile.dispose);
  addTearDown(capture.dispose);
  // The harness keeps the errors for itself: hand them back, so that a failed
  // expectation is told by its own words.
  final onError = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: ARScreen(
      platformOverride: PlatformType.android,
      supportsArOverride: supportsAr,
      trackingAdapterForTesting: tracking,
      permissionCoordinator: CameraPermissionCoordinator(
        checkStatus: () async => PermissionStatus.granted,
        request: () async => PermissionStatus.granted,
      ),
    ),
    size: const Size(1100, 1600),
    profileProvider: profile,
    extraProviders: <SingleChildWidget>[
      ChangeNotifierProvider<ArtworkProvider>.value(value: provider),
      ChangeNotifierProvider<PlatformProvider>.value(value: platform),
      ChangeNotifierProvider<SpatialCaptureProvider>.value(value: capture),
    ],
  );
  FlutterError.onError = onError;
  expect(errors, isEmpty);
  return (tracking: tracking, provider: provider);
}

Future<void> _pumpAsync(WidgetTester tester, [int count = 8]) async {
  for (var index = 0; index < count; index++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 80));
  }
}

/// A request that never comes fails here instead of holding the whole run.
Future<void> _untilHistoryIsAsked(
  WidgetTester tester,
  _HeldScanArtworkProvider provider,
) async {
  for (var i = 0; i < 20 && !provider.historyRequested.isCompleted; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(provider.historyRequested.isCompleted, isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() => AccountSessionFixture.end());

  testWidgets('the list stays usable while a QR history lookup is held',
      (tester) async {
    final mounted = await _mount(tester);
    addTearDown(mounted.provider.dispose);
    final state = tester.state(find.byType(ARScreen)) as dynamic;
    final qrLookup = state.handleScannedArtworkForTesting(
      <String, dynamic>{'artworkId': 'scan-art', 'title': 'Scanned artwork'},
    ) as Future<void>;
    await _untilHistoryIsAsked(tester, mounted.provider);
    final listOpen = state.openArtworkChoiceSheetForTesting() as Future<void>;
    await listOpen;
    await tester.pump();
    final generationBeforeChoice =
        state.placementSelectionGenerationForTesting as int;
    await tester.tap(find.text('List model choice'));
    await tester.pump();
    mounted.provider.history.complete(
      const ArtworkSpatialHistory(history: <ArtworkSpatialCapture>[]),
    );
    await qrLookup;
    await _pumpAsync(tester);

    expect(state.selectedArtworkIdForTesting, 'list-choice');
    expect(state.requestedModeForTesting, 'place');
    expect(
      state.placementSelectionGenerationForTesting,
      greaterThan(generationBeforeChoice),
    );
    expect(state.placementPreviewLoadingForTesting, isFalse);
    expect(state.placedWorksForTesting, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the open work list follows scan-only Retry and a model refresh',
      (tester) async {
    final provider = _RefreshingScanArtworkProvider();
    await _mount(tester, artworkProvider: provider);
    addTearDown(provider.dispose);
    final state = tester.state(find.byType(ARScreen)) as dynamic;
    final opening = state.openArtworkChoiceSheetForTesting() as Future<void>;
    await opening;
    await tester.pump();

    final l10n = AppLocalizations.of(tester.element(find.byType(ARScreen)))!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pump();
    final row = find.byKey(ValueKey<String>(provider.artwork.id));
    expect(find.text('Scan artwork'), findsOneWidget);
    expect(row, findsOneWidget);
    expect(provider.current.single.model3DURL, isNull);

    await provider.loadArtworks(refresh: true);
    await tester.pump();
    expect(find.text('Scan artwork'), findsOneWidget);
    expect(row, findsOneWidget);
    expect(provider.current.single.model3DURL, isNotNull);
    expect(provider.reads, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one camera session lives through the lookup of a scan',
      (tester) async {
    final mounted = await _mount(tester, supportsAr: true);
    addTearDown(mounted.provider.dispose);
    final state = tester.state(find.byType(ARScreen)) as dynamic;
    state.chooseArtworkForTesting(
      <String, dynamic>{'id': 'scan-art', 'artworkId': 'scan-art'},
      mode: 'place',
    );
    await _untilHistoryIsAsked(tester, mounted.provider);
    await _pumpAsync(tester);
    final l10n = AppLocalizations.of(tester.element(find.byType(ARScreen)))!;
    expect(find.text(l10n.commonLoading), findsOneWidget);
    expect(find.text(l10n.arPlacementSelectArtwork), findsNothing);
    expect(mounted.tracking.viewMounts, 1);

    mounted.provider.history.complete(
      const ArtworkSpatialHistory(history: <ArtworkSpatialCapture>[]),
    );
    await _pumpAsync(tester);
    expect(find.text(l10n.commonLoading), findsNothing);
    expect(mounted.tracking.viewMounts, 1);
    expect(mounted.tracking.viewUnmounts, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a marker View lookup cannot overtake the newer work',
      (tester) async {
    final mounted = await _mount(tester);
    addTearDown(mounted.provider.dispose);
    final state = tester.state(find.byType(ARScreen)) as dynamic;
    state.showNearbyMarkerForTesting(
      ArtMarker(
        id: 'marker-scan',
        name: 'Scan marker',
        description: '',
        position: _scanPosition,
        artworkId: 'scan-art',
        type: ArtMarkerType.artwork,
        createdAt: DateTime(2026, 12, 1),
        createdBy: 'ar20-user',
        requiresProximity: false,
      ),
    );
    await tester.pump();
    // The notice slides in before its button can be pressed.
    await tester.pump(const Duration(seconds: 1));
    final l10n = AppLocalizations.of(tester.element(find.byType(ARScreen)))!;
    await tester.tap(find.text(l10n.commonView));
    await _untilHistoryIsAsked(tester, mounted.provider);
    state.chooseArtworkForTesting(
      <String, dynamic>{'id': 'new-marker-choice'},
      mode: 'view',
    );
    mounted.provider.history.complete(
      const ArtworkSpatialHistory(history: <ArtworkSpatialCapture>[]),
    );
    await _pumpAsync(tester);

    expect(state.selectedArtworkIdForTesting, 'new-marker-choice');
    expect(state.requestedModeForTesting, 'view');
    expect(state.placementPreviewLoadingForTesting, isFalse);
    expect(find.text(l10n.arPlacementPreviewFailed), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a QR history response cannot replace a newer choice',
      (tester) async {
    final mounted = await _mount(tester);
    addTearDown(mounted.provider.dispose);
    final state = tester.state(find.byType(ARScreen)) as dynamic;
    final qrLookup = state.handleScannedArtworkForTesting(
      <String, dynamic>{'artworkId': 'scan-art', 'title': 'Scanned artwork'},
    ) as Future<void>;
    await _untilHistoryIsAsked(tester, mounted.provider);
    state.chooseArtworkForTesting(
      <String, dynamic>{'id': 'new-qr-choice'},
      mode: 'view',
    );
    mounted.provider.history.complete(
      const ArtworkSpatialHistory(history: <ArtworkSpatialCapture>[]),
    );
    await qrLookup;
    await _pumpAsync(tester);

    expect(state.selectedArtworkIdForTesting, 'new-qr-choice');
    expect(state.requestedModeForTesting, 'view');
    expect(state.placementPreviewLoadingForTesting, isFalse);
    expect(state.placedWorksForTesting, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a model QR result goes through the shared choice path',
      (tester) async {
    final mounted = await _mount(tester);
    addTearDown(mounted.provider.dispose);
    final state = tester.state(find.byType(ARScreen)) as dynamic;

    await state.handleScannedArtworkForTesting(
      <String, dynamic>{'artworkId': 'list-choice'},
    );
    await _pumpAsync(tester);

    expect(state.selectedArtworkIdForTesting, 'list-choice');
    expect(state.requestedModeForTesting, 'place');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Delete removes the named node and its placed row',
      (tester) async {
    final mounted = await _mount(tester);
    addTearDown(mounted.provider.dispose);
    final state = tester.state(find.byType(ARScreen)) as dynamic;
    mounted.tracking.nodes['native-node-ar20'] = FakeArNode(
      name: 'native-node-ar20',
      modelPath: '/models/work.glb',
      anchor: ArPlacementAnchorPose(
        position: vector.Vector3(0, 0, -1),
        rotation: vector.Vector4(0, 0, 0, 1),
      ),
      localScale: 1,
      localYawRadians: 0,
    );
    state.showPlacedWorksForTesting(<Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'placed-ar20',
        'title': 'Placed work',
        'artist': 'Artist',
        'nativeNodeName': 'native-node-ar20',
      },
    ]);
    await tester.pump();
    final l10n = AppLocalizations.of(tester.element(find.byType(ARScreen)))!;
    await tester.tap(find.byTooltip(l10n.commonDelete));
    await _pumpAsync(tester, 2);

    expect(mounted.tracking.calls, contains('removeNode:native-node-ar20'));
    expect(mounted.tracking.nodes, isEmpty);
    expect(state.placedWorksForTesting, isEmpty);
    expect(tester.takeException(), isNull);
  });

  FakeArNode standing(String name) => FakeArNode(
        name: name,
        modelPath: '/models/work.glb',
        anchor: ArPlacementAnchorPose(
          position: vector.Vector3(0, 0, -1),
          rotation: vector.Vector4(0, 0, 0, 1),
        ),
        localScale: 1,
        localYawRadians: 0,
      );

  testWidgets('Clear all takes the works out of the room too', (tester) async {
    final mounted = await _mount(tester);
    addTearDown(mounted.provider.dispose);
    final state = tester.state(find.byType(ARScreen)) as dynamic;
    mounted.tracking.nodes['node-one'] = standing('node-one');
    mounted.tracking.nodes['node-two'] = standing('node-two');
    state.showPlacedWorksForTesting(<Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'one',
        'title': 'One',
        'nativeNodeName': 'node-one'
      },
      <String, dynamic>{
        'id': 'two',
        'title': 'Two',
        'nativeNodeName': 'node-two'
      },
      <String, dynamic>{'id': 'code', 'title': 'From a code'},
    ]);
    await _pumpAsync(tester, 4);
    Navigator.of(tester.element(find.text('One'))).pop();
    await _pumpAsync(tester, 4);
    final l10n = AppLocalizations.of(tester.element(find.byType(ARScreen)))!;
    state.showSettingsForTesting();
    await _pumpAsync(tester, 4);
    final clear = find.text(l10n.arClearAllArtworksTitle);
    await tester.ensureVisible(clear);
    await tester.tap(clear);
    await _pumpAsync(tester, 4);

    expect(mounted.tracking.nodes, isEmpty);
    expect(state.placedWorksForTesting, isEmpty);
    expect(find.text(l10n.arAllArtworksClearedToast), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a work that cannot be taken out of the room keeps its row',
      (tester) async {
    final mounted = await _mount(tester);
    addTearDown(mounted.provider.dispose);
    final state = tester.state(find.byType(ARScreen)) as dynamic;
    mounted.tracking.nodes['node-one'] = standing('node-one');
    mounted.tracking.nodes['node-two'] = standing('node-two');
    mounted.tracking.undeletableNodes.add('node-one');
    state.showPlacedWorksForTesting(<Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'one',
        'title': 'One',
        'nativeNodeName': 'node-one'
      },
      <String, dynamic>{
        'id': 'two',
        'title': 'Two',
        'nativeNodeName': 'node-two'
      },
    ]);
    await _pumpAsync(tester, 4);
    Navigator.of(tester.element(find.text('One'))).pop();
    await _pumpAsync(tester, 4);
    final l10n = AppLocalizations.of(tester.element(find.byType(ARScreen)))!;
    state.showSettingsForTesting();
    await _pumpAsync(tester, 4);
    final clear = find.text(l10n.arClearAllArtworksTitle);
    await tester.ensureVisible(clear);
    await tester.tap(clear);
    await _pumpAsync(tester, 4);

    expect(mounted.tracking.nodes.keys, <String>['node-one']);
    expect(
      (state.placedWorksForTesting as List).map((work) => work['id']),
      <String>['one'],
    );
    expect(find.text(l10n.commonActionFailedToast), findsOneWidget);
    expect(find.text(l10n.arAllArtworksClearedToast), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('works in the room go with the camera session, codes stay',
      (tester) async {
    addTearDown(
      () => tester.binding
          .handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    final mounted = await _mount(tester, supportsAr: true);
    addTearDown(mounted.provider.dispose);
    final state = tester.state(find.byType(ARScreen)) as dynamic;
    state.chooseArtworkForTesting(
      <String, dynamic>{'id': 'list-choice', 'artworkId': 'list-choice'},
      mode: 'place',
    );
    await _pumpAsync(tester);
    expect(mounted.tracking.viewMounts, 1);
    state.showPlacedWorksForTesting(<Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'one',
        'title': 'One',
        'nativeNodeName': 'node-one'
      },
      <String, dynamic>{'id': 'code', 'title': 'From a code'},
    ]);
    await _pumpAsync(tester, 4);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await _pumpAsync(tester, 4);

    expect(mounted.tracking.disposeCount, greaterThan(0));
    expect(
      (state.placedWorksForTesting as List<Map<String, dynamic>>)
          .map((work) => work['id']),
      <String>['code'],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('native scan eviction removes its placed-work row',
      (tester) async {
    final mounted = await _mount(tester);
    addTearDown(mounted.provider.dispose);
    final state = tester.state(find.byType(ARScreen)) as dynamic;
    state.showPlacedWorksForTesting(<Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'placed-scan-a',
        'title': 'Placed scan A',
        'nativeNodeName': 'placement-preview-scan-a',
      },
    ]);
    await tester.pump();

    mounted.tracking.notifyNodeRemoved('placement-preview-scan-a');
    await tester.pump();

    expect(state.placedWorksForTesting, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
