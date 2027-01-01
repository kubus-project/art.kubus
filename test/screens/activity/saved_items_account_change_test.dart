import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:flutter/material.dart';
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
      find.textContaining('Nothing saved yet.'),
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
      find.textContaining('Nothing saved yet.'),
      findsOneWidget,
    );
  });

  testWidgets('a removal the account change cancelled says nothing',
      (tester) async {
    AccountIdentity.setAccountKey('saved-account-a');
    final provider = _HeldRemovalProvider();
    addTearDown(provider.dispose);
    final previousOnError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      size: const Size(1440, 900),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    FlutterError.onError = previousOnError;
    // An artist and a marker open; a group has no page behind its id.
    // The picture and the words of one record lead to the same place.
    Iterable<VoidCallback?> ways(String name) => tester
        .widgetList<KubusPressable>(find.byWidgetPredicate(
          (w) => w is KubusPressable && w.label.startsWith(name),
        ))
        .map((w) => w.onPressed);
    expect(ways('artist record'), [isNotNull, isNotNull]);
    expect(ways('marker record'), [isNotNull, isNotNull]);
    expect(ways('group record'), [isNull, isNull]);

    await tester.tap(find.byTooltip(RegExp(r'^Remove .+ from Saved$')).first);
    await tester.pump();
    expect(provider.removals, 1);
    AccountIdentity.setAccountKey('saved-account-b');
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    provider.removal.completeError(StateError('the account changed'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Something went wrong. Please try again.'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  for (final (error, says) in <(Object, bool)>[
    (StateError('a page was not read'), true),
    (const SavedItemsOperationCancelled(), false),
  ]) {
    testWidgets('clearing that ends with $error says so: $says',
        (tester) async {
      AccountIdentity.setAccountKey('saved-account-a');
      final provider = _HeldRemovalProvider()..clearError = error;
      addTearDown(provider.dispose);
      final previousOnError = FlutterError.onError;
      await pumpProductSurface(
        tester,
        child: const SavedItemsScreen(),
        size: const Size(1440, 900),
        extraProviders: [
          ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
        ],
      );
      FlutterError.onError = previousOnError;
      final l10n = lookupAppLocalizations(const Locale('en'));

      unawaited(showSavedItemsClearAllDialog(
        tester.element(find.byType(SavedItemsScreen)),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.savedItemsClearAllDialogAction).last);
      await tester.pumpAndSettle();

      expect(find.text(l10n.savedItemsClearedToast), findsNothing);
      expect(
        find.text(l10n.commonActionFailedToast),
        says ? findsOneWidget : findsNothing,
      );
    });
  }
}

class _HeldRemovalProvider extends SavedItemsProvider {
  final Completer<void> removal = Completer<void>();
  int removals = 0;
  Object? clearError;
  final _records = [
    for (final type in const [
      SavedItemType.artist,
      SavedItemType.marker,
      SavedItemType.group,
    ])
      SavedItemRecord(
        type: type,
        id: '${type.name}-1',
        savedAt: DateTime.utc(2026, 12, 1),
        title: '${type.name} record',
      ),
  ];
  @override
  bool get isInitialized => true;
  @override
  bool get syncFailed => false;
  @override
  int get totalSavedCount => _records.length;
  @override
  bool hasMore(SavedItemType type) => false;
  @override
  List<SavedItemRecord> getSavedItems({SavedItemType? type}) => [
        for (final r in _records)
          if (type == null || r.type == type) r
      ];
  @override
  Future<void> removeItem(SavedItemType type, String id) {
    removals += 1;
    return removal.future;
  }

  @override
  Future<void> clearAll() async => throw clearError!;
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
