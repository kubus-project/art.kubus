// Frames of the collection page, for looking at. Set KUBUS_RUN_VISUAL_QA=1.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/collection_record.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collections_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/art/collection_settings_screen.dart';
import 'package:art_kubus/screens/web3/artist/collection_creator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

final _out = Platform.environment['KUBUS_FRAMES'] ??
    'C:/kubus-build/tmp-flutter/collection-frames';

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

class _Api implements ArtworkBackendApi {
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
  }) async =>
      [
        _artwork('river', 'Riverside mural'),
        _artwork('lamp', 'Lamp by the bridge'),
        _artwork('field', 'Field of light over the old harbour'),
        _artwork('door', 'Blue door'),
        _artwork('steps', 'Stone steps'),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

class _Collections extends CollectionsProvider {
  final record = const CollectionRecord(
    id: 'c1',
    walletAddress: _wallet,
    name: 'Works on paper',
    description: 'Drawings and prints from the river walks.',
    isPublic: true,
    artworkCount: 2,
    artworks: [
      CollectionArtworkRecord(id: 'lamp', title: 'Lamp by the bridge'),
      CollectionArtworkRecord(id: 'other', title: 'Borrowed piece'),
    ],
  );

  @override
  List<CollectionRecord> get collections => [record];
  @override
  CollectionRecord? getCollectionById(String id) => record;
}

class _Wallet extends WalletProvider {
  @override
  String? get currentWalletAddress => _wallet;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.environment['KUBUS_RUN_VISUAL_QA'] != '1') {
    test('collection frames', () {},
        skip: 'Set KUBUS_RUN_VISUAL_QA=1 to render.');
    return;
  }
  setUpAll(() async {
    Directory(_out).createSync(recursive: true);
    await QaFontLoader.ensureLoaded();
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    final root = tester.binding.rootElement!.renderObject!;
    await tester.runAsync(() async {
      // ignore: invalid_use_of_protected_member
      final layer = root.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & tester.view.physicalSize);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    for (final changing in const [false, true]) {
      final name = '${changing ? 'change' : 'make'}-${size.width.toInt()}';
      testWidgets(name, (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final previous = FlutterError.onError;
        final errors = await pumpProductSurface(
          tester,
          child: changing
              ? const CollectionSettingsScreen(
                  collectionIndex: -1,
                  collectionName: 'Works on paper',
                  collectionId: 'c1')
              : const CollectionCreator(),
          size: size,
          signedInProfile: _profile,
          extraProviders: [
            ChangeNotifierProvider<CollectionsProvider>(
                create: (_) => _Collections()),
            ChangeNotifierProvider<ArtworkProvider>(
                create: (_) => ArtworkProvider(backendApi: _Api())),
            ChangeNotifierProvider<WalletProvider>(create: (_) => _Wallet()),
          ],
        );
        FlutterError.onError = previous;
        await settle(tester);
        await shoot(tester, name);
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        var page = 1;
        while (position.pixels < position.maxScrollExtent && page < 5) {
          position.jumpTo((position.pixels + size.height * 0.8)
              .clamp(0, position.maxScrollExtent));
          await settle(tester);
          await shoot(tester, '$name-${++page}');
        }
        expect(errors, isEmpty);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
      });
    }
  }
}
