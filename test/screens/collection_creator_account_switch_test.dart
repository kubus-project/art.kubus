import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/collection_record.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collections_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/web3/artist/collection_creator.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import '../support/account_session_fixture.dart';

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
const _accountA = '40000000-0000-4000-8000-000000000010';
const _profileA = '10000000-0000-4000-8000-000000000010';
const _accountB = '40000000-0000-4000-8000-000000000020';
const _profileB = '10000000-0000-4000-8000-000000000020';

class _HeldCollections extends CollectionsProvider {
  final uploadStarted = Completer<void>();
  final thumbnail = Completer<String?>();
  var uploads = 0;
  var creates = 0;

  @override
  Future<String?> uploadCollectionThumbnail({
    required Uint8List bytes,
    required String fileName,
  }) {
    uploads++;
    uploadStarted.complete();
    return thumbnail.future;
  }

  @override
  Future<
      ({
        bool success,
        String? collectionId,
        CollectionRecord? record,
        bool refreshRequired,
      })> createCollection({
    required String name,
    String? description,
    bool isPublic = true,
    String? thumbnailUrl,
    String? walletAddress,
  }) async {
    creates++;
    return (
      success: true,
      collectionId: 'new-collection',
      record: null,
      refreshRequired: false,
    );
  }
}

class _CoverPicker extends FilePicker with MockPlatformInterfaceMixin {
  /// Closed without a choice.
  bool closes = false;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    dynamic onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      closes
          ? null
          : FilePickerResult([
              PlatformFile(name: 'cover.png', size: _png.length, bytes: _png),
            ]);
}

class _ArtworkApi implements ArtworkBackendApi {
  final calls = <({bool mine, String? authorProfileId})>[];
  Completer<List<Artwork>>? delayedMine;
  bool returnOwnArtwork = true;

  @override
  Future<List<Artwork>> getArtworks({
    String? category,
    bool? arEnabled,
    int page = 1,
    int limit = 20,
    String? walletAddress,
    bool includePrivateForWallet = false,
    List<String>? ids,
    bool mine = false,
    String? authorProfileId,
  }) async {
    calls.add((mine: mine, authorProfileId: authorProfileId));
    if (mine) {
      final pending = delayedMine;
      if (pending != null) return pending.future;
      if (returnOwnArtwork) return [_artwork('Private A library item')];
    }
    return const <Artwork>[];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used here');
}

Artwork _artwork(String title) => Artwork(
      id: title.toLowerCase().replaceAll(' ', '-'),
      title: title,
      artist: 'Creator',
      description: 'Private library fixture',
      position: const LatLng(46.0511, 14.5051),
      rewards: 0,
      createdAt: DateTime.utc(2026, 1, 1),
      isPublic: false,
    );

UserProfile _profile({required String accountId, required String profileId}) =>
    UserProfile(
      id: profileId,
      userId: accountId,
      walletAddress: '',
      username: 'creator',
      displayName: 'Creator',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );

Future<void> _pumpCreator(
  WidgetTester tester, {
  required ProfileProvider profile,
  required ArtworkProvider artworks,
  required CollectionsProvider collections,
  required Web3Provider web3,
}) async {
  // Desktop width: the phone's island reads providers this test leaves out.
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        ChangeNotifierProvider<ArtworkProvider>.value(value: artworks),
        ChangeNotifierProvider<CollectionsProvider>.value(value: collections),
        ChangeNotifierProvider<Web3Provider>.value(value: web3),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: const [Locale('en'), Locale('sl')],
        home: const CollectionCreator(),
      ),
    ),
  );
}

/// The checks drawn on chosen works.
Finder _chosen() => find.byKey(const ValueKey<bool>(true));

Future<void> _pumpFrames(WidgetTester tester, [int count = 4]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  // A signed-in surface has a live session behind its held profile.
  setUp(() => AccountSessionFixture.start(accountId: 'test-account'));
  tearDown(AccountSessionFixture.end);

  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
  });

  testWidgets(
      'account switch clears private library and selection; same-account refresh preserves it',
      (tester) async {
    final api = _ArtworkApi();
    final artworkProvider = ArtworkProvider(backendApi: api);
    final profileProvider = ProfileProvider();
    final collectionsProvider = CollectionsProvider();
    final web3Provider = Web3Provider();
    addTearDown(artworkProvider.dispose);
    addTearDown(profileProvider.dispose);
    addTearDown(collectionsProvider.dispose);
    addTearDown(web3Provider.dispose);

    AccountSessionFixture.start(accountId: _accountA);
    profileProvider.setCurrentUser(
      _profile(accountId: _accountA, profileId: _profileA),
    );
    await _pumpCreator(
      tester,
      profile: profileProvider,
      artworks: artworkProvider,
      collections: collectionsProvider,
      web3: web3Provider,
    );

    final localizations = AppLocalizations.of(
      tester.element(find.byType(CollectionCreator)),
    )!;
    // The library opens with the page (no button asks for it any more).
    await _pumpFrames(tester);
    expect(find.text('Private A library item'), findsOneWidget);
    expect(api.calls, contains((mine: true, authorProfileId: null)));
    expect(api.calls, contains((mine: false, authorProfileId: _profileA)));

    final tile = find.text('Private A library item');
    await tester.ensureVisible(tile);
    await tester.pump();
    await tester.tap(tile);
    await _pumpFrames(tester);
    expect(_chosen(), findsOneWidget);

    // Refreshing the token/profile with the same canonical identity keeps the
    // current selection; account identity changes are the reset boundary.
    profileProvider.setCurrentUser(
      _profile(accountId: _accountA, profileId: _profileA)
          .copyWith(displayName: 'Creator refreshed'),
    );
    await _pumpFrames(tester);
    expect(find.text('Private A library item'), findsWidgets);
    expect(_chosen(), findsOneWidget);

    // B has no works of its own; B's library loads by itself too.
    api.returnOwnArtwork = false;
    AccountSessionFixture.start(accountId: _accountB);
    profileProvider.setCurrentUser(
      _profile(accountId: _accountB, profileId: _profileB),
    );
    AccountIdentity.notifyListenersChanged();
    await _pumpFrames(tester);

    expect(find.text('Private A library item'), findsNothing);
    expect(_chosen(), findsNothing);
    expect(find.text(localizations.collectionWorksChosen(0)), findsOneWidget);
    expect(api.calls, hasLength(4));
  });

  testWidgets('late A library response cannot restore A content after switch',
      (tester) async {
    final api = _ArtworkApi()..delayedMine = Completer<List<Artwork>>();
    final artworkProvider = ArtworkProvider(backendApi: api);
    final profileProvider = ProfileProvider();
    final collectionsProvider = CollectionsProvider();
    final web3Provider = Web3Provider();
    addTearDown(artworkProvider.dispose);
    addTearDown(profileProvider.dispose);
    addTearDown(collectionsProvider.dispose);
    addTearDown(web3Provider.dispose);

    AccountSessionFixture.start(accountId: _accountA);
    profileProvider.setCurrentUser(
      _profile(accountId: _accountA, profileId: _profileA),
    );
    await _pumpCreator(
      tester,
      profile: profileProvider,
      artworks: artworkProvider,
      collections: collectionsProvider,
      web3: web3Provider,
    );

    await tester.pump();
    expect(api.calls, contains((mine: true, authorProfileId: null)));

    // Only A's read is held back.
    final held = api.delayedMine!;
    api.delayedMine = null;
    api.returnOwnArtwork = false;
    AccountSessionFixture.start(accountId: _accountB);
    profileProvider.setCurrentUser(
      _profile(accountId: _accountB, profileId: _profileB),
    );
    AccountIdentity.notifyListenersChanged();
    await _pumpFrames(tester);

    held.complete([_artwork('Late private A item')]);
    await _pumpFrames(tester);

    expect(find.text('Late private A item'), findsNothing);
    expect(artworkProvider.artworks, isEmpty);
  });

  testWidgets(
      'a cover released before the next frame cannot create a collection as B',
      (tester) async {
    AccountIdentity.resetForTesting();
    addTearDown(AccountIdentity.resetForTesting);
    AccountSessionFixture.start(accountId: _accountA);
    final artworkProvider = ArtworkProvider();
    final profileProvider = ProfileProvider()
      ..setCurrentUser(_profile(accountId: _accountA, profileId: _profileA));
    final collectionsProvider = _HeldCollections();
    final web3Provider = Web3Provider();
    addTearDown(artworkProvider.dispose);
    addTearDown(profileProvider.dispose);
    addTearDown(collectionsProvider.dispose);
    addTearDown(web3Provider.dispose);
    final picker = _CoverPicker()..closes = true;
    FilePicker.platform = picker;

    await _pumpCreator(
      tester,
      profile: profileProvider,
      artworks: artworkProvider,
      collections: collectionsProvider,
      web3: web3Provider,
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('collection_name')),
        matching: find.byType(TextField),
      ),
      'A collection',
    );
    // Closing the picker is a change of mind and says nothing.
    await tester.tap(find.byKey(const Key('collection_cover_pick')));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong. Please try again.'), findsNothing);

    picker.closes = false;
    await tester.tap(find.byKey(const Key('collection_cover_pick')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('collection_save')));
    await tester.pump();
    expect(collectionsProvider.uploadStarted.isCompleted, isTrue);

    AccountIdentity.setAccountKey(_accountB);
    AccountIdentity.notifyListenersChanged();
    // The returned URL arrives in the same frame as the identity change.
    collectionsProvider.thumbnail.complete('/uploads/collections/cover.png');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(collectionsProvider.uploads, 1);
    expect(collectionsProvider.creates, 0);
    expect(find.byType(SnackBar), findsNothing);
  });
}
