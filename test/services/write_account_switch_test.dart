import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/account_closure.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/auth_session_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';

/// Holds every request until [settle], as a sign-in in progress does.
class _HeldSignIn implements AuthSessionCoordinator {
  Completer<AuthReauthResult>? _held;

  /// Runs when the server refuses a credential, before the retry.
  void Function()? onRefused;

  void hold() => _held = Completer<AuthReauthResult>();

  void settle() {
    final held = _held;
    _held = null;
    held?.complete(const AuthReauthResult(AuthReauthOutcome.success));
  }

  @override
  bool get isResolving => _held != null;

  @override
  Future<AuthReauthResult?> waitForResolution() async => _held?.future;

  @override
  Future<AuthReauthResult> handleAuthFailure(AuthFailureContext context) async {
    onRefused?.call();
    return const AuthReauthResult(AuthReauthOutcome.success);
  }

  @override
  void reset() {}
}

class _GatedClosureStore extends AuthCredentialStore {
  _GatedClosureStore(this.followUpReceipts) : super(web: true);

  final List<String?> followUpReceipts;
  final Completer<void> firstReadStarted = Completer<void>();
  final Completer<void> releaseFirstRead = Completer<void>();
  int reads = 0;

  @override
  Future<String?> readClosureReceipt() async {
    reads += 1;
    if (reads == 1) {
      firstReadStarted.complete();
      await releaseFirstRead.future;
      return null;
    }
    return followUpReceipts.isEmpty ? null : followUpReceipts.removeAt(0);
  }
}

String _accountOf(http.BaseRequest request) {
  final header = request.headers.entries
      .where((entry) => entry.key.toLowerCase() == 'authorization')
      .map((entry) => entry.value)
      .firstOrNull;
  final parts = (header ?? '').split('.');
  if (parts.length < 2) return '';
  final claims = jsonDecode(
    utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
  ) as Map<String, dynamic>;
  return claims['sub'] as String;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installEmptySecureStorage();

  late final api = BackendApiService();
  late _HeldSignIn signIn;
  late List<String> writers;
  late int refusals;
  late int requests;

  void become(String account) => api.refreshAuthSessionForTesting(
        AccountSessionFixture.jwt(accountId: account),
      );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
    signIn = _HeldSignIn();
    writers = <String>[];
    refusals = 0;
    requests = 0;
    api.bindAuthCoordinator(signIn);
    api.setHttpClient(MockClient((request) async {
      requests += 1;
      writers.add(_accountOf(request));
      if (refusals > 0) {
        refusals -= 1;
        return http.Response('{"success":false,"error":"Token expired"}', 401);
      }
      return http.Response('{"success":true,"data":{}}', 200);
    }));
    become('account-a');
  });

  tearDown(() {
    signIn.settle();
    api.bindAuthCoordinator(_HeldSignIn());
    api.setAuthTokenForTesting(null);
    api.resetCredentialStoreForTesting();
    api.setHttpClient(createPlatformHttpClient());
    BackendApiService.disableHttpFailureDiagnosticsForTesting = false;
  });

  Future<Object?> settled(Future<Object?> request) =>
      request.then<Object?>((value) => value, onError: (Object error) => error);

  Future<Object?> settledDynamic(Future<dynamic> request) =>
      request.then<Object?>((value) => value, onError: (Object error) => error);

  (_GatedClosureStore, Future<Object?>) beginClosureRead(
    Future<dynamic> Function() dispatch, {
    List<String?> followUpReceipts = const <String?>[],
  }) {
    final store = _GatedClosureStore(List<String?>.of(followUpReceipts));
    api.resetCredentialStoreForTesting(store: store);
    final request = settledDynamic(dispatch());
    return (store, request);
  }

  final writes = <String, Future<Object?> Function()>{
    'read mark': () => api.markMessageRead('conversation', 'message'),
    'message': () => api.sendMessage('conversation', 'Hello'),
    'message with a picture': () => api.uploadMessageAttachment(
          'conversation',
          <int>[1, 2, 3],
          'picture.png',
          'image/png',
          compress: false,
        ),
  };

  for (final MapEntry(key: name, value: write) in writes.entries) {
    test('a waiting $name is not sent as the next account', () async {
      signIn.hold();
      final request = settled(write());
      await pumpEventQueue();
      become('account-b');
      signIn.settle();
      await request;
      expect(writers, isEmpty);
    });

    test('a refused $name is not repeated as the next account', () async {
      refusals = 1;
      signIn.onRefused = () => become('account-b');
      await settled(write());
      expect(writers, <String>['account-a']);
    });

    test('a waiting $name survives a renewed sign-in of the same account',
        () async {
      signIn.hold();
      final request = settled(write());
      await pumpEventQueue();
      become('account-a');
      signIn.settle();
      await request;
      expect(writers, <String>['account-a']);
    });
  }

  final closureRaceRequests = <String, Future<dynamic> Function()>{
    'write': () => api.markMessageRead('conversation', 'message'),
    'GET': () => api.getMyProfile(),
    'upload': () => api.uploadMessageAttachment(
          'conversation',
          <int>[1, 2, 3],
          'picture.png',
          'image/png',
          compress: false,
        ),
  };

  for (final MapEntry(key: name, value: dispatch)
      in closureRaceRequests.entries) {
    test('a same-account renewal during the $name closure read is sent once',
        () async {
      final (store, request) = beginClosureRead(dispatch);
      await store.firstReadStarted.future;
      final renewedToken = AccountSessionFixture.jwt(
        accountId: 'account-a',
        email: 'renewed-account-a@example.invalid',
      );
      api.refreshAuthSessionForTesting(renewedToken);
      store.releaseFirstRead.complete();

      await request;

      expect(requests, 1);
      expect(writers, <String>['account-a']);
      expect(store.reads, 2,
          reason: 'the credential that will be sent needs its own check');
    });
  }

  for (final MapEntry(key: name, value: dispatch)
      in closureRaceRequests.entries) {
    test('another account during the $name closure read is refused', () async {
      final (store, request) = beginClosureRead(dispatch);
      await store.firstReadStarted.future;
      become('account-b');
      store.releaseFirstRead.complete();

      // These calls report a refusal in their answer instead of throwing.
      expect(await request, <String, dynamic>{
        'success': false,
        'error': 'Bad state: Authentication session changed',
      });
      expect(requests, 0);
    });
  }

  test('sign-out during the closure read is refused without sending', () async {
    final (store, request) = beginClosureRead(
      () => api.getMyProfile(),
    );
    await store.firstReadStarted.future;
    api.setAuthTokenForTesting(null);
    store.releaseFirstRead.complete();

    final result = await request;

    // This call reports a refusal in its answer instead of throwing.
    expect(result, <String, dynamic>{
      'success': false,
      'error': 'Bad state: Authentication session changed',
    });
    expect(requests, 0);
  });

  test('closure pending for the renewed credential refuses without sending',
      () async {
    final receipt = AccountClosureReceipt(
      operationId: '00000000-0000-4000-8000-000000000001',
      statusToken: 'a' * 64,
      accountId: 'account-a',
    );
    final (store, request) = beginClosureRead(
      () => api.uploadMessageAttachment(
        'conversation',
        <int>[1, 2, 3],
        'picture.png',
        'image/png',
        compress: false,
      ),
      followUpReceipts: <String?>[receipt.encode()],
    );
    await store.firstReadStarted.future;
    api.refreshAuthSessionForTesting(
      AccountSessionFixture.jwt(
        accountId: 'account-a',
        email: 'renewed-account-a@example.invalid',
      ),
    );
    store.releaseFirstRead.complete();

    final result = await request;

    // This call reports a refusal in its answer instead of throwing.
    expect(result, <String, dynamic>{
      'success': false,
      'error': 'Bad state: Account closure is pending for this account',
    });
    expect(store.reads, 2);
    expect(requests, 0);
  });

  final prepared = <String,
      Future<Object?> Function(
    void Function(Object) onProgress,
  )>{
    'message picture': (onProgress) => api.uploadMessageAttachment(
          'conversation',
          <int>[1, 2, 3],
          'picture.png',
          'image/png',
          onCompressionProgress: onProgress,
        ),
    'conversation picture': (onProgress) => api.uploadConversationAvatar(
          'conversation',
          <int>[1, 2, 3],
          'picture.png',
          'image/png',
          onCompressionProgress: onProgress,
        ),
    'file': (onProgress) => api.uploadFile(
          fileBytes: <int>[1, 2, 3],
          fileName: 'picture.png',
          fileType: 'image/png',
          onCompressionProgress: onProgress,
        ),
    'profile picture': (onProgress) => api.uploadAvatarToProfile(
          fileBytes: <int>[1, 2, 3],
          fileName: 'picture.png',
          fileType: 'image/png',
          onCompressionProgress: onProgress,
        ),
  };

  for (final MapEntry(key: name, value: upload) in prepared.entries) {
    test('a $name prepared by one account is not sent as the next', () async {
      var switched = false;
      await settled(upload((_) {
        if (switched) return;
        switched = true;
        become('account-b');
      }));
      expect(switched, isTrue);
      expect(writers, isEmpty);
    });
  }

  test('a picture begun signed out stays with the first account that sends it',
      () async {
    api.setAuthTokenForTesting(null);
    api.setHttpClient(MockClient((request) async {
      writers.add(_accountOf(request));
      become('account-b');
      return http.Response('{"success":false}', 429,
          headers: const <String, String>{'retry-after': '1'});
    }));

    final result = await settled(api.uploadAvatarToProfile(
      fileBytes: <int>[1, 2, 3],
      fileName: 'picture.png',
      fileType: 'image/png',
      onCompressionProgress: (_) {
        if (writers.isEmpty) become('account-a');
      },
    ));

    expect(result, isA<StateError>());
    expect(writers, <String>['account-a']);
  });

  // The first wait of these calls is for the session itself.
  final waitsForSession = <String, Future<Object?> Function()>{
    'file': () => api.uploadFile(
          fileBytes: <int>[1, 2, 3],
          fileName: 'picture.png',
          fileType: 'image/png',
          compress: false,
        ),
    'event': () => api.createEvent(<String, dynamic>{'title': 'Opening'}),
    'exhibition change': () =>
        api.updateExhibition('exhibition', <String, dynamic>{'title': 'New'}),
    'event removal': () => api.deleteEvent('event'),
    'invitation answer': () => api.acceptInvite('invite'),
    'profile change': () =>
        api.updateProfile('wallet-a', <String, dynamic>{'bio': 'Hello'}),
  };

  for (final MapEntry(key: name, value: write) in waitsForSession.entries) {
    test('a $name waiting for its session is not sent as the next account',
        () async {
      final request = settled(write());
      become('account-b');
      await request;
      expect(requests, 0);
    });

    test('a $name waiting for its session goes out for the same account',
        () async {
      final request = settled(write());
      api.refreshAuthSessionForTesting(AccountSessionFixture.jwt(
        accountId: 'account-a',
        email: 'renewed-account-a@example.invalid',
      ));
      await request;
      expect(writers, isNotEmpty);
      expect(writers.toSet(), <String>{'account-a'});
    });
  }

  for (final status in <int>[429, 500]) {
    for (final next in <String>['account-a', 'account-b']) {
      test('a profile save repeated after $status with $next signed in',
          () async {
        api.setHttpClient(MockClient((request) async {
          writers.add(_accountOf(request));
          if (writers.length > 1) {
            return http.Response('{"success":true,"data":{}}', 200);
          }
          become(next);
          return http.Response('{"success":false}', status,
              headers: const <String, String>{'retry-after': '0'});
        }));

        final result = await settled(
          api.saveProfile(<String, dynamic>{'displayName': 'Fake person'}),
        );

        if (next == 'account-a') {
          expect(result, isA<Map<String, dynamic>>());
          expect(writers, <String>['account-a', 'account-a']);
        } else {
          expect(result, isA<StateError>());
          expect(writers, <String>['account-a']);
        }
      });
    }
  }

  test('a write refused without a session is sent after signing in', () async {
    api.setAuthTokenForTesting(null);
    refusals = 1;
    signIn.onRefused = () => become('account-a');
    await settled(api.markMessageRead('conversation', 'message'));
    expect(writers, <String>['', 'account-a']);
  });

  // A credential without a readable account can only be the same one or not.
  for (final (before, after) in <(String?, String)>[
    ('unreadable-a', 'unreadable-b'),
    ('unreadable-a', AccountSessionFixture.jwt(accountId: 'account-b')),
    (null, 'unreadable-b'),
  ]) {
    test('a write is not sent when ${before ?? 'account-a'} becomes $after',
        () async {
      if (before != null) api.setAuthTokenForTesting(before);
      signIn.hold();
      final request = settled(api.sendMessage('conversation', 'Hello'));
      await pumpEventQueue();
      api.setAuthTokenForTesting(after);
      signIn.settle();
      await request;
      expect(requests, 0);
    });
  }

  test('a write goes out while its unreadable credential stays the same',
      () async {
    api.setAuthTokenForTesting('unreadable-a');
    signIn.hold();
    final request = settled(api.sendMessage('conversation', 'Hello'));
    await pumpEventQueue();
    signIn.settle();
    await request;
    expect(requests, 1);
  });
}
