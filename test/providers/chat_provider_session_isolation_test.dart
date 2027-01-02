import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import '../helpers/secure_storage_absent.dart';

/// Serves chat endpoints from the test. Held requests are queued per endpoint
/// and resolved oldest-first, so a test can answer account A's request after
/// the session has moved on to account B.
class _ChatHttp {
  _ChatHttp({this.walletlessProfile = false});

  final bool walletlessProfile;
  final Map<String, List<Completer<http.Response>>> _held = {};
  final Map<String, Completer<void>> _arrived = {};

  /// Every request as "METHOD path", in arrival order.
  final List<String> requests = [];

  http.Response? _immediate(String path) {
    if (path == '/api/profiles/me') {
      return http.Response(
        jsonEncode({
          'success': true,
          'data': walletlessProfile
              ? <String, dynamic>{}
              : {'wallet_address': 'walletA'},
        }),
        200,
      );
    }
    if (path.endsWith('/members')) {
      return http.Response(jsonEncode({'success': true, 'data': []}), 200);
    }
    return null;
  }

  /// Endpoint key for a request, or null when the mock does not serve it.
  String? _keyFor(String method, String path) {
    if (path == '/api/messages') {
      return method == 'POST' ? 'create' : 'conversations';
    }
    if (path.startsWith('/api/messages/')) {
      if (path.endsWith('/messages') && method == 'POST') return 'send';
      if (path.endsWith('/messages')) return 'messages';
      if (RegExp(r'^/api/messages/[^/]+/messages/[^/]+/read$').hasMatch(path)) {
        return 'messageRead';
      }
      if (RegExp(r'^/api/messages/[^/]+/read$').hasMatch(path)) {
        return 'conversationRead';
      }
    }
    return null;
  }

  /// Future that completes when the first request for [key] reaches the mock.
  Future<void> arrived(String key) {
    return _arrived.putIfAbsent(key, () => Completer<void>()).future;
  }

  Future<void> arrivedCount(String key, int count) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while ((_held[key]?.length ?? 0) < count) {
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException('Timed out waiting for $count $key requests');
      }
      await Future<void>.delayed(Duration.zero);
    }
  }

  /// Answers the oldest held request for [key].
  void complete(String key, Map<String, dynamic> body, {int status = 200}) {
    final queue = _held[key]!;
    queue.removeAt(0).complete(http.Response(jsonEncode(body), status));
  }

  MockClient client() {
    return MockClient((request) async {
      final path = request.url.path;
      requests.add('${request.method} $path');
      final immediate = _immediate(path);
      if (immediate != null) return immediate;
      final key = _keyFor(request.method, path);
      if (key == null) {
        return http.Response(jsonEncode({'success': false}), 404);
      }
      if (key == 'conversationRead') {
        return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
      }
      final completer = Completer<http.Response>();
      _held.putIfAbsent(key, () => []).add(completer);
      final arrived = _arrived.putIfAbsent(key, () => Completer<void>());
      if (!arrived.isCompleted) arrived.complete();
      return completer.future;
    });
  }
}

Map<String, dynamic> _conversation(String id) => {
      'id': id,
      'title': 'Conversation $id',
      'unreadCount': 3,
      'memberWallets': ['walletB'],
    };

Map<String, dynamic> _message(String id, String conversationId) => {
      'id': id,
      'conversationId': conversationId,
      'senderWallet': 'walletB',
      'message': 'hello from B',
      'createdAt': DateTime.utc(2026, 10, 21).toIso8601String(),
    };

/// The signed-in account as the app hands it to the provider.
class _SignedIn extends ProfileProvider {
  _SignedIn(this.account);

  String account;

  @override
  bool get isSignedIn => true;

  @override
  UserProfile get currentUser => UserProfile(
        id: account,
        userId: account,
        walletAddress: '',
        username: account,
        displayName: account,
        bio: '',
        avatar: '',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
}

const _walletlessA = 'walletless-account-a';
const _walletlessB = 'walletless-account-b';

/// A session token carrying only the canonical account id, as a walletless
/// account has. [refresh] re-issues the token for the same account.
String _walletlessToken(String accountId, {int refresh = 0}) {
  final payload = jsonEncode({
    'id': accountId,
    'iat': refresh,
    'exp':
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
            1000,
  });
  return 'e30.${base64Url.encode(utf8.encode(payload)).replaceAll('=', '')}.synthetic';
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

  test('late conversations for account A are dropped after sign-out', () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    provider.setCurrentWalletForTesting('walletA');

    final pending = provider.refreshConversations();
    await http.arrived('conversations');

    // Sign-out: no token, no wallet, no profile.
    BackendApiService().setAuthTokenForTesting(null);
    provider.bindAuthContext(walletAddress: null);
    expect(provider.conversations, isEmpty);

    http.complete('conversations', {
      'success': true,
      'data': [_conversation('convA')],
    });
    await expectLater(pending, completes);

    expect(provider.conversations, isEmpty);
    expect(provider.unreadCounts, isEmpty);
  });

  test('late messages for account A are not returned or cached after sign-out',
      () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    provider.setCurrentWalletForTesting('walletA');

    final pending = provider.loadMessages('convA');
    await http.arrived('messages');

    BackendApiService().setAuthTokenForTesting(null);
    provider.bindAuthContext(walletAddress: null);

    http.complete('messages', {
      'success': true,
      'data': [_message('m1', 'convA')],
    });
    final result = await pending;

    expect(result, isEmpty);
    expect(provider.messages, isEmpty);
  });

  test('a delayed open does not mark read after Back closes the conversation',
      () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');
    final provider = ChatProvider();
    addTearDown(provider.dispose);
    provider.setCurrentWalletForTesting('walletA');

    final opening = provider.openConversation('convA');
    await http.arrived('messages');
    await provider.closeConversation('convA');
    http.complete('messages', {'success': true, 'data': []});
    await opening;

    expect(
      http.requests
          .where((request) => request.endsWith('/api/messages/convA/read')),
      isEmpty,
      reason: 'a conversation closed during loading stays unread',
    );
  });

  test('an old open cannot mark a reopened conversation read', () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');
    final provider = ChatProvider();
    addTearDown(provider.dispose);
    provider.setCurrentWalletForTesting('walletA');

    final firstOpen = provider.openConversation('convA');
    await http.arrivedCount('messages', 1);
    await provider.closeConversation('convA');
    final reopened = provider.openConversation('convA');
    await http.arrivedCount('messages', 2);

    http.complete('messages', {'success': true, 'data': []});
    await firstOpen;
    expect(
      http.requests
          .where((request) => request.endsWith('/api/messages/convA/read')),
      isEmpty,
      reason: 'the first open belongs to the closed lifecycle',
    );

    http.complete('messages', {'success': true, 'data': []});
    await reopened;
    expect(
      http.requests
          .where((request) => request.endsWith('/api/messages/convA/read')),
      hasLength(1),
      reason: 'the current open lifecycle may mark its conversation read',
    );
  });

  test('a delayed open cannot mark read after the chat session changes',
      () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');
    final provider = ChatProvider();
    addTearDown(provider.dispose);
    provider.setCurrentWalletForTesting('walletA');

    final opening = provider.openConversation('convA');
    await http.arrived('messages');
    provider.resetSessionForTesting('walletChanged');
    BackendApiService().setAuthTokenForTesting('tokenB');
    provider.setCurrentWalletForTesting('walletB');
    http.complete('messages', {'success': true, 'data': []});
    await opening;

    expect(
      http.requests
          .where((request) => request.endsWith('/api/messages/convA/read')),
      isEmpty,
      reason: 'the previous generation cannot read under the new account',
    );
  });

  test(
      'late conversation refresh for account A is dropped after '
      'wallet change', () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    provider.setCurrentWalletForTesting('walletA');

    final pending = provider.refreshConversations();
    await http.arrived('conversations');

    // Switch to B while A's list request is still in flight.
    unawaited(provider.setCurrentWallet('walletB'));
    await Future<void>.delayed(Duration.zero);

    http.complete('conversations', {
      'success': true,
      'data': [_conversation('convA')],
    });
    await pending;

    expect(provider.conversations, isEmpty);
    expect(provider.unreadCounts, isEmpty);
  });

  test(
      'sendMessage completing for account A does not write to the new '
      'session after wallet change', () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    provider.setCurrentWalletForTesting('walletA');

    final pending = provider.sendMessage('convA', 'hi');
    await http.arrived('send');

    unawaited(provider.setCurrentWallet('walletB'));
    await Future<void>.delayed(Duration.zero);

    http.complete('send', {
      'success': true,
      'data': _message('m2', 'convA'),
    });
    await pending;

    expect(provider.messages.containsKey('convA'), isFalse);
    expect(provider.messages, isEmpty);
  });

  test('late message read cannot mark the new account conversation read',
      () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    provider.setCurrentWalletForTesting('walletA');

    final pending = provider.markMessageRead('convA', 'm1');
    await http.arrived('messageRead');

    final accountAGeneration = provider.sessionGeneration;
    provider.resetSessionForTesting('walletChanged');
    BackendApiService().setAuthTokenForTesting('tokenB');
    provider.setCurrentWalletForTesting('walletB');
    expect(provider.sessionGeneration, greaterThan(accountAGeneration));

    // Server says the message is not found, which would normally fall back to
    // marking the whole conversation read under the new account token.
    http.complete('messageRead', {'success': false}, status: 404);
    await pending;

    expect(http.requests, isNot(contains('PUT /api/messages/convA/read')));
  });

  test('wallet change clears per-account caches and conversations', () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    provider.setCurrentWalletForTesting('walletA');

    // Populate A's state from a completed load.
    final loadA = provider.loadMessages('convA');
    await http.arrived('messages');
    http.complete('messages', {
      'success': true,
      'data': [_message('m1', 'convA')],
    });
    await loadA;
    expect(provider.messages.containsKey('convA'), isTrue);

    final refreshA = provider.refreshConversations();
    await http.arrived('conversations');
    http.complete('conversations', {
      'success': true,
      'data': [_conversation('convA')],
    });
    await refreshA;
    expect(provider.conversations, isNotEmpty);
    expect(provider.unreadCounts['convA'], 3);

    // Wallet change to B: A's caches, conversations and unread counts go.
    unawaited(provider.setCurrentWallet('walletB'));
    await Future<void>.delayed(Duration.zero);

    expect(provider.messages, isEmpty);
    expect(provider.conversations, isEmpty);
    expect(provider.unreadCounts, isEmpty);
    expect(provider.totalUnread, 0);
  });

  test(
      'socket message for a conversation of the previous session is ignored '
      'after switch', () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    provider.setCurrentWalletForTesting('walletA');

    final refreshA = provider.refreshConversations();
    await http.arrived('conversations');
    http.complete('conversations', {
      'success': true,
      'data': [_conversation('convA')],
    });
    await refreshA;
    expect(provider.conversations, isNotEmpty);

    unawaited(provider.setCurrentWallet('walletB'));
    await Future<void>.delayed(Duration.zero);
    expect(provider.conversations, isEmpty);

    // A late frame for A's conversation arrives after the switch.
    provider.handleIncomingMessageForTesting(_message('m3', 'convA'));

    expect(provider.messages.containsKey('convA'), isFalse);
    expect(provider.unreadCounts, isEmpty);
  });

  test(
      'switch from wallet account A to a walletless account clears A chat '
      'state', () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    provider.setCurrentWalletForTesting('walletA');

    final refreshA = provider.refreshConversations();
    await http.arrived('conversations');
    http.complete('conversations', {
      'success': true,
      'data': [_conversation('convA')],
    });
    await refreshA;
    final loadA = provider.loadMessages('convA');
    await http.arrived('messages');
    http.complete('messages', {
      'success': true,
      'data': [_message('m1', 'convA')],
    });
    await loadA;
    expect(provider.conversations, isNotEmpty);
    expect(provider.messages.containsKey('convA'), isTrue);
    expect(provider.participantIdentitySnapshot, isNotEmpty);
    expect(provider.debugResourceSnapshot['cachedUsers'], greaterThan(0));
    expect(provider.unreadCounts['convA'], 3);

    // Account B signs in with its own token and no wallet.
    BackendApiService().setAuthTokenForTesting('tokenB');
    provider.bindAuthContext(profileProvider: _SignedIn('account-B'));

    expect(provider.conversations, isEmpty);
    expect(provider.messages, isEmpty);
    expect(provider.unreadCounts, isEmpty);
    expect(provider.totalUnread, 0);
    expect(provider.participantIdentitySnapshot, isEmpty);
    expect(provider.debugResourceSnapshot['cachedUsers'], 0);
  });

  test(
      'walletless account switch clears cached chat state while token refresh '
      'for the same account preserves it', () async {
    final http = _ChatHttp(walletlessProfile: true);
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    // Account A has no wallet. Initialize and seed its account-scoped state.
    final account = _SignedIn('account-A');
    provider.bindAuthContext(profileProvider: account);
    await http.arrived('conversations');
    http.complete('conversations', {
      'success': true,
      'data': [_conversation('convA')],
    });
    await Future<void>.delayed(Duration.zero);
    final loadA = provider.loadMessages('convA');
    await http.arrived('messages');
    http.complete('messages', {
      'success': true,
      'data': [_message('m1', 'convA')],
    });
    await loadA;
    expect(provider.conversations, isNotEmpty);
    expect(provider.messages.containsKey('convA'), isTrue);
    expect(provider.participantIdentitySnapshot, isNotEmpty);
    expect(provider.debugResourceSnapshot['cachedUsers'], greaterThan(0));

    // Refreshing A's bearer token must not invalidate its caches.
    BackendApiService().setAuthTokenForTesting('tokenA-refreshed');
    provider.bindAuthContext(profileProvider: account);
    expect(provider.conversations, isNotEmpty);
    expect(provider.messages.containsKey('convA'), isTrue);
    expect(provider.participantIdentitySnapshot, isNotEmpty);
    expect(provider.debugResourceSnapshot['cachedUsers'], greaterThan(0));

    // Account B is also walletless; a different canonical account must reset A.
    BackendApiService().setAuthTokenForTesting('tokenB');
    account.account = 'account-B';
    provider.bindAuthContext(profileProvider: account);
    expect(provider.conversations, isEmpty);
    expect(provider.messages, isEmpty);
    expect(provider.unreadCounts, isEmpty);
    expect(provider.totalUnread, 0);
    expect(provider.participantIdentitySnapshot, isEmpty);
    expect(provider.debugResourceSnapshot['cachedUsers'], 0);
  });

  test(
      'linked account switch clears cached chat state when the wallet is the '
      'same', () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    final account = _SignedIn('account-A');
    provider.bindAuthContext(
        profileProvider: account, walletAddress: 'walletA');
    await http.arrived('conversations');
    http.complete('conversations', {
      'success': true,
      'data': [_conversation('convA')],
    });
    await Future<void>.delayed(Duration.zero);
    final loadA = provider.loadMessages('convA');
    await http.arrived('messages');
    http.complete('messages', {
      'success': true,
      'data': [_message('m1', 'convA')],
    });
    await loadA;
    expect(provider.conversations, isNotEmpty);
    expect(provider.messages.containsKey('convA'), isTrue);

    BackendApiService().setAuthTokenForTesting('tokenB');
    account.account = 'account-B';
    provider.bindAuthContext(
        profileProvider: account, walletAddress: 'walletA');
    expect(provider.conversations, isEmpty);
    expect(provider.messages, isEmpty);
    expect(provider.participantIdentitySnapshot, isEmpty);
  });

  test('case-only wallet identity change resets account chat state', () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    final account = _SignedIn('account-A');
    provider.bindAuthContext(
        profileProvider: account, walletAddress: 'walletA');
    await http.arrived('conversations');
    http.complete('conversations', {
      'success': true,
      'data': [_conversation('convA')],
    });
    await Future<void>.delayed(Duration.zero);
    final loadA = provider.loadMessages('convA');
    await http.arrived('messages');
    http.complete('messages', {
      'success': true,
      'data': [_message('m1', 'convA')],
    });
    await loadA;
    expect(provider.conversations, isNotEmpty);
    expect(provider.messages.containsKey('convA'), isTrue);

    provider.bindAuthContext(
        profileProvider: account, walletAddress: 'WalletA');
    expect(provider.conversations, isEmpty);
    expect(provider.messages, isEmpty);
  });

  test('clearing the wallet on a wallet session drops its chat state',
      () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    provider.setCurrentWalletForTesting('walletA');

    final refreshA = provider.refreshConversations();
    await http.arrived('conversations');
    http.complete('conversations', {
      'success': true,
      'data': [_conversation('convA')],
    });
    await refreshA;
    expect(provider.conversations, isNotEmpty);

    await provider.setCurrentWallet('');

    expect(provider.conversations, isEmpty);
    expect(provider.unreadCounts, isEmpty);
  });

  test('socket message is ignored while no wallet is bound', () {
    final provider = ChatProvider();
    provider.setCurrentWalletForTesting(null);

    provider.handleIncomingMessageForTesting(_message('m4', 'convX'));

    expect(provider.messages, isEmpty);
    expect(provider.unreadCounts, isEmpty);
  });

  test(
      'createConversation completing for account A writes nothing after '
      'wallet change', () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    provider.setCurrentWalletForTesting('walletA');

    final pending = provider.createConversationOutcome(
      'Chat',
      false,
      ['walletB'],
    );
    await http.arrived('conversations');
    http.complete('conversations', {'success': true, 'data': []});
    await http.arrived('create');

    unawaited(provider.setCurrentWallet('walletB'));
    await Future<void>.delayed(Duration.zero);

    http.complete('create', {
      'success': true,
      'data': _conversation('convNew'),
    });
    final created = await pending;

    expect(created.conversation, isNull);
    expect(provider.conversations, isEmpty);
    expect(provider.unreadCounts, isEmpty);
  });

  test(
      'conversation creation does not create anything after a wallet change '
      'during the conversation pre-check', () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    provider.setCurrentWalletForTesting('walletA');

    final pending = provider.createConversationOutcome(
      'Chat',
      false,
      ['walletB'],
    );
    await http.arrived('conversations');

    unawaited(provider.setCurrentWallet('walletB'));
    await Future<void>.delayed(Duration.zero);

    http.complete('conversations', {
      'success': true,
      'data': [_conversation('convA')],
    });
    final created = await pending;

    expect(created.conversation, isNull);
    expect(provider.conversations, isEmpty);
    // Nothing was created. Switching wallet may legitimately ask for the new
    // wallet's debug token, so only the conversation create is forbidden.
    expect(
      http.requests.where((r) => r == 'POST /api/messages'),
      isEmpty,
    );
  });

  test(
      'conversation created for account A is not returned after message load crosses sessions',
      () async {
    final http = _ChatHttp();
    BackendApiService().setHttpClient(http.client());
    BackendApiService().setAuthTokenForTesting('tokenA');

    final provider = ChatProvider();
    addTearDown(provider.dispose);
    provider.setCurrentWalletForTesting('walletA');
    final accountAGeneration = provider.sessionGeneration;

    final pending = provider.createConversationOutcome(
      'Chat',
      false,
      const <String>['walletB'],
    );
    await http.arrived('conversations').timeout(
          const Duration(seconds: 5),
          onTimeout: () =>
              fail('conversation pre-check never reached the mock'),
        );
    http.complete('conversations', {'success': true, 'data': []});
    await http.arrived('create').timeout(
          const Duration(seconds: 5),
          onTimeout: () => fail('conversation create never reached the mock'),
        );
    http.complete('create', {
      'success': true,
      'data': _conversation('convA'),
    });
    await http.arrived('messages').timeout(
          const Duration(seconds: 5),
          onTimeout: () => fail('message load never reached the mock'),
        );

    provider.resetSessionForTesting('walletChanged');
    provider.setCurrentWalletForTesting('walletB');
    expect(provider.currentWalletForTesting, 'walletB');
    expect(provider.sessionGeneration, greaterThan(accountAGeneration));
    http.complete('messages', {'success': true, 'data': []});

    final outcome = await pending.timeout(
      const Duration(seconds: 5),
      onTimeout: () =>
          fail('account A conversation remained pending after switch'),
    );
    expect(outcome.conversation, isNull);
    expect(provider.conversations, isEmpty);
    expect(provider.messages, isEmpty);
    expect(
      http.requests
          .where((request) => request.endsWith('/api/messages/convA/read')),
      isEmpty,
      reason: 'account B must not mark account A conversation as read',
    );
  });

  test(
      'profile-created conversation stays unread until its visible screen opens',
      () async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel(
      'dexterous.com/flutter/local_notifications',
    );
    final notificationCalls = <MethodCall>[];
    final notificationShown = Completer<void>();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      notificationCalls.add(call);
      if (call.method == 'show' && !notificationShown.isCompleted) {
        notificationShown.complete();
      }
      return null;
    });
    final notifications = PushNotificationService()
      ..permissionGrantedForTesting = true;

    try {
      final http = _ChatHttp();
      BackendApiService().setHttpClient(http.client());
      BackendApiService().setAuthTokenForTesting('tokenA');

      final provider = ChatProvider();
      addTearDown(provider.dispose);
      provider.setCurrentWalletForTesting('walletA');

      final pending = provider.createConversationOutcome(
        'Chat',
        false,
        const <String>['walletB'],
        openConversationOnCreate: false,
      );
      await http.arrived('conversations');
      http.complete('conversations', {'success': true, 'data': []});
      await http.arrived('create');
      http.complete('create', {
        'success': true,
        'data': _conversation('convDeferred'),
      });

      final outcome = await pending;
      expect(outcome.conversation?.id, 'convDeferred');
      expect(
        http.requests.any((request) =>
            request.contains('/api/messages/convDeferred/messages') ||
            request.endsWith('/api/messages/convDeferred/read')),
        isFalse,
        reason:
            'creating a chat behind another page cannot load or mark it read',
      );

      provider.handleIncomingMessageForTesting({
        'id': 'message-after-deferred-create',
        'eventId': 'message-after-deferred-create',
        'conversation_id': 'convDeferred',
        'sender_wallet': 'walletB',
        'content': 'hello after creation',
        'message': 'hello after creation',
        'created_at': DateTime.utc(2026, 12, 20).toIso8601String(),
      });

      expect(provider.unreadCounts['convDeferred'], 1,
          reason: 'the later incoming message stays available as unread');
      expect(provider.totalUnread, 1);
      await notificationShown.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () =>
            fail('the later incoming message did not show a notification'),
      );
      final showCall =
          notificationCalls.singleWhere((call) => call.method == 'show');
      final arguments = showCall.arguments! as Map<Object?, Object?>;
      final payload =
          jsonDecode(arguments['payload']! as String) as Map<String, dynamic>;
      expect(payload['conversationId'], 'convDeferred');
      expect(payload['eventId'], 'message-after-deferred-create');
      expect(
        http.requests.any(
            (request) => request.endsWith('/api/messages/convDeferred/read')),
        isFalse,
        reason: 'no read acknowledgement was sent without a visible chat',
      );
    } finally {
      notifications.permissionGrantedForTesting = false;
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    }
  });

  group('walletless account identity', () {
    test('a walletless switch from A to B clears A conversations at the switch',
        () async {
      final http = _ChatHttp(walletlessProfile: true);
      BackendApiService().setHttpClient(http.client());
      BackendApiService()
          .setAuthTokenForTesting(_walletlessToken(_walletlessA));

      final provider = ChatProvider();
      addTearDown(provider.dispose);

      final loadA = provider.refreshConversations();
      await http.arrived('conversations');
      http.complete('conversations', {
        'success': true,
        'data': [_conversation('convA')],
      });
      await loadA;
      expect(provider.conversations, isNotEmpty);

      // Walletless A -> B. Both wallets are empty, and the profile that carries
      // the account id has not loaded yet. Only the identity change reaches the
      // provider before B's first request.
      BackendApiService()
          .setAuthTokenForTesting(_walletlessToken(_walletlessB));
      AccountIdentity.notifyListenersChanged();

      expect(provider.conversations, isEmpty);
      expect(provider.unreadCounts, isEmpty);
    });

    test('a same-account identity change keeps the loaded conversations',
        () async {
      final http = _ChatHttp(walletlessProfile: true);
      BackendApiService().setHttpClient(http.client());
      BackendApiService()
          .setAuthTokenForTesting(_walletlessToken(_walletlessA));

      final provider = ChatProvider();
      addTearDown(provider.dispose);
      // Account A becomes the current account; the identity listener records it.
      AccountIdentity.notifyListenersChanged();

      final loadA = provider.refreshConversations();
      await http.arrived('conversations');
      http.complete('conversations', {
        'success': true,
        'data': [_conversation('convA')],
      });
      await loadA;

      // A wallet link re-issues A's token: same account, nothing to clear.
      BackendApiService()
          .setAuthTokenForTesting(_walletlessToken(_walletlessA, refresh: 1));
      AccountIdentity.notifyListenersChanged();

      expect(provider.conversations, isNotEmpty);
      expect(provider.unreadCounts['convA'], 3);
    });
  });
}
