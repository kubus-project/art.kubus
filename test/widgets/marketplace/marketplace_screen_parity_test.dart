import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/collectible.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collectibles_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_marketplace_screen.dart';
import 'package:art_kubus/screens/web3/marketplace/marketplace.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Artwork _marketplaceArtwork() {
  return Artwork(
    id: 'art-market-1',
    title: 'Marketplace Artwork',
    artist: 'Artist One',
    description: 'Photography artwork for marketplace rendering.',
    imageUrl: '/uploads/art-market-1-cover.png',
    position: const LatLng(46.0, 14.0),
    rewards: 2,
    createdAt: DateTime.utc(2025, 1, 1),
    category: 'Photography',
  );
}

Artwork _arArtwork() {
  return Artwork(
    id: 'art-market-2',
    title: 'Sculpture Artwork',
    artist: 'Artist Two',
    description: 'AR sculpture for filter checks.',
    imageUrl: '/uploads/art-market-2-cover.png',
    position: const LatLng(46.1, 14.1),
    rewards: 1,
    createdAt: DateTime.utc(2025, 2, 1),
    category: 'Sculpture',
  );
}

Future<CollectiblesProvider> _seedCollectibles(
  ArtworkProvider artworkProvider,
) async {
  final collectiblesProvider = CollectiblesProvider()
    ..bindArtworkProvider(artworkProvider);

  artworkProvider.addOrUpdateArtwork(_marketplaceArtwork());
  final series = await collectiblesProvider.createNFTSeries(
    artworkId: 'art-market-1',
    name: 'Marketplace Series',
    description: 'Series for marketplace parity checks.',
    creatorAddress: 'wallet-market-1',
    totalSupply: 10,
    rarity: CollectibleRarity.rare,
    mintPrice: 14,
    imageUrl: '/uploads/series-market-1.png',
  );

  final collectible = await collectiblesProvider.mintCollectible(
    seriesId: series.id,
    ownerAddress: 'wallet-owner-1',
    transactionHash: 'tx-market-1',
  );
  await collectiblesProvider.listCollectibleForSale(
    collectibleId: collectible.id,
    price: '55',
  );
  await collectiblesProvider.mintCollectible(
    seriesId: series.id,
    ownerAddress: 'wallet-owner-1',
    transactionHash: 'tx-market-2',
  );

  artworkProvider.addOrUpdateArtwork(_arArtwork());
  final arSeries = await collectiblesProvider.createNFTSeries(
    artworkId: 'art-market-2',
    name: 'Sculpture Series',
    description: 'AR series for marketplace controls.',
    creatorAddress: 'wallet-market-2',
    totalSupply: 5,
    rarity: CollectibleRarity.epic,
    mintPrice: 20,
    imageUrl: '/uploads/series-market-2.png',
    requiresARInteraction: true,
  );
  await collectiblesProvider.mintCollectible(
    seriesId: arSeries.id,
    ownerAddress: 'wallet-owner-2',
    transactionHash: 'tx-market-2',
  );

  return collectiblesProvider;
}

Widget _buildApp({
  required Widget home,
  required ArtworkProvider artworkProvider,
  required CollectiblesProvider collectiblesProvider,
  required ThemeProvider themeProvider,
  required NavigationProvider navigationProvider,
  required Web3Provider web3Provider,
  WalletProvider? walletProvider,
}) {
  final resolvedWalletProvider =
      walletProvider ?? WalletProvider(deferInit: true);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: artworkProvider),
      ChangeNotifierProvider.value(value: collectiblesProvider),
      ChangeNotifierProvider.value(value: themeProvider),
      ChangeNotifierProvider.value(value: navigationProvider),
      ChangeNotifierProvider.value(value: web3Provider),
      ChangeNotifierProvider.value(value: resolvedWalletProvider),
      // The phone's island reads these.
      ChangeNotifierProvider(create: (_) => NotificationProvider()),
      ChangeNotifierProvider(create: (_) => CollabProvider()),
      ChangeNotifierProvider<ProfileProvider>(
        create: (_) => ProfileProvider(),
      ),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routes: {
        '/connect-wallet': (_) => const Scaffold(body: SizedBox.shrink()),
        '/ar': (_) => const Scaffold(body: SizedBox.shrink()),
      },
      home: home,
    ),
  );
}

Future<void> _pumpFrames(WidgetTester tester, {int count = 8}) async {
  for (var i = 0; i < count; i += 1) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

List<String> _networkImageUrls(WidgetTester tester) {
  final urls = <String>[];
  for (final image in tester.widgetList<Image>(find.byType(Image))) {
    final imageProvider = image.image;
    if (imageProvider is NetworkImage) {
      urls.add(imageProvider.url);
    } else if (imageProvider is ResizeImage &&
        imageProvider.imageProvider is NetworkImage) {
      urls.add((imageProvider.imageProvider as NetworkImage).url);
    }
  }
  return urls;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'Marketplace_onboarding_completed': true,
      'skipOnboardingForReturningUsers': false,
    });
  });

  testWidgets(
      'mobile and desktop marketplace cards render the same truthful value and cover image',
      (tester) async {
    final artworkProvider = ArtworkProvider();
    final collectiblesProvider = await _seedCollectibles(artworkProvider);
    final themeProvider = ThemeProvider();
    final navigationProvider = NavigationProvider();
    final web3Provider = Web3Provider();

    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.binding.setSurfaceSize(const Size(430, 932));
    await tester.pumpWidget(
      _buildApp(
        home: const Marketplace(),
        artworkProvider: artworkProvider,
        collectiblesProvider: collectiblesProvider,
        themeProvider: themeProvider,
        navigationProvider: navigationProvider,
        web3Provider: web3Provider,
      ),
    );
    await _pumpFrames(tester);

    expect(find.text('55 KUB8'), findsWidgets);
    expect(
      _networkImageUrls(tester).any(
        (url) => url.contains('art-market-1-cover.png'),
      ),
      isTrue,
    );

    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    await tester.pumpWidget(
      _buildApp(
        home: const DesktopMarketplaceScreen(),
        artworkProvider: artworkProvider,
        collectiblesProvider: collectiblesProvider,
        themeProvider: themeProvider,
        navigationProvider: navigationProvider,
        web3Provider: web3Provider,
      ),
    );
    await _pumpFrames(tester, count: 10);

    expect(find.text('55 KUB8'), findsWidgets);
    expect(find.textContaining('SOL'), findsNothing);
    expect(
      _networkImageUrls(tester).any(
        (url) => url.contains('art-market-1-cover.png'),
      ),
      isTrue,
    );
  });

  testWidgets('desktop search filters reset sort and view controls are real',
      (tester) async {
    final artworkProvider = ArtworkProvider();
    final collectiblesProvider = await _seedCollectibles(artworkProvider);
    final themeProvider = ThemeProvider();
    final navigationProvider = NavigationProvider();
    final web3Provider = Web3Provider();

    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    await tester.pumpWidget(
      _buildApp(
        home: const DesktopMarketplaceScreen(),
        artworkProvider: artworkProvider,
        collectiblesProvider: collectiblesProvider,
        themeProvider: themeProvider,
        navigationProvider: navigationProvider,
        web3Provider: web3Provider,
      ),
    );
    await _pumpFrames(tester);

    expect(find.text('Marketplace Series'), findsOneWidget);
    expect(find.text('Sculpture Series'), findsOneWidget);
    expect(find.text('Buy Now'), findsNothing);
    expect(find.text('Make Offer'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('desktop-editions-search')),
      'Sculpture',
    );
    await tester.pump();
    expect(find.text('Marketplace Series'), findsNothing);
    expect(find.text('Sculpture Series'), findsOneWidget);

    await tester.tap(find.byKey(const Key('desktop-editions-reset')));
    await tester.pump();
    expect(find.text('Marketplace Series'), findsOneWidget);
    expect(find.text('Sculpture Series'), findsOneWidget);

    await tester.tap(find.byKey(const Key('desktop-editions-listed-filter')));
    await tester.pump();
    expect(find.text('Marketplace Series'), findsOneWidget);
    expect(find.text('Sculpture Series'), findsNothing);

    await tester.tap(find.byKey(const Key('desktop-editions-reset')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('desktop-editions-ar-filter')));
    await tester.pump();
    expect(find.text('Marketplace Series'), findsNothing);
    expect(find.text('Sculpture Series'), findsOneWidget);

    await tester.tap(find.byKey(const Key('desktop-editions-reset')));
    await tester.pump();
    await tester.ensureVisible(find.descendant(
        of: find.byKey(const Key('desktop-editions-sort')),
        matching: find.text('Title')));
    await tester.tap(find.descendant(
        of: find.byKey(const Key('desktop-editions-sort')),
        matching: find.text('Title')));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Marketplace Series')).dx,
      lessThan(tester.getTopLeft(find.text('Sculpture Series')).dx),
    );

    final rows = find.descendant(
        of: find.byKey(const Key('desktop-editions-view-toggle')),
        matching: find.text('Rows'));
    await tester.ensureVisible(rows);
    await tester.tap(rows);
    await tester.pump();
    expect(find.byKey(const Key('desktop-editions-list')), findsOneWidget);
    expect(find.byKey(const Key('desktop-editions-grid')), findsNothing);
  });

  testWidgets('desktop details enumerate every edition token owned by wallet',
      (tester) async {
    final artworkProvider = ArtworkProvider();
    final collectiblesProvider = await _seedCollectibles(artworkProvider);
    final walletProvider = WalletProvider(deferInit: true)
      ..setCurrentWalletAddressForTesting('wallet-owner-1');

    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    await tester.pumpWidget(
      _buildApp(
        home: const DesktopMarketplaceScreen(),
        artworkProvider: artworkProvider,
        collectiblesProvider: collectiblesProvider,
        themeProvider: ThemeProvider(),
        navigationProvider: NavigationProvider(),
        web3Provider: Web3Provider(),
        walletProvider: walletProvider,
      ),
    );
    await _pumpFrames(tester);

    await tester.tap(find.text('Marketplace Series'));
    await tester.pumpAndSettle();

    final owned = collectiblesProvider
        .getCollectiblesByOwner('wallet-owner-1')
        .where(
            (item) => item.seriesId == collectiblesProvider.allSeries.first.id)
        .toList(growable: false);
    expect(owned, hasLength(2));
    for (final collectible in owned) {
      expect(find.text('No. ${collectible.tokenId}'), findsOneWidget);
    }
    // The shared sheet closes by its own mark, never by a filled button.
    expect(find.widgetWithText(KubusButton, 'Close'), findsNothing);
    final close = find.byTooltip('Close');
    expect(close, findsOneWidget);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.byType(KubusAlertDialog), findsNothing);
  });
}
