import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/features/web3/wallet_edition_inventory.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/collectible.dart';
import 'package:art_kubus/providers/attestation_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collectibles_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_wallet_screen.dart';
import 'package:art_kubus/widgets/wallet_custody_status_panel.dart';
import 'package:art_kubus/widgets/common/kubus_dropdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/stored_editions.dart';

class _WalletWithIdentity extends WalletProvider {
  _WalletWithIdentity() : super(deferInit: true);

  static const String address = 'wallet-owner';

  @override
  WalletAuthoritySnapshot get authority => const WalletAuthoritySnapshot(
        state: WalletAuthorityState.localSignerReady,
        signerSource: WalletSignerSource.local,
        walletAddress: address,
        hasLocalSigner: true,
        hasExternalSigner: false,
        externalWalletConnected: false,
        externalWalletName: null,
        hasEncryptedBackup: false,
        encryptedBackupStatusKnown: true,
        hasPasskeyProtection: false,
        mnemonicBackupRequired: false,
        recoveryNeeded: false,
      );

  @override
  String? get currentWalletAddress => address;

  @override
  String get currentSolanaNetwork => 'devnet';

  // The fixture is a restored, linked wallet. Without this, the session phase
  // defaults to idle, which the presentation resolver (#400) correctly maps to
  // "unknown", so the desktop screen shows its loading branch instead of the
  // wallet this test is about.
  @override
  WalletSessionPhase get sessionPhase => WalletSessionPhase.ready;

  @override
  bool get hasWalletIdentity => true;

  @override
  bool get canTransact => true;
}

Future<CollectiblesProvider> _ownedEditionProvider() async {
  final artworkProvider = ArtworkProvider();
  artworkProvider.addOrUpdateArtwork(
    Artwork(
      id: 'art-owned',
      title: 'Owned Edition Artwork',
      artist: 'Owner Artist',
      description: 'Canonical wallet inventory test.',
      imageUrl: '/uploads/owned-edition.png',
      position: const LatLng(46, 14),
      rewards: 0,
      createdAt: DateTime.utc(2026, 8, 1),
      category: 'Sculpture',
    ),
  );
  final provider = CollectiblesProvider()..bindArtworkProvider(artworkProvider);
  final series = await provider.createNFTSeries(
    artworkId: 'art-owned',
    name: 'Owned Edition Series',
    description: 'Series held by the active wallet.',
    creatorAddress: 'creator-wallet',
    totalSupply: 3,
    rarity: CollectibleRarity.rare,
    mintPrice: 0,
    imageUrl: '/uploads/owned-edition.png',
  );
  await provider.mintCollectible(
    seriesId: series.id,
    ownerAddress: _WalletWithIdentity.address,
    transactionHash: 'tx-owned-edition',
  );
  return provider;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  TestWidgetsFlutterBinding.ensureInitialized();

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets(
        'desktop wallet is Devnet only and uses canonical editions (${locale.languageCode})',
        (tester) async {
      final collectibles = await _ownedEditionProvider();
      final canonicalOwned = WalletEditionInventory.resolve(
        collectiblesProvider: collectibles,
        walletAddress: _WalletWithIdentity.address,
      );
      expect(canonicalOwned, hasLength(1));
      expect(
        collectibles.allSeries
            .any((series) => series.id == canonicalOwned.single.seriesId),
        isTrue,
      );
      final wallet = _WalletWithIdentity();
      final theme = ThemeProvider();
      // The window itself, so that the page's grid sees a desktop.
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeProvider>.value(value: theme),
            ChangeNotifierProvider<NavigationProvider>(
              create: (_) => NavigationProvider(),
            ),
            ChangeNotifierProvider<ProfileProvider>(
              create: (_) => ProfileProvider(),
            ),
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
            // The app provides it at its root; the badges panel reads it.
            ChangeNotifierProvider<AttestationProvider>(
              create: (_) => AttestationProvider(),
            ),
            ChangeNotifierProvider<CollectiblesProvider>.value(
              value: collectibles,
            ),
          ],
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routes: {
              '/connect-wallet': (_) => const Scaffold(),
              '/import-wallet': (_) => const Scaffold(),
            },
            home: const DesktopWalletScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(DesktopWalletScreen)),
      )!;

      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is KubusDropdown<String> &&
              widget.items.any(
                (item) => item.value == 'mainnet' || item.value == 'testnet',
              ),
        ),
        findsNothing,
      );
      // The head and the Network row use the same words (V3 point 11e).
      expect(find.text(l10n.walletHomeTestNetworkLabel), findsNWidgets(2));
      expect(find.text(l10n.walletHomeEditionsAction), findsOneWidget);
      expect(find.text(l10n.walletHomeDigitalEditionsLabel), findsOneWidget);
      expect(find.byType(WalletCustodyStatusPanel), findsOneWidget);
      expect(find.text(l10n.walletHomeDesktopTabStaking), findsNothing);
      expect(find.textContaining(RegExp('stak', caseSensitive: false)),
          findsNothing);
    });
  }
}
