import 'dart:async';

import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/types.dart';

const _visitCountsStorageKey = 'flutter.screen_visit_counts';
const _lastVisitStorageKey = 'flutter.screen_last_visit_times';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('a visit before provider initialization is added to stored counts',
      () async {
    final store = _VisitCountStore(_initialValues(), holdRead: true);
    SharedPreferencesStorePlatform.instance = store;
    final navigation = NavigationProvider();
    addTearDown(navigation.dispose);

    navigation.trackScreenVisit('community');
    final initialization = navigation.initialize();
    await store.readStarted.future;
    expect(store.writeCount, 0);

    store.releaseRead.complete();
    await initialization;

    expect(navigation.visitCounts['community'], 6);
    expect(navigation.visitCounts['profile'], 2);
    expect(store.value(_visitCountsStorageKey), 'community:6,profile:2');
  });

  test('a visit during a held stored-count read is retained', () async {
    final store = _VisitCountStore(_initialValues(), holdRead: true);
    SharedPreferencesStorePlatform.instance = store;
    final navigation = NavigationProvider();
    addTearDown(navigation.dispose);

    final initialization = navigation.initialize();
    await store.readStarted.future;
    navigation.trackScreenVisit('community');
    expect(store.writeCount, 0);

    store.releaseRead.complete();
    await initialization;

    expect(navigation.visitCounts['community'], 6);
    expect(navigation.visitCounts['profile'], 2);
    expect(store.value(_visitCountsStorageKey), 'community:6,profile:2');
  });

  test('two quick visits are both added to stored counts', () async {
    final store = _VisitCountStore(_initialValues(), holdRead: true);
    SharedPreferencesStorePlatform.instance = store;
    final navigation = NavigationProvider();
    addTearDown(navigation.dispose);

    navigation.trackScreenVisit('community');
    navigation.trackScreenVisit('community');
    final initialization = navigation.initialize();
    await store.readStarted.future;
    expect(store.writeCount, 0);

    store.releaseRead.complete();
    await initialization;

    expect(navigation.visitCounts['community'], 7);
    expect(navigation.visitCounts['profile'], 2);
    expect(store.value(_visitCountsStorageKey), 'community:7,profile:2');
  });

  test('a failed stored-count read keeps visits in memory and writes nothing',
      () async {
    final initialValues = _initialValues();
    final store = _VisitCountStore(initialValues, failRead: true);
    SharedPreferencesStorePlatform.instance = store;
    final navigation = NavigationProvider();
    addTearDown(navigation.dispose);

    navigation.trackScreenVisit('community');
    await navigation.initialize();

    expect(navigation.visitCounts['community'], 1);
    expect(navigation.visitCounts['profile'], isNull);
    expect(store.writeCount, 0);
    expect(store.snapshot, initialValues);
  });

  test('visit counts do not cross an account change during initialization',
      () async {
    addTearDown(AccountIdentity.resetForTesting);
    final store = _VisitCountStore(_initialValues(), holdRead: true);
    SharedPreferencesStorePlatform.instance = store;
    final navigation = NavigationProvider();
    addTearDown(navigation.dispose);
    AccountIdentity.setAccountKey('account-a');

    final initialization = navigation.initialize();
    await store.readStarted.future;
    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();
    store.releaseRead.complete();
    await initialization;

    expect(navigation.visitCounts, isEmpty);
    expect(navigation.frequentScreens, hasLength(4));
    expect(store.value(_visitCountsStorageKey), isNull);
    expect(store.value(_lastVisitStorageKey), isNull);
  });

  test('signing in keeps the visit counts and signing out ends them', () async {
    addTearDown(AccountIdentity.resetForTesting);
    final store = _VisitCountStore(_initialValues());
    SharedPreferencesStorePlatform.instance = store;
    final navigation = NavigationProvider();
    addTearDown(navigation.dispose);
    await navigation.initialize();

    AccountIdentity.setAccountKey('account-a');
    expect(navigation.visitCounts['community'], 5);

    AccountIdentity.setAccountKey('');
    AccountIdentity.notifyListenersChanged();
    await AccountIdentity.runCleanup(
      AccountCleanupKind.session,
      AccountIdentity.purgeChangedAccount,
    );
    expect(navigation.visitCounts, isEmpty);
    expect(store.value(_visitCountsStorageKey), isNull);
    expect(store.value(_lastVisitStorageKey), isNull);

    navigation.trackScreenVisit('events');
    await Future<void>.delayed(Duration.zero);
    expect(store.value(_visitCountsStorageKey), 'events:1');
  });
}

Map<String, Object> _initialValues() {
  final now = DateTime.now().millisecondsSinceEpoch;
  return <String, Object>{
    _visitCountsStorageKey: 'community:5,profile:2',
    _lastVisitStorageKey: 'community:$now,profile:$now',
  };
}

class _VisitCountStore extends InMemorySharedPreferencesStore {
  _VisitCountStore(
    super.initialValues, {
    this.holdRead = false,
    this.failRead = false,
  })  : _snapshot = Map<String, Object>.from(initialValues),
        super.withData();

  final bool holdRead;
  final bool failRead;
  final Map<String, Object> _snapshot;
  final Completer<void> readStarted = Completer<void>();
  final Completer<void> releaseRead = Completer<void>();
  int writeCount = 0;

  Map<String, Object> get snapshot =>
      Map<String, Object>.unmodifiable(_snapshot);

  Object? value(String key) => _snapshot[key];

  @override
  Future<Map<String, Object>> getAllWithParameters(
    GetAllParameters parameters,
  ) async {
    if (!readStarted.isCompleted) readStarted.complete();
    if (holdRead) await releaseRead.future;
    if (failRead) throw StateError('stored visit counts unavailable');
    return super.getAllWithParameters(parameters);
  }

  @override
  Future<bool> remove(String key) {
    _snapshot.remove(key);
    return super.remove(key);
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    writeCount++;
    final stored = await super.setValue(valueType, key, value);
    _snapshot[key] = value;
    return stored;
  }
}
