import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/collectible.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/collectibles_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/web3/marketplace/marketplace.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/qa_font_loader.dart';

const _owner = 'fixture-owner';

/// The wallet of a person who can sign, on a test network.
class _Wallet extends WalletProvider {
  _Wallet({required this.connected}) : super(deferInit: true);
  final bool connected;

  @override
  String get currentSolanaNetwork => 'devnet';

  @override
  String? get currentWalletAddress => connected ? _owner : null;

  @override
  WalletAuthoritySnapshot get authority => connected
      ? const WalletAuthoritySnapshot(
          state: WalletAuthorityState.localSignerReady,
          signerSource: WalletSignerSource.local,
          walletAddress: _owner,
          hasLocalSigner: true,
          hasExternalSigner: false,
          externalWalletConnected: false,
          externalWalletName: null,
          hasEncryptedBackup: false,
          encryptedBackupStatusKnown: true,
          hasPasskeyProtection: false,
          mnemonicBackupRequired: false,
          recoveryNeeded: false,
        )
      : super.authority;
}

class _UnreadWorks extends ArtworkProvider {
  @override
  bool get artworksReadFailed => true;
}

class _SignedIn extends ProfileProvider {
  @override
  bool get isSignedIn => true;

  @override
  bool get hasHydratedProfile => true;
}

class _Collectibles extends CollectiblesProvider {
  _Collectibles({this.failed = false});
  final bool failed;

  @override
  String? get error => failed ? 'SocketException: no route' : super.error;

  @override
  Future<void> initialize({bool loadMockIfEmpty = false}) async {}

  @override
  Future<void> refreshWalletCollectibleIndex(
    String walletAddress, {
    bool force = false,
  }) async {}

  @override
  bool hasReadCollectiblesOf(String walletAddress) => true;
}

Future<CollectiblesProvider> _seed(ArtworkProvider artworks) async {
  final provider = _Collectibles()..bindArtworkProvider(artworks);
  const works = [
    ('a', 'Night garden', 'Ana Kovač', true, '12'),
    ('b', 'Stairs to the river', 'Maja Novak', false, null),
    ('c', 'Paper boats', 'Luka Zupan', false, '40'),
    ('d', 'The long wall', 'Ana Kovač', false, null),
    ('e', 'Blue window', 'Nina Horvat', false, null),
  ];
  for (final (id, title, artist, ar, price) in works) {
    artworks.addOrUpdateArtwork(Artwork(
      id: id,
      title: title,
      artist: artist,
      description: 'A work on a wall in the old town, seen from the bridge.',
      position: const LatLng(46.0, 14.0),
      rewards: 1,
      createdAt: DateTime.utc(2026, 1, 1),
      category: 'Street art',
    ));
    final series = await provider.createNFTSeries(
      artworkId: id,
      name: title,
      description: 'Ten editions of a work seen from the bridge.',
      creatorAddress: 'creator-$id',
      totalSupply: 10,
      rarity: CollectibleRarity.rare,
      mintPrice: 14,
      requiresARInteraction: ar,
    );
    for (var i = 0; i < 3; i++) {
      final edition = await provider.mintCollectible(
        seriesId: series.id,
        ownerAddress: i == 2 && id != 'e' && id != 'd' ? 'someone' : _owner,
        transactionHash: 'tx-$id-$i',
        // As the server's record of a wallet's editions brings them.
        properties: {
          'mint_address': 'mint-of-$id',
          'ownership_state': 'creator_wallet_indexed_unverified',
          'ownership_evidence': const {'currentOwnerVerified': false},
          'collection_ids': const <String>[],
        },
      );
      if (i == 0 && price != null) {
        await provider.listCollectibleForSale(
            collectibleId: edition.id, price: price);
      }
    }
  }
  return provider;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  // The drawn covers are read from the asset bundle.
  await tester
      .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  await tester.pump(const Duration(milliseconds: 200));
}

GlobalKey? _boundary;

Future<void> _open(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  String locale = 'en',
  double textScale = 1,
  bool connected = true,
  CollectiblesProvider? collectibles,
  ArtworkProvider? works,
  bool waitForCovers = true,
}) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final artworks = works ?? ArtworkProvider();
  final data = collectibles ?? await _seed(artworks);
  final theme = ThemeProvider();
  _boundary = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(
    key: _boundary,
    child: MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: theme),
        ChangeNotifierProvider<ArtworkProvider>.value(value: artworks),
        ChangeNotifierProvider<CollectiblesProvider>.value(value: data),
        ChangeNotifierProvider(create: (_) => NavigationProvider()),
        ChangeNotifierProvider(create: (_) => MainTabProvider()),
        ChangeNotifierProvider(create: (_) => MapDeepLinkProvider()),
        ChangeNotifierProvider(create: (_) => Web3Provider()),
        ChangeNotifierProvider<WalletProvider>(
            create: (_) => _Wallet(connected: connected)),
        ChangeNotifierProvider<ProfileProvider>(create: (_) => _SignedIn()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => CollabProvider()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme.lightTheme,
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: size.width >= 1024
            ? KubusIslandScope(
                uprightInset: KubusIslandMetrics.uprightInset(size.width),
                openPlaces: () {},
                child: const Marketplace(),
              )
            : const Marketplace(),
      ),
    ),
  ));
  if (waitForCovers) {
    await _settle(tester);
  } else {
    await tester.pumpAndSettle();
  }
}

Future<void> _frame(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull, reason: name);
  final folder = Platform.environment['KUBUS_MARKET_FRAMES'];
  if (folder == null) return;
  Directory(folder).createSync(recursive: true);
  final boundary =
      _boundary!.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('$folder/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> _section(WidgetTester tester, int index) async {
  await tester.tap(find.byKey(ValueKey<String>('market-tab-$index')));
  await _settle(tester);
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    for (final locale in ['en', 'sl']) {
      for (final scale in [1.0, 1.3]) {
        final name = '${size.width.toInt()}-$locale-x${(scale * 10).toInt()}';
        testWidgets('one title, one Back, every section: $name',
            (tester) async {
          await _open(tester, size: size, locale: locale, textScale: scale);
          expect(find.byType(KubusSquareTitle), findsOneWidget);
          final l10n = lookupAppLocalizations(Locale(locale));
          expect(find.byTooltip(l10n.commonBack).evaluate().length,
              lessThanOrEqualTo(1));
          expect(find.text(l10n.walletHomeTestNetworkLabel), findsOneWidget);
          await _frame(tester, 'editions-$name');
          await _section(tester, 1);
          await _frame(tester, 'trending-$name');
          await _section(tester, 2);
          expect(find.text(l10n.marketplaceYoursTitle), findsOneWidget);
          await _frame(tester, 'mine-$name');
        });
      }
    }
  }

  testWidgets('a person without a wallet is told of the test network too',
      (tester) async {
    await _open(tester, connected: false);
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.walletHomeTestNetworkLabel), findsOneWidget);
  });

  testWidgets('the sheet offers, and the offer asks for a price',
      (tester) async {
    await _open(tester);
    await _section(tester, 2);
    await tester.ensureVisible(find.text('Offer for sale').first);
    await tester.pump();
    await tester.tap(find.text('Offer for sale').first);
    await _settle(tester);
    expect(find.text('Price (KUB8)'), findsOneWidget);
    await _frame(tester, 'offer-390-en');
    await tester.enterText(find.byType(EditableText).last, '0');
    await tester.pump();
    expect(find.text('Enter a price greater than 0.'), findsOneWidget);
  });

  testWidgets('a price above zero offers the edition', (tester) async {
    await _open(tester);
    await _section(tester, 2);
    await tester.ensureVisible(find.text('Offer for sale').first);
    await tester.pump();
    await tester.tap(find.text('Offer for sale').first);
    await _settle(tester);
    await tester.enterText(find.byType(EditableText).last, '25');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    expect(find.text('Listed for sale.'), findsOneWidget);
    expect(find.text('25 KUB8'), findsOneWidget);
  });

  testWidgets('the sheet leaves before the confirmation is asked',
      (tester) async {
    await _open(tester);
    await tester.ensureVisible(find.text('Night garden').first);
    await tester.pump();
    await tester.tap(find.text('Night garden').first);
    await _settle(tester);
    await tester.ensureVisible(find.text('Take off sale'));
    await tester.pump();
    await tester.tap(find.text('Take off sale'));
    await _settle(tester);
    expect(find.text('Share collection'), findsNothing);
    expect(find.text('This edition will no longer be offered for sale.'),
        findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await _settle(tester);
    expect(find.text('This edition will no longer be offered for sale.'),
        findsNothing);
  });

  testWidgets('taking off sale asks first', (tester) async {
    await _open(tester);
    await _section(tester, 2);
    await tester.tap(find.text('Take off sale').first);
    await _settle(tester);
    expect(find.text('This edition will no longer be offered for sale.'),
        findsOneWidget);
    await _frame(tester, 'takeoff-390-en');
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('the edition sheet ${size.width.toInt()}', (tester) async {
      await _open(tester, size: size);
      await tester.ensureVisible(find.text('Night garden').first);
      await tester.pump();
      await tester.tap(find.text('Night garden').first);
      await _settle(tester);
      expect(find.text('Share collection'), findsOneWidget);
      await _frame(tester, 'sheet-${size.width.toInt()}-en');
    });
  }

  testWidgets('the sheet of an own edition says only what a reader can use',
      (tester) async {
    await _open(tester);
    await _section(tester, 2);
    await tester.ensureVisible(find.text('Night garden').first);
    await tester.pump();
    await tester.tap(find.text('Night garden').first);
    await _settle(tester);
    expect(find.text('Share collection'), findsOneWidget);
    expect(find.text('Address on Solana'), findsOneWidget);
    expect(find.text('mint-of-a'), findsOneWidget);
    // What the record keeps for itself, and a name that repeats the title.
    expect(find.textContaining('Ownership'), findsNothing);
    expect(find.textContaining('Artwork Id'), findsNothing);
    expect(find.textContaining('creator_wallet'), findsNothing);
    expect(find.text('Artwork'), findsNothing);
    expect(find.text('Collection'), findsNothing);
  });

  testWidgets('phone filter sheet narrows the wall', (tester) async {
    await _open(tester);
    await tester.tap(find.byKey(const ValueKey<String>('market-filter')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('desktop-editions-ar-filter')));
    await _settle(tester);
    await _frame(tester, 'filter-390-en');
    expect(find.text('1 edition'), findsOneWidget);
  });

  testWidgets('nothing matches offers to clear', (tester) async {
    await _open(tester);
    await tester.enterText(find.byType(EditableText).first, 'zzz');
    await _settle(tester);
    expect(find.text('Nothing matches.'), findsOneWidget);
    await _frame(tester, 'nomatch-390-en');
    await tester.tap(find.text('Clear the filter'));
    await _settle(tester);
    expect(find.text('Nothing matches.'), findsNothing);
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    final width = size.width.toInt();
    testWidgets('a failed list says so once $width', (tester) async {
      await _open(tester,
          size: size, collectibles: _Collectibles(failed: true));
      expect(find.byType(KubusProblemLine), findsOneWidget);
      expect(find.text('No editions here yet.'), findsNothing);
      await _frame(tester, 'failed-$width-en');
      await _section(tester, 2);
      expect(find.byType(KubusProblemLine), findsOneWidget);
    });

    testWidgets('works that did not load are no empty Market $width',
        (tester) async {
      await _open(tester,
          size: size, collectibles: _Collectibles(), works: _UnreadWorks());
      expect(find.byType(KubusProblemLine), findsOneWidget);
      expect(find.text('No editions here yet.'), findsNothing);
    });

    testWidgets('empty and no wallet $width', (tester) async {
      await _open(tester,
          size: size, connected: false, collectibles: _Collectibles());
      expect(find.text('No editions here yet.'), findsOneWidget);
      await _frame(tester, 'empty-$width-en');
      await _section(tester, 2);
      expect(find.text('Connect wallet'), findsWidgets);
      await _frame(tester, 'nowallet-$width-en');
    });
  }

  for (final scale in const <double>[1, 1.3, 2]) {
    testWidgets(
        'empty Market keeps its real action above the island at x$scale',
        (tester) async {
      await _open(
        tester,
        size: const Size(360, 669),
        textScale: scale,
        connected: false,
        collectibles: _Collectibles(),
        waitForCovers: false,
      );
      final l10n =
          AppLocalizations.of(tester.element(find.byType(Marketplace)))!;
      final action = find.text(l10n.commonOpenMap);
      final island = find.byType(KubusPhoneIsland);
      expect(find.text(l10n.marketplaceEmpty), findsOneWidget);
      expect(island, findsOneWidget);
      await tester.ensureVisible(action);
      await tester.pump();
      expect(action.hitTestable(), findsOneWidget);
      expect(tester.getRect(action).bottom,
          lessThanOrEqualTo(tester.getRect(island).top));

      await tester.tap(action);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  test('no old look is left in the page files', () {
    final files = [
      'lib/screens/web3/marketplace/marketplace.dart',
      'lib/screens/desktop/web3/desktop_marketplace_screen.dart',
      for (final entity in Directory('lib/widgets/marketplace').listSync())
        entity.path,
    ];
    final old = RegExp(r'\bIcons\.|Glass(Card|Panel)|Gradient|BackdropFilter|'
        r'BoxShadow|CircleAvatar|web3_onboarding');
    for (final path in files) {
      final source = File(path).readAsStringSync();
      expect(old.firstMatch(source)?.group(0), isNull, reason: path);
      expect(source.split('\n').length, lessThan(720), reason: path);
    }
  });
}
