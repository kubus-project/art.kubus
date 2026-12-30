import 'dart:convert';

import 'package:art_kubus/providers/account_security_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/browser_session_backend_test.dart' show HeldSignInPreference;
import '../helpers/secure_storage_absent.dart';
import '../support/account_security_answers.dart';
import '../support/account_session_fixture.dart';

String get _key =>
    'artwork_view_history_v1.${BackendApiService().authAccountKey}';

String _viewed(String id, int daysAgo) => jsonEncode({
      'artworkId': id,
      'viewedAt':
          DateTime.now().subtract(Duration(days: daysAgo)).toIso8601String(),
    });

void _seed() => SharedPreferences.setMockInitialValues({
      _key: [_viewed('new', 1), _viewed('old', 120)],
    });

Future<List<String>> _stored() async {
  final prefs = await SharedPreferences.getInstance();
  return [
    for (final raw in prefs.getStringList(_key) ?? <String>[])
      (jsonDecode(raw) as Map)['artworkId'] as String,
  ];
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

AccountSecurityProvider _security(AccountSecurityFetch fetch) {
  final security =
      AccountSecurityProvider(api: BackendApiService(), fetch: fetch)
        ..bindAccount(
            accountId: 'account-a', isSignedIn: true, hasAccountToken: true);
  addTearDown(security.dispose);
  return security;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ArtworkProvider artworks;

  setUp(() {
    installEmptySecureStorage();
    AccountSessionFixture.start(accountId: 'account-a');
    addTearDown(AccountSessionFixture.end);
    _seed();
    artworks = ArtworkProvider();
    addTearDown(artworks.dispose);
  });

  test('B opens History while the A purge is stalled', () async {
    final held = HeldSignInPreference('account_cache_purge_pending_v1')
      ..install();
    final prefs = await SharedPreferences.getInstance();
    final history = [_viewed('private-a', 1)];
    final previous = _key;
    await prefs.setStringList(
        'artwork_view_history_v1.guest.local', [_viewed('guest-view', 1)]);
    await prefs.setStringList(_key, history);
    // Old installations also have this list with no owner.
    await prefs.setStringList('artwork_view_history_v1', history);
    await artworks.ensureHistoryLoaded();
    expect(artworks.viewHistoryEntries.single.artworkId, 'private-a');
    final change = BackendApiService()
        .setAuthToken(AccountSessionFixture.jwt(accountId: 'account-b'));
    try {
      await _settle();
      expect(held.started, isTrue);
      expect(BackendApiService().authAccountKey, isEmpty);
      await artworks.ensureHistoryLoaded();
      expect(artworks.historyLoaded, isTrue);
      // Nobody is signed in while B waits: what shows is the guest list, which
      // the held clean-up has not removed yet. Nothing of A.
      expect(
          artworks.viewHistoryEntries.map((e) => e.artworkId), ['guest-view']);
    } finally {
      if (!held.release.isCompleted) held.release.complete();
    }
    await change;
    await _settle();
    expect(artworks.viewHistoryEntries, isEmpty);
    // What is stored, not the copy this test read before the switch.
    expect((await held.getAll()).keys,
        isNot(contains('flutter.artwork_view_history_v1')));
    expect((await held.getAll()).keys, isNot(contains('flutter.$previous')));
    expect((await held.getAll()).keys,
        isNot(contains('flutter.artwork_view_history_v1.guest.local')));
    await BackendApiService()
        .setAuthToken(AccountSessionFixture.jwt(accountId: 'account-a'));
    await _settle();
    await artworks.ensureHistoryLoaded();
    expect(artworks.viewHistoryEntries, isEmpty);
  });

  test('a held purge of A leaves what B has looked at since', () async {
    final held = HeldSignInPreference('account_cache_purge_pending_v1')
      ..install();
    final prefs = await SharedPreferences.getInstance();
    final previous = _key;
    await prefs.setStringList(previous, [_viewed('private-a', 1)]);
    final change = BackendApiService()
        .setAuthToken(AccountSessionFixture.jwt(accountId: 'account-b'));
    try {
      await _settle();
      expect(held.started, isTrue);
      expect(BackendApiService().authAccountKey, isEmpty);
      await artworks.ensureHistoryLoaded();
      expect(artworks.viewHistoryEntries, isEmpty);
    } finally {
      if (!held.release.isCompleted) held.release.complete();
    }
    await change;
    await _settle();
    expect(BackendApiService().authAccountKey, 'account-b');
    final own = AccountIdentity.viewHistoryKey;
    expect(own, isNot(previous));
    await prefs.setStringList(own, [_viewed('seen-by-b', 0)]);
    final stored = await held.getAll();
    expect(stored.keys, isNot(contains('flutter.$previous')));
    expect(stored.keys, contains('flutter.$own'));
  });

  test('first wallet preserves the account list until sign-out', () async {
    final prefs = await SharedPreferences.getInstance();
    const guest = 'artwork_view_history_v1.guest.local';
    await prefs.setStringList(guest, [_viewed('guest', 1)]);
    final previous = _key;
    await artworks.ensureHistoryLoaded();
    expect(artworks.viewHistoryEntries, hasLength(2));
    final api = BackendApiService();
    await api.setAuthToken(AccountSessionFixture.jwt(
        accountId: 'account-a',
        wallet: 'walletlinkedtestaddress0000000000001'));
    await _settle();
    expect(await _stored(), ['new', 'old']);
    await api.clearAuth();
    expect(prefs.containsKey(previous), isFalse);
    // Ruling AP-4 4H A: one clean-up for a sign-out and a switch, and with no
    // account key left the guest list goes too.
    expect(prefs.containsKey(guest), isFalse);
    await api.setAuthToken(AccountSessionFixture.jwt(accountId: 'account-a'));
    await artworks.ensureHistoryLoaded();
    expect(artworks.viewHistoryEntries, isEmpty);
  });

  test('prunes what is older than the cutoff and keeps the rest', () async {
    await artworks.pruneViewHistoryOlderThan(
        DateTime.now().subtract(const Duration(days: 90)));

    expect(artworks.viewHistoryEntries.map((e) => e.artworkId), ['new']);
    expect(await _stored(), ['new']);
  });

  test('uses the choice the server says is in force', () async {
    final security = _security(() async =>
        accountSecurityAnswer(activityRetention: retentionBlock(days: 90)));
    await _settle();

    artworks.bindAccountSecurity(security);
    await _settle();

    expect(await _stored(), ['new']);
  });

  for (final (name, fetch) in <(String, AccountSecurityFetch)>[
    (
      'a choice that still waits',
      () async => accountSecurityAnswer(
          activityRetention: retentionBlock(
              days: 90, effectiveFrom: '2026-12-23T10:00:00.000Z'))
    ),
    (
      'keeping everything',
      () async => accountSecurityAnswer(activityRetention: retentionBlock())
    ),
    ('no answer', () async => throw const AccountSecurityHttpException(503)),
  ]) {
    test('prunes nothing with $name', () async {
      final security = _security(fetch);
      await _settle();

      artworks.bindAccountSecurity(security);
      await _settle();

      expect(await _stored(), ['new', 'old']);
    });
  }

  for (final (name, block) in <(String, Map<String, dynamic>)>[
    // The device is a year ahead of the server; what it stored is a day old.
    (
      'a device a year ahead of the server',
      retentionBlock(
          days: 90,
          asOf: DateTime.now()
              .subtract(const Duration(days: 365))
              .toUtc()
              .toIso8601String())
    ),
    ('no server time', retentionBlock(days: 90)..remove('asOf')),
    ('a server time that is none', retentionBlock(days: 90, asOf: 'x')),
  ]) {
    test('takes nothing that is a day old, or nothing at all: $name', () async {
      SharedPreferences.setMockInitialValues({
        _key: [_viewed('new', 1), _viewed('old', 1)],
      });
      final security = _security(
          () async => accountSecurityAnswer(activityRetention: block));
      await _settle();

      artworks.bindAccountSecurity(security);
      await _settle();

      expect(await _stored(), ['new', 'old']);
    });
  }

  test("never prunes another account's history by an old answer", () async {
    final security = _security(() async =>
        accountSecurityAnswer(activityRetention: retentionBlock(days: 90)));
    await _settle();
    // Another account signs in before the security provider is bound again.
    AccountSessionFixture.start(accountId: 'account-b');
    await _settle();
    _seed();

    artworks.bindAccountSecurity(security);
    await _settle();

    expect(await _stored(), ['new', 'old']);
  });
}
