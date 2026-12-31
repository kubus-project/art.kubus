import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/collectibles_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/web3/wallet/nft_gallery.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';

const _first = 'A8FtJ7fvJHZfsmMLfT85rTE6itNCf4qu26A4nU9LeCZ2';
const _second = '11111111111111111111111111111111';

class _Api implements BackendApiService {
  final asked = <String>[];
  Completer<void>? gate;
  bool fails = false;
  List<Map<String, dynamic>> records = const [];

  @override
  Future<Map<String, dynamic>> getWalletCollectibleIndex(
    String walletAddress,
  ) async {
    asked.add(walletAddress);
    await gate?.future;
    if (fails) throw StateError('no answer');
    return <String, dynamic>{
      'data': <String, dynamic>{'collectibles': records},
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Wallet extends WalletProvider {
  _Wallet()
      : super(deferInit: true, solanaWalletService: SolanaWalletService());
  String? address;

  @override
  String? get currentWalletAddress => address;

  int refreshes = 0;

  @override
  Future<void> refreshData() async => refreshes++;

  void use(String? next) {
    address = next;
    notifyListeners();
  }
}

void main() {
  late _Api api;
  late _Wallet wallet;
  late CollectiblesProvider editions;

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<AppLocalizations> open(
    WidgetTester tester, {
    Widget page = const NFTGallery(),
    List<Map<String, dynamic>> records = const [],
  }) async {
    api = _Api()..records = records;
    wallet = _Wallet();
    editions = CollectiblesProvider(backendApiService: api);
    addTearDown(wallet.dispose);
    addTearDown(editions.dispose);
    final onError = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: page,
      size: const Size(390, 844),
      extraProviders: [
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider<CollectiblesProvider>.value(value: editions),
      ],
    );
    FlutterError.onError = onError;
    // A change told while the page is being built is never drawn in a release.
    expect(errors, isEmpty);
    return AppLocalizations.of(tester.element(find.byWidget(page)))!;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  testWidgets('a wallet restored later, and another one after it, are read',
      (tester) async {
    final l10n = await open(tester);
    expect(api.asked, isEmpty);

    wallet.use(_first);
    await settle(tester);
    expect(api.asked, [_first]);
    expect(find.text(l10n.walletHomeNoCollectiblesDescription), findsOneWidget);

    wallet.use(_second);
    await settle(tester);
    expect(api.asked, [_first, _second]);
    expect(find.text(l10n.walletHomeNoCollectiblesDescription), findsOneWidget);
    wallet.use(_second);
    await settle(tester);
    expect(api.asked, hasLength(2));
  });

  testWidgets('what another account left half read is read again',
      (tester) async {
    final l10n = await open(tester);
    api.gate = Completer<void>();
    wallet.use(_first);
    await settle(tester);
    editions.clearAccountScopedState();
    await settle(tester);
    expect(api.asked, [_first]);
    api.gate!.complete();
    await settle(tester);
    expect(api.asked, [_first, _first]);
    expect(find.text(l10n.walletHomeNoCollectiblesDescription), findsOneWidget);
  });

  testWidgets('refreshing the wallet page reads its editions again too',
      (tester) async {
    final l10n = await open(tester, page: const WalletHome());
    api.fails = true;
    wallet.use(_first);
    await settle(tester);
    expect(api.asked, [_first]);
    expect(editions.collectiblesReadFailedFor(_first), isTrue);

    await tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await settle(tester);
    expect(wallet.refreshes, 1);
    expect(api.asked, hasLength(2));

    api.fails = false;
    await tester.tap(find.byTooltip(l10n.commonMore));
    await settle(tester);
    tester
        .widget<KubusOptionRow>(
            find.widgetWithText(KubusOptionRow, l10n.commonRefresh))
        .onTap!();
    await tester.pumpAndSettle();
    expect(wallet.refreshes, 2);
    expect(api.asked, hasLength(3));
    expect(editions.hasReadCollectiblesOf(_first), isTrue);
  });

  testWidgets('an edition is shown although its artwork has not been read',
      (tester) async {
    final l10n = await open(tester, records: <Map<String, dynamic>>[
      <String, dynamic>{
        'artworkId': 'w-1',
        'collectibleId': 'artwork_collectible_w-1',
        'seriesId': 'artwork_series_w-1',
        'tokenId': '1',
        'ownerAddress': _first,
        'creatorAddress': _first,
        'status': 'minted',
        'mintedAt': '2026-12-01T10:00:00.000Z',
        'mintAddress': 'mint-1',
        'title': 'Light over water',
      },
    ]);
    wallet.use(_first);
    await settle(tester);
    expect(find.text('Light over water'), findsOneWidget);
    expect(find.text(l10n.walletHomeNoCollectiblesDescription), findsNothing);

    // No transaction is known for it, so nothing is said about one, and the
    // edition itself opens the work it was made of.
    expect(find.textContaining(l10n.walletGalleryTokenId('1')), findsOneWidget);
    expect(find.textContaining('ransaction'), findsNothing);
    final row = tester.widget<KubusPressable>(
      find.ancestor(
        of: find.text('Light over water'),
        matching: find.byType(KubusPressable),
      ),
    );
    expect(row.onPressed, isNotNull);

    // An address with other capital letters is another wallet.
    expect(editions.getCollectiblesByOwner(_first), hasLength(1));
    expect(editions.getCollectiblesByOwner(_first.toLowerCase()), isEmpty);
    final entry = editions
        .getMarketplaceEntryForCollectible(editions.allCollectibles.single)!;
    expect(entry.title, 'Light over water');
    // One token in a wallet does not say how many there are.
    expect(entry.totalSupply, isNull);
    expect(entry.mintedCount, isNull);
    expect(entry.isSoldOut, isFalse);
  });
}
