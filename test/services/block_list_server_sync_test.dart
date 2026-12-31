import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/block_server.dart';

const _accountA = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
const _accountB = '1c2d3e4f-5a6b-4c7d-8e9f-0a1b2c3d4e5f';
const _person = '0b9e8d7c-6a5b-4c3d-9e2f-1a2b3c4d5e6f';
const _other = '2d3e4f5a-6b7c-4d9e-8f1a-2b3c4d5e6f70';
const _personWallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
const _otherWallet = '8xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';

/// Lets the reads that nobody waits for finish.
Future<void> _settle() async {
  for (var i = 0; i < 40; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

String _deviceKey(String account) => AccountIdentity.scopedKey(
      AccountIdentity.blockedWalletsKey,
      accountKey: account,
    )!;

Future<Set<String>> _stored(String account) async {
  final prefs = await SharedPreferences.getInstance();
  return AccountIdentity.decodeWalletList(prefs.getString(_deviceKey(account)));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;
  late BlockListService service;
  late FakeBlockServer server;

  /// Holds the first list read until it is completed.
  Completer<void>? heldRead;
  late Completer<void> readStarted;

  /// Holds this device's own blocks on their way until it is completed.
  Completer<void>? heldImport;
  Completer<void>? heldDelete;
  late Completer<void> deleteStarted;

  /// Fails the reads of the list only; a block or an unblock is answered.
  var failingReads = false;

  void deviceHolds(Map<String, List<String>> blocks) {
    SharedPreferences.setMockInitialValues(<String, Object>{
      for (final entry in blocks.entries)
        _deviceKey(entry.key): jsonEncode(entry.value),
    });
  }

  setUp(() {
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    api = BackendApiService();
    api.resetCredentialStoreForTesting();
    service = BlockListService();
    server = FakeBlockServer()
      ..know(userId: _person, wallet: _personWallet)
      ..know(userId: _other, wallet: _otherWallet);
    heldRead = null;
    heldImport = null;
    heldDelete = null;
    deleteStarted = Completer<void>();
    failingReads = false;
    readStarted = Completer<void>();
    api.setHttpClient(MockClient((request) async {
      if (failingReads && request.method == 'GET') {
        return http.Response('{"success":false}', 503);
      }
      if (request.url.path.endsWith('/import')) await heldImport?.future;
      final answer = server.answer(request);
      final deleteGate = heldDelete;
      if (request.method == 'DELETE' && deleteGate != null) {
        heldDelete = null;
        deleteStarted.complete();
        await deleteGate.future;
      }
      final held = heldRead;
      if (held != null && request.method == 'GET') {
        heldRead = null;
        readStarted.complete();
        await held.future;
      }
      return answer ?? http.Response('{"success":true,"data":[]}', 200);
    }));
    api.setAuthTokenForTesting(null);
    service.setReadAccountSetOverrideForTesting(null);
  });

  tearDown(() async {
    await _settle();
    api.setAuthTokenForTesting(null);
    AccountIdentity.resetForTesting();
    service.setReadAccountSetOverrideForTesting(null);
    api.setHttpClient(createPlatformHttpClient());
  });

  test('signing in reads the list, before any feed asks for it', () async {
    server.entriesOf(_accountA).add(server.accounts[_person]!);

    AccountSessionFixture.start(accountId: _accountA);
    await _settle();

    expect(service.currentlyBlocks(accountId: _person), isTrue);
    expect(service.currentlyBlocks(wallet: _personWallet), isTrue);
    expect(await _stored(_accountA), <String>{_person, _personWallet});
  });

  test('a feed gets the device copy at once and hears of the server list',
      () async {
    deviceHolds(<String, List<String>>{
      _accountA: <String>[_personWallet],
    });
    server.know(wallet: _personWallet, userId: _person);
    server.entriesOf(_accountA).add(server.accounts[_other]!);
    final held = heldRead = Completer<void>();
    AccountSessionFixture.start(accountId: _accountA);

    // The network has not answered yet.
    expect(await service.readBlockedWallets(), <String>{_personWallet});
    await readStarted.future;
    var told = 0;
    void listener() => told += 1;
    service.addListener(listener);
    addTearDown(() => service.removeListener(listener));
    held.complete();
    await _settle();

    expect(told, 1);
    expect(
      await service.readBlockedWallets(),
      <String>{_person, _personWallet, _other, _otherWallet},
    );
  });

  test('a first read without a device copy waits for the server list',
      () async {
    server.entriesOf(_accountA).add(server.accounts[_person]!);
    final held = heldRead = Completer<void>();
    AccountSessionFixture.start(accountId: _accountA);
    await readStarted.future;

    var completed = false;
    final firstRead = service.readBlockedWallets().then((blocked) {
      completed = true;
      return blocked;
    });
    await _settle();
    expect(completed, isFalse,
        reason: 'an unknown list cannot be presented as a verified empty list');

    held.complete();
    expect(await firstRead, <String>{_person, _personWallet});
  });

  test('an earlier A sign-in read cannot replace A after returning from B',
      () async {
    final oldAnswer = heldRead = Completer<void>();
    AccountSessionFixture.start(accountId: _accountA);
    await readStarted.future;
    final oldRead = service.readBlockedWallets();

    // A switch of accounts is announced by the session, as in the app.
    void switchTo(String account) {
      AccountSessionFixture.start(accountId: account);
      AccountIdentity.notifyListenersChanged();
    }

    switchTo(_accountB);
    await _settle();
    server.entriesOf(_accountA).add(server.accounts[_person]!);
    switchTo(_accountA);
    await _settle();
    expect(
        await service.readBlockedWallets(), <String>{_person, _personWallet});

    oldAnswer.complete();
    await oldRead;
    await _settle();

    expect(service.currentlyBlocks(accountId: _person), isTrue);
    expect(await _stored(_accountA), <String>{_person, _personWallet});
    expect(
        await service.readBlockedWallets(), <String>{_person, _personWallet});
  });

  test('a first read without a device copy reports a failed server list',
      () async {
    server.failing = true;
    AccountSessionFixture.start(accountId: _accountA);

    await expectLater(service.readBlockedWallets(), throwsStateError);
  });

  test('without the server the device copy stays, and the next read asks again',
      () async {
    deviceHolds(<String, List<String>>{
      _accountA: <String>[_personWallet],
    });
    server.failing = true;
    AccountSessionFixture.start(accountId: _accountA);
    await _settle();
    expect(await service.readBlockedWallets(), <String>{_personWallet});
    expect(await _stored(_accountA), <String>{_personWallet});
    await _settle();

    server.failing = false;
    await service.readBlockedWallets();
    await _settle();

    expect(server.imports, <List<String>>[
      <String>[_personWallet],
    ]);
    expect(
      await service.readBlockedWallets(),
      <String>{_person, _personWallet},
    );
  });

  test('each account hands over its own blocks once, and a guest none',
      () async {
    deviceHolds(<String, List<String>>{
      _accountA: <String>[_personWallet, 'wallet-without-account'],
      _accountB: <String>[_otherWallet],
    });
    await service.blockWallet('blocked-by-a-guest');
    await _settle();
    expect(server.requests, isEmpty);

    AccountSessionFixture.start(accountId: _accountA);
    await _settle();
    // Who the server does not know stays hidden on this device.
    expect(
      await service.readBlockedWallets(),
      <String>{_person, _personWallet, 'wallet-without-account'},
    );
    // A later read must not resend the imported device list.
    service.setReadAccountSetOverrideForTesting(null);
    await service.readBlockedWallets();
    await _settle();
    expect(server.imports, <List<String>>[
      <String>[_personWallet, 'wallet-without-account'],
    ]);
    expect(
        await service.readBlockedWallets(), contains('wallet-without-account'));

    AccountSessionFixture.start(accountId: _accountB);
    AccountIdentity.notifyListenersChanged();
    await _settle();
    expect(server.imports.last, <String>[_otherWallet]);
    expect(await service.readBlockedWallets(), <String>{_other, _otherWallet});
  });

  test('a block the server never knew is lifted on this device', () async {
    deviceHolds(<String, List<String>>{
      _accountA: <String>[_personWallet, 'wallet-without-account'],
    });
    AccountSessionFixture.start(accountId: _accountA);
    await _settle();

    expect(await service.unblockWallet('wallet-without-account'), isTrue);
    expect(await _stored(_accountA), <String>{_person, _personWallet});
    // Read again from the start, it does not come back.
    service.setReadAccountSetOverrideForTesting(null);
    await service.readBlockedWallets();
    await _settle();
    expect(
        await service.readBlockedWallets(), <String>{_person, _personWallet});

    // One the server does hold stays until the server lets go of it.
    server.accounts.clear();
    await expectLater(service.unblockWallet(_personWallet), throwsA(anything));
    expect(service.currentlyBlocks(wallet: _personWallet), isTrue);
  });

  test('long lists travel in parts', () async {
    final held = List<String>.generate(201, (index) => 'wallet-$index');
    deviceHolds(<String, List<String>>{_accountA: held});
    for (final wallet in held) {
      server.know(wallet: wallet);
    }

    AccountSessionFixture.start(accountId: _accountA);
    await _settle();

    expect(server.imports.map((batch) => batch.length), <int>[200, 1]);
    expect(await service.readBlockedWallets(), containsAll(held));
  });

  test('a block is held only once the server has it', () async {
    AccountSessionFixture.start(accountId: _accountA);
    await _settle();

    await service.blockWallet(_person);
    expect(server.entriesOf(_accountA), hasLength(1));
    expect(
      await service.readBlockedWallets(),
      <String>{_person, _personWallet},
    );
    expect(await _stored(_accountA), <String>{_person, _personWallet});

    server.failing = true;
    await expectLater(
      service.blockWallet(_otherWallet),
      throwsA(isA<BackendApiRequestException>()),
    );
    expect(service.currentlyBlocks(wallet: _otherWallet), isFalse);
  });

  test('an unblock waits for the server and frees the id and the wallet',
      () async {
    server.entriesOf(_accountA).add(server.accounts[_person]!);
    AccountSessionFixture.start(accountId: _accountA);
    await _settle();

    server.failing = true;
    await expectLater(
      service.unblockWallet(_personWallet),
      throwsA(isA<BackendApiRequestException>()),
    );
    expect(service.currentlyBlocks(accountId: _person), isTrue);

    server.failing = false;
    await service.unblockWallet(_personWallet);
    expect(server.entriesOf(_accountA), isEmpty);
    expect(await service.readBlockedWallets(), isEmpty);
    expect(await _stored(_accountA), isEmpty);
  });

  test('an old undo cannot erase a block after returning to the account',
      () async {
    server.entriesOf(_accountA).add(server.accounts[_person]!);
    AccountSessionFixture.start(accountId: _accountA);
    await _settle();

    final deleteAnswer = heldDelete = Completer<void>();
    final undo = service.unblockWallet(_personWallet);
    await deleteStarted.future;

    AccountSessionFixture.start(accountId: _accountB);
    AccountIdentity.notifyListenersChanged();
    await _settle();
    server.entriesOf(_accountA).add(server.accounts[_person]!);

    readStarted = Completer<void>();
    final freshReadGate = heldRead = Completer<void>();
    AccountSessionFixture.start(accountId: _accountA);
    AccountIdentity.notifyListenersChanged();
    await readStarted.future;
    freshReadGate.complete();
    final freshRead = service.readBlockedWallets();
    expect(await freshRead, <String>{_person, _personWallet});

    deleteAnswer.complete();
    expect(await undo, isFalse);

    expect(service.currentlyBlocks(accountId: _person), isTrue);
    expect(service.currentlyBlocks(wallet: _personWallet), isTrue);
    expect(await _stored(_accountA), <String>{_person, _personWallet});
    expect(
        await service.readBlockedWallets(), <String>{_person, _personWallet});
  });

  test('a block made while the list is being read is not lost', () async {
    final held = heldRead = Completer<void>();
    AccountSessionFixture.start(accountId: _accountA);
    await readStarted.future;

    await service.blockWallet(_person);
    held.complete();
    await _settle();

    expect(service.currentlyBlocks(accountId: _person), isTrue);
  });

  test('a block works while the list cannot be read, and is not taken for all',
      () async {
    server.entriesOf(_accountA).add(server.accounts[_other]!);
    failingReads = true;
    AccountSessionFixture.start(accountId: _accountA);
    await _settle();

    await service.blockWallet(_personWallet);
    expect(server.entriesOf(_accountA), hasLength(2));
    expect(service.currentlyBlocks(wallet: _personWallet), isTrue);
    await expectLater(service.readBlockedWallets(), throwsStateError);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(_deviceKey(_accountA)), isFalse);

    failingReads = false;
    expect(
      await service.readBlockedWallets(),
      <String>{_person, _personWallet, _other, _otherWallet},
    );
  });

  test('an unblock is not undone by the blocks still on their way', () async {
    deviceHolds(<String, List<String>>{
      _accountA: <String>[_personWallet, _otherWallet],
    });
    final held = heldImport = Completer<void>();
    AccountSessionFixture.start(accountId: _accountA);
    await _settle();

    final undone = service.unblockWallet(_personWallet);
    await _settle();
    held.complete();
    await undone;
    await _settle();

    expect(server.entriesOf(_accountA), <Object>[server.accounts[_other]!]);
    expect(service.currentlyBlocks(wallet: _personWallet), isFalse);
    expect(await service.readBlockedWallets(), <String>{_other, _otherWallet});
  });

  test(
      'resolved legacy identities leave the handover marker after block and undo',
      () async {
    deviceHolds(<String, List<String>>{
      _accountA: <String>[_personWallet],
    });
    // The server has no account with this wallet yet.
    server.accounts.remove(_personWallet);
    AccountSessionFixture.start(accountId: _accountA);
    await _settle();
    final prefs = await SharedPreferences.getInstance();
    final marker = AccountIdentity.scopedKey(
      'blocked_wallets_handed_over_v1',
      accountKey: _accountA,
    )!;
    expect(prefs.getStringList(marker), <String>[_personWallet]);

    server.know(wallet: _personWallet, userId: _person);
    await service.blockWallet(_personWallet);
    expect(prefs.getStringList(marker), isEmpty);
    await service.unblockWallet(_personWallet);

    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey(_accountA);
    AccountIdentity.notifyListenersChanged();
    await _settle();

    expect(server.imports, <List<String>>[
      <String>[_personWallet]
    ]);
    expect(await service.readBlockedWallets(), isEmpty);
  });

  test('a list read for the previous account is dropped', () async {
    server.entriesOf(_accountA).add(server.accounts[_person]!);
    final held = heldRead = Completer<void>();
    AccountSessionFixture.start(accountId: _accountA);
    await readStarted.future;

    AccountSessionFixture.start(accountId: _accountB);
    AccountIdentity.notifyListenersChanged();
    held.complete();
    await _settle();

    expect(await service.readBlockedWallets(), isEmpty);
    expect(await _stored(_accountB), isEmpty);
  });
}
