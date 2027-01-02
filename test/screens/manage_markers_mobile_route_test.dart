import 'dart:async';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/institution.dart';
import 'package:art_kubus/models/map_marker_subject.dart';
import 'package:art_kubus/models/street_art_claim.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/map_markers/manage_markers_screen.dart';
import 'package:art_kubus/screens/map_markers/marker_editor_screen.dart';
import 'package:art_kubus/screens/map_markers/marker_editor_view.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/map_marker_service.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/widgets/creator/flat/creator_frame.dart';
import 'package:art_kubus/widgets/creator/flat/creator_list_row.dart';
import 'package:art_kubus/widgets/creator/flat/unsaved_guard.dart';
import 'package:art_kubus/widgets/common/kubus_empty_state.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/map/marker_model.dart';
import 'package:art_kubus/widgets/map/panels/marker_composer.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../spatial/spatial_test_fixtures.dart' show spatialProfile;
import '../support/account_session_fixture.dart';

class _FakeMarkerApi implements MarkerBackendApi {
  int getMyCalls = 0;
  int createCalls = 0;
  Map<String, dynamic>? createPayload;
  String? authLevelAtCreate;
  String? Function()? authLevel;
  int updateCalls = 0;
  int deleteCalls = 0;
  String? updatedMarkerId;
  Map<String, dynamic>? updatePayload;
  List<ArtMarker> getMyResult = const <ArtMarker>[];
  Object? getMyError;
  Object? deleteError;
  Completer<bool>? deleteCompletion;
  Completer<ArtMarker?>? createCompletion;
  ArtMarker? createResult;

  /// The server keeps what was sent and answers with it.
  bool keepsUpdates = false;

  @override
  String? getAuthToken() => 'token';

  @override
  Future<List<ArtMarker>> getMyArtMarkers() async {
    getMyCalls += 1;
    final error = getMyError;
    if (error != null) throw error;
    return getMyResult;
  }

  @override
  Future<ArtMarker?> createArtMarkerRecord(Map<String, dynamic> payload) async {
    createCalls += 1;
    createPayload = Map<String, dynamic>.from(payload);
    authLevelAtCreate = authLevel?.call();
    return createCompletion?.future ?? createResult;
  }

  @override
  Future<ArtMarker?> updateArtMarkerRecord(
    String markerId,
    Map<String, dynamic> updates,
  ) async {
    updateCalls += 1;
    updatedMarkerId = markerId;
    updatePayload = updates;
    if (!keepsUpdates) return null;
    final kept =
        ArtMarker.fromMap(<String, dynamic>{...updates, 'id': markerId});
    getMyResult = <ArtMarker>[
      for (final marker in getMyResult) marker.id == markerId ? kept : marker,
    ];
    return kept;
  }

  @override
  Future<bool> deleteArtMarkerRecord(String markerId) async {
    deleteCalls += 1;
    final error = deleteError;
    if (error != null) throw error;
    return deleteCompletion?.future ?? false;
  }

  @override
  Future<StreetArtClaim> submitStreetArtClaim({
    required String markerId,
    required String reason,
    String? evidenceUrl,
    String? claimantProfileName,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<List<StreetArtClaim>> getStreetArtClaims(String markerId) async {
    return const <StreetArtClaim>[];
  }

  @override
  Future<StreetArtClaim?> reviewStreetArtClaim({
    required String markerId,
    required String claimId,
    required StreetArtClaimReviewAction action,
    String? note,
  }) async {
    return null;
  }
}

ArtMarker _marker(
  String name, {
  String id = 'marker-1',
  ArtMarkerType type = ArtMarkerType.artwork,
  String category = 'General',
  String? artworkId,
  Map<String, dynamic>? metadata,
}) {
  return ArtMarker(
    id: id,
    name: name,
    description: 'Marker description',
    position: const LatLng(46.0569, 14.5058),
    type: type,
    category: category,
    artworkId: artworkId,
    metadata: metadata,
    createdAt: DateTime.utc(2025, 1, 1),
    createdBy: 'wallet_1',
  );
}

/// The picker the person closes again.
class _NothingPicked extends FilePicker {
  static int asked = 0;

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
  }) async {
    asked++;
    return null;
  }
}

class _QuietArtworkProvider extends ArtworkProvider {
  @override
  Future<void> loadArtworks({bool refresh = false}) async {}

  @override
  Future<void> loadArtworksForWallet(
    String walletAddress, {
    bool force = false,
    bool includePrivateForWallet = true,
  }) async {}
}

class _LateArtworkProvider extends _QuietArtworkProvider {
  _LateArtworkProvider(this.later);

  final List<Artwork> later;

  @override
  Future<void> loadArtworks({bool refresh = false}) async =>
      seedArtworksForTesting(later);
}

/// The read of the person's own works fails until [answers].
class _FailingArtworkProvider extends _QuietArtworkProvider {
  bool answers = false;

  @override
  Future<void> loadArtworks({bool refresh = false}) async {
    if (answers) seedArtworksForTesting([_artworkOption('own', 'Own work')]);
  }

  @override
  bool walletArtworksReadFailed(String? walletAddress) => !answers;
}

class _QuietExhibitionsProvider extends ExhibitionsProvider {
  final List<String> unlinked = <String>[];
  bool refusesUnlink = false;

  @override
  Future<void> initialize({bool refresh = false}) async {}

  @override
  Future<void> unlinkExhibitionMarker(
      String exhibitionId, String markerId) async {
    unlinked.add(exhibitionId);
    if (refusesUnlink) throw StateError('refused');
  }

  @override
  Future<void> linkExhibitionMarkers(
      String exhibitionId, List<String> markerIds) async {}

  @override
  Future<void> linkExhibitionArtworks(
      String exhibitionId, List<String> artworkIds) async {}
}

const _ownerWallet = '9xQeWvG816bUx9EPjHmaT23yvVM2ZWbrrpZb9PusVFin';

class _OwnerWallet extends WalletProvider {
  _OwnerWallet() : super(deferInit: true);

  int ensureCalls = 0;
  bool signs = true;
  String authLevel = 'account_linked';

  /// Holds the signature back until the test answers it.
  Completer<bool>? signature;

  @override
  String? get currentWalletAddress => _ownerWallet;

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
  }) async {
    ensureCalls += 1;
    final signed = await (signature?.future ?? Future<bool>.value(signs));
    if (signed) authLevel = 'wallet_signed';
    return signed;
  }
}

class _FixtureInstitutionProvider extends InstitutionProvider {
  _FixtureInstitutionProvider(this.fixtureInstitutions);

  final List<Institution> fixtureInstitutions;

  @override
  List<Institution> get institutions => fixtureInstitutions;

  @override
  Future<void> refreshData() async {}
}

Widget _pageTestProviders(
  Widget page, {
  InstitutionProvider? institutionProvider,
  ArtworkProvider? artworkProvider,
  ExhibitionsProvider? exhibitionsProvider,
  WalletProvider? walletProvider,
}) =>
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ProfileProvider>(
          create: (_) => ProfileProvider(),
        ),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider(),
        ),
        ChangeNotifierProvider<CollabProvider>(
          create: (_) => CollabProvider(),
        ),
        if (artworkProvider == null)
          ChangeNotifierProvider<ArtworkProvider>(
            create: (_) => ArtworkProvider(),
          )
        else
          ChangeNotifierProvider<ArtworkProvider>.value(value: artworkProvider),
        ChangeNotifierProvider<WalletProvider>(
          create: (_) => walletProvider ?? WalletProvider(),
        ),
        if (exhibitionsProvider == null)
          ChangeNotifierProvider<ExhibitionsProvider>(
            create: (_) => ExhibitionsProvider(),
          )
        else
          ChangeNotifierProvider<ExhibitionsProvider>.value(
            value: exhibitionsProvider,
          ),
        if (institutionProvider == null)
          ChangeNotifierProvider<InstitutionProvider>(
            create: (_) => _FixtureInstitutionProvider(const <Institution>[]),
          )
        else
          ChangeNotifierProvider<InstitutionProvider>.value(
            value: institutionProvider,
          ),
      ],
      child: page,
    );

String _subjectChoiceLabel(AppLocalizations l10n, MarkerSubjectType type) =>
    type == MarkerSubjectType.group || type == MarkerSubjectType.misc
        ? l10n.mapMarkerGroupOther
        : markerSubjectLabel(l10n, type);

Institution _institutionOption() => Institution(
      id: 'institution-option',
      name: 'Gallery option',
      description: 'Public institution option.',
      type: 'gallery',
      address: 'Ljubljana',
      latitude: 46.0569,
      longitude: 14.5058,
      contactEmail: '',
      website: '',
      stats: InstitutionStats(
        totalVisitors: 0,
        activeEvents: 0,
        artworkViews: 0,
        revenue: 0,
        visitorGrowth: 0,
        revenueGrowth: 0,
      ),
      createdAt: DateTime.utc(2025, 1, 1),
    );

Artwork _artworkOption(String id, String title) => Artwork(
      id: id,
      title: title,
      artist: 'Test artist',
      description: 'Existing public work.',
      position: const LatLng(46.0569, 14.5058),
      rewards: 0,
      createdAt: DateTime.utc(2025, 1, 1),
      metadata: const <String, dynamic>{'walletAddress': _ownerWallet},
    );

/// The tiles that say what the marker is; the layer choices below them carry
/// some of the same words.
Iterable<KubusPressable> _kindChoices(WidgetTester tester) =>
    tester.widgetList<KubusPressable>(find.descendant(
      of: find.byKey(const Key('marker_kind_grid')),
      matching: find.byType(KubusPressable),
    ));

/// As in the app: another account's sign-in is announced at once, and the
/// wiring in main.dart starts that account's read.
void _announceAccount(MarkerManagementProvider provider) {
  AccountIdentity.notifyListenersChanged();
  unawaited(provider.initialize());
}

void main() {
  // The drawings are decoded in real time, before any test clock.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await MarkerModelSheet.load(false);
  });

  testWidgets(
    'existing marker kind follows stored subject type, then marker type',
    (tester) async {
      final provider = MarkerManagementProvider(
        api: _FakeMarkerApi(),
        mapMarkerService: MapMarkerService(),
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<MarkerManagementProvider>.value(
          value: provider,
          child: _pageTestProviders(MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SizedBox.shrink(),
          )),
        ),
      );
      final localized = AppLocalizations.of(
        tester.element(find.byType(Navigator).first),
      )!;
      final cases = <(ArtMarkerType?, MarkerSubjectType)>[
        (null, MarkerSubjectType.artwork),
        (ArtMarkerType.artwork, MarkerSubjectType.artwork),
        (ArtMarkerType.streetArt, MarkerSubjectType.streetArt),
        (ArtMarkerType.institution, MarkerSubjectType.institution),
        (ArtMarkerType.event, MarkerSubjectType.event),
        (ArtMarkerType.exhibition, MarkerSubjectType.exhibition),
        (ArtMarkerType.residency, MarkerSubjectType.group),
        (ArtMarkerType.drop, MarkerSubjectType.misc),
        (ArtMarkerType.experience, MarkerSubjectType.misc),
        (ArtMarkerType.other, MarkerSubjectType.misc),
      ];

      for (final (markerType, subjectType) in cases) {
        await tester.pumpWidget(
          ChangeNotifierProvider<MarkerManagementProvider>.value(
            value: provider,
            child: _pageTestProviders(MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: MarkerEditorScreen(
                key: ValueKey<String>('kind-${markerType?.name}'),
                marker: markerType == null
                    ? null
                    : _marker('Kind fallback', type: markerType),
                isNew: false,
              ),
            )),
          ),
        );
        await tester.pumpAndSettle();

        final label = _subjectChoiceLabel(localized, subjectType);
        final matchingChoices = _kindChoices(tester)
            .where((choice) => choice.label == label)
            .toList();
        expect(matchingChoices, hasLength(1),
            reason: markerType?.name ?? 'none');
        expect(matchingChoices.single.selected, isTrue,
            reason: markerType?.name ?? 'none');
      }

      await tester.pumpWidget(
        ChangeNotifierProvider<MarkerManagementProvider>.value(
          value: provider,
          child: _pageTestProviders(MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MarkerEditorScreen(
              marker: _marker(
                'Stored subject kind wins',
                type: ArtMarkerType.institution,
                metadata: const <String, dynamic>{'subjectType': 'event'},
              ),
              isNew: false,
            ),
          )),
        ),
      );
      await tester.pumpAndSettle();
      final storedTypeChoices = _kindChoices(tester)
          .where((choice) => choice.label == localized.mapMarkerLayerEvent)
          .toList();
      expect(storedTypeChoices, hasLength(1));
      expect(storedTypeChoices.single.selected, isTrue);
    },
  );

  testWidgets(
    'an existing unlinked marker stays unlinked and saves its own fields',
    (tester) async {
      final api = _FakeMarkerApi();
      final provider = MarkerManagementProvider(
        api: api,
        mapMarkerService: MapMarkerService(),
      );
      final institutions = _FixtureInstitutionProvider(<Institution>[
        _institutionOption(),
      ]);
      final artworkProvider = _QuietArtworkProvider();
      final exhibitionsProvider = _QuietExhibitionsProvider();
      addTearDown(institutions.dispose);
      addTearDown(artworkProvider.dispose);
      addTearDown(exhibitionsProvider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<MarkerManagementProvider>.value(
          value: provider,
          child: _pageTestProviders(
            MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: MarkerEditorScreen(
                marker: _marker(
                  'Unlinked institution marker',
                  id: 'institution-unlinked',
                  type: ArtMarkerType.institution,
                  artworkId: 'original-artwork-id',
                  metadata: const <String, dynamic>{
                    'markerVariant': 'institution-2',
                  },
                ),
                isNew: false,
              ),
            ),
            institutionProvider: institutions,
            artworkProvider: artworkProvider,
            exhibitionsProvider: exhibitionsProvider,
            walletProvider: _OwnerWallet(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(Navigator).first),
      )!;

      final institutionChoice = _kindChoices(tester)
          .singleWhere((choice) => choice.label == l10n.mapFilterInstitution);
      expect(institutionChoice.selected, isTrue);
      expect(find.text('Gallery option'), findsNothing);
      // There is something to link, and it is not chosen for the person.
      expect(find.text(l10n.manageMarkersNotLinked), findsOneWidget);

      await tester.ensureVisible(find.text(l10n.manageMarkersSaveButton));
      await tester.pump();
      await tester.tap(find.text(l10n.manageMarkersSaveButton));
      await tester.pumpAndSettle();

      expect(api.updateCalls, 1);
      expect(api.updatedMarkerId, 'institution-unlinked');
      expect(api.updatePayload!['type'], 'geolocation');
      expect(api.updatePayload!['markerType'], 'institution');
      expect(api.updatePayload!['artworkId'], 'original-artwork-id');
      final metadata = api.updatePayload!['metadata'] as Map<String, dynamic>;
      expect(metadata.containsKey('subjectType'), isFalse);
      expect(metadata.containsKey('subjectId'), isFalse);
      expect(metadata['markerVariant'], 'institution-2');
    },
  );

  testWidgets(
    'saving untouched markers preserves kind, subject, artwork and drawing',
    (tester) async {
      final cases = <(ArtMarkerType, MarkerSubjectType)>[
        (ArtMarkerType.artwork, MarkerSubjectType.artwork),
        (ArtMarkerType.streetArt, MarkerSubjectType.streetArt),
        (ArtMarkerType.institution, MarkerSubjectType.institution),
        (ArtMarkerType.event, MarkerSubjectType.event),
        (ArtMarkerType.exhibition, MarkerSubjectType.exhibition),
        (ArtMarkerType.residency, MarkerSubjectType.group),
        (ArtMarkerType.drop, MarkerSubjectType.misc),
        (ArtMarkerType.experience, MarkerSubjectType.misc),
        (ArtMarkerType.other, MarkerSubjectType.misc),
      ];

      for (final (markerType, subjectType) in cases) {
        final api = _FakeMarkerApi();
        final provider = MarkerManagementProvider(
          api: api,
          mapMarkerService: MapMarkerService(),
        );
        final artworkProvider = _QuietArtworkProvider();
        final exhibitionsProvider = _QuietExhibitionsProvider();
        addTearDown(artworkProvider.dispose);
        addTearDown(exhibitionsProvider.dispose);
        final markerId = 'unchanged-${markerType.name}';
        final subjectId = 'subject-${markerType.name}';
        final artworkId = 'artwork-${markerType.name}';
        final metadata = <String, dynamic>{
          'subjectType': subjectType.name,
          'subjectId': subjectId,
          'subjectTitle': 'Existing subject',
          if (markerType == ArtMarkerType.institution)
            'markerVariant': 'institution-2',
          if (markerType == ArtMarkerType.artwork)
            'markerVariant': 'painting-2',
          if (markerType == ArtMarkerType.streetArt) ...{
            'coverImageUrl': 'unsupported-marker-cover://stored',
            'imageAuthor': 'Existing author',
            'imageLicense': 'CC BY 4.0',
          },
        };

        await tester.pumpWidget(
          ChangeNotifierProvider<MarkerManagementProvider>.value(
            value: provider,
            child: _pageTestProviders(
              MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: MarkerEditorScreen(
                  marker: _marker(
                    'Unchanged ${markerType.name}',
                    id: markerId,
                    type: markerType,
                    category: markerType == ArtMarkerType.artwork
                        ? 'Painting'
                        : 'General',
                    artworkId: artworkId,
                    metadata: metadata,
                  ),
                  isNew: false,
                ),
              ),
              artworkProvider: artworkProvider,
              exhibitionsProvider: exhibitionsProvider,
              walletProvider: _OwnerWallet(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final l10n = AppLocalizations.of(
          tester.element(find.byType(Navigator).first),
        )!;
        await tester.ensureVisible(find.text(l10n.manageMarkersSaveButton));
        await tester.pump();
        await tester.tap(find.text(l10n.manageMarkersSaveButton));
        await tester.pumpAndSettle();

        expect(api.updateCalls, 1, reason: markerType.name);
        expect(api.updatePayload!['type'], 'geolocation',
            reason: markerType.name);
        expect(api.updatePayload!['markerType'], markerType.name,
            reason: markerType.name);
        expect(api.updatePayload!['artworkId'], artworkId,
            reason: markerType.name);
        final savedMetadata =
            api.updatePayload!['metadata'] as Map<String, dynamic>;
        expect(savedMetadata['subjectType'], subjectType.name,
            reason: markerType.name);
        expect(savedMetadata['subjectId'], subjectId, reason: markerType.name);
        if (markerType == ArtMarkerType.institution) {
          expect(savedMetadata['markerVariant'], 'institution-2');
        } else if (markerType == ArtMarkerType.artwork) {
          expect(savedMetadata['markerVariant'], 'painting-2');
        }
        await tester.pumpWidget(const SizedBox.shrink());
        provider.dispose();
      }
    },
  );

  Future<(_FakeMarkerApi, _QuietExhibitionsProvider, AppLocalizations)>
      openEditor(WidgetTester tester, ArtMarker marker,
          {_OwnerWallet? wallet}) async {
    final api = _FakeMarkerApi()
      ..getMyResult = <ArtMarker>[marker]
      ..keepsUpdates = true;
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    // A marker is deleted from the list it stands in.
    await provider.refresh(force: true);
    final artworks = _QuietArtworkProvider();
    final exhibitions = _QuietExhibitionsProvider();
    addTearDown(artworks.dispose);
    addTearDown(exhibitions.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            // The view itself, so that a finished save closes nothing.
            home: Scaffold(
              body: MarkerEditorView(marker: marker, isNew: false),
            ),
          ),
          artworkProvider: artworks,
          exhibitionsProvider: exhibitions,
          walletProvider: wallet ?? _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(MarkerEditorView)),
    )!;
    return (api, exhibitions, l10n);
  }

  Future<void> save(WidgetTester tester, AppLocalizations l10n) async {
    await tester.ensureVisible(find.text(l10n.manageMarkersSaveButton));
    await tester.pump();
    await tester.tap(find.text(l10n.manageMarkersSaveButton));
    await tester.pumpAndSettle();
  }

  testWidgets('the editor reads both community spellings of a marker',
      (tester) async {
    for (final (metadata, community) in <(Map<String, dynamic>, bool)>[
      ({'community': 'community'}, true),
      ({'isCommunity': 'yes'}, true),
      // The first spelling decides when the two disagree.
      ({'isCommunity': false, 'community': 'community'}, false),
    ]) {
      final (api, _, l10n) = await openEditor(
        tester,
        _marker(
          'Wall',
          type: ArtMarkerType.other,
          metadata: <String, dynamic>{
            'subjectType': 'misc',
            ...metadata,
          },
        ),
      );
      await save(tester, l10n);

      final sent = api.updatePayload!['metadata'] as Map<String, dynamic>;
      expect(sent['isCommunity'], community ? true : null, reason: '$metadata');
      expect(sent['community'], community ? 'community' : null,
          reason: '$metadata');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a link to an exhibition that was not read survives a save',
      (tester) async {
    final (api, exhibitions, l10n) = await openEditor(
      tester,
      _marker(
        'Opening night',
        type: ArtMarkerType.exhibition,
        metadata: const <String, dynamic>{
          'subjectType': 'exhibition',
          'subjectId': 'exhibition-not-read',
          'exhibitionId': 'exhibition-not-read',
        },
      ),
    );
    await save(tester, l10n);

    expect(api.updateCalls, 1);
    expect(exhibitions.unlinked, isEmpty);
  });

  testWidgets('a refused unlink from an exhibition is said after the save',
      (tester) async {
    final (api, exhibitions, l10n) = await openEditor(
      tester,
      _marker(
        'Opening night',
        type: ArtMarkerType.exhibition,
        metadata: const <String, dynamic>{
          'subjectType': 'exhibition',
          'subjectId': 'exhibition-1',
          'exhibitionId': 'exhibition-1',
        },
      ),
    );
    exhibitions.refusesUnlink = true;
    final kinds = find.byKey(const Key('marker_kind_grid'));
    final other = find.descendant(
      of: kinds,
      matching: find.text(l10n.mapMarkerGroupOther),
    );
    await tester.ensureVisible(other);
    await tester.pump();
    await tester.tap(other);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.mapMarkerSubjectTypeMisc));
    await tester.pumpAndSettle();
    await save(tester, l10n);

    expect(api.updateCalls, 1);
    expect(exhibitions.unlinked, <String>['exhibition-1']);
    expect(find.text(l10n.markerEditorLinkSyncFailedWarning), findsOneWidget);
  });

  testWidgets('a standing marker is changed and deleted by a signature',
      (tester) async {
    final wallet = _OwnerWallet()..signs = false;
    final (api, _, l10n) = await openEditor(
      tester,
      _marker(
        'Gallery door',
        type: ArtMarkerType.streetArt,
        metadata: const <String, dynamic>{
          'subjectType': 'streetArt',
          'coverImageUrl': 'unsupported-marker-cover://stored',
          'imageAuthor': 'Existing author',
          'imageLicense': 'CC BY 4.0',
        },
      ),
      wallet: wallet,
    );
    final title = find.descendant(
      of: find.ancestor(
        of: find.text(l10n.commonTitle),
        matching: find.byType(CreatorTextBox),
      ),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(title, 'Renamed door');
    await tester.pump();

    await save(tester, l10n);
    expect(wallet.ensureCalls, 1);
    expect(api.updateCalls, 0, reason: 'refused: nothing goes to the server');
    expect(find.text(l10n.mapMarkerSignNotConfirmed), findsOneWidget);
    expect(
        tester.widget<TextFormField>(title).controller!.text, 'Renamed door');

    Future<void> delete() async {
      await tester.ensureVisible(
          find.widgetWithText(CreatorButton, l10n.manageMarkersDeleteButton));
      await tester.pump();
      await tester.tap(
          find.widgetWithText(CreatorButton, l10n.manageMarkersDeleteButton));
      await tester.pumpAndSettle();
      await tester.tap(
          find.widgetWithText(FilledButton, l10n.manageMarkersDeleteButton));
      await tester.pumpAndSettle();
    }

    await delete();
    expect(wallet.ensureCalls, 2);
    expect(api.deleteCalls, 0);

    wallet.signs = true;
    await delete();
    expect(wallet.ensureCalls, 3);
    expect(api.deleteCalls, 1);
    // The words about the refused signature lie over the button until they go.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await save(tester, l10n);
    expect(api.updateCalls, 1);
  });

  testWidgets('a typed place takes a comma, and NaN is no place',
      (tester) async {
    final (api, _, l10n) =
        await openEditor(tester, _marker('Door', type: ArtMarkerType.other));
    final latitude = find.descendant(
      of: find.byWidgetPredicate((widget) =>
          widget is MarkerFieldFrame &&
          widget.label == l10n.mapMarkerDialogLatitudeLabel),
      matching: find.byType(TextFormField),
    );
    await tester.ensureVisible(find.text(l10n.commonDetails));
    await tester.pump();
    await tester.tap(find.text(l10n.commonDetails));
    await tester.pumpAndSettle();
    await tester.enterText(latitude, 'NaN');
    await save(tester, l10n);
    expect(api.updateCalls, 0);
    expect(find.text(l10n.mapMarkerDialogValidLatitudeError), findsWidgets);
    await tester.enterText(latitude, '46,05');
    await save(tester, l10n);
    expect(api.updatePayload!['latitude'], 46.05);
  });

  testWidgets('an emptied street-art artist is taken off the marker',
      (tester) async {
    final (api, _, l10n) = await openEditor(
      tester,
      _marker(
        'Wall',
        type: ArtMarkerType.streetArt,
        metadata: const <String, dynamic>{
          'subjectType': 'streetArt',
          'artist_name': 'Recorded before',
          'coverImageUrl': 'unsupported-marker-cover://stored',
          'imageAuthor': 'Existing author',
          'imageLicense': 'CC BY 4.0',
        },
      ),
    );
    final field = find.widgetWithText(TextFormField, 'Recorded before');
    await tester.ensureVisible(field);
    await tester.enterText(field, '');
    await tester.pump();
    await save(tester, l10n);

    expect(api.updateCalls, 1);
    // The server lays the details over the stored ones, so the old name has to
    // be sent as nothing, not left out.
    final sent = api.updatePayload!['metadata'] as Map<String, dynamic>;
    expect(sent.containsKey('artist_name'), isTrue);
    expect(sent['artist_name'], isNull);
    expect(sent['artistName'], isNull);
  });

  testWidgets('an artist kept one level down is taken off as well',
      (tester) async {
    final (api, _, l10n) = await openEditor(
      tester,
      _marker(
        'Wall',
        type: ArtMarkerType.streetArt,
        metadata: const <String, dynamic>{
          'subjectType': 'streetArt',
          'metadata': <String, dynamic>{
            'artistName': 'Nested before',
            'source': 'import',
          },
          'coverImageUrl': 'unsupported-marker-cover://stored',
          'imageAuthor': 'Existing author',
          'imageLicense': 'CC BY 4.0',
        },
      ),
    );
    final field = find.widgetWithText(TextFormField, 'Nested before');
    await tester.ensureVisible(field);
    await tester.enterText(field, '');
    await tester.pump();
    await save(tester, l10n);

    expect(api.updateCalls, 1);
    final sent = api.updatePayload!['metadata'] as Map<String, dynamic>;
    expect(sent['metadata'], <String, dynamic>{'source': 'import'});
  });

  test('the app itself starts the list when the account or wallet changes', () {
    // The tests below stand in for this wiring with [_announceAccount].
    final main = File('lib/main.dart').readAsStringSync();
    final start =
        main.indexOf('create: (context) => MarkerManagementProvider()');
    expect(start, greaterThan(0));
    final wiring =
        main.substring(start, main.indexOf('return provider;', start));
    expect(wiring, contains('unawaited(provider.initialize())'));
  });

  testWidgets('an unlinked marker of a new kind needs a record',
      (tester) async {
    final (api, _, l10n) = await openEditor(
      tester,
      _marker('Bench', type: ArtMarkerType.other),
    );
    final kind = find.text(l10n.mapFilterInstitution).first;
    await tester.ensureVisible(kind);
    await tester.pump();
    await tester.tap(kind);
    await tester.pumpAndSettle();
    await save(tester, l10n);

    expect(api.updateCalls, 0);
    expect(find.text(l10n.mapMarkerDialogSelectSubjectToast), findsOneWidget);
  });

  testWidgets('a new marker starts with the first work that arrives late',
      (tester) async {
    final provider = MarkerManagementProvider(
      api: _FakeMarkerApi(),
      mapMarkerService: MapMarkerService(),
    );
    final artworkProvider = _LateArtworkProvider(<Artwork>[
      _artworkOption('first-work', 'First work'),
    ]);
    addTearDown(artworkProvider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MarkerEditorScreen(marker: null, isNew: true),
          ),
          artworkProvider: artworkProvider,
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final picker = tester.widget<CreatorPickBox<MarkerSubjectOption>>(
      find.byType(CreatorPickBox<MarkerSubjectOption>),
    );
    expect(picker.value?.id, 'first-work');
    expect(find.widgetWithText(TextFormField, 'First work'), findsOneWidget);
    expect(
      tester
          .widget<CreatorUnsavedGuard>(find.byType(CreatorUnsavedGuard))
          .dirty,
      isFalse,
    );
  });

  for (final back in [true, false]) {
    testWidgets(
        back
            ? 'Back leaves a new marker that still waits for the signature'
            : 'a refused signature closes the new marker and says why',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final wallet = _OwnerWallet()..signature = Completer<bool>();
      final provider = MarkerManagementProvider(
        api: _FakeMarkerApi(),
        mapMarkerService: MapMarkerService(),
      );
      await provider.refresh(force: true);
      await tester.pumpWidget(
        ChangeNotifierProvider<MarkerManagementProvider>.value(
          value: provider,
          child: _pageTestProviders(
            const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: ManageMarkersScreen(),
            ),
            artworkProvider: _QuietArtworkProvider(),
            exhibitionsProvider: _QuietExhibitionsProvider(),
            walletProvider: wallet,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l10n =
          AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
      await tester.tap(find.text(l10n.manageMarkersNewButton));
      // The loading tiles never settle.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(InlineLoading), findsOneWidget);
      expect(
        tester.widget<CreatorFrame>(find.byType(CreatorFrame)).title,
        l10n.manageMarkersNewButton,
      );
      expect(find.byKey(const Key('page_back')), findsOneWidget);
      expect(find.byType(CreatorPickBox<MarkerSubjectOption>), findsNothing);

      if (back) {
        await tester.tap(find.byKey(const Key('page_back')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }
      wallet.signature!.complete(false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(MarkerEditorScreen), findsNothing);
      expect(find.byType(ManageMarkersScreen), findsOneWidget);
      expect(
        find.text(l10n.mapMarkerSignNotConfirmed),
        back ? findsNothing : findsOneWidget,
      );
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });
  }

  testWidgets('another account closes the editor and gets nothing of its save',
      (tester) async {
    AccountSessionFixture.start(accountId: 'marker-owner');
    addTearDown(AccountSessionFixture.end);
    final api = _FakeMarkerApi()
      ..getMyResult = <ArtMarker>[_marker('Owner marker')]
      ..createCompletion = Completer<ArtMarker?>();
    final wallet = _OwnerWallet();
    api.authLevel = () => wallet.authLevel;
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    await provider.refresh(force: true);
    final artworkProvider = _QuietArtworkProvider()
      ..seedArtworksForTesting(<Artwork>[
        _artworkOption('first-work', 'First work'),
      ]);
    addTearDown(artworkProvider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ManageMarkersScreen(),
          ),
          artworkProvider: artworkProvider,
          walletProvider: wallet,
        ),
      ),
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
    await tester.tap(find.text(l10n.manageMarkersNewButton));
    await tester.pumpAndSettle();
    expect(find.byType(MarkerEditorScreen), findsOneWidget);
    expect(wallet.ensureCalls, 1);
    await tester.ensureVisible(find.text(l10n.mapMarkerAdd));
    await tester.pump();
    await tester.tap(find.text(l10n.mapMarkerAdd));
    await tester.pump();
    expect(api.createCalls, 1);
    expect(wallet.ensureCalls, 2);
    expect(api.authLevelAtCreate, 'wallet_signed');

    api.getMyResult = const <ArtMarker>[];
    AccountSessionFixture.start(accountId: 'another-account');
    _announceAccount(provider);
    await tester.pump();
    await tester.pump();
    expect(find.byType(MarkerEditorScreen), findsNothing);
    api.createCompletion!.complete(_marker('Saved too late'));
    await tester.pumpAndSettle();

    expect(find.byType(ManageMarkersScreen), findsOneWidget);
    // The page stands on: it has read the new account's own, empty list.
    expect(find.byType(KubusEmptyState), findsOneWidget);
    expect(provider.markers, isEmpty);
    expect(find.text(l10n.manageMarkersCreatedToast), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final delete in [false, true]) {
    testWidgets(
        'on a phone a finished ${delete ? 'delete' : 'save'} closes the editor '
        'and changes the list', (tester) async {
      AccountSessionFixture.start(accountId: 'marker-owner');
      addTearDown(AccountSessionFixture.end);
      final api = _FakeMarkerApi()
        ..getMyResult = <ArtMarker>[
          _marker('Owner marker', artworkId: 'first-work'),
        ]
        ..keepsUpdates = true
        ..deleteCompletion = (Completer<bool>()..complete(true));
      final provider = MarkerManagementProvider(
        api: api,
        mapMarkerService: MapMarkerService(),
      );
      await provider.refresh(force: true);
      final artworkProvider = _QuietArtworkProvider()
        ..seedArtworksForTesting(<Artwork>[
          _artworkOption('first-work', 'First work'),
        ]);
      addTearDown(artworkProvider.dispose);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<MarkerManagementProvider>.value(
          value: provider,
          child: _pageTestProviders(
            const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: ManageMarkersScreen(),
            ),
            artworkProvider: artworkProvider,
            walletProvider: _OwnerWallet(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l10n =
          AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
      await tester.tap(find.text('Owner marker'));
      await tester.pumpAndSettle();
      expect(find.byType(MarkerEditorScreen), findsOneWidget);

      if (delete) {
        await tester.ensureVisible(find.text(l10n.manageMarkersDeleteButton));
        await tester.pump();
        await tester.tap(find.text(l10n.manageMarkersDeleteButton));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.manageMarkersDeleteButton).last);
      } else {
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Owner marker'),
          'Renamed marker',
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await Scrollable.ensureVisible(
          tester.element(find.text(l10n.manageMarkersSaveButton)),
          alignment: .5,
        );
        await tester.pump();
        await tester.tap(find.text(l10n.manageMarkersSaveButton));
      }
      await tester.pumpAndSettle();
      expect(api.updateCalls, delete ? 0 : 1);

      expect(find.byType(MarkerEditorScreen), findsNothing);
      expect(find.text(l10n.creatorLeaveTitle), findsNothing);
      expect(find.byType(ManageMarkersScreen), findsOneWidget);
      expect(find.text('Owner marker'), findsNothing);
      expect(
        find.text('Renamed marker'),
        delete ? findsNothing : findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('works that could not be read are not called missing',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final provider = MarkerManagementProvider(
      api: _FakeMarkerApi(),
      mapMarkerService: MapMarkerService(),
    );
    final works = _FailingArtworkProvider();
    addTearDown(works.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MarkerEditorScreen(marker: null, isNew: true),
          ),
          artworkProvider: works,
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
    final none = l10n.mapMarkerDialogNoSubjectsAvailable(
      _subjectChoiceLabel(l10n, MarkerSubjectType.artwork),
    );
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text(none), findsNothing);
    expect(
      find.byTooltip(l10n.mapMarkerDialogRefreshSubjectsTooltip),
      findsNothing,
    );

    works.answers = true;
    await tester.ensureVisible(find.text(l10n.commonRetry));
    await tester.pump();
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    expect(
      tester
          .widget<CreatorPickBox<MarkerSubjectOption>>(
            find.byType(CreatorPickBox<MarkerSubjectOption>),
          )
          .value
          ?.id,
      'own',
    );
  });

  testWidgets('works that failed beside a read place leave one way to retry',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final provider = MarkerManagementProvider(
      api: _FakeMarkerApi(),
      mapMarkerService: MapMarkerService(),
    );
    final works = _FailingArtworkProvider();
    addTearDown(works.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MarkerEditorScreen(
              marker: _marker(
                'Gallery door',
                type: ArtMarkerType.institution,
                metadata: const <String, dynamic>{'subjectType': 'institution'},
              ),
              isNew: false,
            ),
          ),
          artworkProvider: works,
          walletProvider: _OwnerWallet(),
          institutionProvider: _FixtureInstitutionProvider(<Institution>[
            _institutionOption(),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(
        find.text(l10n.mapMarkerDialogNoArEnabledArtworksHint), findsNothing);
    expect(
      find.byTooltip(l10n.mapMarkerDialogRefreshSubjectsTooltip),
      findsNothing,
    );
  });

  testWidgets('a linked 3D work that is not read here keeps its stored name',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _FakeMarkerApi()..keepsUpdates = true;
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    final works = _QuietArtworkProvider();
    addTearDown(works.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MarkerEditorScreen(
              marker: _marker(
                'Gallery door',
                type: ArtMarkerType.institution,
                artworkId: 'model-work',
                metadata: const <String, dynamic>{
                  'subjectType': 'institution',
                  'linkedArtworkId': 'model-work',
                  'linkedArtworkTitle': 'Work with a model',
                },
              ),
              isNew: false,
            ),
          ),
          artworkProvider: works,
          walletProvider: _OwnerWallet(),
          institutionProvider: _FixtureInstitutionProvider(<Institution>[
            _institutionOption(),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
    bool dirty() => tester
        .widget<CreatorUnsavedGuard>(find.byType(CreatorUnsavedGuard))
        .dirty;
    expect(find.text('Work with a model'), findsOneWidget);
    expect(
      find.text(l10n.mapMarkerDialogNoArEnabledArtworksHint),
      findsNothing,
    );
    expect(dirty(), isFalse);

    final clear = find.text(l10n.manageMarkersClearSelectionTooltip);
    await tester.ensureVisible(clear);
    await tester.pump();
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(find.text('Work with a model'), findsNothing);
    expect(dirty(), isTrue);
  });

  testWidgets('another account starts with an empty search', (tester) async {
    AccountSessionFixture.start(accountId: 'marker-owner');
    addTearDown(AccountSessionFixture.end);
    final api = _FakeMarkerApi()
      ..getMyResult = <ArtMarker>[_marker('Owner marker')];
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    await provider.refresh(force: true);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ManageMarkersScreen(),
          ),
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'owner');
    await tester.pumpAndSettle();
    expect(find.text('Owner marker'), findsOneWidget);

    api.getMyResult = <ArtMarker>[_marker('Second person', id: 'second')];
    AccountSessionFixture.start(accountId: 'another-account');
    _announceAccount(provider);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      isEmpty,
    );
    expect(find.text('Second person'), findsOneWidget);
    expect(find.text('Owner marker'), findsNothing);
  });

  testWidgets('another account closes the open kind sheet with the editor',
      (tester) async {
    AccountSessionFixture.start(accountId: 'marker-owner');
    addTearDown(AccountSessionFixture.end);
    final api = _FakeMarkerApi()
      ..getMyResult = <ArtMarker>[_marker('Owner marker')];
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    await provider.refresh(force: true);
    final artworkProvider = _QuietArtworkProvider()
      ..seedArtworksForTesting(<Artwork>[
        _artworkOption('first-work', 'First work'),
      ]);
    addTearDown(artworkProvider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ManageMarkersScreen(),
          ),
          artworkProvider: artworkProvider,
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
    final profile = tester
        .element(find.byType(ManageMarkersScreen))
        .read<ProfileProvider>()
      ..setCurrentUser(spatialProfile('marker-owner', 'owner-wallet'));
    await tester.pump();
    await tester.tap(find.text(l10n.manageMarkersNewButton));
    await tester.pumpAndSettle();
    expect(find.byType(MarkerEditorScreen), findsOneWidget);
    await tester.ensureVisible(find.text(l10n.mapMarkerGroupOther));
    await tester.pump();
    await tester.tap(find.text(l10n.mapMarkerGroupOther));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);

    api.getMyResult = const <ArtMarker>[];
    AccountSessionFixture.start(accountId: 'another-account');
    _announceAccount(provider);
    profile.setCurrentUser(spatialProfile('another-account', 'other-wallet'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(MarkerEditorScreen), findsNothing);
    expect(find.byType(ManageMarkersScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final saved in const <Map<String, dynamic>>[
    {'subjectTitle': 'Second work, as saved'},
    {'subject_title': 'Second work, as saved'},
    {
      'metadata': {'subjectTitle': 'Second work, as saved'}
    },
  ]) {
    testWidgets(
        'a linked marker shows its record and is not a changed page '
        '(${saved.keys.single})', (tester) async {
      final provider = MarkerManagementProvider(
        api: _FakeMarkerApi(),
        mapMarkerService: MapMarkerService(),
      );
      final artworkProvider = _QuietArtworkProvider();
      addTearDown(artworkProvider.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<MarkerManagementProvider>.value(
          value: provider,
          child: _pageTestProviders(
            MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: MarkerEditorScreen(
                marker: _marker(
                  'Linked marker',
                  artworkId: 'second-work',
                  metadata: <String, dynamic>{
                    'subjectType': 'artwork',
                    'subjectId': 'second-work',
                    ...saved,
                  },
                ),
                isNew: false,
              ),
            ),
            artworkProvider: artworkProvider,
            walletProvider: _OwnerWallet(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Its record is not among the works read here: the saved name stands.
      expect(find.text('Second work, as saved'), findsOneWidget);

      artworkProvider.seedArtworksForTesting(<Artwork>[
        _artworkOption('first-work', 'First work'),
        _artworkOption('second-work', 'Second work'),
      ]);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(Navigator).first),
      )!;
      final refresh = find.bySemanticsLabel(
        l10n.mapMarkerDialogRefreshSubjectsTooltip,
      );
      await tester.ensureVisible(refresh.first);
      await tester.pump();
      await tester.tap(refresh.first);
      await tester.pumpAndSettle();
      final picker = tester.widget<CreatorPickBox<MarkerSubjectOption>>(
        find.byType(CreatorPickBox<MarkerSubjectOption>),
      );
      expect(picker.value?.id, 'second-work');
      expect(
        tester
            .widget<CreatorUnsavedGuard>(find.byType(CreatorUnsavedGuard))
            .dirty,
        isFalse,
      );
    });
  }

  testWidgets('closing the picture picker without a choice says nothing',
      (tester) async {
    FilePicker.platform = _NothingPicked();
    final artworkProvider = _QuietArtworkProvider();
    addTearDown(artworkProvider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: MarkerManagementProvider(
          api: _FakeMarkerApi(),
          mapMarkerService: MapMarkerService(),
        ),
        child: _pageTestProviders(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MarkerEditorScreen(
              marker: _marker('Wall', type: ArtMarkerType.streetArt),
              isNew: false,
            ),
          ),
          artworkProvider: artworkProvider,
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(MarkerEditorScreen)))!;
    final pick = find.text(l10n.mapMarkerDialogUploadCover);
    await tester.ensureVisible(pick);
    await tester.pumpAndSettle();
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(_NothingPicked.asked, 1);
    expect(find.text(l10n.commonActionFailedToast), findsNothing);
  });

  testWidgets('a street art marker opens with its credit however it was saved',
      (tester) async {
    final artworkProvider = _QuietArtworkProvider();
    addTearDown(artworkProvider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: MarkerManagementProvider(
          api: _FakeMarkerApi(),
          mapMarkerService: MapMarkerService(),
        ),
        child: _pageTestProviders(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MarkerEditorScreen(
              marker: _marker(
                'Wall',
                type: ArtMarkerType.streetArt,
                metadata: const <String, dynamic>{
                  'subject_type': 'street_art',
                  'image_author': 'Photographer',
                  'metadata': {
                    'image_license': 'CC BY 4.0',
                    'artist_name': 'Painter',
                  },
                },
              ),
              isNew: false,
            ),
          ),
          artworkProvider: artworkProvider,
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final text in ['Photographer', 'CC BY 4.0', 'Painter']) {
      expect(find.widgetWithText(TextFormField, text), findsOneWidget,
          reason: text);
    }
    expect(
      tester
          .widget<CreatorUnsavedGuard>(find.byType(CreatorUnsavedGuard))
          .dirty,
      isFalse,
    );
  });

  testWidgets('a failed delete does not call the list unread', (tester) async {
    final api = _FakeMarkerApi()
      ..getMyResult = <ArtMarker>[_marker('Standing marker')]
      ..deleteError = StateError('refused');
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    await provider.refresh(force: true);
    final artworkProvider = _QuietArtworkProvider();
    addTearDown(artworkProvider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ManageMarkersScreen(),
          ),
          artworkProvider: artworkProvider,
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(await provider.deleteMarker('marker-1'), isFalse);
    await tester.pumpAndSettle();

    expect(provider.error, isNotNull);
    expect(find.byType(HomeMessage), findsNothing);
    expect(find.text('Standing marker'), findsWidgets);
  });

  testWidgets('a new marker selects the map board first available work',
      (tester) async {
    final provider = MarkerManagementProvider(
      api: _FakeMarkerApi(),
      mapMarkerService: MapMarkerService(),
    );
    final artworkProvider = _QuietArtworkProvider()
      ..seedArtworksForTesting(<Artwork>[
        _artworkOption('first-work', 'First work'),
        _artworkOption('second-work', 'Second work'),
      ]);
    addTearDown(artworkProvider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MarkerEditorScreen(marker: null, isNew: true),
          ),
          artworkProvider: artworkProvider,
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(Navigator).first),
    )!;
    final artworkChoice = _kindChoices(tester)
        .singleWhere((choice) => choice.label == l10n.mapMarkerLayerArtwork);
    expect(artworkChoice.selected, isTrue);
    final subjectPicker = tester
        .widgetList<CreatorPickBox<MarkerSubjectOption>>(
          find.byType(CreatorPickBox<MarkerSubjectOption>),
        )
        .single;
    expect(subjectPicker.value?.id, 'first-work');
    expect(subjectPicker.text, 'First work');
  });

  testWidgets('marker radius choices are whole and stay in numeric order',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final provider = MarkerManagementProvider(
      api: _FakeMarkerApi(),
      mapMarkerService: MapMarkerService(),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MarkerEditorScreen(marker: null, isNew: true),
          ),
          walletProvider: _OwnerWallet(),
          artworkProvider: _QuietArtworkProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(Navigator).first),
    )!;
    final labels = <String>[
      l10n.commonDistanceM(10),
      l10n.commonDistanceM(30),
      l10n.commonDistanceM(50),
      l10n.commonDistanceM(100),
    ];
    for (final label in labels) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('50.0 m'), findsNothing);
    // The choices may wrap: they are read row by row, start to end.
    final places = [
      for (final label in labels) tester.getTopLeft(find.text(label)),
    ];
    final read = [...places]..sort(
        (a, b) => a.dy == b.dy ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy));
    expect(places, orderedEquals(read));
  });

  testWidgets('unread markers are not presented as an empty list',
      (tester) async {
    final provider = MarkerManagementProvider(
      api: _FakeMarkerApi(),
      mapMarkerService: MapMarkerService(),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ManageMarkersScreen(),
        )),
      ),
    );

    final l10n =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
    expect(find.byType(KubusEmptyState), findsNothing);
    expect(find.text(l10n.manageMarkersEmptyTitle), findsNothing);
    expect(find.text(l10n.stateReadFailedTitle), findsNothing);
    expect(find.byType(InlineLoading), findsOneWidget);
    expect(find.byType(ManageMarkersScreen), findsOneWidget);
  });

  testWidgets('a failed read shows the generic failure and Retry in the list',
      (tester) async {
    final api = _FakeMarkerApi()..getMyError = StateError('private detail');
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    await provider.refresh(force: true);

    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ManageMarkersScreen(),
        )),
      ),
    );
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;

    expect(find.byType(KubusProblemLine), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.byType(KubusEmptyState), findsNothing);
    expect(find.text(l10n.manageMarkersEmptyTitle), findsNothing);
    expect(find.text(l10n.manageMarkersNewButton), findsOneWidget);
    // Retry is the one way to ask again.
    expect(find.byTooltip(l10n.manageMarkersRefreshTooltip), findsNothing);
    expect(find.text('private detail'), findsNothing);
  });

  for (final width in <double>[390, 1000, 1440]) {
    testWidgets('a successful empty read offers marker creation at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final provider = MarkerManagementProvider(
        api: _FakeMarkerApi(),
        mapMarkerService: MapMarkerService(),
      );
      await provider.refresh(force: true);

      await tester.pumpWidget(
        ChangeNotifierProvider<MarkerManagementProvider>.value(
          value: provider,
          child: _pageTestProviders(MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const ManageMarkersScreen(),
          )),
        ),
      );
      await tester.pumpAndSettle();
      final l10n =
          AppLocalizations.of(tester.element(find.byType(Navigator).first))!;

      // The empty page every other place has: one drawing, one sentence and
      // one action.
      final empty = find.byType(KubusEmptyState);
      expect(empty, findsOneWidget);
      expect(
        find.descendant(
          of: empty,
          matching: find.textContaining(l10n.manageMarkersEmptySubtitle),
        ),
        findsOneWidget,
      );
      expect(find.text(l10n.manageMarkersNewButton), findsOneWidget);
      expect(
        find.descendant(
          of: empty,
          matching: find.text(l10n.manageMarkersNewButton),
        ),
        findsOneWidget,
      );
      expect(find.text(l10n.stateReadFailedTitle), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  test('a failed delete keeps the marker in the provider list', () async {
    final api = _FakeMarkerApi()
      ..getMyResult = <ArtMarker>[_marker('Still here')];
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    await provider.refresh(force: true);

    final deleted = await provider.deleteMarker('marker-1');

    expect(deleted, isFalse);
    expect(
      provider.markers.map((marker) => marker.name),
      contains('Still here'),
    );
  });

  testWidgets('a failed delete asks first and reports failure in the editor',
      (tester) async {
    final provider = MarkerManagementProvider(
      api: _FakeMarkerApi()..getMyResult = <ArtMarker>[_marker('Still here')],
      mapMarkerService: MapMarkerService(),
    );
    await provider.refresh(force: true);

    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const ManageMarkersScreen(),
          ),
          artworkProvider: _QuietArtworkProvider(),
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;

    await tester.ensureVisible(find.text('Still here'));
    await tester.pump();
    await tester.tap(find.text('Still here'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(l10n.manageMarkersDeleteButton));
    await tester.pump();
    await tester.tap(find.text(l10n.manageMarkersDeleteButton));
    await tester.pumpAndSettle();
    expect(find.text(l10n.manageMarkersDeleteConfirmTitle), findsOneWidget);

    await tester.tap(
      find.widgetWithText(FilledButton, l10n.manageMarkersDeleteButton),
    );
    await tester.pumpAndSettle();
    final problem = find.text(l10n.manageMarkersDeleteFailed);
    expect(problem, findsOneWidget);
    // It stands right above the button it belongs to, on the screen.
    final button = tester.getRect(
      find.widgetWithText(CreatorButton, l10n.manageMarkersDeleteButton),
    );
    expect(
        button.top - tester.getRect(problem).bottom, inInclusiveRange(8, 21));
    expect(tester.getRect(problem).top, greaterThan(0));
    expect(button.bottom, lessThan(600));
    expect(
      provider.markers.map((marker) => marker.name),
      contains('Still here'),
    );
  });

  testWidgets('institution editor shows the stored marker drawing choice',
      (tester) async {
    final provider = MarkerManagementProvider(
      api: _FakeMarkerApi(),
      mapMarkerService: MapMarkerService(),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MarkerEditorScreen(
            marker: _marker(
              'Institution marker',
              type: ArtMarkerType.institution,
              metadata: const <String, dynamic>{
                'markerVariant': 'institution-2',
              },
            ),
            isNew: false,
          ),
        )),
      ),
    );
    await tester.pumpAndSettle();

    final choice = tester.widget<Semantics>(
      find.byKey(const Key('marker_variant_option_2')),
    );
    expect(choice.properties.selected, isTrue);
    expect(
      find.byKey(const Key('marker_variant_choice')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('marker_variant_drawing_2')),
      findsOneWidget,
    );
  });

  testWidgets('new marker page has Back without a Close action',
      (tester) async {
    final provider = MarkerManagementProvider(
      api: _FakeMarkerApi(),
      mapMarkerService: MapMarkerService(),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MarkerEditorScreen(marker: null, isNew: true),
          ),
          walletProvider: _OwnerWallet(),
          artworkProvider: _QuietArtworkProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('page_back')), findsOneWidget);
    expect(find.byKey(const Key('creator_close')), findsNothing);
  });

  testWidgets('a desktop delete refused late is said once in its editor',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _FakeMarkerApi()
      ..getMyResult = <ArtMarker>[_marker('Still here')]
      ..deleteCompletion = Completer<bool>();
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    await provider.refresh(force: true);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ManageMarkersScreen(),
          ),
          artworkProvider: _QuietArtworkProvider(),
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
    await tester.tap(find.text('Still here'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(l10n.manageMarkersDeleteButton));
    await tester.pump();
    await tester.tap(find.text(l10n.manageMarkersDeleteButton));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(FilledButton, l10n.manageMarkersDeleteButton),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(provider.markers, isEmpty);
    expect(find.byType(MarkerEditorView), findsOneWidget);

    api.deleteCompletion!.complete(false);
    await tester.pumpAndSettle();
    expect(provider.markers.single.name, 'Still here');
    expect(provider.markerBeingDeleted('marker-1'), isNull);
    expect(find.byType(MarkerEditorView), findsOneWidget);
    expect(find.text(l10n.manageMarkersDeleteFailed), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('another account takes the open leave question away',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AccountSessionFixture.start(accountId: 'marker-owner');
    addTearDown(AccountSessionFixture.end);
    final api = _FakeMarkerApi()
      ..getMyResult = <ArtMarker>[
        _marker('First marker'),
        _marker('Second marker', id: 'marker-2'),
      ];
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    await provider.refresh(force: true);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ManageMarkersScreen(),
        )),
      ),
    );
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
    await tester.tap(find.text('First marker'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.ancestor(
          of: find.text(l10n.commonTitle),
          matching: find.byType(CreatorTextBox),
        ),
        matching: find.byType(TextFormField),
      ),
      'Unsaved marker name',
    );
    await tester.pump();
    await tester.tap(find.text('Second marker'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.creatorLeaveTitle), findsOneWidget);

    AccountSessionFixture.start(accountId: 'another-account');
    _announceAccount(provider);
    await tester.pumpAndSettle();
    expect(find.text(l10n.creatorLeaveTitle), findsNothing);
    expect(find.byType(MarkerEditorView), findsNothing);

    // The new account's own choice is carried out as usual.
    await tester.tap(find.text('Second marker'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MarkerEditorView>(find.byType(MarkerEditorView)).marker?.id,
      'marker-2',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop marker switching asks before dropping an edit',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = _FakeMarkerApi()
      ..getMyResult = <ArtMarker>[
        _marker('First marker'),
        _marker('Second marker', id: 'marker-2'),
      ];
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    await provider.refresh(force: true);

    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ManageMarkersScreen(),
        )),
      ),
    );
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;

    await tester.tap(find.text('First marker'));
    await tester.pumpAndSettle();
    final titleBox = find.ancestor(
      of: find.text(l10n.commonTitle),
      matching: find.byType(CreatorTextBox),
    );
    final titleField = find.descendant(
      of: titleBox,
      matching: find.byType(TextFormField),
    );
    await tester.enterText(titleField, 'Unsaved marker name');
    await tester.pump();

    await tester.tap(find.text('Second marker'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.creatorLeaveTitle), findsOneWidget);
    await tester.tap(find.text(l10n.creatorKeepEditing));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MarkerEditorView>(find.byType(MarkerEditorView)).marker?.id,
      'marker-1',
    );
    expect(tester.widget<TextFormField>(titleField).controller!.text,
        'Unsaved marker name');

    await tester.tap(find.text('Second marker'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.creatorLeave));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MarkerEditorView>(find.byType(MarkerEditorView)).marker?.id,
      'marker-2',
    );
  });

  testWidgets('system and browser Back both guard a dirty marker editor',
      (tester) async {
    final provider = MarkerManagementProvider(
      api: _FakeMarkerApi(),
      mapMarkerService: MapMarkerService(),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const MarkerEditorScreen(marker: null, isNew: true),
          ),
          walletProvider: _OwnerWallet(),
          artworkProvider: _QuietArtworkProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
    final titleBox = find.ancestor(
      of: find.text(l10n.commonTitle),
      matching: find.byType(CreatorTextBox),
    );
    final titleField = find.descendant(
      of: titleBox,
      matching: find.byType(TextFormField),
    );
    await tester.enterText(titleField, 'Keep this draft');
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(l10n.creatorLeaveTitle), findsOneWidget);
    await tester.tap(find.text(l10n.creatorKeepEditing));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(titleField).controller!.text,
        'Keep this draft');

    final browserBack = CreatorUnsavedGuard.confirmLeave();
    expect(browserBack, isNotNull);
    await tester.pumpAndSettle();
    expect(find.text(l10n.creatorLeaveTitle), findsOneWidget);
    await tester.tap(find.text(l10n.creatorKeepEditing));
    await tester.pumpAndSettle();
    expect(await browserBack, isFalse);
    expect(tester.widget<TextFormField>(titleField).controller!.text,
        'Keep this draft');
  });

  testWidgets('a failed save keeps typed fields and a second press is ignored',
      (tester) async {
    final api = _FakeMarkerApi()..createCompletion = Completer<ArtMarker?>();
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MarkerManagementProvider>.value(
              value: provider),
        ],
        child: _pageTestProviders(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const MarkerEditorScreen(marker: null, isNew: true),
          ),
          walletProvider: _OwnerWallet(),
          artworkProvider: _QuietArtworkProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Navigator).first))!;

    await tester.ensureVisible(find.text(l10n.mapMarkerGroupOther));
    await tester.pump();
    await tester.tap(find.text(l10n.mapMarkerGroupOther));
    await tester.pumpAndSettle();
    final other =
        find.widgetWithText(KubusOptionRow, l10n.mapMarkerSubjectTypeMisc);
    await tester.ensureVisible(other);
    await tester.pump();
    await tester.tap(other);
    await tester.pumpAndSettle();
    final titleBox = find.ancestor(
      of: find.text(l10n.commonTitle),
      matching: find.byType(CreatorTextBox),
    );
    final descriptionBox = find.ancestor(
      of: find.text(l10n.communityArtFeedAboutButton),
      matching: find.byType(CreatorTextBox),
    );
    final titleField = find.descendant(
      of: titleBox,
      matching: find.byType(TextFormField),
    );
    final descriptionField = find.descendant(
      of: descriptionBox,
      matching: find.byType(TextFormField),
    );
    await tester.enterText(titleField, 'A saved later marker');
    await tester.enterText(
        descriptionField, 'Description stays after failure.');
    await tester.pump();

    await tester.ensureVisible(find.text(l10n.mapMarkerAdd));
    await tester.pump();
    await tester.tap(find.text(l10n.mapMarkerAdd));
    await tester.pump();
    expect(api.createCalls, 1);
    await tester.tap(find.text(l10n.mapMarkerAdd));
    await tester.pump();
    expect(api.createCalls, 1);

    api.createCompletion!.complete(null);
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(titleField).controller!.text,
        'A saved later marker');
    expect(tester.widget<TextFormField>(descriptionField).controller!.text,
        'Description stays after failure.');
  });

  testWidgets(
      'marker editor supports 390 and 1440 at 2x in both themes/locales',
      (tester) async {
    final provider = MarkerManagementProvider(
      api: _FakeMarkerApi(),
      mapMarkerService: MapMarkerService(),
    );
    final semantics = tester.ensureSemantics();
    addTearDown(tester.view.reset);

    for (final size in <Size>[const Size(390, 844), const Size(1440, 1000)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      for (final locale in <String>['en', 'sl']) {
        for (final brightness in Brightness.values) {
          await tester.pumpWidget(
            ChangeNotifierProvider<MarkerManagementProvider>.value(
              value: provider,
              child: _pageTestProviders(
                MaterialApp(
                  locale: Locale(locale),
                  theme: ThemeData(brightness: brightness),
                  localizationsDelegates:
                      AppLocalizations.localizationsDelegates,
                  supportedLocales: AppLocalizations.supportedLocales,
                  home: MediaQuery(
                    data: MediaQueryData(
                      size: size,
                      textScaler: TextScaler.linear(2),
                    ),
                    child: const MarkerEditorScreen(marker: null, isNew: true),
                  ),
                ),
                walletProvider: _OwnerWallet(),
                artworkProvider: _QuietArtworkProvider(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final l10n = AppLocalizations.of(
              tester.element(find.byType(MarkerEditorScreen)))!;
          expect(find.bySemanticsLabel(l10n.commonTitle), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    }
    tester.view.reset();
    semantics.dispose();
  });

  testWidgets(
      'own marker list supports 390 and 1440 at 2x in both themes/locales',
      (tester) async {
    final provider = MarkerManagementProvider(
      api: _FakeMarkerApi()
        ..getMyResult = <ArtMarker>[_marker('Visible marker')],
      mapMarkerService: MapMarkerService(),
    );
    await provider.refresh(force: true);
    final semantics = tester.ensureSemantics();
    addTearDown(tester.view.reset);

    for (final size in <Size>[const Size(390, 844), const Size(1440, 1000)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      for (final locale in <String>['en', 'sl']) {
        for (final brightness in Brightness.values) {
          await tester.pumpWidget(
            ChangeNotifierProvider<MarkerManagementProvider>.value(
              value: provider,
              child: _pageTestProviders(MaterialApp(
                locale: Locale(locale),
                theme: ThemeData(brightness: brightness),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(2),
                  ),
                  child: const ManageMarkersScreen(),
                ),
              )),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(CreatorListRow), findsOneWidget);
          expect(find.text('Visible marker'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    }
    tester.view.reset();
    semantics.dispose();
  });

  testWidgets(
    'mobile ManageMarkersScreen refreshes list from saved editor route result',
    (tester) async {
      final api = _FakeMarkerApi();
      final provider = MarkerManagementProvider(
        api: api,
        mapMarkerService: MapMarkerService(),
      );
      final oldMarker = _marker('Old marker');
      final savedMarker = _marker('Edited marker');
      provider.ingestMarker(oldMarker);
      api.getMyResult = <ArtMarker>[savedMarker];

      await tester.pumpWidget(
        ChangeNotifierProvider<MarkerManagementProvider>.value(
          value: provider,
          child: _pageTestProviders(MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const ManageMarkersScreen(),
          )),
        ),
      );

      expect(find.text('Old marker'), findsOneWidget);

      await tester.ensureVisible(find.text('Old marker'));
      await tester.pump();
      await tester.tap(find.text('Old marker'));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      expect(navigator.canPop(), isTrue);
      navigator.pop(savedMarker);

      await tester.pumpAndSettle();

      expect(api.getMyCalls, 1);
      expect(find.text('Edited marker'), findsOneWidget);
      expect(find.text('Old marker'), findsNothing);
      expect(find.byType(CreatorListRow), findsOneWidget);
      expect(find.byType(MarkerEditorView), findsNothing,
          reason: 'saving leads back to the list, not into the editor again');
    },
  );

  testWidgets('a new marker keeps typed text on same and changed work picks',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _FakeMarkerApi()
      ..createResult = _marker('Custom marker', artworkId: 'second-work');
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    final artworks = _QuietArtworkProvider()
      ..seedArtworksForTesting(<Artwork>[
        _artworkOption('first-work', 'First work'),
        _artworkOption('second-work', 'Second work'),
      ]);
    addTearDown(artworks.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MarkerEditorScreen(marker: null, isNew: true),
          ),
          artworkProvider: artworks,
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(MarkerEditorScreen)),
    )!;
    Finder field(String label) => find.descendant(
          of: find.ancestor(
            of: find.text(label),
            matching: find.byType(CreatorTextBox),
          ),
          matching: find.byType(TextFormField),
        );
    final title = field(l10n.commonTitle);
    final description = field(l10n.communityArtFeedAboutButton);
    await tester.enterText(title, 'Typed marker name');
    await tester.enterText(description, 'Typed marker description');
    await tester.pumpAndSettle();

    Future<void> choose(String name) async {
      final current = find.descendant(
        of: find.byType(CreatorPickBox<MarkerSubjectOption>).first,
        matching: find.byType(InkWell),
      );
      await tester.ensureVisible(current);
      await tester.pumpAndSettle();
      await tester.tap(current);
      await tester.pumpAndSettle();
      final dialog = find.byType(KubusAlertDialog);
      await tester.tap(
        find.descendant(of: dialog, matching: find.text(name)).last,
      );
      await tester.pumpAndSettle();
    }

    await choose('First work');
    expect(tester.widget<TextFormField>(title).controller!.text,
        'Typed marker name');
    expect(tester.widget<TextFormField>(description).controller!.text,
        'Typed marker description');
    await choose('Second work');
    expect(tester.widget<TextFormField>(title).controller!.text,
        'Typed marker name');
    expect(tester.widget<TextFormField>(description).controller!.text,
        'Typed marker description');
    await tester.ensureVisible(find.text(l10n.mapMarkerAdd));
    await tester.pump();
    await tester.tap(find.text(l10n.mapMarkerAdd));
    await tester.pumpAndSettle();

    expect(api.createPayload?['name'], 'Typed marker name');
    expect(api.createPayload?['description'], 'Typed marker description');
    expect(api.createPayload?['artworkId'], 'second-work');
    expect(
      (api.createPayload?['metadata'] as Map<String, dynamic>)['subjectId'],
      'second-work',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new marker follows a changed work while defaults are intact',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final provider = MarkerManagementProvider(
      api: _FakeMarkerApi(),
      mapMarkerService: MapMarkerService(),
    );
    final artworks = _QuietArtworkProvider()
      ..seedArtworksForTesting(<Artwork>[
        _artworkOption('first-work', 'First work'),
        _artworkOption('second-work', 'Second work'),
      ]);
    addTearDown(artworks.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MarkerEditorScreen(marker: null, isNew: true),
          ),
          artworkProvider: artworks,
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(MarkerEditorScreen)),
    )!;
    final picker = tester.widget<CreatorPickBox<MarkerSubjectOption>>(
      find.byType(CreatorPickBox<MarkerSubjectOption>).first,
    );
    expect(picker.text, 'First work');
    final box = find.descendant(
      of: find.byType(CreatorPickBox<MarkerSubjectOption>).first,
      matching: find.byType(InkWell),
    );
    await tester.ensureVisible(box);
    await tester.pumpAndSettle();
    await tester.tap(box);
    await tester.pumpAndSettle();
    final dialog = find.byType(KubusAlertDialog);
    await tester.tap(
      find.descendant(of: dialog, matching: find.text('Second work')).last,
    );
    await tester.pumpAndSettle();
    final subjectPicker = tester.widget<CreatorPickBox<MarkerSubjectOption>>(
      find.byType(CreatorPickBox<MarkerSubjectOption>).first,
    );
    expect(subjectPicker.text, 'Second work');
    final title = find.descendant(
      of: find.ancestor(
        of: find.text(l10n.commonTitle),
        matching: find.byType(CreatorTextBox),
      ),
      matching: find.byType(TextFormField),
    );
    expect(tester.widget<TextFormField>(title).controller!.text, 'Second work');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a resizing open editor keeps the same draft state',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _FakeMarkerApi()
      ..getMyResult = <ArtMarker>[_marker('Existing marker')];
    final provider = MarkerManagementProvider(
      api: api,
      mapMarkerService: MapMarkerService(),
    );
    await provider.refresh(force: true);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: provider,
        child: _pageTestProviders(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ManageMarkersScreen(),
          ),
          artworkProvider: _QuietArtworkProvider(),
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ManageMarkersScreen)),
    )!;
    expect(tester.takeException(), isNull, reason: 'the list at 800');
    tester.view.physicalSize = const Size(1050, 1000);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'the list at 1050');
    await tester.ensureVisible(find.text(l10n.manageMarkersNewButton));
    await tester.tap(find.text(l10n.manageMarkersNewButton));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'the new editor at 1050');
    final editor = find.byType(MarkerEditorView);
    expect(editor, findsOneWidget);
    final editorState = tester.state<State<MarkerEditorView>>(editor);
    final title = find.descendant(
      of: find.ancestor(
        of: find.text(l10n.commonTitle),
        matching: find.byType(CreatorTextBox),
      ),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(title, 'State that survives resize');
    await tester.pumpAndSettle();

    for (final width in [950.0, 850.0, 1050.0]) {
      tester.view.physicalSize = Size(width, 1000);
      final old = FlutterError.onError;
      FlutterError.onError = (d) => debugPrint('DIAG $width ${d.toString()}');
      await tester.pumpAndSettle();
      FlutterError.onError = old;
      expect(tester.state<State<MarkerEditorView>>(editor), same(editorState));
      expect(tester.widget<TextFormField>(title).controller!.text,
          'State that survives resize');
      // Down to 900 the list stays beside the editor; below, the editor stands
      // alone.
      final row =
          find.byKey(const ValueKey<String>('manage-marker-row-marker-1'));
      if (width >= 900) {
        expect(tester.getTopRight(row).dx,
            lessThanOrEqualTo(tester.getTopLeft(editor).dx),
            reason: 'columns at $width');
      } else {
        expect(row, findsNothing);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a standing marker is not filled in when its works are read',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final artworks = _QuietArtworkProvider()
      ..seedArtworksForTesting(<Artwork>[
        _artworkOption('first-work', 'First work'),
      ]);
    addTearDown(artworks.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MarkerManagementProvider>.value(
        value: MarkerManagementProvider(
          api: _FakeMarkerApi(),
          mapMarkerService: MapMarkerService(),
        ),
        child: _pageTestProviders(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MarkerEditorScreen(
              marker: _marker('Standing marker', artworkId: 'first-work')
                  .copyWith(description: ''),
              isNew: false,
            ),
          ),
          artworkProvider: artworks,
          walletProvider: _OwnerWallet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(MarkerEditorScreen)),
    )!;
    final description = find.descendant(
      of: find.ancestor(
        of: find.text(l10n.communityArtFeedAboutButton),
        matching: find.byType(CreatorTextBox),
      ),
      matching: find.byType(TextFormField),
    );
    expect(tester.widget<TextFormField>(description).controller!.text, isEmpty);
    expect(
      tester
          .widget<CreatorUnsavedGuard>(find.byType(CreatorUnsavedGuard))
          .dirty,
      isFalse,
    );
  });
}
