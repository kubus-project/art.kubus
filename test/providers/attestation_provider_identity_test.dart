import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/providers/attestation_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedInProfile extends ProfileProvider {
  @override
  bool get isSignedIn => true;
}

http.Response _json(int status, Object body) => http.Response(
      jsonEncode(body),
      status,
      headers: const <String, String>{'content-type': 'application/json'},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    BackendApiService().setAuthTokenForTesting('test-token');
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
    AccountIdentity.resetForTesting();
  });

  test('a late attestation failure cannot change the new wallet state',
      () async {
    final firstStarted = Completer<void>();
    final secondStarted = Completer<void>();
    final firstAnswer = Completer<http.Response>();
    final secondAnswer = Completer<http.Response>();
    var requests = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/attestations/me') {
        requests += 1;
        if (requests == 1) {
          firstStarted.complete();
          return firstAnswer.future;
        }
        secondStarted.complete();
        return secondAnswer.future;
      }
      return _json(
          200, <String, Object?>{'success': true, 'data': <Object?>[]});
    }));

    AccountIdentity.setAccountKey('account-a');
    final profile = _SignedInProfile();
    final provider = AttestationProvider();
    addTearDown(provider.dispose);
    provider.bindAuthContext(
      identityOwner: profile,
      walletAddress: 'wallet-a',
    );
    await firstStarted.future;

    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();
    provider.bindAuthContext(
      identityOwner: profile,
      walletAddress: 'wallet-b',
    );
    await secondStarted.future;

    final secondFinished = Completer<void>();
    void listener() {
      if (requests == 2 && !provider.isLoading && !secondFinished.isCompleted) {
        secondFinished.complete();
      }
    }

    provider.addListener(listener);
    addTearDown(() => provider.removeListener(listener));
    secondAnswer.complete(_json(200, <String, Object?>{
      'success': true,
      'data': <String, Object?>{'attestations': <Object?>[]},
    }));
    await secondFinished.future;

    firstAnswer.complete(_json(500, <String, Object?>{'success': false}));
    await Future<void>.delayed(Duration.zero);

    expect(provider.lastError, isNull);
    expect(provider.isLoading, isFalse);
  });

  test('a late list of the previous account is not shown to the next one',
      () async {
    final answers = <Completer<http.Response>>[
      Completer<http.Response>(),
      Completer<http.Response>(),
    ];
    var requests = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/attestations/me') {
        return answers[requests++].future;
      }
      return _json(200, <String, Object?>{'success': true});
    }));
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    http.Response list(String id) => _json(200, <String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'attestations': <Object?>[
              <String, Object?>{'id': id, 'type': 'poap', 'title': id},
            ],
          },
        });

    final profile = _SignedInProfile();
    final provider = AttestationProvider();
    addTearDown(provider.dispose);
    AccountIdentity.setAccountKey('account-a');
    provider.bindAuthContext(identityOwner: profile, walletAddress: 'wallet-a');
    await settle();
    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();
    provider.bindAuthContext(identityOwner: profile, walletAddress: 'wallet-b');
    await settle();
    expect(requests, 2);

    answers[1].complete(list('of-b'));
    await settle();
    answers[0].complete(list('of-a'));
    await settle();

    expect(provider.attestations.map((entry) => entry.id), <String>['of-b']);
  });
}
