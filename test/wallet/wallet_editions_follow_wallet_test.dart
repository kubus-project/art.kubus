import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/collectibles_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/web3/wallet/nft_gallery.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';

const _first = 'a8ftj7fvjhzfsmmlft85rte6itncf4qu26a4nu9lecz2';
const _second = '11111111111111111111111111111111';

class _Api implements BackendApiService {
  final asked = <String>[];
  Completer<void>? gate;
  bool fails = false;

  @override
  Future<Map<String, dynamic>> getWalletCollectibleIndex(
    String walletAddress,
  ) async {
    asked.add(walletAddress.toLowerCase());
    await gate?.future;
    if (fails) throw StateError('no answer');
    return <String, dynamic>{
      'data': <String, dynamic>{'collectibles': <dynamic>[]},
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
  }) async {
    api = _Api();
    wallet = _Wallet();
    editions = CollectiblesProvider(backendApiService: api);
    addTearDown(wallet.dispose);
    addTearDown(editions.dispose);
    final onError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: page,
      size: const Size(390, 844),
      extraProviders: [
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider<CollectiblesProvider>.value(value: editions),
      ],
    );
    FlutterError.onError = onError;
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
        .widget<MenuItemButton>(
            find.widgetWithText(MenuItemButton, l10n.commonRefresh))
        .onPressed!();
    await settle(tester);
    expect(wallet.refreshes, 2);
    expect(api.asked, hasLength(3));
    expect(editions.hasReadCollectiblesOf(_first), isTrue);
  });
}
