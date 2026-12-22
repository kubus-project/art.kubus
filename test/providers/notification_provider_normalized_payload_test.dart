import 'dart:convert';

import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _NotificationCall {
  const _NotificationCall(this.method, this.arguments);

  final String method;
  final Map<String, Object?> arguments;
}

class _RecordingPushNotificationService implements PushNotificationService {
  final calls = <_NotificationCall>[];

  void _record(String method, Map<String, Object?> arguments) {
    calls.add(_NotificationCall(method, arguments));
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<void> waitForPermissionSettlement({
    Duration timeout = const Duration(seconds: 2),
  }) async {}

  @override
  Future<bool> refreshPermissionStatus() async => true;

  @override
  Future<void> showCommunityInteractionNotification({
    required String postId,
    required String type,
    required String userName,
    String? comment,
  }) async {
    _record('community', <String, Object?>{
      'postId': postId,
      'type': type,
      'userName': userName,
      'comment': comment,
    });
  }

  @override
  Future<void> showFollowerNotification({
    required String userId,
    required String userName,
    String? userAvatar,
  }) async {
    _record('follower', <String, Object?>{
      'userId': userId,
      'userName': userName,
      'userAvatar': userAvatar,
    });
  }

  @override
  Future<void> showRewardNotification({
    required String title,
    required int? amount,
    required String? reasonCode,
    String? currency,
  }) async {
    _record('reward', <String, Object?>{
      'title': title,
      'amount': amount,
      'reasonCode': reasonCode,
      'currency': currency,
    });
  }

  @override
  Future<void> showArtworkDiscoveryNotification({
    required String artworkId,
    required String title,
    required String artist,
  }) async {
    _record('artwork_discovery', <String, Object?>{
      'artworkId': artworkId,
      'title': title,
      'artist': artist,
    });
  }

  @override
  Future<void> showNFTMintingNotification({
    required String artworkId,
    required String artworkTitle,
    required String status,
    String? transactionId,
    bool localOnly = false,
  }) async {
    _record('nft_minting', <String, Object?>{
      'artworkId': artworkId,
      'artworkTitle': artworkTitle,
      'status': status,
      'transactionId': transactionId,
    });
  }

  @override
  Future<void> showTradingNotification({
    required String tradeId,
    required String? type,
    required String artworkTitle,
    required double? amount,
    String? buyerName,
    String? sellerName,
    bool localOnly = false,
  }) async {
    _record('trading', <String, Object?>{
      'tradeId': tradeId,
      'type': type,
      'artworkTitle': artworkTitle,
      'amount': amount,
      'buyerName': buyerName,
      'sellerName': sellerName,
    });
  }

  @override
  Future<void> showAchievementNotification({
    required String achievementId,
    required int? rewardTokens,
    String? badgeIcon,
  }) async {
    _record('achievement', <String, Object?>{
      'achievementId': achievementId,
      'rewardTokens': rewardTokens,
      'badgeIcon': badgeIcon,
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

enum _DetailKind { text, identifier, number }

class _DetailProbe {
  const _DetailProbe({
    required this.nestedKey,
    required this.outerKey,
    required this.argumentKey,
    required this.nestedValue,
    required this.outerValue,
    this.kind = _DetailKind.text,
  });

  final String nestedKey;
  final String outerKey;
  final String argumentKey;
  final Object nestedValue;
  final Object outerValue;
  final _DetailKind kind;

  Object get wrongType =>
      kind == _DetailKind.number ? true : <String, bool>{'bad': true};
  Object get blank => '   ';
}

class _NotificationScenario {
  const _NotificationScenario({
    required this.type,
    required this.method,
    required this.probes,
    this.outerDefaults = const <String, Object?>{},
    this.nestedDefaults = const <String, Object?>{},
  });

  final String type;
  final String method;
  final List<_DetailProbe> probes;
  final Map<String, Object?> outerDefaults;
  final Map<String, Object?> nestedDefaults;
}

Map<String, dynamic> _notificationPayload(
  _NotificationScenario scenario, {
  Map<String, Object?> outer = const <String, Object?>{},
  Map<String, Object?> nested = const <String, Object?>{},
  bool rawWrapped = false,
}) {
  final envelope = <String, Object?>{
    'type': scenario.type,
    ...scenario.outerDefaults,
    ...outer,
    'data': <String, Object?>{
      'type': scenario.type,
      ...scenario.nestedDefaults,
      ...nested,
    },
  };
  if (rawWrapped) return <String, dynamic>{'raw': jsonEncode(envelope)};
  return Map<String, dynamic>.from(envelope);
}

final _interactionProbes = <_DetailProbe>[
  const _DetailProbe(
    nestedKey: 'postId',
    outerKey: 'postId',
    argumentKey: 'postId',
    nestedValue: 'nested-post',
    outerValue: 'outer-post',
    kind: _DetailKind.identifier,
  ),
  const _DetailProbe(
    nestedKey: 'userName',
    outerKey: 'userName',
    argumentKey: 'userName',
    nestedValue: 'Nested person',
    outerValue: 'Outer person',
  ),
];

final _notificationScenarios = <_NotificationScenario>[
  for (final type in <String>['comment', 'like', 'share', 'repost', 'mention'])
    _NotificationScenario(
      type: type,
      method: 'community',
      probes: <_DetailProbe>[
        ..._interactionProbes,
        if (type == 'comment')
          const _DetailProbe(
            nestedKey: 'commentPreview',
            outerKey: 'comment',
            argumentKey: 'comment',
            nestedValue: 'Nested comment',
            outerValue: 'Outer comment',
          ),
      ],
    ),
  for (final type in <String>['follow', 'follower', 'followed'])
    _NotificationScenario(
      type: type,
      method: 'follower',
      outerDefaults: const <String, Object?>{'userId': 'required-user'},
      probes: const <_DetailProbe>[
        _DetailProbe(
          nestedKey: 'followerWallet',
          outerKey: 'userId',
          argumentKey: 'userId',
          nestedValue: 'nested-user',
          outerValue: 'outer-user',
          kind: _DetailKind.identifier,
        ),
        _DetailProbe(
          nestedKey: 'userName',
          outerKey: 'userName',
          argumentKey: 'userName',
          nestedValue: 'Nested follower',
          outerValue: 'Outer follower',
        ),
        _DetailProbe(
          nestedKey: 'avatar',
          outerKey: 'avatar',
          argumentKey: 'userAvatar',
          nestedValue: 'nested-avatar',
          outerValue: 'outer-avatar',
        ),
      ],
    ),
  _NotificationScenario(
    type: 'reward',
    method: 'reward',
    probes: const <_DetailProbe>[
      _DetailProbe(
        nestedKey: 'amount',
        outerKey: 'amount',
        argumentKey: 'amount',
        nestedValue: 12,
        outerValue: 99,
        kind: _DetailKind.number,
      ),
      _DetailProbe(
        nestedKey: 'reasonCode',
        outerKey: 'reasonCode',
        argumentKey: 'reasonCode',
        nestedValue: 'nested-reason',
        outerValue: 'outer-reason',
      ),
      _DetailProbe(
        nestedKey: 'currency',
        outerKey: 'currency',
        argumentKey: 'currency',
        nestedValue: 'KUB8',
        outerValue: 'SOL',
      ),
    ],
  ),
  _NotificationScenario(
    type: 'artwork_discovery',
    method: 'artwork_discovery',
    probes: const <_DetailProbe>[
      _DetailProbe(
        nestedKey: 'artworkId',
        outerKey: 'artworkId',
        argumentKey: 'artworkId',
        nestedValue: 'nested-artwork',
        outerValue: 'outer-artwork',
        kind: _DetailKind.identifier,
      ),
      _DetailProbe(
        nestedKey: 'title',
        outerKey: 'title',
        argumentKey: 'title',
        nestedValue: 'Nested artwork',
        outerValue: 'Outer artwork',
      ),
      _DetailProbe(
        nestedKey: 'artist',
        outerKey: 'artist',
        argumentKey: 'artist',
        nestedValue: 'Nested artist',
        outerValue: 'Outer artist',
      ),
    ],
  ),
  _NotificationScenario(
    type: 'nft_minting',
    method: 'nft_minting',
    probes: const <_DetailProbe>[
      _DetailProbe(
        nestedKey: 'artworkId',
        outerKey: 'artworkId',
        argumentKey: 'artworkId',
        nestedValue: 'nested-artwork',
        outerValue: 'outer-artwork',
        kind: _DetailKind.identifier,
      ),
      _DetailProbe(
        nestedKey: 'artworkTitle',
        outerKey: 'artworkTitle',
        argumentKey: 'artworkTitle',
        nestedValue: 'Nested artwork',
        outerValue: 'Outer artwork',
      ),
      _DetailProbe(
        nestedKey: 'status',
        outerKey: 'status',
        argumentKey: 'status',
        nestedValue: 'success',
        outerValue: 'failed',
      ),
      _DetailProbe(
        nestedKey: 'transactionId',
        outerKey: 'transactionId',
        argumentKey: 'transactionId',
        nestedValue: 'nested-transaction',
        outerValue: 'outer-transaction',
        kind: _DetailKind.identifier,
      ),
    ],
  ),
  _NotificationScenario(
    type: 'trading',
    method: 'trading',
    outerDefaults: const <String, Object?>{'tradeType': 'offer_received'},
    nestedDefaults: const <String, Object?>{'tradeType': 'offer_received'},
    probes: const <_DetailProbe>[
      _DetailProbe(
        nestedKey: 'tradeId',
        outerKey: 'tradeId',
        argumentKey: 'tradeId',
        nestedValue: 'nested-trade',
        outerValue: 'outer-trade',
        kind: _DetailKind.identifier,
      ),
      _DetailProbe(
        nestedKey: 'tradeType',
        outerKey: 'tradeType',
        argumentKey: 'type',
        nestedValue: 'offer_accepted',
        outerValue: 'sale_completed',
      ),
      _DetailProbe(
        nestedKey: 'artworkTitle',
        outerKey: 'artworkTitle',
        argumentKey: 'artworkTitle',
        nestedValue: 'Nested artwork',
        outerValue: 'Outer artwork',
      ),
      _DetailProbe(
        nestedKey: 'amount',
        outerKey: 'amount',
        argumentKey: 'amount',
        nestedValue: 4.5,
        outerValue: 99.0,
        kind: _DetailKind.number,
      ),
      _DetailProbe(
        nestedKey: 'buyerName',
        outerKey: 'buyerName',
        argumentKey: 'buyerName',
        nestedValue: 'Nested buyer',
        outerValue: 'Outer buyer',
      ),
      _DetailProbe(
        nestedKey: 'sellerName',
        outerKey: 'sellerName',
        argumentKey: 'sellerName',
        nestedValue: 'Nested seller',
        outerValue: 'Outer seller',
      ),
    ],
  ),
  _NotificationScenario(
    type: 'achievement',
    method: 'achievement',
    probes: const <_DetailProbe>[
      _DetailProbe(
        nestedKey: 'achievementId',
        outerKey: 'achievementId',
        argumentKey: 'achievementId',
        nestedValue: 'nested-achievement',
        outerValue: 'outer-achievement',
        kind: _DetailKind.identifier,
      ),
      _DetailProbe(
        nestedKey: 'rewardTokens',
        outerKey: 'rewardTokens',
        argumentKey: 'rewardTokens',
        nestedValue: 5,
        outerValue: 99,
        kind: _DetailKind.number,
      ),
    ],
  ),
];

({NotificationProvider provider, _RecordingPushNotificationService service})
    _harness() {
  final service = _RecordingPushNotificationService();
  final provider = NotificationProvider(pushService: service);
  addTearDown(provider.dispose);
  return (provider: provider, service: service);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final type in <String>[
    'offer_received',
    'offer_accepted',
    'sale_completed',
  ]) {
    test('nested trading data asks the service to show $type', () async {
      final harness = _harness();
      final data = <String, Object?>{
        'type': 'trading',
        'tradeType': type,
        'tradeId': 'nested-$type',
        'artworkTitle': 'Nested artwork',
        'amount': 4.5,
        'buyerName': 'Nested buyer',
        'sellerName': 'Nested seller',
      };

      await harness.provider.handleIncomingNotification(<String, dynamic>{
        'tradeType': 'sale',
        'tradeId': 'outer-$type',
        'artworkTitle': 'Outer artwork',
        'amount': 99,
        'data': data,
      });

      expect(harness.service.calls, hasLength(1));
      expect(harness.service.calls.single.method, 'trading');
      expect(harness.service.calls.single.arguments, <String, Object?>{
        'tradeId': 'nested-$type',
        'type': type,
        'artworkTitle': 'Nested artwork',
        'amount': 4.5,
        'buyerName': 'Nested buyer',
        'sellerName': 'Nested seller',
      });
    });

    test('raw-wrapped trading data asks the service to show $type', () async {
      final harness = _harness();
      final raw = <String, Object?>{
        'tradeType': 'sale',
        'tradeId': 'outer-raw-$type',
        'artworkTitle': 'Outer raw artwork',
        'amount': 99,
        'data': <String, Object?>{
          'type': 'trading',
          'tradeType': type,
          'tradeId': 'raw-$type',
          'artworkTitle': 'Raw artwork',
          'amount': 7.25,
          'buyerName': 'Raw buyer',
          'sellerName': 'Raw seller',
        },
      };

      await harness.provider.handleIncomingNotification(<String, dynamic>{
        'raw': jsonEncode(raw),
      });

      expect(harness.service.calls, hasLength(1));
      expect(harness.service.calls.single.method, 'trading');
      expect(harness.service.calls.single.arguments, <String, Object?>{
        'tradeId': 'raw-$type',
        'type': type,
        'artworkTitle': 'Raw artwork',
        'amount': 7.25,
        'buyerName': 'Raw buyer',
        'sellerName': 'Raw seller',
      });
    });
  }

  test('flat trading payload still reaches the service unchanged', () async {
    final harness = _harness();

    await harness.provider.handleIncomingNotification(<String, dynamic>{
      'type': 'trading',
      'tradeType': 'sale_completed',
      'tradeId': 'flat-trade',
      'artworkTitle': 'Flat artwork',
      'amount': 3.25,
      'buyerName': 'Flat buyer',
      'sellerName': 'Flat seller',
    });

    expect(harness.service.calls.single.method, 'trading');
    expect(harness.service.calls.single.arguments, <String, Object?>{
      'tradeId': 'flat-trade',
      'type': 'sale_completed',
      'artworkTitle': 'Flat artwork',
      'amount': 3.25,
      'buyerName': 'Flat buyer',
      'sellerName': 'Flat seller',
    });
  });

  for (final type in <String>[
    'comment',
    'like',
    'share',
    'repost',
    'mention'
  ]) {
    test('nested $type data uses normalized interaction fields', () async {
      final harness = _harness();

      await harness.provider.handleIncomingNotification(<String, dynamic>{
        'postId': 'outer-post',
        'comment': 'Outer comment',
        'sender': <String, Object?>{'displayName': 'Outer sender'},
        'data': <String, Object?>{
          'type': type,
          'postId': 'nested-post',
          'commentPreview': 'Nested comment',
          'sender': <String, Object?>{'displayName': 'Nested sender'},
        },
      });

      expect(harness.service.calls.single.method, 'community');
      expect(harness.service.calls.single.arguments, <String, Object?>{
        'postId': 'nested-post',
        'type': type,
        'userName': 'Nested sender',
        'comment': type == 'comment' ? 'Nested comment' : null,
      });
    });
  }

  for (final type in <String>['follow', 'follower', 'followed']) {
    test('nested $type data uses normalized follower fields', () async {
      final harness = _harness();

      await harness.provider.handleIncomingNotification(<String, dynamic>{
        'userId': 'outer-user',
        'userName': 'Outer user',
        'avatar': 'outer-avatar',
        'data': <String, Object?>{
          'type': type,
          'userId': 'nested-user',
          'userName': 'Nested user',
          'avatar': 'nested-avatar',
        },
      });

      expect(harness.service.calls.single.method, 'follower');
      expect(harness.service.calls.single.arguments, <String, Object?>{
        'userId': 'nested-user',
        'userName': 'Nested user',
        'userAvatar': 'nested-avatar',
      });
    });
  }

  test('nested reward data uses normalized reward fields', () async {
    final harness = _harness();

    await harness.provider.handleIncomingNotification(<String, dynamic>{
      'amount': 99,
      'reasonCode': 'outer-reason',
      'currency': 'OUTER',
      'data': <String, Object?>{
        'type': 'reward',
        'amount': 12,
        'reasonCode': 'nested-reason',
        'currency': 'KUB8',
      },
    });

    expect(harness.service.calls.single.method, 'reward');
    expect(harness.service.calls.single.arguments['amount'], 12);
    expect(
        harness.service.calls.single.arguments['reasonCode'], 'nested-reason');
    expect(harness.service.calls.single.arguments['currency'], 'KUB8');
  });

  test('nested artwork discovery data uses normalized artwork fields',
      () async {
    final harness = _harness();

    await harness.provider.handleIncomingNotification(<String, dynamic>{
      'artworkId': 'outer-artwork',
      'title': 'Outer title',
      'artist': 'Outer artist',
      'data': <String, Object?>{
        'type': 'artwork_discovery',
        'artworkId': 'nested-artwork',
        'title': 'Nested title',
        'artist': 'Nested artist',
      },
    });

    expect(harness.service.calls.single.method, 'artwork_discovery');
    expect(harness.service.calls.single.arguments, <String, Object?>{
      'artworkId': 'nested-artwork',
      'title': 'Nested title',
      'artist': 'Nested artist',
    });
  });

  test('nested NFT minting data uses normalized artwork fields', () async {
    final harness = _harness();

    await harness.provider.handleIncomingNotification(<String, dynamic>{
      'artworkId': 'outer-artwork',
      'artworkTitle': 'Outer title',
      'status': 'failed',
      'transactionId': 'outer-transaction',
      'data': <String, Object?>{
        'type': 'nft_minting',
        'artworkId': 'nested-artwork',
        'artworkTitle': 'Nested title',
        'status': 'success',
        'transactionId': 'nested-transaction',
      },
    });

    expect(harness.service.calls.single.method, 'nft_minting');
    expect(harness.service.calls.single.arguments, <String, Object?>{
      'artworkId': 'nested-artwork',
      'artworkTitle': 'Nested title',
      'status': 'success',
      'transactionId': 'nested-transaction',
    });
  });

  test('nested achievement data uses normalized achievement fields', () async {
    final harness = _harness();

    await harness.provider.handleIncomingNotification(<String, dynamic>{
      'achievementId': 'outer-achievement',
      'rewardTokens': 99,
      'data': <String, Object?>{
        'type': 'achievement',
        'achievementId': 'nested-achievement',
        'rewardTokens': 5,
      },
    });

    expect(harness.service.calls.single.method, 'achievement');
    expect(harness.service.calls.single.arguments, <String, Object?>{
      'achievementId': 'nested-achievement',
      'rewardTokens': 5,
      'badgeIcon': null,
    });
  });

  for (final scenario in _notificationScenarios) {
    for (final probe in scenario.probes) {
      final expectedNested = probe.kind == _DetailKind.identifier
          ? probe.nestedValue.toString()
          : probe.nestedValue;
      final expectedOuter = probe.kind == _DetailKind.identifier
          ? probe.outerValue.toString()
          : probe.outerValue;

      for (final invalidNested in <Object?>[
        null,
        probe.blank,
        probe.wrongType,
      ]) {
        test(
          '${scenario.type} falls back to outer ${probe.nestedKey} when nested is invalid',
          () async {
            final harness = _harness();
            await harness.provider.handleIncomingNotification(
              _notificationPayload(
                scenario,
                outer: <String, Object?>{probe.outerKey: probe.outerValue},
                nested: <String, Object?>{probe.nestedKey: invalidNested},
              ),
            );

            expect(harness.service.calls, hasLength(1));
            expect(harness.service.calls.single.method, scenario.method);
            expect(
              harness.service.calls.single.arguments[probe.argumentKey],
              expectedOuter,
            );
          },
        );
      }

      test(
        '${scenario.type} prefers usable nested ${probe.nestedKey} over outer',
        () async {
          final harness = _harness();
          await harness.provider.handleIncomingNotification(
            _notificationPayload(
              scenario,
              outer: <String, Object?>{probe.outerKey: probe.outerValue},
              nested: <String, Object?>{probe.nestedKey: probe.nestedValue},
            ),
          );

          expect(harness.service.calls, hasLength(1));
          expect(harness.service.calls.single.method, scenario.method);
          expect(
            harness.service.calls.single.arguments[probe.argumentKey],
            expectedNested,
          );
        },
      );
    }

    test('${scenario.type} ignores wrong-typed details in both envelopes',
        () async {
      final harness = _harness();
      final invalidOuter = <String, Object?>{};
      final invalidNested = <String, Object?>{};
      for (final probe in scenario.probes) {
        invalidOuter[probe.outerKey] = probe.wrongType;
        invalidNested[probe.nestedKey] = probe.wrongType;
      }

      await harness.provider.handleIncomingNotification(
        _notificationPayload(
          scenario,
          outer: invalidOuter,
          nested: invalidNested,
        ),
      );

      if (scenario.method == 'follower' || scenario.method == 'trading') {
        expect(harness.service.calls, isEmpty);
        return;
      }

      expect(harness.service.calls, hasLength(1));
      final call = harness.service.calls.single;
      expect(call.method, scenario.method);
      switch (scenario.method) {
        case 'community':
          expect(call.arguments['postId'], '');
          expect(call.arguments['userName'], isA<String>());
          expect(call.arguments['userName'], isNotEmpty);
          expect(call.arguments['comment'], isNull);
          break;
        case 'reward':
          expect(call.arguments['amount'], isNull);
          expect(call.arguments['reasonCode'], isNull);
          expect(call.arguments['currency'], isNull);
          break;
        case 'artwork_discovery':
          expect(call.arguments['artworkId'], '');
          expect(call.arguments['title'], '');
          expect(call.arguments['artist'], '');
          break;
        case 'nft_minting':
          expect(call.arguments['artworkId'], '');
          expect(call.arguments['artworkTitle'], '');
          expect(call.arguments['status'], '');
          expect(call.arguments['transactionId'], isNull);
          break;
        case 'achievement':
          expect(call.arguments['achievementId'], '');
          expect(call.arguments['rewardTokens'], isNull);
          break;
      }
    });
  }

  test('nested sender fields fall back to outer sender when unusable',
      () async {
    final harness = _harness();

    await harness.provider.handleIncomingNotification(<String, dynamic>{
      'type': 'comment',
      'sender': <String, Object?>{
        'displayName': 'Outer sender',
        'avatar': 'outer-avatar',
      },
      'data': <String, Object?>{
        'type': 'comment',
        'sender': <String, Object?>{
          'displayName': <String>['wrong'],
          'avatar': '   ',
        },
      },
    });

    expect(harness.service.calls.single.arguments['userName'], 'Outer sender');
    expect(harness.service.calls.single.arguments['postId'], '');
  });

  test('raw-wrapped discovery uses outer values for invalid nested details',
      () async {
    final harness = _harness();
    final raw = <String, Object?>{
      'type': 'artwork_discovery',
      'artworkId': 'outer-artwork',
      'title': 'Outer title',
      'artist': 'Outer artist',
      'data': <String, Object?>{
        'type': 'artwork_discovery',
        'artworkId': <String>['wrong'],
        'title': null,
        'artist': '   ',
      },
    };

    await harness.provider.handleIncomingNotification(<String, dynamic>{
      'raw': jsonEncode(raw),
    });

    expect(harness.service.calls.single.method, 'artwork_discovery');
    expect(harness.service.calls.single.arguments, <String, Object?>{
      'artworkId': 'outer-artwork',
      'title': 'Outer title',
      'artist': 'Outer artist',
    });
  });

  test('numeric strings parse as numbers and numeric IDs become text',
      () async {
    final rewardHarness = _harness();
    await rewardHarness.provider.handleIncomingNotification(<String, dynamic>{
      'amount': 99,
      'data': <String, Object?>{'type': 'reward', 'amount': '12.0'},
    });
    expect(rewardHarness.service.calls.single.arguments['amount'], 12);

    final artworkHarness = _harness();
    await artworkHarness.provider.handleIncomingNotification(
      <String, dynamic>{
        'type': 'artwork_discovery',
        'artworkId': 'outer-artwork',
        'data': <String, Object?>{
          'type': 'artwork_discovery',
          'artworkId': 42,
        },
      },
    );
    expect(
      artworkHarness.service.calls.single.arguments['artworkId'],
      '42',
    );
  });

  test('out-of-range nested numbers fall back to valid outer numbers',
      () async {
    for (final invalid in <Object?>[-5, 2.5, '-1', '2.5']) {
      final rewardHarness = _harness();
      await rewardHarness.provider.handleIncomingNotification(
        <String, dynamic>{
          'amount': 10,
          'data': <String, Object?>{'type': 'reward', 'amount': invalid},
        },
      );
      expect(
        rewardHarness.service.calls.single.arguments['amount'],
        10,
        reason: 'reward amount with nested $invalid',
      );

      final achievementHarness = _harness();
      await achievementHarness.provider.handleIncomingNotification(
        <String, dynamic>{
          'achievementId': 'first_discovery',
          'rewardTokens': 7,
          'data': <String, Object?>{
            'type': 'achievement',
            'rewardTokens': invalid,
          },
        },
      );
      expect(
        achievementHarness.service.calls.single.arguments['rewardTokens'],
        7,
        reason: 'achievement tokens with nested $invalid',
      );
    }

    for (final invalid in <Object?>[-5, '-1', double.nan]) {
      final tradingHarness = _harness();
      await tradingHarness.provider.handleIncomingNotification(
        <String, dynamic>{
          'tradeId': 'trade-1',
          'tradeType': 'offer_received',
          'artworkTitle': 'Fixture work',
          'amount': 4.5,
          'data': <String, Object?>{'type': 'trading', 'amount': invalid},
        },
      );
      expect(
        tradingHarness.service.calls.single.arguments['amount'],
        4.5,
        reason: 'trading amount with nested $invalid',
      );
    }
  });

  test('a data field that is not a map does not drop a typed event', () async {
    for (final data in <Object?>[
      '{"type":"like"}',
      <String>['like'],
      7
    ]) {
      final harness = _harness();
      await harness.provider.handleIncomingNotification(<String, dynamic>{
        'data': data,
        'raw': jsonEncode(<String, Object?>{
          'type': 'artwork_discovery',
          'artworkId': 'raw-artwork',
          'title': 'Raw title',
          'artist': 'Raw artist',
        }),
      });

      expect(
        harness.service.calls.single.method,
        'artwork_discovery',
        reason: 'data was $data',
      );
    }
  });
}
