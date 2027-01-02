import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/collection_record.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collections_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/screens/art/collection_settings_screen.dart';
import 'package:art_kubus/screens/web3/artist/collection_creator.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';

const _wallet = 'WalletUploader1111111111111111111111111111111';

final _profile = UserProfile(
  id: 'u1',
  userId: 'u1',
  walletAddress: _wallet,
  username: 'maja',
  displayName: 'Maja Novak',
  bio: '',
  avatar: '',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

Artwork _artwork(String id, String title) => Artwork(
      id: id,
      title: title,
      artist: 'Maja Novak',
      description: '',
      position: const LatLng(46.05, 14.5),
      rewards: 0,
      createdAt: DateTime.utc(2026),
      walletAddress: _wallet,
      metadata: const {'walletAddress': _wallet},
    );

class _ArtworkApi implements ArtworkBackendApi {
  _ArtworkApi({this.fail = false});
  bool fail;
  List<Artwork> works = [
    _artwork('river', 'Riverside mural'),
    _artwork('lamp', 'Lamp by the bridge'),
  ];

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
    if (fail) throw StateError('synthetic outage');
    return works;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

class _Collections extends CollectionsProvider {
  final calls = <String>[];
  bool failAdd = false;
  Completer<CollectionRecord?>? membershipAnswer;
  Completer<CollectionRecord?>? updateAnswer;
  CollectionRecord record = const CollectionRecord(
    id: 'c1',
    walletAddress: _wallet,
    name: 'Works on paper',
    description: 'Drawings.',
    isPublic: true,
    artworkCount: 1,
    artworks: [CollectionArtworkRecord(id: 'other', title: 'Borrowed piece')],
  );

  @override
  List<CollectionRecord> get collections => [record];
  @override
  CollectionRecord? getCollectionById(String id) =>
      id == record.id ? record : null;

  @override
  Future<
      ({
        bool success,
        String? collectionId,
        CollectionRecord? record,
        bool refreshRequired
      })> createCollection({
    required String name,
    String? description,
    bool isPublic = true,
    String? thumbnailUrl,
    String? walletAddress,
  }) async {
    calls.add('create $name');
    record = record.copyWith(name: name, artworks: const [], artworkCount: 0);
    return (
      success: true,
      collectionId: 'c1',
      record: record,
      refreshRequired: false,
    );
  }

  @override
  Future<CollectionRecord?> updateCollection({
    required String id,
    String? name,
    String? description,
    bool? isPublic,
    String? thumbnailUrl,
  }) async {
    calls.add('update $name');
    final pending = updateAnswer;
    if (pending != null) return pending.future;
    return record;
  }

  @override
  Future<CollectionRecord?> addArtworks({
    required String collectionId,
    required List<String> artworkIds,
  }) async {
    calls.add('add ${artworkIds.join(',')}');
    if (failAdd) throw StateError('synthetic');
    final pending = membershipAnswer;
    if (pending != null) return pending.future;
    return record;
  }

  @override
  Future<CollectionRecord?> removeArtwork({
    required String collectionId,
    required String artworkId,
  }) async {
    calls.add('remove $artworkId');
    final pending = membershipAnswer;
    if (pending != null) return pending.future;
    return record;
  }
}

class _Wallet extends WalletProvider {
  _Wallet(this.address);
  final String? address;
  @override
  String? get currentWalletAddress => address;
}

Future<List<String>> _pump(
  WidgetTester tester,
  Widget page, {
  required _Collections collections,
  _ArtworkApi? api,
  Size size = const Size(390, 844),
  String lang = 'en',
  double scale = 1,
  String? wallet = _wallet,
}) async {
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: page,
    size: size,
    locale: Locale(lang),
    textScale: scale,
    signedInProfile: _profile,
    extraProviders: [
      ChangeNotifierProvider<CollectionsProvider>.value(value: collections),
      ChangeNotifierProvider<ArtworkProvider>(
          create: (_) => ArtworkProvider(backendApi: api ?? _ArtworkApi())),
      ChangeNotifierProvider<WalletProvider>(create: (_) => _Wallet(wallet)),
    ],
  );
  // Later failures belong to the test binding again.
  FlutterError.onError = previous;
  await tester.pump(const Duration(milliseconds: 400));
  return errors;
}

AppLocalizations _l10n(WidgetTester tester, Type page) =>
    AppLocalizations.of(tester.element(find.byType(page)))!;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200,
        scrollable: find.byType(Scrollable).first);
  }
  // A focused field scrolls itself into view; let that end, then aim.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(finder);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Finder _work(String id) => find.byKey(ValueKey<String>('collection_work_$id'));
Finder _checked(String id) => find.descendant(
    of: _work(id), matching: find.byKey(const ValueKey<bool>(true)));

const _making = CollectionCreator(embedded: true);
const _changing = CollectionSettingsScreen(
    collectionIndex: -1, collectionName: 'Works on paper', collectionId: 'c1');

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().resetCredentialStoreForTesting();
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    for (final lang in const ['en', 'sl']) {
      for (final scale in const [1.0, 1.3]) {
        for (final changing in const [false, true]) {
          testWidgets(
              'builds whole: ${changing ? 'change' : 'make'} '
              '${size.width.toInt()} $lang $scale', (tester) async {
            final errors = await _pump(
              tester,
              changing ? _changing : _making,
              collections: _Collections(),
              size: size,
              lang: lang,
              scale: scale,
            );
            expect(errors, isEmpty);
            expect(find.byType(KubusSquareTitle), findsOneWidget);
            expect(find.byKey(const Key('page_back')).evaluate().length,
                lessThanOrEqualTo(1));
            for (final key in [
              'collection_name',
              'collection_about',
              'collection_public',
              'collection_search',
              'collection_save',
              if (changing) ...[
                'collection_open',
                'collection_share',
                'collection_delete',
              ],
            ]) {
              await tester.scrollUntilVisible(find.byKey(Key(key)), 200,
                  scrollable: find.byType(Scrollable).first);
              expect(find.byKey(Key(key)), findsOneWidget, reason: key);
            }
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox());
            await tester.pump(const Duration(seconds: 5));
          });
        }
      }
    }
  }

  testWidgets('a private collection has no Share, for nobody else can open it',
      (tester) async {
    final collections = _Collections();
    collections.record = collections.record.copyWith(isPublic: false);
    await _pump(tester, _changing,
        collections: collections, size: const Size(1440, 1800));
    expect(find.byKey(const Key('collection_open')), findsOneWidget);
    expect(find.byKey(const Key('collection_share')), findsNothing);
    // The switch alone changes nothing before it is saved.
    await _tap(tester, find.byKey(const Key('collection_public')));
    expect(find.byKey(const Key('collection_share')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Save without a name says so and sends nothing', (tester) async {
    final collections = _Collections();
    await _pump(tester, _making, collections: collections);
    final l10n = _l10n(tester, CollectionCreator);
    await _tap(tester, find.byKey(const Key('collection_save')));
    expect(find.text(l10n.collectionCreatorNameRequiredError), findsOneWidget);
    expect(collections.calls, isEmpty);
  });

  testWidgets('a collection save answered after account switch has no success',
      (tester) async {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('collection-account-a');
    addTearDown(AccountIdentity.resetForTesting);
    final collections = _Collections()
      ..updateAnswer = Completer<CollectionRecord?>();
    await _pump(tester, _changing,
        collections: collections, size: const Size(1440, 900));
    final name = find.byKey(const Key('collection_name'));
    await tester.enterText(name, 'A private title');
    await tester.tap(find.byKey(const Key('collection_save')));
    await tester.pump();
    expect(collections.calls, contains('update A private title'));

    AccountIdentity.setAccountKey('collection-account-b');
    AccountIdentity.notifyListenersChanged();
    collections.updateAnswer!.complete(collections.record);
    for (var index = 0; index < 8; index++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final l10n = _l10n(tester, CollectionSettingsScreen);
    expect(find.text(l10n.collectionSettingsSavedToast('A private title')),
        findsNothing);
    expect(find.byType(CollectionSettingsScreen), findsOneWidget);
    expect(
        tester
            .widget<TextFormField>(find.descendant(
              of: name,
              matching: find.byType(TextFormField),
            ))
            .controller!
            .text,
        'A private title');
  });

  testWidgets('a collection save failure after account switch has no notice',
      (tester) async {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('collection-account-a');
    addTearDown(AccountIdentity.resetForTesting);
    final collections = _Collections()
      ..updateAnswer = Completer<CollectionRecord?>();
    await _pump(tester, _changing,
        collections: collections, size: const Size(1440, 900));
    final name = find.byKey(const Key('collection_name'));
    await tester.enterText(name, 'A private title');
    await tester.tap(find.byKey(const Key('collection_save')));
    await tester.pump();
    expect(collections.calls, contains('update A private title'));

    AccountIdentity.setAccountKey('collection-account-b');
    AccountIdentity.notifyListenersChanged();
    collections.updateAnswer!.completeError(StateError('old account failure'));
    for (var index = 0; index < 8; index++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final l10n = _l10n(tester, CollectionSettingsScreen);
    expect(find.text(l10n.collectionSettingsSaveFailedToast), findsNothing);
    expect(find.byType(CollectionSettingsScreen), findsOneWidget);
    expect(
        tester
            .widget<TextFormField>(find.descendant(
              of: name,
              matching: find.byType(TextFormField),
            ))
            .controller!
            .text,
        'A private title');
  });

  testWidgets('a membership completion after account switch drops its toggle',
      (tester) async {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('collection-account-a');
    addTearDown(AccountIdentity.resetForTesting);
    final collections = _Collections()
      ..membershipAnswer = Completer<CollectionRecord?>();
    addTearDown(collections.dispose);
    await _pump(tester, _changing,
        collections: collections, size: const Size(1440, 900));
    await _tap(tester, _work('river'));
    expect(collections.calls, ['add river']);
    expect(_checked('river'), findsOneWidget);

    AccountIdentity.setAccountKey('collection-account-b');
    AccountIdentity.notifyListenersChanged();
    collections.membershipAnswer!.complete(collections.record);
    for (var index = 0; index < 8; index++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(_checked('river'), findsNothing);
    final l10n = _l10n(tester, CollectionSettingsScreen);
    expect(find.text(l10n.collectionDetailAddArtworkFailedToast), findsNothing);
  });

  testWidgets('after the first save a second save changes, never makes again',
      (tester) async {
    final collections = _Collections();
    await _pump(tester, _making,
        collections: collections, size: const Size(1440, 900));
    await tester.enterText(find.byType(TextFormField).first, 'Night walk');
    await _tap(tester, _work('river'));
    await _tap(tester, find.byKey(const Key('collection_save')));
    expect(collections.calls, ['create Night walk', 'add river']);
    await tester.scrollUntilVisible(
        find.byKey(const Key('collection_open')), 200,
        scrollable: find.byType(Scrollable).first);
    await _tap(tester, find.byKey(const Key('collection_save')));
    expect(collections.calls.last, 'update Night walk');
    expect(
        collections.calls.where((c) => c.startsWith('create')), hasLength(1));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a work inside that is not mine stays and can be removed',
      (tester) async {
    final collections = _Collections();
    await _pump(tester, _changing, collections: collections);
    await tester.scrollUntilVisible(_work('other'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(_checked('other'), findsOneWidget);
    await _tap(tester, _work('other'));
    expect(collections.calls, ['remove other']);
    await tester.scrollUntilVisible(_work('lamp'), 200,
        scrollable: find.byType(Scrollable).first);
    await _tap(tester, _work('lamp'));
    expect(collections.calls, ['remove other', 'add lamp']);
    expect(_checked('lamp'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a tapped work keeps its place', (tester) async {
    await _pump(tester, _making,
        collections: _Collections(), size: const Size(1440, 900));
    final lamp = tester.getTopLeft(_work('lamp'));
    final river = tester.getTopLeft(_work('river'));
    final second = lamp.dx > river.dx ? 'lamp' : 'river';
    final place = tester.getTopLeft(_work(second)).dx;
    await _tap(tester, _work(second));
    expect(_checked(second), findsOneWidget);
    expect(tester.getTopLeft(_work(second)).dx, place);
  });

  testWidgets('a work that could not be added is not shown as chosen',
      (tester) async {
    final collections = _Collections()..failAdd = true;
    await _pump(tester, _changing,
        collections: collections, size: const Size(1440, 900));
    final l10n = _l10n(tester, CollectionSettingsScreen);
    await _tap(tester, _work('river'));
    expect(collections.calls, ['add river']);
    expect(_checked('river'), findsNothing);
    expect(
        find.text(l10n.collectionDetailAddArtworkFailedToast), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  for (final changing in const [false, true]) {
    testWidgets(
        'a library that did not load says so once, '
        '${changing ? 'change' : 'make'}', (tester) async {
      final api = _ArtworkApi(fail: true);
      await _pump(tester, changing ? _changing : _making,
          collections: _Collections(), api: api, size: const Size(1440, 900));
      final l10n = _l10n(
          tester, changing ? CollectionSettingsScreen : CollectionCreator);
      // The people of the collection, above, have a line and a Retry of their own.
      final failure =
          find.widgetWithText(KubusProblemLine, l10n.commonDidNotLoad);
      expect(failure, findsOneWidget);
      expect(find.text(l10n.collectionWorksEmpty), findsNothing);
      api.fail = false;
      await _tap(tester,
          find.descendant(of: failure, matching: find.text(l10n.commonRetry)));
      expect(failure, findsNothing);
      expect(_work('river'), findsOneWidget);
    });
  }

  testWidgets('no works yet is one sentence with the way to make one',
      (tester) async {
    await _pump(tester, _making,
        collections: _Collections(),
        api: _ArtworkApi()..works = [],
        size: const Size(1440, 900));
    final l10n = _l10n(tester, CollectionCreator);
    expect(find.text(l10n.collectionWorksEmpty), findsOneWidget);
    expect(find.byKey(const Key('collection_make_work')), findsOneWidget);
  });

  testWidgets('without a wallet the works inside stay and the reason is said',
      (tester) async {
    await _pump(tester, _changing,
        collections: _Collections(), wallet: null, size: const Size(1440, 900));
    final l10n = _l10n(tester, CollectionSettingsScreen);
    expect(find.text(l10n.collectionWorksConnectWallet), findsOneWidget);
    expect(_work('other'), findsOneWidget);
    expect(_work('river'), findsNothing);
  });

  testWidgets('leaving with a typed name asks first', (tester) async {
    await _pump(tester, _making, collections: _Collections());
    final l10n = _l10n(tester, CollectionCreator);
    await tester.enterText(find.byType(TextFormField).first, 'Night walk');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(l10n.creatorLeaveTitle), findsOneWidget);
  });
}
