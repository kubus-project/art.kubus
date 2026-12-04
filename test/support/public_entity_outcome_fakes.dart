import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/collab_invite.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/attendance_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/collab_api.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

/// The artwork every public-artwork outcome test reads.
const publicArtworkTestId = 'art_1';

/// A removed or private artwork: the API's own 404 for the current-media read.
const publicArtworkNotFound = BackendApiRequestException(
  statusCode: 404,
  path: '/api/artworks/art_1?currentMedia=true',
);

/// An outage: not an answer, so the screen must report a failed load.
const publicArtworkServerError = BackendApiRequestException(
  statusCode: 500,
  path: '/api/artworks/art_1?currentMedia=true',
);

final publicArtworkTestArtwork = Artwork(
  id: publicArtworkTestId,
  title: 'Artwork',
  artist: 'Artist',
  description: 'Desc',
  position: const LatLng(0, 0),
  rewards: 0,
  createdAt: DateTime(2020, 1, 1),
);

/// An artwork backend whose public reads fail with [error].
class FailingArtworkBackendApi
    implements ArtworkBackendApi, ArtworkCurrentMediaApi {
  FailingArtworkBackendApi(this.error);

  final Object error;

  @override
  int get authSessionEpoch => 0;

  @override
  Future<ArtworkCurrentMediaDetail> getArtworkCurrentMediaDetail(
    String identifier, {
    required bool includeAuth,
  }) async =>
      throw error;

  @override
  Future<Artwork> getArtwork(String artworkId) async => throw error;

  @override
  Future<int?> recordArtworkView(String artworkId) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// An artwork backend whose current-media read waits for [release]. [started] completes when the read begins, so a
/// test can end the account while the read is in flight.
class HeldArtworkBackendApi
    implements ArtworkBackendApi, ArtworkCurrentMediaApi {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();

  @override
  int get authSessionEpoch => 0;

  @override
  Future<ArtworkCurrentMediaDetail> getArtworkCurrentMediaDetail(
    String identifier, {
    required bool includeAuth,
  }) async {
    if (!started.isCompleted) started.complete();
    await release.future;
    return ArtworkCurrentMediaDetail(
      artwork: publicArtworkTestArtwork,
      publicMediaAllowed: false,
    );
  }

  @override
  Future<Artwork> getArtwork(String artworkId) async =>
      publicArtworkTestArtwork;

  @override
  Future<int?> recordArtworkView(String artworkId) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class NoCollaborationApi implements CollaborationApi {
  @override
  String? getAuthToken() => null;

  @override
  Future<List<CollabMember>> listCollaborators(
    String entityType,
    String entityId,
  ) async =>
      const <CollabMember>[];

  @override
  Future<List<CollabInvite>> listMyCollabInvites() async =>
      const <CollabInvite>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class NoopSavedItemsRepository extends SavedItemsRepository {
  @override
  Future<bool> hasBackendSession() async => false;

  @override
  Future<Map<String, bool>> getSavedBatchStatus(
    Iterable<SavedItemRecord> items,
  ) async =>
      const <String, bool>{};
}

/// The providers an artwork detail screen reads, around the given artwork and
/// takeover providers. Nothing here is a network call: the artwork backend is
/// the caller's fake.
List<SingleChildWidget> publicArtworkProviders({
  required ArtworkProvider artworkProvider,
  required PublicEntityTakeoverProvider takeover,
}) =>
    [
      ChangeNotifierProvider.value(value: artworkProvider),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => WalletProvider(deferInit: true)),
      ChangeNotifierProvider(create: (_) => TaskProvider()),
      ChangeNotifierProvider(
        create: (_) => SavedItemsProvider(
          repository: NoopSavedItemsRepository(),
        ),
      ),
      ChangeNotifierProvider(
        create: (_) => CollabProvider(api: NoCollaborationApi()),
      ),
      ChangeNotifierProvider(create: (_) => AttendanceProvider()),
      ChangeNotifierProvider.value(value: takeover),
    ];

/// Renders an artwork screen as a public entry for [publicArtworkTestId] and
/// returns the takeover provider it signals. [screen] builds the screen for
/// the artwork id. [cached] puts the artwork in the local cache first, so the
/// screen refreshes it instead of fetching it.
Future<PublicEntityTakeoverProvider> pumpPublicArtworkEntry(
  WidgetTester tester, {
  required Widget Function(String artworkId) screen,
  required Object error,
  Size size = const Size(390, 844),
  bool cached = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final artworkProvider =
      ArtworkProvider(backendApi: FailingArtworkBackendApi(error));
  if (cached) artworkProvider.addOrUpdateArtwork(publicArtworkTestArtwork);
  final takeover = PublicEntityTakeoverProvider()
    ..seed(
      initialUri: Uri.parse('/en/artworks/$publicArtworkTestId'),
      target: ShareDeepLinkTarget(
        type: ShareEntityType.artwork,
        id: publicArtworkTestId,
        localeCode: 'en',
      ),
    );

  await tester.pumpWidget(
    MultiProvider(
      providers: publicArtworkProviders(
        artworkProvider: artworkProvider,
        takeover: takeover,
      ),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: screen(publicArtworkTestId),
      ),
    ),
  );
  // The screen's load runs after the first frame. Its entrance animations never
  // settle, so pump a fixed number of frames instead of pumpAndSettle.
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return takeover;
}

/// Renders a public artwork entry whose read is still in flight when the account changes. The provider discards that
/// read and returns null with no error, so the screen must report a failed load, not a missing artwork.
Future<PublicEntityTakeoverProvider>
    pumpPublicArtworkEntryAccountChangedDuringRead(
  WidgetTester tester, {
  required Widget Function(String artworkId) screen,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final backend = HeldArtworkBackendApi();
  final artworkProvider = ArtworkProvider(backendApi: backend);
  final takeover = PublicEntityTakeoverProvider()
    ..seed(
      initialUri: Uri.parse('/en/artworks/$publicArtworkTestId'),
      target: ShareDeepLinkTarget(
        type: ShareEntityType.artwork,
        id: publicArtworkTestId,
        localeCode: 'en',
      ),
    );

  await tester.pumpWidget(
    MultiProvider(
      providers: publicArtworkProviders(
        artworkProvider: artworkProvider,
        takeover: takeover,
      ),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: screen(publicArtworkTestId),
      ),
    ),
  );
  for (var i = 0; i < 20 && !backend.started.isCompleted; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(backend.started.isCompleted, isTrue,
      reason: 'the screen starts the artwork read on its first frames');

  // The account changes while the read is in flight, then the read returns.
  artworkProvider.clearAccountScopedState();
  backend.release.complete();
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return takeover;
}
