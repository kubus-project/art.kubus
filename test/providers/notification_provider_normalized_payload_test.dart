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
}
