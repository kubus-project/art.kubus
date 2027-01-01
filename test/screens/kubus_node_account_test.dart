import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/providers/availability_operator_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/screens/node/kubus_node_screen.dart';
import 'package:art_kubus/screens/node/my_nodes_screen.dart';
import 'package:art_kubus/screens/node/node_pairing_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/services/node/kubus_node_transport.dart';
import 'package:art_kubus/services/node/node_identity_proof.dart';
import 'package:art_kubus/services/node/node_transport_resolver.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/node/node_installation_pairing.dart';
import 'package:art_kubus/widgets/node/node_ui.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/held_session_credential_store.dart';
import '../support/node_fixtures.dart';

String _token(String account) {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${part({'alg': 'none'})}.${part({
        'user_id': account,
        'exp': 4102444800,
      })}.x';
}

/// What a commit of a new session does: the token, then the announcement.
void _signIn(String? account) {
  BackendApiService()
      .setAuthTokenForTesting(account == null ? null : _token(account));
  AccountIdentity.notifyListenersChanged();
}

class _Store implements KubusNodeCredentialStore {
  final values = <String, String>{};
  Completer<void>? holdDelete;
  @override
  Future<void> delete(String key) async {
    await holdDelete?.future;
    values.remove(key);
  }

  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;

  bool get holdsCredential =>
      values.values.any((value) => value.contains('kubus_local_'));
}

late SimpleKeyPair _keyPair;
late Uint8List _publicKey;
late SimpleKeyPair _secondKeyPair;
late Uint8List _secondKey;

Future<http.Response> _proof(http.Request request, String nodeId,
    SimpleKeyPair keyPair, Uint8List publicKey) async {
  final body = jsonDecode(request.body) as Map<String, dynamic>;
  final signature = await Ed25519().sign(
    buildIdentityProofMessage(
      protocolVersion: kIdentityProofProtocolVersion,
      sessionId: kHttpIdentitySessionId,
      nonce: Uint8List.fromList(
          base64.decode(base64.normalize(body['nonce'].toString()))),
      publicKey: publicKey,
      clientRole: 'client',
    ),
    keyPair: keyPair,
  );
  return http.Response(
      jsonEncode({
        'protocolVersion': kIdentityProofProtocolVersion,
        'sessionId': kHttpIdentitySessionId,
        'nodeId': nodeId,
        'fingerprint': nodeFingerprintFromPublicKey(publicKey),
        'publicKey': base64Url.encode(publicKey),
        'signature': base64.encode(signature.bytes),
      }),
      200);
}

/// A paired Node that records every request it is sent.
class _Node {
  final calls = <String>[];
  Completer<void>? hold;
  late final client = MockClient((request) async {
    final path = request.url.path;
    // A second Node, paired by code.
    if (request.url.host == '192.168.1.9') {
      if (path.endsWith('/identity/proof')) {
        return _proof(request, 'node-2', _secondKeyPair, _secondKey);
      }
      if (path.endsWith('/pairing/exchange')) {
        return http.Response('{"token":"kubus_local_second"}', 201);
      }
      return http.Response(
          jsonEncode({
            'nodeId': 'node-2',
            'fingerprint': nodeFingerprintFromPublicKey(_secondKey),
            'publicKey': base64Url.encode(_secondKey),
          }),
          200);
    }
    if (path.endsWith('/identity/proof')) {
      return _proof(request, 'node-1', _keyPair, _publicKey);
    }
    calls.add('${request.method} $path');
    if (hold != null) await hold!.future;
    if (path.endsWith('/info')) {
      return http.Response('{"label":"Studio tower"}', 200);
    }
    return http.Response('{}', 200);
  });
}

/// An open channel to a Node, which records that it was closed.
class _Channel implements KubusNodeTransport {
  _Channel(this.kind);
  @override
  final KubusNodeTransportKind kind;
  bool closed = false;

  @override
  bool get isAvailable => !closed;
  @override
  Future<KubusNodeResponse> request(KubusNodeRequest request) async =>
      const KubusNodeResponse(statusCode: 200, body: '{}');
  @override
  Future<KubusNodeResponse> streamUpload(
    KubusNodeRequest req, {
    required File file,
    required String contentType,
    void Function(int sentBytes)? onBytesSent,
    NodeTransferCancellation? cancellation,
  }) =>
      request(req);
  @override
  void close() => closed = true;
}

/// A channel that keeps what was sent over it and answers with a job.
class _JobChannel extends _Channel {
  _JobChannel() : super(KubusNodeTransportKind.webRtcDirect);
  final sent = <KubusNodeRequest>[];
  @override
  Future<KubusNodeResponse> request(KubusNodeRequest request) async {
    sent.add(request);
    return const KubusNodeResponse(
      statusCode: 200,
      body: '{"id":"job-1","status":"queued"}',
    );
  }
}

KubusNodePairingPayload get _secondNode => KubusNodePairingPayload(
      sessionId: 'session-2',
      secret: 'secret-2',
      endpoint: Uri.parse('http://192.168.1.9:8787'),
      nodeId: 'node-2',
      fingerprint: nodeFingerprintFromPublicKey(_secondKey),
      publicKey: base64Url.encode(_secondKey),
    );

/// A pairing as an older version stored it: no owner.
Future<_Store> _olderPairing([_Store? into]) async {
  final store = into ?? _Store();
  await store.write('kubus_node_endpoint_v1', 'http://192.168.1.8:8787');
  await store.write('kubus_node_credential_v1', 'kubus_local_testtoken');
  await store.write('kubus_node_id_v2', 'node-1');
  await store.write(
      'kubus_node_fingerprint_v1', nodeFingerprintFromPublicKey(_publicKey));
  await store.write('kubus_node_public_key_v1', base64Url.encode(_publicKey));
  return store;
}

Future<void> _drain() =>
    Future<void>.delayed(const Duration(milliseconds: 100));

KubusNodeProvider _provider(_Store store, _Node node) {
  final provider = KubusNodeProvider(
    service: KubusNodeService(
        credentialStore: store, isWeb: false, client: node.client),
  );
  addTearDown(provider.dispose);
  return provider;
}

const _nodeA = KubusNodeSnapshot(
  info: {'label': 'Node A'},
  status: {},
  capabilities: [],
  worker: {},
  storage: {},
  network: {},
);

/// Pairs another Node, whose first read fails.
class _SwapService extends KubusNodeService {
  _SwapService() : super(credentialStore: _Store(), isWeb: false);
  String id = 'a';

  @override
  String get nodeId => id;
  @override
  bool get isPaired => true;
  @override
  Future<void> pair(KubusNodePairingPayload payload,
      {String label = 'art.kubus app'}) async {
    id = 'b';
  }

  @override
  Future<KubusNodeSnapshot> fetchSnapshot() async =>
      id == 'a' ? _nodeA : throw StateError('unreachable');
  @override
  Future<List<KubusNodeJob>> listJobs() async => runningJobs;
  @override
  Future<Map<String, dynamic>> getComputeSettings() async => fullSettings;
}

class _LookupFails extends FakeNode {
  _LookupFails(this.failure);
  final Object failure;

  @override
  Future<Map<String, dynamic>> lookupInstallation(String code) async =>
      throw failure;
}

class _Lookups extends FakeNode {
  _Lookups({this.authorizeFailure});
  final Object? authorizeFailure;
  final asked = <String>[];
  Completer<void>? hold;

  @override
  Future<Map<String, dynamic>> lookupInstallation(String code) async {
    asked.add(code);
    await hold?.future;
    return super.lookupInstallation(code);
  }

  @override
  Future<void> authorizeInstallation(String installationId) async {
    if (authorizeFailure case final failure?) throw failure;
  }
}

class _Unpaired extends FakeNode {
  _Unpaired({super.snapshot});
  int unpaired = 0;
  @override
  Future<void> unpair() async => unpaired++;
}

class _HeldSpatial extends KubusNodeService {
  _HeldSpatial() : super(credentialStore: _Store(), isWeb: false);
  final held = Completer<Map<String, dynamic>>();
  @override
  Future<Map<String, dynamic>> getSpatial(String id) => held.future;
}

/// The list of Nodes as the provider really keeps it, with no wire.
class _Listed extends KubusNodeProvider {
  int loads = 0;
  @override
  Future<void> loadOwnedNodes() async => loads++;
}

Future<void> _show(WidgetTester tester, KubusNodeProvider node, Widget home,
    {Size size = const Size(1440, 2400)}) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<KubusNodeProvider>.value(value: node),
        ChangeNotifierProvider(create: (_) => AvailabilityOperatorProvider()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _enterCode(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField), 'ABCDEFGH');
  await tester.pump();
}

Future<void> _find(WidgetTester tester) async {
  await _enterCode(tester);
  await tester.tap(find.text('Find Node'));
  await _settle(tester);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    _keyPair = await Ed25519().newKeyPairFromSeed(List<int>.filled(32, 9));
    _publicKey = Uint8List.fromList((await _keyPair.extractPublicKey()).bytes);
    _secondKeyPair =
        await Ed25519().newKeyPairFromSeed(List<int>.filled(32, 5));
    _secondKey =
        Uint8List.fromList((await _secondKeyPair.extractPublicKey()).bytes);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
    AccountIdentity.resetForTesting();
  });

  group('a pairing belongs to the account that made it', () {
    test('A, then B, then A again', () async {
      final store = await _olderPairing();
      final node = _Node();
      _signIn('account-a');
      final provider = _provider(store, node);
      await provider.initialize();
      expect(provider.isPaired, isTrue);
      expect(provider.snapshot?.info['label'], 'Studio tower');

      _signIn('account-b');
      // Gone at the change itself, before anything is awaited.
      expect(provider.isPaired, isFalse);
      expect(provider.snapshot, isNull);
      expect(provider.jobs, isEmpty);
      expect(provider.computeSettings, isEmpty);
      await _drain();
      expect(provider.isPaired, isFalse);
      node.calls.clear();
      await expectLater(provider.service.listJobs(), throwsStateError);
      await provider.unpair();
      expect(node.calls, isEmpty);
      expect(store.holdsCredential, isTrue);

      _signIn('account-a');
      await _drain();
      expect(provider.isPaired, isTrue);
      expect(provider.snapshot?.info['label'], 'Studio tower');
    });

    test('sign-out closes it and keeps it', () async {
      final store = await _olderPairing();
      final node = _Node();
      _signIn('account-a');
      final provider = _provider(store, node);
      await provider.initialize();
      _signIn(null);
      await _drain();
      expect(provider.isPaired, isFalse);
      expect(provider.snapshot, isNull);
      node.calls.clear();
      await expectLater(provider.service.listJobs(), throwsStateError);
      expect(node.calls, isEmpty);
      _signIn('account-a');
      await _drain();
      expect(provider.isPaired, isTrue);
    });

    for (final (what, next) in <(String, String?)>[
      ('sign-out', null),
      ('another account', 'account-b'),
    ]) {
      test('$what closes a direct and a relayed channel', () async {
        final store = await _olderPairing();
        _signIn('account-a');
        final provider = _provider(store, _Node());
        await provider.initialize();
        final channels = [
          _Channel(KubusNodeTransportKind.webRtcDirect),
          _Channel(KubusNodeTransportKind.webRtcRelay),
        ];
        channels.forEach(provider.service.adoptTransportForTesting);
        _signIn(next);
        // At the change itself, before anything is awaited.
        expect(channels.map((channel) => channel.closed), [true, true]);
      });
    }

    test('a guest sees nothing and does not take an older pairing', () async {
      final store = await _olderPairing();
      final node = _Node();
      final provider = _provider(store, node);
      await provider.initialize();
      await _drain();
      expect(provider.isPaired, isFalse);
      expect(node.calls, isEmpty);
      _signIn('account-b');
      await _drain();
      expect(provider.isPaired, isTrue);
      expect(store.values.containsKey('kubus_node_credential_v1'), isFalse);
    });

    test('an older pairing goes to the first account that reads it', () async {
      final store = await _olderPairing();
      _signIn('account-a');
      await _provider(store, _Node()).initialize();
      _signIn('account-b');
      final other = _provider(store, _Node());
      await other.initialize();
      expect(other.isPaired, isFalse);
    });

    test('an answer that arrives after the switch is dropped', () async {
      final store = await _olderPairing();
      final node = _Node();
      _signIn('account-a');
      final provider = _provider(store, node);
      await provider.initialize();
      node.hold = Completer<void>();
      final slow = provider.refresh();
      await _drain();
      _signIn('account-b');
      node.hold!.complete();
      await slow;
      expect(provider.snapshot, isNull);
      expect(provider.state, KubusNodeConnectionState.unpaired);
      expect(provider.error, isNull);
    });
  });

  group('pairing another Node ends every channel to the last one', () {
    Future<(KubusNodeProvider, KubusNodeService)> paired() async {
      final store = await _olderPairing();
      _signIn('account-a');
      final provider = _provider(store, _Node());
      await provider.initialize();
      return (provider, provider.service);
    }

    Future<KubusNodeTransport?> open(
        KubusNodeService service, Completer<KubusNodeTransport> pending) async {
      service.connectChannel = (_, __) => pending.future;
      final kind = await service.connectRemote(
        signalingBaseUrl: 'http://127.0.0.1:1',
        authToken: () async => 't',
        iceConfiguration: () async => throw StateError('unused'),
      );
      return kind == null ? null : await pending.future;
    }

    test('the open ones', () async {
      final (_, service) = await paired();
      final channels = [
        _Channel(KubusNodeTransportKind.webRtcDirect),
        _Channel(KubusNodeTransportKind.webRtcRelay),
      ];
      channels.forEach(service.adoptTransportForTesting);
      await service.pair(_secondNode);
      expect(service.nodeId, 'node-2');
      expect(channels.map((channel) => channel.closed), [true, true]);
    });

    test('one still being opened', () async {
      final (_, service) = await paired();
      final pending = Completer<KubusNodeTransport>();
      final connecting = open(service, pending);
      await _drain();
      await service.pair(_secondNode);
      final late = _Channel(KubusNodeTransportKind.webRtcDirect);
      pending.complete(late);
      expect(await connecting, isNull);
      expect(late.closed, isTrue);
    });

    test('a first attachment still on its way', () async {
      final (_, service) = await paired();
      final pending = Completer<KubusNodeTransport>();
      service.connectChannel = (_, __) => pending.future;
      final attaching = expectLater(
          service.attachRemote(
            nodeId: 'node-1',
            publicKey: base64Url.encode(_publicKey),
            fingerprint: nodeFingerprintFromPublicKey(_publicKey),
            signalingBaseUrl: 'http://127.0.0.1:1',
            authToken: () async => 't',
            iceConfiguration: () async => throw StateError('unused'),
            authorize: (_, __, ___) async => const {},
          ),
          throwsStateError);
      await _drain();
      await service.pair(_secondNode);
      final late = _Channel(KubusNodeTransportKind.webRtcDirect);
      pending.complete(late);
      await attaching;
      expect(late.closed, isTrue);
      expect(service.nodeId, 'node-2');
    });
  });

  group('network compute hands over the sign-in', () {
    Future<(KubusNodeProvider, _Node)> atHome(
        Future<KubusNodeTransport> Function() open) async {
      final store = await _olderPairing();
      _signIn('account-a');
      final node = _Node();
      final provider = _provider(store, node);
      provider.service.connectChannel = (_, __) => open();
      await provider.initialize();
      await _drain();
      return (provider, node);
    }

    test('over an encrypted channel, opened for it where there is none',
        () async {
      final channel = _JobChannel();
      var opened = 0;
      final (provider, node) = await atHome(() async {
        // The first attempt, right after the start, finds nobody.
        if (++opened == 1) throw const SocketException('down');
        return channel;
      });
      expect(opened, 1);

      // Two questions at once open one channel.
      await Future.wait([
        provider.refreshRemoteJob('job-1'),
        provider.retrieveRemoteResult('job-1'),
      ]);

      expect(opened, 2);
      expect(channel.sent, hasLength(2));
      expect(
        channel.sent.map((r) => r.jsonBody!['backendAuthorization']),
        everyElement(startsWith('Bearer ')),
      );
      expect(
          node.calls.where((call) => call.contains('/compute/jobs')), isEmpty);
    });

    test('never over the plain address at home', () async {
      final (provider, node) =
          await atHome(() async => throw const SocketException('down'));

      await expectLater(
        provider.refreshRemoteJob('job-1'),
        throwsA(isA<KubusNodeUnreachableException>()),
      );

      expect(
          node.calls.where((call) => call.contains('/compute/jobs')), isEmpty);
      // The address at home stays good for everything else.
      await provider.refresh();
      expect(provider.isPaired, isTrue);
    });
  });

  group('a pairing made as a guest', () {
    test('goes to the account that signs in and has none', () async {
      final store = _Store();
      final provider = _provider(store, _Node());
      await provider.initialize();
      await provider.service.pair(_secondNode);
      _signIn('account-a');
      await _drain();
      expect(provider.isPaired, isTrue);
      expect(provider.service.nodeId, 'node-2');
      expect(store.values.keys.where((key) => key.endsWith('.guest')), isEmpty);
    });

    test('stays where it is when the account has its own', () async {
      final store = await _olderPairing();
      _signIn('account-a');
      final provider = _provider(store, _Node());
      await provider.initialize();
      _signIn(null);
      await _drain();
      await provider.service.pair(_secondNode);
      _signIn('account-a');
      await _drain();
      expect(provider.service.nodeId, 'node-1');
      _signIn(null);
      await _drain();
      expect(provider.service.nodeId, 'node-2');
    });

    test('does not take the place of a pairing the account ended', () async {
      final store = await _olderPairing();
      _signIn('account-a');
      final provider = _provider(store, _Node());
      await provider.initialize();
      _signIn(null);
      await _drain();
      await provider.service.pair(_secondNode);
      _signIn('account-a');
      await _drain();
      await provider.unpair();
      final later = _provider(store, _Node());
      await later.initialize();
      expect(later.isPaired, isFalse);
      _signIn(null);
      await _drain();
      expect(later.service.nodeId, 'node-2');
    });
  });

  group('unpair acts only for who asked', () {
    /// A and B each with a pairing of their own, A signed in.
    Future<(_Store, KubusNodeProvider)> two() async {
      final store = await _olderPairing();
      _signIn('account-a');
      final provider = _provider(store, _Node());
      await provider.initialize();
      await _olderPairing(store);
      _signIn('account-b');
      await _drain();
      _signIn('account-a');
      await _drain();
      return (store, provider);
    }

    test('B unpairs its own and A keeps the other', () async {
      final (_, provider) = await two();
      _signIn('account-b');
      await _drain();
      expect(provider.isPaired, isTrue);
      await provider.unpair();
      expect(provider.isPaired, isFalse);
      _signIn('account-a');
      await _drain();
      expect(provider.isPaired, isTrue);
    });

    test('a switch while storage is slow leaves the next pairing shown',
        () async {
      final (store, provider) = await two();
      store.holdDelete = Completer<void>();
      final gone = provider.unpair();
      await _drain();
      _signIn('account-b');
      await _drain();
      store.holdDelete!.complete();
      await gone;
      expect(provider.isPaired, isTrue);
      expect(provider.state, KubusNodeConnectionState.paired);
      expect(provider.snapshot, isNotNull);
    });

    test('a switch right after it began does not put the next one down',
        () async {
      final (_, provider) = await two();
      final gone = provider.unpair();
      _signIn('account-b');
      await gone;
      await _drain();
      expect(provider.isPaired, isTrue);
    });

    testWidgets('a confirmation opened before the switch does nothing',
        (tester) async {
      final l10n = AppLocalizationsEn();
      _signIn('account-a');
      final node = _Unpaired(snapshot: fullSnapshot);
      await _show(tester, node, const KubusNodeScreen(embedded: true));
      await tester.tap(find.byTooltip(l10n.kubusNodeSettings));
      await _settle(tester);
      final unpair =
          find.widgetWithText(TextButton, l10n.kubusNodeUnpairAction);
      await tester.ensureVisible(unpair);
      await tester.tap(unpair);
      await _settle(tester);
      _signIn('account-b');
      await _settle(tester);
      // The page's own "Forget paired node" stands behind the dialog.
      await tester.tap(find.descendant(
          of: find.byType(KubusAlertDialog),
          matching:
              find.widgetWithText(FilledButton, l10n.kubusNodeUnpairAction)));
      await _settle(tester);
      expect(node.unpaired, 0);
    });
  });

  test('a publication read for one account is not sent under the next',
      () async {
    final sent = <String>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      sent.add(request.url.path);
      return http.Response('{"success":true,"data":{}}', 200);
    }));
    _signIn('account-a');
    final service = _HeldSpatial();
    final provider = KubusNodeProvider(service: service);
    addTearDown(provider.dispose);
    final refused = expectLater(
        provider.requestPublication(spatialId: 's', artworkId: 'a'),
        throwsStateError);
    _signIn('account-b');
    service.held.complete({'manifest': <String, dynamic>{}});
    await refused;
    expect(sent, isEmpty);
  });

  testWidgets('a scanned code is gone at the switch', (tester) async {
    final l10n = AppLocalizationsEn();
    _signIn('account-a');
    await _show(tester, FakeNode(paired: false), const NodePairingScreen());
    final manual = find.text(l10n.kubusNodeScanManualAction);
    if (manual.evaluate().isNotEmpty) {
      await tester.tap(manual);
      await _settle(tester);
    }
    await tester.enterText(
        find.byType(TextField),
        'kubus-node://pair?e=http://192.168.1.9:8787&s=session&k=secret'
        '&n=node-2&f=print-2');
    await tester.pump();
    await tester.tap(find.byType(NodeButton).first);
    await _settle(tester);
    expect(find.byType(TextField), findsNothing);
    _signIn('account-b');
    await _settle(tester);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
  });

  test('no list of Nodes is asked for while a switch is still pending',
      () async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    final api = BackendApiService();
    final store = HeldSessionCredentialStore(_token('account-b'));
    api.resetCredentialStoreForTesting(store: store);
    addTearDown(api.resetCredentialStoreForTesting);
    _signIn('account-a');
    final sent = <String>[];
    api.setHttpClient(MockClient((request) async {
      sent.add(request.url.path);
      return http.Response('{"data":{"nodes":[]}}', 200);
    }));
    final provider = KubusNodeProvider(service: _SwapService());
    addTearDown(provider.dispose);
    final committing = api.setAuthToken(_token('account-b'));
    await store.entered.future;
    expect(api.hasPendingAccountSwitch, isTrue);
    sent.clear();
    await provider.loadOwnedNodes();
    expect(sent.where((path) => path.contains('node')), isEmpty);
    expect(provider.ownedNodesRead, isFalse);
    expect(provider.loadingOwnedNodes, isFalse);
    store.release.complete();
    await committing;
  });

  test('the setup code is written to no log and no error', () async {
    final lines = <String>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => lines.add(message ?? '');
    BackendApiService().setHttpClient(
        MockClient((_) async => http.Response('{"success":false}', 404)));
    Object? failure;
    try {
      await BackendApiService().getNodeInstallationByCode('QRSTVWXY');
    } catch (error) {
      failure = error;
    } finally {
      debugPrint = print;
    }
    expect(failure, isA<BackendApiRequestException>());
    expect('$failure ${(failure! as BackendApiRequestException).path}',
        isNot(contains('QRSTVWXY')));
    expect(lines.join('\n'), isNot(contains('QRSTVWXY')));
  });

  test('another Node never wears the last one\'s figures', () async {
    final provider = KubusNodeProvider(service: _SwapService());
    addTearDown(provider.dispose);
    await provider.refresh();
    expect(provider.snapshot, isNotNull);
    await provider.pair(KubusNodePairingPayload(
      sessionId: 's',
      secret: 'x',
      endpoint: Uri.parse('http://192.168.1.9:8787'),
    ));
    expect(provider.snapshot, isNull);
    expect(provider.jobs, isEmpty);
    expect(provider.computeSettings, isEmpty);
  });

  test('contribution is forgotten at the switch, and late answers too',
      () async {
    final held = <Completer<void>>[];
    var hold = false;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (hold) {
        final completer = Completer<void>();
        held.add(completer);
        await completer.future;
      }
      if (request.url.path.endsWith('/operator-tokens')) {
        return http.Response(
            '{"data":{"tokens":[{"id":"1","label":"A token"}]}}', 200);
      }
      return http.Response(
          '{"data":{"nodeStatus":{"status":"online","node":{"id":"n"}}}}', 200);
    }));
    _signIn('account-a');
    final operator = AvailabilityOperatorProvider();
    addTearDown(operator.dispose);
    await operator.loadTokens(walletAddress: 'w');
    expect(operator.nodeStatus, isNotNull);
    expect(operator.tokens, isNotEmpty);

    hold = true;
    final slow = operator.loadTokens(walletAddress: 'w');
    await _drain();
    _signIn('account-b');
    expect(operator.nodeStatus, isNull);
    expect(operator.tokens, isEmpty);
    expect(operator.isLoading, isFalse);
    hold = false;
    for (final completer in held) {
      completer.complete();
    }
    await slow;
    expect(operator.nodeStatus, isNull);
    expect(operator.tokens, isEmpty);
  });

  testWidgets('My Nodes says "no Node" only after a read, and reads again',
      (tester) async {
    final node = _Listed();
    await _show(tester, node, const MyNodesScreen());
    expect(find.text('No kubus Node is connected'), findsNothing);
    final loads = node.loads;
    _signIn('account-b');
    await _settle(tester);
    expect(node.loads, loads + 1);
    expect(find.text('No kubus Node is connected'), findsNothing);
  });

  group('the setup code', () {
    testWidgets('a looked-up Node is gone at the switch', (tester) async {
      _signIn('account-a');
      await _show(
          tester, _Lookups(), const Scaffold(body: NodeInstallationPairing()));
      await _find(tester);
      expect(find.text('Authorise'), findsOneWidget);
      _signIn('account-b');
      await _settle(tester);
      expect(find.text('Authorise'), findsNothing);
      expect(find.text('Studio tower'), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty);
    });

    testWidgets('a lookup that answers after the switch is dropped',
        (tester) async {
      _signIn('account-a');
      final node = _Lookups()..hold = Completer<void>();
      await _show(
          tester, node, const Scaffold(body: NodeInstallationPairing()));
      await _find(tester);
      _signIn('account-b');
      node.hold!.complete();
      await _settle(tester);
      expect(find.text('Authorise'), findsNothing);
    });

    testWidgets('Enter looks the code up', (tester) async {
      final node = _Lookups();
      await _show(
          tester, node, const Scaffold(body: NodeInstallationPairing()));
      await _enterCode(tester);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _settle(tester);
      expect(node.asked, ['ABCDEFGH']);
      expect(find.text('Authorise'), findsOneWidget);
    });

    for (final (failure, said, retry) in <(Object, String, bool)>[
      (
        const BackendApiRequestException(statusCode: 404, path: '/x'),
        'No Node is waiting for that code.',
        false
      ),
      (
        const BackendApiRequestException(statusCode: 429, path: '/x'),
        'Wait a minute before trying again.',
        false
      ),
      (
        const BackendApiRequestException(statusCode: 500, path: '/x'),
        'This did not load.',
        true
      ),
      (TimeoutException('slow'), 'This did not load.', true),
    ]) {
      testWidgets('a failed lookup says what was read: $failure',
          (tester) async {
        await _show(tester, _LookupFails(failure),
            const Scaffold(body: NodeInstallationPairing()));
        await _find(tester);
        expect(find.textContaining(said), findsOneWidget);
        if (!said.startsWith('No Node')) {
          expect(find.textContaining('No Node is waiting'), findsNothing);
        }
        expect(find.text('Retry'), retry ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('a 401 leads to signing in', (tester) async {
      await _show(
          tester,
          _LookupFails(
              const BackendApiRequestException(statusCode: 401, path: '/x')),
          const Scaffold(body: NodeInstallationPairing()));
      await _find(tester);
      expect(find.text('Not now'), findsOneWidget);
      expect(find.textContaining('No Node is waiting'), findsNothing);
    });

    testWidgets('an authorization with no answer is not called refused',
        (tester) async {
      final node = _Lookups(authorizeFailure: TimeoutException('slow'));
      await _show(
          tester, node, const Scaffold(body: NodeInstallationPairing()));
      await _find(tester);
      await tester.tap(find.text('Authorise'));
      await _settle(tester);
      expect(
          find.textContaining('not known whether it worked'), findsOneWidget);
      expect(find.textContaining('Nothing was issued'), findsNothing);
      await tester.tap(find.text('Look again'));
      await _settle(tester);
      expect(node.asked, ['ABCDEFGH', 'ABCDEFGH']);
    });
  });

  test('the lookup keeps the status the backend answered', () async {
    BackendApiService().setHttpClient(
        MockClient((_) async => http.Response('{"success":false}', 404)));
    _signIn('account-a');
    await expectLater(
      BackendApiService().getNodeInstallationByCode('ABCDEFGH'),
      throwsA(isA<BackendApiRequestException>()
          .having((e) => e.statusCode, 'status', 404)),
    );
  });

  testWidgets('no words link stands under the Nodes cube', (tester) async {
    await _show(tester, FakeNode(snapshot: fullSnapshot),
        const KubusNodeScreen(embedded: true),
        size: const Size(390, 2400));
    expect(find.byKey(const ValueKey<String>('cube:Nodes')), findsOneWidget);
    expect(find.text('My Nodes'), findsNothing);
  });
}
