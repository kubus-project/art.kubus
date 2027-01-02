import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'store_profile_test_helpers.dart';
import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart';
import '../screens/identity/identity_test_wallets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  storeProfileWidgetTest(
      'store app shell and home render for a signed-out visitor',
      (tester) async {
    final errors = await pumpProductSurface(
      tester,
      child: const HomeScreen(),
    );

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(errors, isEmpty);
    expect(tester.takeException(), isNull);
  });

  storeProfileWidgetTest('store home counts nothing by a linked wallet',
      (tester) async {
    // An account that also has a wallet.
    const account = '11111111-1111-4111-8111-111111111111';
    final owner = qaOwner().copyWith(id: account, userId: account);
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const HomeScreen(),
      size: const Size(390, 2400),
      signedInProfile: owner,
      extraProviders: heldWalletProviders(owner.walletAddress),
    );
    FlutterError.onError = prior;

    final tabs = tester.widget<HomeTabs>(find.byType(HomeTabs));
    expect((tabs.stats as PhoneHomeSummary).metrics.key,
        ValueKey<String>('home-metrics:${owner.accountId}:'));
    expect(find.byType(HomeWallet), findsNothing);
  });

  storeProfileWidgetTest(
      'store app shell and home render for a walletless account',
      (tester) async {
    final errors = await pumpProductSurface(
      tester,
      child: const HomeScreen(),
      signedInProfile: qaOwner().copyWith(walletAddress: ''),
    );

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(errors, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
