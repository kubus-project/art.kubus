import 'package:art_kubus/screens/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'store_profile_test_helpers.dart';
import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart';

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
