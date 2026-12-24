import 'dart:async';

import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
  });

  tearDown(AccountIdentity.resetForTesting);

  testWidgets('a new account starts Saved after the earlier read failed',
      (tester) async {
    AccountIdentity.setAccountKey('saved-account-a');
    final provider = _AccountSwitchSavedItemsProvider(failFirstRead: true);
    addTearDown(provider.dispose);

    final errors = await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    expect(errors, isEmpty);
    await tester.pump();
    await tester.pump();
    expect(provider.initializeCalls, 1);
    expect(find.text('This did not load.'), findsOneWidget);

    AccountIdentity.setAccountKey('saved-account-b');
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    await tester.pump();

    expect(provider.initializeCalls, 2);
    expect(find.text('This did not load.'), findsNothing);
    expect(
      find.text(
          'Save artworks, institutions and other items to find them here later.'),
      findsOneWidget,
    );
  });

  testWidgets('a late failed read from the old account changes nothing',
      (tester) async {
    AccountIdentity.setAccountKey('saved-account-a');
    final provider = _AccountSwitchSavedItemsProvider();
    addTearDown(provider.dispose);

    final errors = await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    expect(errors, isEmpty);
    await tester.pump();
    expect(provider.initializeCalls, 1);

    AccountIdentity.setAccountKey('saved-account-b');
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    await tester.pump();
    expect(provider.initializeCalls, 2);

    provider.firstRead.completeError(StateError('account A read failed'));
    await tester.pump();
    await tester.pump();

    expect(find.text('This did not load.'), findsNothing);
    expect(
      find.text(
          'Save artworks, institutions and other items to find them here later.'),
      findsOneWidget,
    );
  });
}

class _AccountSwitchSavedItemsProvider extends SavedItemsProvider {
  _AccountSwitchSavedItemsProvider({this.failFirstRead = false});

  final bool failFirstRead;
  final Completer<void> firstRead = Completer<void>();
  int initializeCalls = 0;
  bool _initialized = false;

  @override
  bool get isInitialized => _initialized;

  @override
  int get totalSavedCount => 0;

  @override
  bool get syncFailed => false;

  @override
  Future<void> initialize({bool syncBackend = true}) {
    initializeCalls += 1;
    if (initializeCalls == 1) {
      if (failFirstRead) {
        return Future<void>.error(StateError('account A read failed'));
      }
      return firstRead.future;
    }
    _initialized = true;
    notifyListeners();
    return Future<void>.value();
  }
}
