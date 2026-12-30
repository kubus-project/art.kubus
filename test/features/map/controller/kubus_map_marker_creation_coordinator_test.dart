import 'dart:async';
import 'dart:typed_data';

import 'package:art_kubus/features/map/controller/kubus_map_marker_creation_coordinator.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/map_marker_subject.dart';
import 'package:art_kubus/widgets/map_marker_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  const messages = KubusMapMarkerCreationMessages(
    createFailed: 'create failed',
    walletRequired: 'wallet required',
    imageAuthorRequired: 'author required',
    imageLicenseRequired: 'license required',
  );
  const snappedPosition = LatLng(46.0569, 14.5058);
  final createdAt = DateTime.utc(2026, 7, 29);

  Artwork artwork() => Artwork(
        id: 'artwork-1',
        walletAddress: 'wallet-1',
        title: 'Street art',
        artist: 'Artist',
        description: 'Description',
        imageUrl: 'https://cdn.example/cover.jpg',
        position: snappedPosition,
        rewards: 0,
        createdAt: createdAt,
      );

  ArtMarker marker() => ArtMarker(
        id: 'marker-1',
        name: 'Street art',
        description: 'Description',
        position: snappedPosition,
        type: ArtMarkerType.streetArt,
        artworkId: 'artwork-1',
        createdAt: createdAt,
        createdBy: 'wallet-1',
      );

  MapMarkerFormResult form({
    String? imageAuthor = 'Photographer',
    String? imageLicense = 'CC BY 4.0',
    String? artistName,
    bool authoredBySelf = false,
  }) {
    return MapMarkerFormResult(
      title: 'Street art',
      description: 'Description',
      category: 'graffiti',
      markerType: ArtMarkerType.streetArt,
      subjectType: MarkerSubjectType.streetArt,
      isPublic: true,
      isActive: false,
      requiresProximity: false,
      activationRadius: 30,
      isCommunity: false,
      coverImageBytes: Uint8List.fromList(const <int>[1, 2, 3]),
      coverImageFileName: 'cover.jpg',
      coverImageFileType: 'image/jpeg',
      imageAuthor: imageAuthor,
      imageLicense: imageLicense,
      artistName: artistName,
      authoredBySelf: authoredBySelf,
    );
  }

  KubusStreetArtArtworkCreator artworkCreator(
    Artwork createdArtwork, {
    void Function(String? artistName, bool authoredBySelf)? onRequest,
  }) {
    return ({
      required String title,
      required String description,
      required String coverImageUrl,
      required String walletAddress,
      required String category,
      required LatLng position,
      required bool isPublic,
      required String? artistName,
      required String imageAuthor,
      required String imageLicense,
      required bool authoredBySelf,
    }) async {
      onRequest?.call(artistName, authoredBySelf);
      expect(coverImageUrl, 'https://cdn.example/cover.jpg');
      expect(walletAddress, 'wallet-1');
      expect(position, snappedPosition);
      expect(imageAuthor, 'Photographer');
      expect(imageLicense, 'CC BY 4.0');
      return createdArtwork;
    };
  }

  KubusStreetArtCoverUploader coverUploader() {
    return ({
      required Uint8List fileBytes,
      required String? fileName,
      required String? fileType,
      required String? walletAddress,
      required String source,
      required String debugLabel,
    }) async {
      expect(fileBytes, isNotEmpty);
      expect(source, 'map_marker_creation_coordinator');
      return 'https://cdn.example/cover.jpg';
    };
  }

  for (final leaveAfter in const <String>['cover', 'artwork', 'marker']) {
    test('another account after the $leaveAfter write stops the flow',
        () async {
      var current = true;
      final steps = <String>[];
      void done(String step) {
        steps.add(step);
        if (step == leaveAfter) current = false;
      }

      final coordinator = KubusMapMarkerCreationCoordinator(
        coverUploader: ({
          required Uint8List fileBytes,
          required String? fileName,
          required String? fileType,
          required String? walletAddress,
          required String source,
          required String debugLabel,
        }) async {
          done('cover');
          return 'https://cdn.example/cover.jpg';
        },
        artworkCreator: artworkCreator(artwork(), onRequest: (_, __) {
          done('artwork');
        }),
        artworkRollback: (
          Artwork? artwork, {
          required bool markerPersistenceAttempted,
        }) async {
          steps.add('rollback');
        },
        markerPersister: ({
          required LatLng location,
          required String title,
          required String description,
          required ArtMarkerType type,
          required String category,
          required String? artworkId,
          required Map<String, dynamic>? metadata,
          required List<String> tags,
          required bool isPublic,
          required double scale,
          required String? modelCID,
          required String? modelURL,
          required bool isActive,
          required bool requiresProximity,
          required double activationRadius,
        }) async {
          done('marker');
          return marker();
        },
      );

      final outcome = await coordinator.createMarker(
        position: const LatLng(46.0, 14.0),
        currentZoom: 16,
        form: form(),
        walletAddress: 'wallet-1',
        messages: messages,
        ingestMarker: (_) => steps.add('ingest'),
        upsertArtwork: (_) => steps.add('upsert'),
        linkExhibitionMarkers: (_, __) async {},
        linkExhibitionArtworks: (_, __) async {},
        snapToVisibleGrid: (_, __) => snappedPosition,
        isAccountCurrent: () => current,
      );

      const order = <String>['cover', 'artwork', 'marker'];
      expect(steps, order.sublist(0, order.indexOf(leaveAfter) + 1));
      expect(outcome.marker, isNull);
      expect(outcome.error, isNull);
    });
  }

  test(
    'persists street art and synchronizes shared provider callbacks',
    () async {
      final createdArtwork = artwork();
      final persistedMarker = marker();
      final ingestedMarkers = <ArtMarker>[];
      final upsertedArtworks = <Artwork>[];
      Map<String, dynamic>? persistedMetadata;

      final coordinator = KubusMapMarkerCreationCoordinator(
        coverUploader: coverUploader(),
        artworkCreator: artworkCreator(createdArtwork),
        artworkRollback: (
          Artwork? artwork, {
          required bool markerPersistenceAttempted,
        }) async {
          fail('Successful persistence must not roll back its artwork.');
        },
        markerPersister: ({
          required LatLng location,
          required String title,
          required String description,
          required ArtMarkerType type,
          required String category,
          required String? artworkId,
          required Map<String, dynamic>? metadata,
          required List<String> tags,
          required bool isPublic,
          required double scale,
          required String? modelCID,
          required String? modelURL,
          required bool isActive,
          required bool requiresProximity,
          required double activationRadius,
        }) async {
          expect(location, snappedPosition);
          expect(activationRadius, 30);
          expect(isActive, isFalse);
          expect(requiresProximity, isFalse);
          expect(artworkId, createdArtwork.id);
          persistedMetadata = metadata;
          return persistedMarker;
        },
      );

      final outcome = await coordinator.createMarker(
        position: const LatLng(46.0, 14.0),
        currentZoom: 16,
        form: form(),
        walletAddress: 'wallet-1',
        messages: messages,
        ingestMarker: ingestedMarkers.add,
        upsertArtwork: upsertedArtworks.add,
        linkExhibitionMarkers: (_, __) async {},
        linkExhibitionArtworks: (_, __) async {},
        snapToVisibleGrid: (_, __) => snappedPosition,
      );

      expect(outcome.marker, same(persistedMarker));
      expect(outcome.error, isNull);
      expect(ingestedMarkers, <ArtMarker>[persistedMarker]);
      expect(upsertedArtworks, <Artwork>[createdArtwork]);
      expect(
        persistedMetadata,
        containsPair('createdFrom', 'map_marker_creation_coordinator'),
      );
      expect(
        persistedMetadata,
        containsPair('coverImageAttribution', 'Photographer / CC BY 4.0'),
      );
    },
  );

  test(
    'does not roll back after an ambiguous marker persistence result',
    () async {
      var rollbackCalls = 0;
      final coordinator = KubusMapMarkerCreationCoordinator(
        coverUploader: coverUploader(),
        artworkCreator: artworkCreator(artwork()),
        artworkRollback: (
          Artwork? artwork, {
          required bool markerPersistenceAttempted,
        }) async {
          rollbackCalls++;
        },
        markerPersister: ({
          required LatLng location,
          required String title,
          required String description,
          required ArtMarkerType type,
          required String category,
          required String? artworkId,
          required Map<String, dynamic>? metadata,
          required List<String> tags,
          required bool isPublic,
          required double scale,
          required String? modelCID,
          required String? modelURL,
          required bool isActive,
          required bool requiresProximity,
          required double activationRadius,
        }) async {
          return null;
        },
      );

      final outcome = await coordinator.createMarker(
        position: snappedPosition,
        currentZoom: 16,
        form: form(),
        walletAddress: 'wallet-1',
        messages: messages,
        ingestMarker: (_) {},
        upsertArtwork: (_) {},
        linkExhibitionMarkers: (_, __) async {},
        linkExhibitionArtworks: (_, __) async {},
      );

      expect(outcome.succeeded, isFalse);
      expect(rollbackCalls, 0);
    },
  );

  test(
    'returns localized validation error before marker persistence',
    () async {
      var persistenceCalls = 0;
      final coordinator = KubusMapMarkerCreationCoordinator(
        coverUploader: coverUploader(),
        artworkCreator: artworkCreator(artwork()),
        markerPersister: ({
          required LatLng location,
          required String title,
          required String description,
          required ArtMarkerType type,
          required String category,
          required String? artworkId,
          required Map<String, dynamic>? metadata,
          required List<String> tags,
          required bool isPublic,
          required double scale,
          required String? modelCID,
          required String? modelURL,
          required bool isActive,
          required bool requiresProximity,
          required double activationRadius,
        }) async {
          persistenceCalls++;
          return marker();
        },
      );

      final outcome = await coordinator.createMarker(
        position: snappedPosition,
        currentZoom: 16,
        form: form(imageAuthor: ''),
        walletAddress: 'wallet-1',
        messages: messages,
        ingestMarker: (_) {},
        upsertArtwork: (_) {},
        linkExhibitionMarkers: (_, __) async {},
        linkExhibitionArtworks: (_, __) async {},
      );

      expect(outcome.marker, isNull);
      expect((outcome.error as StateError).message, 'author required');
      expect(persistenceCalls, 0);
    },
  );
  Future<KubusMapMarkerCreationOutcome> createWith({
    required MapMarkerFormResult form,
    required KubusStreetArtArtworkCreator creator,
    String? walletAddress = 'wallet-1',
  }) {
    final coordinator = KubusMapMarkerCreationCoordinator(
      coverUploader: coverUploader(),
      artworkCreator: creator,
      artworkRollback: (
        Artwork? artwork, {
        required bool markerPersistenceAttempted,
      }) async {},
      markerPersister: ({
        required LatLng location,
        required String title,
        required String description,
        required ArtMarkerType type,
        required String category,
        required String? artworkId,
        required Map<String, dynamic>? metadata,
        required List<String> tags,
        required bool isPublic,
        required double scale,
        required String? modelCID,
        required String? modelURL,
        required bool isActive,
        required bool requiresProximity,
        required double activationRadius,
      }) async =>
          marker(),
    );
    return coordinator.createMarker(
      position: snappedPosition,
      currentZoom: 16,
      form: form,
      walletAddress: walletAddress,
      messages: messages,
      ingestMarker: (_) {},
      upsertArtwork: (_) {},
      linkExhibitionMarkers: (_, __) async {},
      linkExhibitionArtworks: (_, __) async {},
      snapToVisibleGrid: (_, __) => snappedPosition,
    );
  }

  test('sending the same draft again places the work that already stands',
      () async {
    var covers = 0, works = 0, writes = 0;
    final linked = <String?>[], nonces = <String?>[];
    final places = <LatLng>[];
    var snapped = snappedPosition;
    final coordinator = KubusMapMarkerCreationCoordinator(
      coverUploader: ({
        required Uint8List fileBytes,
        required String? fileName,
        required String? fileType,
        required String? walletAddress,
        required String source,
        required String debugLabel,
      }) async {
        covers++;
        return 'https://cdn.example/cover.jpg';
      },
      artworkCreator: artworkCreator(artwork(), onRequest: (_, __) => works++),
      markerPersister: ({
        required LatLng location,
        required String title,
        required String description,
        required ArtMarkerType type,
        required String category,
        required String? artworkId,
        required Map<String, dynamic>? metadata,
        required List<String> tags,
        required bool isPublic,
        required double scale,
        required String? modelCID,
        required String? modelURL,
        required bool isActive,
        required bool requiresProximity,
        required double activationRadius,
      }) async {
        linked.add(artworkId);
        nonces.add(metadata?['clientNonce'] as String?);
        places.add(location);
        return ++writes == 1 ? null : marker();
      },
    );
    final draft = form();
    var account = 'first';
    Future<KubusMapMarkerCreationOutcome> send(MapMarkerFormResult form) {
      final sender = account;
      return coordinator.createMarker(
        position: snappedPosition,
        currentZoom: 16,
        form: form,
        walletAddress: 'wallet-1',
        messages: messages,
        ingestMarker: (_) {},
        upsertArtwork: (_) {},
        linkExhibitionMarkers: (_, __) async {},
        linkExhibitionArtworks: (_, __) async {},
        snapToVisibleGrid: (_, __) => snapped,
        isAccountCurrent: () => account == sender,
      );
    }

    expect((await send(draft)).succeeded, isFalse);
    // The map behind the form moved on; the place stays where it was sent.
    snapped = const LatLng(1, 1);
    expect((await send(draft)).succeeded, isTrue);
    expect((covers, works, writes), (1, 1, 2));
    expect(linked.toSet(), hasLength(1));
    expect(nonces.first, isNotEmpty);
    expect(nonces.toSet(), hasLength(1));
    expect(places.toSet(), {snappedPosition});
    snapped = snappedPosition;
    // Placed: the next one is a new work.
    expect((await send(draft)).succeeded, isTrue);
    expect(works, 2);
    expect(nonces.toSet(), hasLength(2));
    // A lost answer of one account is not taken up by the next.
    account = 'account-a';
    writes = 0;
    expect((await send(draft)).succeeded, isFalse);
    account = 'account-b';
    expect((await send(draft)).succeeded, isTrue);
    expect(works, 4);
    expect(nonces.toSet(), hasLength(4));
  });

  test('a late answer of one account leaves the next one its own retry',
      () async {
    final late = Completer<ArtMarker?>();
    final nonces = <String?>[];
    final coordinator = KubusMapMarkerCreationCoordinator(
      coverUploader: ({
        required Uint8List fileBytes,
        required String? fileName,
        required String? fileType,
        required String? walletAddress,
        required String source,
        required String debugLabel,
      }) async =>
          'https://cdn.example/cover.jpg',
      artworkCreator: artworkCreator(artwork()),
      markerPersister: ({
        required LatLng location,
        required String title,
        required String description,
        required ArtMarkerType type,
        required String category,
        required String? artworkId,
        required Map<String, dynamic>? metadata,
        required List<String> tags,
        required bool isPublic,
        required double scale,
        required String? modelCID,
        required String? modelURL,
        required bool isActive,
        required bool requiresProximity,
        required double activationRadius,
      }) {
        nonces.add(metadata?['clientNonce'] as String?);
        return nonces.length == 1 ? late.future : Future.value();
      },
    );
    var account = 'a';
    final draft = form();
    Future<KubusMapMarkerCreationOutcome> send() {
      final sender = account;
      return coordinator.createMarker(
        position: snappedPosition,
        currentZoom: 16,
        form: draft,
        walletAddress: 'wallet-1',
        messages: messages,
        ingestMarker: (_) {},
        upsertArtwork: (_) {},
        linkExhibitionMarkers: (_, __) async {},
        linkExhibitionArtworks: (_, __) async {},
        snapToVisibleGrid: (_, __) => snappedPosition,
        isAccountCurrent: () => account == sender,
      );
    }

    final first = send();
    await pumpEventQueue();
    account = 'b';
    expect((await send()).succeeded, isFalse);
    late.complete(marker());
    expect((await first).succeeded, isFalse);
    expect((await send()).succeeded, isFalse);
    expect(nonces, hasLength(3));
    expect(nonces[1], isNot(nonces[0]));
    expect(nonces[2], nonces[1]);
  });

  test('the creator declaration reaches the street-art artwork request',
      () async {
    String? seenArtist;
    bool? seenFlag;
    final outcome = await createWith(
      form: form(artistName: 'Damjan Stevovic', authoredBySelf: true),
      creator: artworkCreator(
        artwork(),
        onRequest: (artist, flag) {
          seenArtist = artist;
          seenFlag = flag;
        },
      ),
    );
    expect(outcome.succeeded, isTrue);
    expect(seenFlag, isTrue);
    expect(seenArtist, 'Damjan Stevovic');
  });

  test('without the declaration the request carries no authorship', () async {
    bool? seenFlag;
    final outcome = await createWith(
      form: form(artistName: 'Someone else'),
      creator: artworkCreator(
        artwork(),
        onRequest: (_, flag) => seenFlag = flag,
      ),
    );
    expect(outcome.succeeded, isTrue);
    expect(seenFlag, isFalse);
  });

  for (final refused in const <String>['none', 'marker', 'artwork']) {
    test('an exhibition link that is refused ($refused) is handed back',
        () async {
      final links = <String>[];
      Future<void> link(String kind, String exhibitionId, List<String> ids) {
        links.add('$kind $exhibitionId ${ids.single}');
        return refused == kind
            ? Future<void>.error(StateError('refused'))
            : Future<void>.value();
      }

      final coordinator = KubusMapMarkerCreationCoordinator(
        coverUploader: coverUploader(),
        artworkCreator: artworkCreator(artwork()),
        artworkRollback: (
          Artwork? artwork, {
          required bool markerPersistenceAttempted,
        }) async {
          fail('A marker that stands takes nothing back');
        },
        markerPersister: ({
          required LatLng location,
          required String title,
          required String description,
          required ArtMarkerType type,
          required String category,
          required String? artworkId,
          required Map<String, dynamic>? metadata,
          required List<String> tags,
          required bool isPublic,
          required double scale,
          required String? modelCID,
          required String? modelURL,
          required bool isActive,
          required bool requiresProximity,
          required double activationRadius,
        }) async =>
            marker(),
      );
      final ingested = <ArtMarker>[];
      final outcome = await coordinator.createMarker(
        position: const LatLng(46.0, 14.0),
        currentZoom: 16,
        form: MapMarkerFormResult(
          title: 'Opening night',
          description: 'Description',
          category: 'exhibition',
          markerType: ArtMarkerType.exhibition,
          subjectType: MarkerSubjectType.exhibition,
          subject: const MarkerSubjectOption(
            type: MarkerSubjectType.exhibition,
            id: 'exhibition-1',
            title: 'Opening night',
            subtitle: '',
          ),
          linkedArtwork: artwork(),
          isPublic: true,
          isActive: true,
          requiresProximity: false,
          activationRadius: 30,
          isCommunity: false,
        ),
        walletAddress: 'wallet-1',
        messages: messages,
        ingestMarker: ingested.add,
        upsertArtwork: (_) {},
        linkExhibitionMarkers: (id, ids) => link('marker', id, ids),
        linkExhibitionArtworks: (id, ids) => link('artwork', id, ids),
      );

      expect(outcome.succeeded, isTrue);
      expect(outcome.exhibitionLinkFailed, refused != 'none');
      expect(ingested, hasLength(1));
      expect(
        links,
        const <String>[
          'marker exhibition-1 marker-1',
          'artwork exhibition-1 artwork-1',
        ],
        reason: 'one refused link never holds the other back',
      );
    });
  }
}
