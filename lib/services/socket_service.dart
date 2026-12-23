import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:convert';
import 'auth_session_coordinator.dart';
import 'backend_api_service.dart';
// wallet_utils is intentionally not used here because the server now expects
// canonical wallet casing when subscribing to user rooms. Keep the import
// commented for reference.
// import '../utils/wallet_utils.dart';

typedef NotificationCallback = void Function(Map<String, dynamic> data);

class SocketService {
  static final SocketService _instance = SocketService._internal();
  factory SocketService() => _instance;
  SocketService._internal();

  io.Socket? _socket;
  String? _socketBaseUrl;
  String? _socketAuthToken;

  /// The token whose account the backend reported as suspended. While the
  /// session still carries it, [connect] refuses, so no caller can start a
  /// reconnect loop against a socket the server will keep rejecting.
  String? _inactiveAccountToken;
  Completer<bool>? _connectCompleter;
  final List<NotificationCallback> _notificationListeners = [];
  final List<NotificationCallback> _unreadSummaryListeners = [];
  final List<NotificationCallback> _messageListeners = [];
  final List<NotificationCallback> _messageReadListeners = [];
  final List<NotificationCallback> _conversationListeners = [];
  // Apart from the list above: those listeners read any event as a conversation.
  final List<NotificationCallback> _conversationDeletedListeners = [];
  final List<NotificationCallback> _collabListeners = [];
  final List<VoidCallback> _connectListeners = [];
  final List<NotificationCallback> _markerListeners = [];
  // Stream controllers for consumers that prefer Streams
  final StreamController<Map<String, dynamic>> _messageController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _messageReadController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>>
      _conversationMemberReadController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _notificationController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _unreadSummaryController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _collabController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _postController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _markerController =
      StreamController<Map<String, dynamic>>.broadcast();
  final List<NotificationCallback> _postListeners = [];
  String? _currentSubscribedWallet;
  // The authenticated account UUID the personal room was subscribed by. Held
  // alongside the wallet so a walletless session (no wallet) can resubscribe and
  // tear down by UUID.
  String? _currentSubscribedAccountId;
  // Counts personal-room subscribe attempts, so a superseded attempt never
  // clears the identity a newer attempt holds.
  int _personalSubscribeAttempt = 0;
  final Set<String> _subscribedConversations = {};
  final Map<String, _PendingSubscriptionAck> _pendingSubscriptionAcks = {};
  bool _notificationHandlerRegistered = false;
  final List<NotificationCallback> _messageReactionListeners = [];

  void _log(String msg) {
    if (!kDebugMode) return;
    try {
      debugPrint('SocketService: ${DateTime.now().toIso8601String()} - $msg');
    } catch (_) {}
  }

  void _logEventDetails(String eventName, Map<String, dynamic> payload) {
    // Simplified logging for production
    final messageId = payload['message_id'] ?? payload['messageId'] ?? '';
    final wallet = payload['wallet'] ?? payload['reader'] ?? '';
    final conversationId =
        payload['conversation_id'] ?? payload['conversationId'] ?? '';
    _log('$eventName -> msg=$messageId, wallet=$wallet, conv=$conversationId');
  }

  void _addToListeners<T>(List<T> list, T cb) {
    if (!list.contains(cb)) list.add(cb);
  }

  void _removeFromListeners<T>(List<T> list, T cb) {
    list.remove(cb);
  }

  /// Add a listener for incoming notifications. Multiple listeners are supported.
  void addNotificationListener(NotificationCallback cb) =>
      _addToListeners(_notificationListeners, cb);

  /// Remove a previously added listener.
  void removeNotificationListener(NotificationCallback cb) =>
      _removeFromListeners(_notificationListeners, cb);

  /// Add a listener for authoritative account notification/message unread
  /// snapshots. These events are separate from notification rows.
  void addUnreadSummaryListener(NotificationCallback cb) =>
      _addToListeners(_unreadSummaryListeners, cb);

  void removeUnreadSummaryListener(NotificationCallback cb) =>
      _removeFromListeners(_unreadSummaryListeners, cb);

  void addCollabListener(NotificationCallback cb) =>
      _addToListeners(_collabListeners, cb);

  void removeCollabListener(NotificationCallback cb) =>
      _removeFromListeners(_collabListeners, cb);

  void addMessageListener(NotificationCallback cb) =>
      _addToListeners(_messageListeners, cb);

  void addMessageReadListener(NotificationCallback cb) =>
      _addToListeners(_messageReadListeners, cb);

  void removeMessageListener(NotificationCallback cb) =>
      _removeFromListeners(_messageListeners, cb);

  void removeMessageReadListener(NotificationCallback cb) =>
      _removeFromListeners(_messageReadListeners, cb);

  void addConversationDeletedListener(NotificationCallback cb) =>
      _addToListeners(_conversationDeletedListeners, cb);

  void removeConversationDeletedListener(NotificationCallback cb) =>
      _removeFromListeners(_conversationDeletedListeners, cb);

  void addConversationListener(NotificationCallback cb) =>
      _addToListeners(_conversationListeners, cb);

  void removeConversationListener(NotificationCallback cb) =>
      _removeFromListeners(_conversationListeners, cb);

  void addMessageReactionListener(NotificationCallback cb) =>
      _addToListeners(_messageReactionListeners, cb);

  void removeMessageReactionListener(NotificationCallback cb) =>
      _removeFromListeners(_messageReactionListeners, cb);

  /// Test seam: when true, [connect] reports failure without creating a socket,
  /// so a widget test never dials the backend. A real handshake can finish after
  /// the test has torn down and leave a close timer on its fake clock.
  @visibleForTesting
  static bool debugDisableConnect = false;

  /// Socket.IO options for a handshake that carries [token].
  ///
  /// `forceNew` is required. Without it socket_io_client reuses the Manager it
  /// cached for this URL, and that Manager returns the Socket it already holds.
  /// That Socket keeps the `auth` it was constructed with, so after a
  /// suspension and a fresh sign-in the handshake would carry the old JWT.
  static Map<String, dynamic> handshakeOptionsFor(String token) {
    return <String, dynamic>{
      // Prefer WebSocket but allow polling fallback (some networks/proxies
      // block WS, which otherwise surfaces as "No transports available").
      'transports': ['websocket', 'polling'],
      'autoConnect': false,
      'forceNew': true,
      // Default socket.io backoff caps at 5s forever; when the server is
      // unreachable that means a radio wakeup every few seconds for the
      // whole session. Let retries back off up to 30s instead — reconnects
      // after transient drops still happen quickly (first retries stay ~1s).
      'reconnectionDelay': 1000,
      'reconnectionDelayMax': 30000,
      'auth': token.isNotEmpty ? {'token': token} : {},
      'extraHeaders':
          token.isNotEmpty ? {'Authorization': 'Bearer $token'} : {},
    };
  }

  /// Connects socket to backend. If `baseUrl` is null uses `BackendApiService().baseUrl`.
  /// Returns true when connected, false on error/timeout.
  Future<bool> connect([String? baseUrl]) async {
    if (debugDisableConnect) return false;
    final api = BackendApiService();

    // Ensure auth token is loaded so we can supply it to the socket handshake.
    try {
      await api.ensureAuthLoaded();
    } catch (e) {
      _log('ensureAuthLoaded failed: $e');
    }

    final resolvedBase = (baseUrl ?? api.baseUrl).replaceAll(
      RegExp(r'/+$'),
      '',
    );

    final nextToken = (api.getAuthToken() ?? '').trim();
    final currentToken = (_socketAuthToken ?? '').trim();

    // A new sign-in (different token) clears the suspension; the same token
    // never reconnects.
    if (nextToken != _inactiveAccountToken) _inactiveAccountToken = null;
    if (_inactiveAccountToken != null) {
      _log('connect skipped: account suspended');
      return false;
    }

    // If auth token changes (login/logout) we must recreate the socket so the
    // handshake includes the new token. This prevents "anonymous socket" state
    // where presence/chat subscriptions silently fail until app restart.
    if (_socket != null && nextToken != currentToken) {
      disconnect();
    }

    // If the target base URL changes, reset the socket instance.
    if (_socket != null &&
        _socketBaseUrl != null &&
        _socketBaseUrl != resolvedBase) {
      disconnect();
    }

    if (_socket != null && _socket!.connected) return true;

    // Reuse an in-flight connect attempt.
    if (_connectCompleter != null) {
      return _connectCompleter!.future.timeout(
        const Duration(seconds: 6),
        onTimeout: () => false,
      );
    }

    if (_socket == null) {
      final token = (api.getAuthToken() ?? '').trim();
      _socketAuthToken = token.isNotEmpty ? token : null;
      final options = handshakeOptionsFor(token);

      _socketBaseUrl = resolvedBase;
      _socket = io.io(resolvedBase, options);

      // Register all event handlers once per socket instance.
      _notificationHandlerRegistered = false;
      _registerAllHandlers();

      _socket!.onConnect((_) => _handleConnected());

      _socket!.onDisconnect((_) {
        _log('Disconnected');
        _resolveAllPendingSubscriptionAcks(false);
        _subscribedConversations.clear();
        final c = _connectCompleter;
        if (c != null && !c.isCompleted) c.complete(false);
        _connectCompleter = null;
      });

      // Fail fast on connection errors.
      _socket!.on('connect_error', (err) {
        _log('connect_error: $err');
        if (AccountInactiveSignal.isSocketError(err)) {
          _handleAccountInactive();
          return;
        }
        _resolveAllPendingSubscriptionAcks(false);
        final c = _connectCompleter;
        if (c != null && !c.isCompleted) c.complete(false);
        _connectCompleter = null;
      });

      // Event-time rejection: the server emits `auth:error` and disconnects.
      _socket!.on('auth:error', (data) {
        _log('auth:error: $data');
        if (AccountInactiveSignal.isSocketError(data)) _handleAccountInactive();
      });
    }

    _connectCompleter = Completer<bool>();

    // Start connection.
    try {
      _socket!.connect();
    } catch (e) {
      _log('connect() error: $e');
      final c = _connectCompleter;
      if (c != null && !c.isCompleted) c.complete(false);
      _connectCompleter = null;
      return false;
    }

    // Wait up to 6 seconds for connect.
    return _connectCompleter!.future.timeout(
      const Duration(seconds: 6),
      onTimeout: () => false,
    );
  }

  // Stream getters for consumers
  bool get isConnected => _socket?.connected == true;

  bool isSubscribedToConversation(String conversationId) {
    return _subscribedConversations.contains(conversationId);
  }

  Stream<Map<String, dynamic>> get onMessageReceived =>
      _messageController.stream;
  Stream<Map<String, dynamic>> get onMessageRead =>
      _messageReadController.stream;
  Stream<Map<String, dynamic>> get onConversationMemberRead =>
      _conversationMemberReadController.stream;
  Stream<Map<String, dynamic>> get onNotification =>
      _notificationController.stream;
  Stream<Map<String, dynamic>> get onUnreadSummary =>
      _unreadSummaryController.stream;
  Stream<Map<String, dynamic>> get onCollab => _collabController.stream;
  Stream<Map<String, dynamic>> get onPostCreated => _postController.stream;
  Stream<Map<String, dynamic>> get onMarkerCreated => _markerController.stream;

  void addPostListener(NotificationCallback cb) =>
      _addToListeners(_postListeners, cb);

  void removePostListener(NotificationCallback cb) =>
      _removeFromListeners(_postListeners, cb);

  void addMarkerListener(NotificationCallback cb) =>
      _addToListeners(_markerListeners, cb);

  void removeMarkerListener(NotificationCallback cb) =>
      _removeFromListeners(_markerListeners, cb);

  /// Connects and attempts to subscribe, resolving when subscription is confirmed or rejects on timeout/error
  Future<bool> connectAndSubscribe(
    String baseUrl,
    String walletAddress, {
    String? accountId,
    Duration timeout = const Duration(seconds: 6),
  }) async {
    try {
      final connected = await connect(baseUrl);
      if (!connected) return false;
      return await _subscribeUserWithAck(
        walletAddress,
        accountId: accountId,
        timeout: timeout,
      );
    } catch (e) {
      _log('connectAndSubscribe error: $e');
      return false;
    }
  }

  void addConnectListener(VoidCallback cb) =>
      _addToListeners(_connectListeners, cb);

  void removeConnectListener(VoidCallback cb) =>
      _removeFromListeners(_connectListeners, cb);

  /// Subscribe to personal user room. Requires server validation with JWT.
  /// Will auto-connect if needed and avoid duplicate subscriptions.
  ///
  /// A session with a wallet subscribes by wallet; the server joins the account
  /// room for the authenticated account in the same subscription. A walletless
  /// session subscribes by its account UUID. [accountId] must be the current
  /// session's account id, never another account's.
  void subscribeUser(String walletAddress, {String? accountId}) {
    unawaited(_subscribeUserWithAck(walletAddress, accountId: accountId));
  }

  Future<bool> _subscribeUserWithAck(
    String walletAddress, {
    String? accountId,
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final roomWallet = walletAddress.trim();
    final previousWallet = (_currentSubscribedWallet ?? '').trim();
    final previousAccount = (_currentSubscribedAccountId ?? '').trim();
    var roomAccount = (accountId ?? '').trim();
    // A wallet subscribe from the same session without an id keeps the id it
    // held: teardown leaves the account room by that id.
    if (roomAccount.isEmpty &&
        roomWallet.isNotEmpty &&
        roomWallet == previousWallet) {
      roomAccount = previousAccount;
    }
    // The identifier the server accepts: the wallet when there is one, else the
    // authenticated account UUID. Empty identities never subscribe.
    final identity = roomWallet.isNotEmpty ? roomWallet : roomAccount;
    if (identity.isEmpty) return false;
    final expectedRoom = _personalRoomKey(roomWallet, roomAccount);

    final previousIdentity =
        previousWallet.isNotEmpty ? previousWallet : previousAccount;
    final socketReady = _socket != null && _socket!.connected;

    if (!socketReady) {
      _holdPersonalSubscription(roomWallet, roomAccount);
      _log('subscribeUser queued until socket connects');
      unawaited(connect());
      return false;
    }

    if (previousIdentity == identity &&
        !_pendingSubscriptionAcks.containsKey(expectedRoom)) {
      // The room is already joined. Record the account id this call names, so
      // teardown can leave the account room by it.
      _holdPersonalSubscription(roomWallet, roomAccount);
      _log('Already subscribed to the personal room');
      return true;
    }

    if (previousIdentity.isNotEmpty) {
      _socket!.emit('unsubscribe:user', previousIdentity);
      _resolvePendingSubscriptionAck(
        _personalRoomKey(previousWallet, previousAccount),
        false,
      );
    }

    _holdPersonalSubscription(roomWallet, roomAccount);
    final attempt = ++_personalSubscribeAttempt;
    final ok = await _awaitSubscriptionAck(
      room: expectedRoom,
      timeout: timeout,
      emitRequest: () {
        _socket!.emit('subscribe:user', identity);
        _log(
          'emitted subscribe:user (${roomWallet.isNotEmpty ? 'wallet' : 'account'})',
        );
      },
    );
    if (ok) {
      _log('subscribe:ok for personal room ($expectedRoom)');
      return true;
    }
    _log('subscribe:error for personal room');
    // A superseded attempt must not clear the identity a newer one now holds.
    if (attempt == _personalSubscribeAttempt &&
        _holdsPersonalSubscription(roomWallet, roomAccount)) {
      _releasePersonalSubscription();
    }
    return false;
  }

  /// The room the server joins for a personal subscription: `user:<wallet>` when
  /// the session has a wallet, else `account:<uuid>`.
  String _personalRoomKey(String wallet, String accountId) =>
      wallet.isNotEmpty ? 'user:$wallet' : 'account:$accountId';

  void _holdPersonalSubscription(String wallet, String accountId) {
    _currentSubscribedWallet = wallet.isEmpty ? null : wallet;
    _currentSubscribedAccountId = accountId.isEmpty ? null : accountId;
  }

  bool _holdsPersonalSubscription(String wallet, String accountId) =>
      (_currentSubscribedWallet ?? '') == wallet &&
      (_currentSubscribedAccountId ?? '') == accountId;

  void _releasePersonalSubscription() {
    _currentSubscribedWallet = null;
    _currentSubscribedAccountId = null;
  }

  void _handleConnected() {
    _log('Connected');
    // Re-subscribe with the identity this session already held.
    _resubscribe();
    // Notify connect listeners so UI can refresh data.
    for (final cb in _connectListeners) {
      try {
        cb();
      } catch (e) {
        _log('connect listener error: $e');
      }
    }
    final c = _connectCompleter;
    if (c != null && !c.isCompleted) c.complete(true);
    _connectCompleter = null;
  }

  void _registerAllHandlers() {
    if (_socket == null) return;
    if (_notificationHandlerRegistered) return;
    _notificationHandlerRegistered = true;

    // Helper to normalize incoming payloads which may be a Map, JSON string, or a List
    Map<String, dynamic>? mapFromPayload(dynamic data) {
      try {
        if (data == null) {
          return null;
        }
        if (data is Map<String, dynamic>) {
          return Map<String, dynamic>.from(data);
        }
        if (data is String) {
          try {
            final parsed = json.decode(data);
            if (parsed is Map<String, dynamic>) {
              return Map<String, dynamic>.from(parsed);
            }
            if (parsed is List && parsed.isNotEmpty && parsed.first is Map) {
              return Map<String, dynamic>.from(parsed.first as Map);
            }
          } catch (_) {
            // not JSON, ignore
          }
        }
        if (data is List && data.isNotEmpty) {
          final first = data.first;
          if (first is Map) {
            return Map<String, dynamic>.from(first);
          }
          if (first is String) {
            try {
              final parsed = json.decode(first);
              if (parsed is Map<String, dynamic>) {
                return Map<String, dynamic>.from(parsed);
              }
            } catch (_) {}
          }
        }
      } catch (_) {}
      return null;
    }

    _socket!.on('subscribe:ok', (payload) {
      final rooms = _extractSubscriptionRooms(payload);
      if (rooms.isEmpty) {
        if (_pendingSubscriptionAcks.length == 1) {
          _resolvePendingSubscriptionAck(
            _pendingSubscriptionAcks.keys.first,
            true,
          );
        }
        return;
      }
      // The ack lists every room the socket joined. A pending request for any
      // of them is satisfied: a wallet subscribe joins the account room too.
      for (final room in rooms) {
        _resolvePendingSubscriptionAck(room, true);
      }
    });

    _socket!.on('subscribe:error', (payload) {
      try {
        _log('subscribe:error payload=$payload');
      } catch (_) {}
      final room = _extractSubscriptionRoom(payload);
      if (room != null && room.isNotEmpty) {
        _resolvePendingSubscriptionAck(room, false);
        return;
      }
      _resolveAllPendingSubscriptionAcks(false);
    });

    _socket!.on('notification:new', (data) {
      try {
        _log('Received notification:new');
        final mapped = mapFromPayload(data);
        if (mapped != null) {
          _log(
            'notification:new -> listeners=${_notificationListeners.length}',
          );
          for (final l in _notificationListeners) {
            try {
              l(mapped);
            } catch (e) {
              _log('notification:new listener error: $e');
            }
          }
          try {
            _notificationController.add(mapped);
            _log('notification:new -> controller.added');
          } catch (e) {
            _log('notification controller add error: $e');
          }
        } else {
          _log(
            'notification:new -> payload could not be mapped; dropping (never route to message listeners)',
          );
        }
      } catch (e) {
        _log('notification:new handler error: $e');
      }
    });

    _socket!.on('notification:unread-summary', (data) {
      try {
        final mapped = mapFromPayload(data);
        if (mapped == null) {
          _log(
            'notification:unread-summary payload could not be mapped; dropping',
          );
          return;
        }
        _log(
          'notification:unread-summary -> listeners=${_unreadSummaryListeners.length}',
        );
        for (final listener in _unreadSummaryListeners) {
          try {
            listener(mapped);
          } catch (e) {
            _log('notification:unread-summary listener error: $e');
          }
        }
        try {
          _unreadSummaryController.add(mapped);
        } catch (e) {
          _log('unread-summary controller add error: $e');
        }
      } catch (e) {
        _log('notification:unread-summary handler error: $e');
      }
    });

    void emitCollabEvent(String eventName, dynamic data) {
      try {
        final mapped = mapFromPayload(data);
        if (mapped == null) return;
        final payload = Map<String, dynamic>.from(mapped);
        payload['event'] = eventName;
        _log('$eventName -> listeners=${_collabListeners.length}');
        for (final l in _collabListeners) {
          try {
            l(payload);
          } catch (e) {
            _log('$eventName listener error: $e');
          }
        }
        try {
          _collabController.add(payload);
        } catch (e) {
          _log('collab controller add error: $e');
        }
      } catch (e) {
        _log('$eventName handler error: $e');
      }
    }

    _socket!.on(
      'collab:invites-updated',
      (data) => emitCollabEvent('collab:invites-updated', data),
    );
    _socket!.on(
      'collab:members-updated',
      (data) => emitCollabEvent('collab:members-updated', data),
    );

    _socket!.on('chat:conversation-updated', (data) {
      try {
        _log('Received chat:conversation-updated');
        if (data is Map<String, dynamic>) {
          final mapped = Map<String, dynamic>.from(data);
          for (final l in _conversationListeners) {
            try {
              l(mapped);
            } catch (e) {
              _log('chat:conversation-updated listener error: $e');
            }
          }
        }
      } catch (e) {
        _log('chat:conversation-updated handler error: $e');
      }
    });

    void emitMarkerEvent(
      String eventName,
      dynamic data, {
      bool deleted = false,
    }) {
      try {
        _log('Received $eventName');
        final mapped = mapFromPayload(data);
        if (mapped == null) return;
        final payload = Map<String, dynamic>.from(mapped);
        payload['event'] = eventName;
        if (deleted) payload['deleted'] = true;
        _log('$eventName -> listeners=${_markerListeners.length}');
        for (final l in _markerListeners) {
          try {
            l(payload);
          } catch (e) {
            _log('marker listener error: $e');
          }
        }
        try {
          _markerController.add(payload);
          _log('$eventName -> controller.added');
        } catch (e) {
          _log('marker controller add error: $e');
        }
      } catch (e) {
        _log('$eventName handler error: $e');
      }
    }

    _socket!.on(
      'art-marker:created',
      (data) => emitMarkerEvent('art-marker:created', data),
    );
    _socket!.on(
      'art-marker:updated',
      (data) => emitMarkerEvent('art-marker:updated', data),
    );
    _socket!.on(
      'art-marker:deleted',
      (data) => emitMarkerEvent('art-marker:deleted', data, deleted: true),
    );
    // Feed updates: new posts or reposts
    _socket!.on('community:new_post', (data) {
      try {
        _log('Received community:new_post');
        final mapped = mapFromPayload(data);
        if (mapped != null) {
          for (final l in _postListeners) {
            try {
              l(mapped);
            } catch (e) {
              _log('post listener error: $e');
            }
          }
          try {
            _postController.add(mapped);
            _log('community:new_post -> controller.added');
          } catch (e) {
            _log('post controller add error: $e');
          }
        }
      } catch (e) {
        _log('community:new_post handler error: $e');
      }
    });
    // Also handle read-all events
    _socket!.on('notification:read-all', (data) {
      try {
        final mapped = (data is Map<String, dynamic>)
            ? Map<String, dynamic>.from(data)
            : {'type': 'read-all', 'data': data};
        _log(
          'notification:read-all -> listeners=${_notificationListeners.length}',
        );
        for (final l in _notificationListeners) {
          try {
            l(mapped);
          } catch (e) {
            _log('ReadAll listener error: $e');
          }
        }
      } catch (e) {
        _log('notification:read-all handler error: $e');
      }
    });

    // Message & conversation handlers
    _socket!.on('chat:new-message', (data) {
      try {
        _log('Received chat:new-message');
        final mapped = mapFromPayload(data);
        if (mapped != null) {
          _log('chat:new-message -> listeners=${_messageListeners.length}');
          for (final l in _messageListeners) {
            try {
              l(mapped);
            } catch (e) {
              _log('chat:new-message listener error: $e');
            }
          }
          try {
            _messageController.add(mapped);
            _log('chat:new-message -> controller.added');
          } catch (e) {
            _log('message controller add error: $e');
          }
        } else {
          _log('chat:new-message -> payload could not be mapped; dropping');
        }
      } catch (e) {
        _log('chat:new-message handler error: $e');
      }
    });

    _socket!.on('chat:message-read', (data) {
      try {
        _log('Received chat:message-read');
        final mapped = mapFromPayload(data);
        if (mapped != null) {
          _log(
            'chat:message-read -> listeners=${_messageReadListeners.length}',
          );
          for (final l in _messageReadListeners) {
            try {
              l(mapped);
            } catch (e) {
              _log('chat:message-read listener error: $e');
            }
          }
          try {
            _messageReadController.add(mapped);
            _log('chat:message-read -> controller.added');
          } catch (e) {
            _log('messageRead controller add error: $e');
          }
        } else {
          _log('chat:message-read -> payload could not be mapped; dropping');
        }
      } catch (e) {
        _log('chat:message-read handler error: $e');
      }
    });

    _socket!.on('chat:new-conversation', (data) {
      try {
        _log('Received chat:new-conversation');
        final mapped = mapFromPayload(data);
        if (mapped != null) {
          _log(
            'chat:new-conversation -> listeners=${_conversationListeners.length}',
          );
          for (final l in _conversationListeners) {
            try {
              l(mapped);
            } catch (e) {
              _log('chat:new-conversation listener error: $e');
            }
          }
        } else {
          _log(
            'chat:new-conversation -> payload could not be mapped; dropping',
          );
        }
      } catch (e) {
        _log('chat:new-conversation handler error: $e');
      }
    });

    _socket!.on('chat:members-updated', (data) {
      try {
        _log('Received chat:members-updated');
        final mapped = mapFromPayload(data);
        if (mapped != null) {
          _log(
            'chat:members-updated -> listeners=${_conversationListeners.length}',
          );
          for (final l in _conversationListeners) {
            try {
              l(mapped);
            } catch (e) {
              _log('chat:members-updated listener error: $e');
            }
          }
          try {
            _conversationMemberReadController.add(mapped);
            _log('chat:members-updated -> controller.added');
          } catch (e) {
            _log('conversationMember controller add error: $e');
          }
        } else {
          _log('chat:members-updated -> payload could not be mapped; dropping');
        }
      } catch (e) {
        _log('chat:members-updated handler error: $e');
      }
    });

    // Also accept server event names used elsewhere to maximize compatibility
    _socket!.on('message:received', (data) {
      try {
        _log('Received message:received');
        final mapped = mapFromPayload(data);
        if (mapped != null) {
          _log('message:received -> listeners=${_messageListeners.length}');
          for (final l in _messageListeners) {
            try {
              l(mapped);
            } catch (e) {
              _log('message:received listener error: $e');
            }
          }
          try {
            _messageController.add(mapped);
            _log('message:received -> controller.added');
          } catch (e) {
            _log('message controller add error: $e');
          }
        } else {
          _log('message:received -> payload could not be mapped; dropping');
        }
      } catch (e) {
        _log('message:received handler error: $e');
      }
    });

    _socket!.on('message:read', (data) {
      try {
        _log('Received message:read');
        final mapped = mapFromPayload(data);
        if (mapped != null) {
          _logEventDetails('message:read', mapped);
          _log('message:read -> listeners=${_messageReadListeners.length}');
          for (final l in _messageReadListeners) {
            try {
              l(mapped);
            } catch (e) {
              _log('message:read listener error: $e');
            }
          }
          try {
            _messageReadController.add(mapped);
            _log('message:read -> controller.added');
          } catch (e) {
            _log('messageRead controller add error: $e');
          }
        } else {
          _log('message:read -> payload could not be mapped; dropping');
        }
      } catch (e) {
        _log('message:read handler error: $e');
      }
    });

    _socket!.on('conversation:member:read', (data) {
      try {
        _log('Received conversation:member:read');
        final mapped = mapFromPayload(data);
        if (mapped != null) {
          _logEventDetails('conversation:member:read', mapped);
          _log(
            'conversation:member:read -> listeners=${_conversationListeners.length}',
          );
          for (final l in _conversationListeners) {
            try {
              l(mapped);
            } catch (e) {
              _log('conversation:member:read listener error: $e');
            }
          }
          try {
            _conversationMemberReadController.add(mapped);
            _log('conversation:member:read -> controller.added');
          } catch (e) {
            _log('conversationMember controller add error: $e');
          }
        }
      } catch (e) {
        _log('conversation:member:read handler error: $e');
      }
    });

    _socket!.on('message:reaction', (data) {
      try {
        _log('Received message:reaction');
        if (data is Map<String, dynamic>) {
          final mapped = Map<String, dynamic>.from(data);
          _log(
            'message:reaction -> listeners=${_messageReactionListeners.length}',
          );
          for (final l in _messageReactionListeners) {
            try {
              l(mapped);
            } catch (e) {
              _log('message:reaction listener error: $e');
            }
          }
        }
      } catch (e) {
        _log('message:reaction handler error: $e');
      }
    });

    _socket!.on('chat:conversation-deleted', (data) {
      try {
        if (data is! Map) return;
        final mapped = Map<String, dynamic>.from(data);
        for (final l in _conversationDeletedListeners) {
          try {
            l(mapped);
          } catch (e) {
            _log('conversation-deleted listener error: $e');
          }
        }
      } catch (e) {
        _log('chat:conversation-deleted handler error: $e');
      }
    });

    _socket!.on('chat:conversation-renamed', (data) {
      try {
        _log('Received chat:conversation-renamed');
        if (data is Map<String, dynamic>) {
          final mapped = Map<String, dynamic>.from(data);
          _log(
            'chat:conversation-renamed -> listeners=${_conversationListeners.length}',
          );
          for (final l in _conversationListeners) {
            try {
              l(mapped);
            } catch (e) {
              _log('conversation-renamed listener error: $e');
            }
          }
        }
      } catch (e) {
        _log('chat:conversation-renamed handler error: $e');
      }
    });
  }

  // Handled inline in _registerNotificationHandler

  /// Resubscribes the identity this session held before the socket dropped.
  void _resubscribe() {
    final wallet = (_currentSubscribedWallet ?? '').trim();
    final accountId = (_currentSubscribedAccountId ?? '').trim();
    if (wallet.isEmpty && accountId.isEmpty) return;
    _log('Re-subscribing personal room after reconnect');
    // Allows the resubscription: the dropped socket has nothing to unsubscribe.
    _releasePersonalSubscription();
    subscribeUser(wallet, accountId: accountId);
  }

  /// Leaves the rooms of the account being torn down: its personal rooms, by
  /// wallet and by account UUID, and every joined conversation room. Either
  /// identifier may be empty. An empty identifier falls back to the one this
  /// socket subscribed, so a teardown does not depend on the caller's copy.
  void leaveAccountRooms({String? walletAddress, String? accountId}) {
    final wallet = (walletAddress ?? '').trim().isNotEmpty
        ? walletAddress!.trim()
        : (_currentSubscribedWallet ?? '');
    final account = (accountId ?? '').trim().isNotEmpty
        ? accountId!.trim()
        : (_currentSubscribedAccountId ?? '');
    unsubscribeUser(wallet, accountId: account);
    leaveAllConversations();
  }

  /// Unsubscribes the personal rooms named by [walletAddress] and [accountId].
  /// The wallet is the identifier [subscribeUser] sends, so it is sent as-is.
  /// The UUID is the room the server joins for the authenticated account.
  void unsubscribeUser(String walletAddress, {String? accountId}) {
    final roomWallet = walletAddress.trim();
    final roomAccount = (accountId ?? '').trim();
    // Cleared even with no socket attached: a subscription queued before the
    // socket existed would otherwise resubscribe this identity on connect.
    if (roomWallet.isNotEmpty && _currentSubscribedWallet == roomWallet) {
      _currentSubscribedWallet = null;
    }
    if (roomAccount.isNotEmpty && _currentSubscribedAccountId == roomAccount) {
      _currentSubscribedAccountId = null;
    }
    final socket = _socket;
    if (socket == null) return;
    if (roomWallet.isNotEmpty) {
      socket.emit('unsubscribe:user', roomWallet);
      _resolvePendingSubscriptionAck('user:$roomWallet', false);
    }
    if (roomAccount.isNotEmpty && roomAccount != roomWallet) {
      socket.emit('unsubscribe:user', roomAccount);
      _resolvePendingSubscriptionAck('account:$roomAccount', false);
    }
  }

  /// Subscribe to a conversation room so the client receives message/read/member events
  Future<bool> subscribeConversation(
    String conversationId, {
    Duration timeout = const Duration(seconds: 6),
  }) async {
    if (_socket == null || !_socket!.connected) {
      _log('Cannot subscribe to conversation - socket not connected');
      return false;
    }

    final nid = conversationId;
    if (_subscribedConversations.contains(nid)) {
      _log('Already subscribed to conversation $nid');
      return true;
    }
    final ok = await _awaitSubscriptionAck(
      room: 'conversation:$nid',
      timeout: timeout,
      emitRequest: () => _socket!.emit('subscribe:conversation', nid),
    );
    if (ok == true) {
      _subscribedConversations.add(nid);
      return true;
    }
    return false;
  }

  /// Leave a previously subscribed conversation room
  void leaveConversation(String conversationId) {
    if (_socket == null) return;
    final nid = conversationId;
    if (!_subscribedConversations.contains(nid)) return;
    _socket!.emit('leave:conversation', nid);
    _subscribedConversations.remove(nid);
    _resolvePendingSubscriptionAck('conversation:$nid', false);
    _log('left conversation $nid');
  }

  void leaveAllConversations() {
    if (_socket == null) {
      _subscribedConversations.clear();
      return;
    }
    final ids = _subscribedConversations.toList(growable: false);
    for (final id in ids) {
      try {
        _socket!.emit('leave:conversation', id);
      } catch (_) {}
      _resolvePendingSubscriptionAck('conversation:$id', false);
    }
    _subscribedConversations.clear();
  }

  /// The backend suspended the signed-in account. Stop for good (no
  /// reconnect) and hand the session to the shared auth coordinator, which
  /// ends it exactly as for a REST `403 ACCOUNT_INACTIVE`.
  void _handleAccountInactive() {
    final token =
        (_socketAuthToken ?? BackendApiService().getAuthToken() ?? '').trim();
    // An anonymous socket has no account to suspend; a repeat is a no-op.
    if (token.isEmpty || _inactiveAccountToken == token) return;
    _inactiveAccountToken = token;

    final pending = _connectCompleter;
    if (pending != null && !pending.isCompleted) pending.complete(false);
    disconnect();
    unawaited(BackendApiService().reportAccountInactive(source: 'SOCKET'));
  }

  @visibleForTesting
  ({int posts, int notifications}) get debugFeedListenerCounts => (
        posts: _postListeners.length,
        notifications: _notificationListeners.length
      );

  @visibleForTesting
  void debugHandleServerAuthError(dynamic payload) {
    if (AccountInactiveSignal.isSocketError(payload)) {
      _handleAccountInactive();
    }
  }

  @visibleForTesting
  bool get debugAccountInactive => _inactiveAccountToken != null;

  @visibleForTesting
  void debugResetAccountInactive() => _inactiveAccountToken = null;

  /// Test seam: the socket that emits are recorded on. Null detaches it.
  @visibleForTesting
  void debugAttachSocketForTesting(io.Socket? socket) => _socket = socket;

  /// Test seam: replaces the subscribed identity and joined conversation rooms.
  @visibleForTesting
  void debugSeedRoomsForTesting({
    String? wallet,
    String? accountId,
    Iterable<String> conversations = const <String>[],
  }) {
    _currentSubscribedWallet = wallet;
    _currentSubscribedAccountId = accountId;
    _subscribedConversations
      ..clear()
      ..addAll(conversations);
  }

  /// Test seam: registers the event handlers on the attached socket.
  @visibleForTesting
  void debugRegisterHandlersForTesting() {
    _notificationHandlerRegistered = false;
    _registerAllHandlers();
  }

  /// Test seam: runs the connect handler, as a reconnect does.
  @visibleForTesting
  void debugHandleConnectForTesting() => _handleConnected();

  void disconnect() {
    _resolveAllPendingSubscriptionAcks(false);
    _socket?.disconnect();
    _socket = null;
    _socketBaseUrl = null;
    _socketAuthToken = null;
    _releasePersonalSubscription();
    _subscribedConversations.clear();
    _notificationHandlerRegistered = false;
    _connectCompleter = null;
  }

  /// Returns the wallet address the socket is currently subscribed to (user room), or null.
  String? get currentSubscribedWallet => _currentSubscribedWallet;

  /// The account UUID the personal room was subscribed by, or null.
  String? get currentSubscribedAccountId => _currentSubscribedAccountId;

  Set<String> get subscribedConversationIds =>
      Set<String>.unmodifiable(_subscribedConversations);

  Map<String, Object?> get debugResourceSnapshot => <String, Object?>{
        'connected': _socket?.connected == true,
        'baseUrl': _socketBaseUrl,
        'currentSubscribedWallet': _currentSubscribedWallet,
        'subscribedConversationCount': _subscribedConversations.length,
        'pendingSubscriptionAcks': _pendingSubscriptionAcks.length,
        'listenerCounts': <String, int>{
          'notification': _notificationListeners.length,
          'unreadSummary': _unreadSummaryListeners.length,
          'message': _messageListeners.length,
          'messageRead': _messageReadListeners.length,
          'conversation': _conversationListeners.length,
          'collab': _collabListeners.length,
          'connect': _connectListeners.length,
          'marker': _markerListeners.length,
          'messageReaction': _messageReactionListeners.length,
        },
      };

  Future<bool> _awaitSubscriptionAck({
    required String room,
    required void Function() emitRequest,
    required Duration timeout,
  }) async {
    _resolvePendingSubscriptionAck(room, false);
    final completer = Completer<bool>();
    late final _PendingSubscriptionAck pending;
    pending = _PendingSubscriptionAck(
      room: room,
      completer: completer,
      timeoutTimer: Timer(timeout, () {
        if (!completer.isCompleted) {
          completer.complete(false);
        }
        if (identical(_pendingSubscriptionAcks[room], pending)) {
          _pendingSubscriptionAcks.remove(room);
        }
      }),
    );
    _pendingSubscriptionAcks[room] = pending;
    try {
      emitRequest();
    } catch (e) {
      _log('failed to emit subscription request for $room: $e');
      _resolvePendingSubscriptionAck(room, false);
      return false;
    }
    final ok = await completer.future;
    if (identical(_pendingSubscriptionAcks[room], pending)) {
      _pendingSubscriptionAcks.remove(room);
    }
    pending.timeoutTimer.cancel();
    return ok;
  }

  /// Every room a subscribe ack names: the primary `room` and the `rooms` list.
  List<String> _extractSubscriptionRooms(dynamic payload) {
    final found = <String>[];
    void add(dynamic value) {
      final room = (value ?? '').toString().trim();
      if (room.isNotEmpty && !found.contains(room)) found.add(room);
    }

    try {
      dynamic data = payload;
      if (data is String && data.isNotEmpty) data = json.decode(data);
      if (data is Map) {
        add(data['room']);
        final rooms = data['rooms'];
        if (rooms is List) {
          for (final room in rooms) {
            add(room);
          }
        }
      }
    } catch (_) {}
    return found;
  }

  String? _extractSubscriptionRoom(dynamic payload) {
    try {
      if (payload is Map && payload['room'] != null) {
        return payload['room'].toString();
      }
      if (payload is String && payload.isNotEmpty) {
        final decoded = json.decode(payload);
        if (decoded is Map && decoded['room'] != null) {
          return decoded['room'].toString();
        }
      }
    } catch (_) {}
    return null;
  }

  void _resolvePendingSubscriptionAck(String room, bool ok) {
    final pending = _pendingSubscriptionAcks.remove(room);
    if (pending == null) return;
    pending.timeoutTimer.cancel();
    if (!pending.completer.isCompleted) {
      pending.completer.complete(ok);
    }
  }

  void _resolveAllPendingSubscriptionAcks(bool ok) {
    if (_pendingSubscriptionAcks.isEmpty) return;
    final rooms = _pendingSubscriptionAcks.keys.toList(growable: false);
    for (final room in rooms) {
      _resolvePendingSubscriptionAck(room, ok);
    }
  }
}

class _PendingSubscriptionAck {
  _PendingSubscriptionAck({
    required this.room,
    required this.completer,
    required this.timeoutTimer,
  });

  final String room;
  final Completer<bool> completer;
  final Timer timeoutTimer;
}
