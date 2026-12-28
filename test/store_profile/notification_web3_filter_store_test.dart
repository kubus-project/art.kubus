import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/features/web3/web3_entry_gate.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_notifications_fixture.dart';
import '../support/account_session_fixture.dart';
import 'store_profile_test_helpers.dart';

class _PushServiceProbe implements PushNotificationService {
  final calls = <Invocation>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #refreshPermissionStatus) {
      return Future<bool>.value(true);
    }
    if (invocation.memberName == #initialize ||
        invocation.memberName == #waitForPermissionSettlement) {
      return Future<void>.value();
    }
    if (invocation.memberName.toString().startsWith('Symbol("show')) {
      calls.add(invocation);
    }
    return Future<void>.value();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  storeProfileTest(
      'notification policy blocks wallet, marketplace and DAO kinds', () {
    for (final type in const <String>[
      'reward',
      'rewards',
      'nft_minting',
      'trading',
      'auction',
      'staking',
      'transaction',
      'token_transfer',
      'wallet_connected',
      'token_reward',
      'marketplace_listing',
      'dao_vote',
      'marketplace',
      'governance',
      'proposal',
      'vote',
      'notification:reward',
      ' Notification:Trading ',
    ]) {
      expect(
        Web3EntryGate.canHandleNotificationType(type),
        isFalse,
        reason: '$type is a web3 notification kind',
      );
    }
    for (final kind in const <String>['airdrop', 'kub8']) {
      for (final type in <String>[kind, 'notification:$kind']) {
        expect(
          Web3EntryGate.canHandleNotificationType(type,
              payload: <String, dynamic>{'type': type}),
          isFalse,
          reason: type,
        );
      }
    }
    expect(Web3EntryGate.canHandleNotificationType('achievement'), isTrue);
    expect(Web3EntryGate.canHandleNotificationType('notification:new'), isTrue);
    expect(Web3EntryGate.canHandleNotificationType('notification:comment'),
        isTrue);
    expect(Web3EntryGate.canHandleNotificationType('future_notice'), isTrue);
    expect(
      Web3EntryGate.canHandleNotificationType(
        'future_notice',
        payload: <String, dynamic>{'actionUrl': 'app://governance/proposal/1'},
      ),
      isFalse,
    );
  });

  storeProfileTest(
      'incoming socket notification messages are dropped before local display',
      () async {
    final push = _PushServiceProbe();
    final provider = NotificationProvider(pushService: push);
    addTearDown(provider.dispose);

    for (final type in const <String>[
      'reward',
      'nft_minting',
      'trading',
      'auction',
      'staking',
      'governance',
      'token_transfer',
    ]) {
      await provider.handleIncomingNotification(<String, dynamic>{
        'type': type,
        'eventId': 'event-$type',
        'amount': 42,
        'tradeType': 'offer_received',
      });
    }

    expect(push.calls, isEmpty);

    provider.setAuthenticatedSessionForTesting(wallet: 'store-test-wallet');
    provider.handleNotificationForTesting(<String, dynamic>{
      'type': 'reward',
      'eventId': 'socket-reward-1',
      'amount': 42,
    });
    expect(provider.debugSnapshot['scheduledSyncActive'], isFalse);

    await provider.handleIncomingNotification(<String, dynamic>{
      'type': 'achievement',
      'eventId': 'achievement-1',
      'achievementId': 'masterwork',
      'rewardTokens': 42,
    });
    final achievementCall = push.calls.single;
    expect(achievementCall.memberName, #showAchievementNotification);
    expect(achievementCall.namedArguments[#rewardTokens], isNull);
  });

  storeProfileTest(
      'polled notification rows filter web3 before the activity list', () {
    final provider = RecentActivityProvider();
    addTearDown(provider.dispose);

    for (final type in const <String>[
      'reward',
      'nft_minting',
      'trading',
      'auction',
      'staking',
      'governance',
      'token_transfer',
      'notification:reward',
    ]) {
      final row = provider.mapRowForTesting(<String, dynamic>{
        'id': 'row-$type',
        'type': type,
        'payload': <String, dynamic>{
          'type': type,
          if (type == 'achievement') 'rewardTokens': 42,
        },
        'timestamp': DateTime.utc(2026, 12, 1).toIso8601String(),
      });
      expect(row, isNotNull, reason: type);
      expect(isActivityAvailable(row!), isFalse, reason: type);
    }

    for (final type in const <String>['achievement', 'future_notice']) {
      final row = provider.mapRowForTesting(<String, dynamic>{
        'id': 'row-$type',
        'type': type,
        'payload': <String, dynamic>{'type': type},
        'timestamp': DateTime.utc(2026, 12, 1).toIso8601String(),
      });
      expect(row, isNotNull, reason: type);
      expect(isActivityAvailable(row!), isTrue, reason: type);
      if (type == 'achievement') {
        expect(row.description.toLowerCase(), isNot(contains('token')));
        expect(row.description.toLowerCase(), isNot(contains('kub8')));
        expect(row.description, isNot(contains('42')));
      }
    }

    final wrappedReward = provider.mapRowForTesting(<String, dynamic>{
      'id': 'wrapped-reward',
      'raw': jsonEncode(<String, dynamic>{'type': 'reward'}),
      'timestamp': DateTime.utc(2026, 12, 1).toIso8601String(),
    });
    expect(wrappedReward, isNotNull);
    expect(isActivityAvailable(wrappedReward!), isFalse);
  });

  storeProfileTest('stored local notification rows omit web3 kinds', () async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AccountCacheStore.resetForTesting();
    AccountSessionFixture.start(accountId: 'store-local-notifications');
    addTearDown(() async {
      AccountSessionFixture.end();
      await AccountCacheStore.resetForTesting();
    });
    await storeInAppNotifications(<Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'comment-1',
        'type': 'comment',
        'timestamp': hoursAgo(1),
      },
      <String, dynamic>{
        'id': 'reward-1',
        'type': 'reward',
        'timestamp': hoursAgo(1),
      },
      <String, dynamic>{
        'id': 'governance-1',
        'type': 'governance',
        'timestamp': hoursAgo(1),
      },
      <String, dynamic>{
        'id': 'achievement-1',
        'type': 'achievement',
        'payload': <String, dynamic>{'rewardTokens': 42},
        'timestamp': hoursAgo(1),
      },
      <String, dynamic>{
        'id': 'future-1',
        'type': 'future_notice',
        'timestamp': hoursAgo(1),
      },
    ]);

    final rows = await PushNotificationService().getInAppNotifications();

    expect(
      rows.map((row) => row['type']),
      <String>['comment', 'achievement', 'future_notice'],
    );
  });

  storeProfileTest('unread summary counts only allowed notification rows',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final api = BackendApiService();
    api.setAuthTokenForTesting('fake-store-token');
    var messages = 2;
    var rowsFail = false;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/notifications/unread-summary') {
        return http.Response(
          jsonEncode(<String, Object?>{
            'notificationUnreadCount': 9,
            'messageUnreadCount': messages,
            'totalUnreadCount': 9 + messages,
          }),
          200,
        );
      }
      if (request.url.path == '/api/notifications') {
        expect(request.url.queryParameters['unreadOnly'], 'true');
        if (rowsFail) return http.Response('{}', 400);
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <Map<String, Object?>>[
              <String, Object?>{'id': 'comment-1', 'type': 'comment'},
              <String, Object?>{'id': 'message-1', 'type': 'message'},
              <String, Object?>{
                'id': 'message-2',
                'type': 'notification:message',
              },
              <String, Object?>{'id': 'reward-1', 'type': 'reward'},
              <String, Object?>{
                'id': 'reward-2',
                'type': 'notification:reward',
              },
              <String, Object?>{
                'id': 'airdrop-1',
                'type': 'notification:airdrop',
              },
              <String, Object?>{'id': 'airdrop-2', 'type': 'airdrop'},
              <String, Object?>{'id': 'kub8-1', 'type': 'kub8'},
              <String, Object?>{
                'id': 'kub8-2',
                'type': 'notification:kub8',
              },
              <String, Object?>{
                'id': 'achievement-2',
                'type': 'achievement',
                'data': <String, Object?>{'achievementId': 'market_master'},
              },
              <String, Object?>{'id': 'nft-1', 'type': 'nft_minting'},
              <String, Object?>{'id': 'trade-1', 'type': 'trading'},
              <String, Object?>{'id': 'dao-1', 'type': 'governance'},
              <String, Object?>{'id': 'token-1', 'type': 'token_transfer'},
              <String, Object?>{'id': 'achievement-1', 'type': 'achievement'},
              <String, Object?>{'id': 'future-1', 'type': 'future_notice'},
              <String, Object?>{
                'id': 'future-nft',
                'type': 'future_notice',
                'title': 'NFT week',
              },
              <String, Object?>{
                'id': 'future-price',
                'type': 'future_notice',
                'data': jsonEncode(<String, Object?>{
                  'message': 'One edition now costs 40 KUB8.',
                }),
              },
            ],
          }),
          200,
        );
      }
      fail('Unexpected request: ${request.method} ${request.url.path}');
    }));
    addTearDown(() {
      api.setAuthTokenForTesting(null);
      api.setHttpClient(createPlatformHttpClient());
    });

    final provider = NotificationProvider()
      ..setAuthenticatedSessionForTesting();
    addTearDown(provider.dispose);
    await provider.refresh(force: true);

    expect(provider.unreadCount, 3);
    expect(provider.messageUnreadCount, 2);
    expect(provider.totalUnreadCount, 5);

    messages = 4;
    rowsFail = true;
    await provider.refresh(force: true);

    expect(provider.unreadCount, 3, reason: 'never the unfiltered nine');
    expect(provider.messageUnreadCount, 4);
  });

  storeProfileTest(
      'the local notification service suppresses web3 alerts and strips achievement tokens',
      () async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues(<String, Object>{
      'pushNotifications': true,
    });
    const channel = MethodChannel(
      'dexterous.com/flutter/local_notifications',
    );
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final service = PushNotificationService()
      ..permissionGrantedForTesting = true;
    service.setAppLanguageCode('en');

    addTearDown(() {
      service.permissionGrantedForTesting = false;
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    await service.showRewardNotification(
      title: 'Reward',
      amount: 42,
      reasonCode: 'masterwork',
      currency: 'KUB8',
    );
    await service.showNFTMintingNotification(
      artworkId: 'art-1',
      artworkTitle: 'Artwork',
      status: 'success',
    );
    await service.showTradingNotification(
      tradeId: 'trade-1',
      type: 'offer_received',
      artworkTitle: 'Artwork',
      amount: 42,
    );
    await service.showAuctionNotification(
      auctionId: 'auction-1',
      type: 'started',
      artworkTitle: 'Artwork',
    );
    await service.showStakingNotification(type: 'reward', rewardAmount: 42);
    await service.showSystemNotification(
      title: 'Wallet update',
      message: 'A wallet transaction arrived.',
      actionUrl: 'app://rewards',
    );
    await service.showAchievementNotification(
      achievementId: 'masterwork',
      rewardTokens: 42,
    );

    final shown = calls.where((call) => call.method == 'show').toList();
    expect(shown, hasLength(1));
    final arguments = shown.single.arguments! as Map<Object?, Object?>;
    final title = arguments['title']?.toString() ?? '';
    final body = arguments['body']?.toString() ?? '';
    final payload = jsonDecode(arguments['payload'] as String) as Map;
    final renderedCopy = '$title $body'.toLowerCase();
    expect(renderedCopy, isNot(contains('42')));
    expect(renderedCopy, isNot(contains('kub8')));
    expect(renderedCopy, isNot(contains('token')));
    expect(payload, isNot(contains('rewardTokens')));
  });

  storeProfileTest(
      'a store build neither creates nor names a web3 channel, nor says SOL',
      () async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues(<String, Object>{
      'pushNotifications': true,
    });
    const channel = MethodChannel(
      'dexterous.com/flutter/local_notifications',
    );
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final service = PushNotificationService()
      ..permissionGrantedForTesting = true;
    addTearDown(() {
      service
        ..permissionGrantedForTesting = false
        ..setAppLanguageCode('en');
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    for (final language in const ['en', 'sl']) {
      service.setAppLanguageCode(language);
      await service.showRewardNotification(
          title: 'Reward', amount: 4, reasonCode: 'masterwork');
      await service.showNFTMintingNotification(
          artworkId: 'art-1', artworkTitle: 'Artwork', status: 'success');
      for (final type in const [
        'offer_received',
        'offer_accepted',
        'sale_completed',
      ]) {
        await service.showTradingNotification(
            tradeId: 'trade-1', type: type, artworkTitle: 'Artwork', amount: 4);
      }
      await service.showAuctionNotification(
          auctionId: 'auction-1', type: 'started', artworkTitle: 'Artwork');
      await service.showStakingNotification(type: 'reward', rewardAmount: 4);
      await service.showAchievementNotification(
          achievementId: 'first_trade', rewardTokens: 4);
      // An art collection is not web3: it shows, so the check is not empty.
      await service.showCollectionNotification(
          type: 'added', artworkTitle: 'Artwork', collectorName: 'Ana');
    }

    expect(
      calls.map((call) => call.method),
      isNot(contains('createNotificationChannel')),
    );
    final shown = calls.where((call) => call.method == 'show').toList();
    expect(shown, hasLength(2));
    for (final call in shown) {
      final arguments = call.arguments! as Map<Object?, Object?>;
      final android = arguments['platformSpecifics']! as Map<Object?, Object?>;
      expect(android['channelId'], 'collections');
      expect(
        '${arguments['title']} ${arguments['body']} '
        '${android['channelName']} ${android['channelDescription']}',
        isNot(matches(RegExp(r'\bSOL\b'))),
      );
    }
  });

  storeProfileTest(
      'a server announcement about web3 is neither printed nor listed',
      () async {
    await storeInAppNotifications(<Map<String, dynamic>>[
      for (final (id, title, body) in const <(String, String, String)>[
        ('price', 'A new price', 'One edition now costs 40 KUB8.'),
        ('nft', 'NFT week', 'Come and see.'),
        (
          'ordinary',
          'Festival week',
          'The fifth edition opens in the treasury.'
        ),
      ])
        <String, dynamic>{
          'id': id,
          'type': 'future_notice',
          'locale': 'en',
          'title': title,
          'body': body,
          'timestamp': hoursAgo(1),
        },
      <String, dynamic>{
        'id': 'comment',
        'type': 'comment',
        'sender': <String, dynamic>{'displayName': 'Mira'},
        'payload': <String, dynamic>{'commentPreview': 'My wallet is green'},
        'timestamp': hoursAgo(2),
      },
    ]);
    AccountSessionFixture.start(accountId: syntheticNotificationAccount);
    final profile = ProfileProvider()
      ..setCurrentUser(UserProfile(
        id: 'profile-1',
        userId: syntheticNotificationAccount,
        walletAddress: '',
        username: 'test-account',
        displayName: 'Test account',
        bio: '',
        avatar: '',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ));
    final provider = RecentActivityProvider()
      ..bindProfileProvider(profile)
      ..setLanguageCode('en');
    addTearDown(() {
      provider.dispose();
      profile.dispose();
    });
    await provider.refresh(force: true);

    final byId = {for (final item in provider.activities) item.id: item};
    expect(byId.keys, unorderedEquals(<String>['ordinary', 'comment']));
    expect(byId['ordinary']!.title, 'Festival week');
    expect(byId['ordinary']!.description, contains('treasury'));
    for (final item in provider.activities) {
      final copy = '${item.title} ${item.description}';
      expect(copy, isNot(contains('KUB8')));
      expect(copy, isNot(contains('NFT')));
    }
  });

  storeProfileTest('web3 push payloads do not dispatch or notify listeners',
      () async {
    final service = PushNotificationService();
    final taps = <String>[];
    final received = <String>[];
    void listener(String payload) => taps.add(payload);
    service.addOnNotificationTapListener(listener);
    service.onNotificationReceived = (type, data) => received.add(type);
    addTearDown(() {
      service.removeOnNotificationTapListener(listener);
      service.onNotificationReceived = null;
    });

    service.handleNotificationTapForTesting(
      jsonEncode(<String, Object>{
        'type': 'reward',
        'amount': 42,
        'actionUrl': 'app://rewards',
      }),
    );

    expect(taps, isEmpty);
    expect(received, isEmpty);

    service.queueLaunchTapForTesting(
      jsonEncode(<String, Object>{
        'type': 'reward',
        'actionUrl': 'app://rewards',
      }),
    );
    await Future<void>.delayed(Duration.zero);
    expect(taps, isEmpty);

    service.handleNotificationTapForTesting(
      jsonEncode(<String, Object>{'type': 'future_notice'}),
    );
    expect(taps, hasLength(1));
    expect(received, <String>['future_notice']);
  });

  test('web profile still shows reward, NFT and marketplace notifications',
      () async {
    if (!AppConfig.web3Enabled) {
      markTestSkipped('Run without KUBUS_WEB3_ENABLED=false.');
      return;
    }
    final push = _PushServiceProbe();
    final provider = NotificationProvider(pushService: push);
    addTearDown(provider.dispose);

    for (final payload in const <Map<String, dynamic>>[
      <String, dynamic>{'type': 'reward', 'amount': 42, 'currency': 'KUB8'},
      <String, dynamic>{'type': 'nft_minting', 'artworkId': 'art-1'},
      <String, dynamic>{
        'type': 'trading',
        'tradeId': 'trade-1',
        'tradeType': 'offer_received',
      },
      <String, dynamic>{
        'type': 'achievement',
        'achievementId': 'masterwork',
        'rewardTokens': 42,
      },
    ]) {
      await provider.handleIncomingNotification(payload);
    }

    expect(
      push.calls.map((call) => call.memberName),
      <Symbol>[
        #showRewardNotification,
        #showNFTMintingNotification,
        #showTradingNotification,
        #showAchievementNotification,
      ],
    );
    expect(push.calls.last.namedArguments[#rewardTokens], 42);
  });
}
