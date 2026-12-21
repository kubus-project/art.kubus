import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import '../helpers/secure_storage_absent.dart';

/// Synthetic API used to hold a message-read response across conversation
/// lifecycle changes while recording the exact API method and path.
class _ChatHttp {
  final Map<String, List<Completer<http.Response>>> _held = {};
  final Map<String, Completer<void>> _arrived = {};
  final List<String> requests = [];

  Future<void> arrived(String key) {
    return _arrived.putIfAbsent(key, () => Completer<void>()).future;
  }

  void complete(String key, Map<String, dynamic> body, {int status = 200}) {
    final queue = _held[key]!;
    queue.removeAt(0).complete(http.Response(jsonEncode(body), status));
  }

  String? _keyFor(String method, String path) {
    if (method == 'PUT' &&
        RegExp(r'^/api/messages/[^/]+/messages/[^/]+/read$')
            .hasMatch(path)) {
      return 'messageRead';
    }
    if (method == 'PUT' &&
        RegExp(r'^/api/messages/[^/]+/read$').hasMatch(path)) {
      return 'conversationRead';
    }
    return null;
  }

  http.Response? _immediate(String method, String path) {
    if (path == '/api/profiles/me') {
      return http.Response(
        jsonEncode({
          'success': true,
          'data': {'wallet_address': 'walletA'},
        }),
        200,
      );
    }
    if (path.endsWith('/members')) {
      return http.Response(jsonEncode({'success': true, 'data': []}), 200);
    }
    if (path == '/api/messages' && method == 'GET') {
      return http.Response(jsonEncode({'success': true, 'data': []}), 200);
    }
    if (RegExp(r'^/api/messages/[^/]+/messages$').hasMatch(path) &&
        method == 'GET') {
      return http.Response(jsonEncode({'success': true, 'data': []}), 200);
    }
    return null;
  }

  MockClient client() {
    return MockClient((request) async {
      final path = request.url.path;
      final method = request.method;
      requests.add('$method $path');

      final key = _keyFor(method, path);
      if (key == 'conversationRead') {
        return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
      }
      if (key == 'messageRead') {
        final completer = Completer<http.Response>();
        _held.putIfAbsent(key!, () => []).add(completer);
        final arrived = _arrived.putIfAbsent(key, () => Completer<void>());
        if (!arrived.isCompleted) arrived.complete();
        return completer.future;
      }

      final immediate = _immediate(method, path);
      if (immediate != null) return immediate;
      return http.Response(jsonEncode({'success': false}), 404);
    });
  }
}

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
  });

  test(
      'no conversation read fallback is sent for account A after wallet '
      'change', () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    provider.setCurrentWalletForTesting('walletA');

    final pending = provider.markMessageRead('convA', 'm1');
    await http.arrived('messageRead');

    unawaited(provider.setCurrentWallet('walletB'));
    await Future<void>.delayed(Duration.zero);

    // Server says the message is not found, which would normally fall back to
    // marking the whole conversation read.
    http.complete('messageRead', {'success': false}, status: 404);
    await pending;

    expect(
      http.requests.where((r) => r == 'POST /api/messages/convA/read'),
      isEmpty,
    );
    expect(
      http.requests.where((r) => r.endsWith('/api/messages/convA/read')),
      isEmpty,
    );
  });

  test(
      'a stale message-read 404 cannot read a same-wallet reopened '
      'conversation', () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    addTearDown(provider.dispose);
    provider.setCurrentWalletForTesting('walletA');
    final sessionGeneration = provider.sessionGeneration;

    await provider.openConversation('convA');
    final oldMessageRead = provider.markMessageRead('convA', 'm-old');
    await http.arrived('messageRead');

    await provider.closeConversation('convA');
    await provider.openConversation('convA');
    expect(provider.sessionGeneration, sessionGeneration);

    const conversationReadPath = 'PUT /api/messages/convA/read';
    expect(
      http.requests.where((request) => request == conversationReadPath),
      hasLength(2),
      reason: 'the initial and reopened conversation each mark read once',
    );

    http.complete('messageRead', {'success': false}, status: 404);
    await oldMessageRead;

    expect(
      http.requests.where(
        (request) =>
            request == 'PUT /api/messages/convA/messages/m-old/read',
      ),
      hasLength(1),
    );
    expect(
      http.requests.where((request) => request == conversationReadPath),
      hasLength(2),
      reason: 'the old open epoch must not start another conversation read',
    );
  });

  test('a failed message read falls back in the same active open epoch',
      () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    addTearDown(provider.dispose);
    provider.setCurrentWalletForTesting('walletA');
    await provider.openConversation('convA');

    final failedMessageRead = provider.markMessageRead('convA', 'm-current');
    await http.arrived('messageRead');
    http.complete('messageRead', {'success': false}, status: 404);
    await failedMessageRead;

    expect(
      http.requests.where(
        (request) =>
            request == 'PUT /api/messages/convA/messages/m-current/read',
      ),
      hasLength(1),
    );
    expect(
      http.requests.where(
        (request) => request == 'PUT /api/messages/convA/read',
      ),
      hasLength(2),
      reason: 'openConversation and the active fallback each read the thread',
    );
  });
}
