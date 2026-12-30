import 'dart:async';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/services/achievement_service.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_notification_preference.dart';
import 'package:art_kubus/services/notification_show_gate.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/account_session_fixture.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().resetCredentialStoreForTesting();
  });
  tearDown(AccountIdentity.resetForTesting);

  final AppLocalizations en = AppLocalizationsEn();
  final AppLocalizations sl = AppLocalizationsSl();

  test('an unreadable device notification setting defaults to enabled',
      () async {
    expect(
      await isDeviceNotificationEnabled(
        loadPreferences: () async => throw StateError('store unavailable'),
      ),
      isTrue,
    );
  });

  test('web notification rechecks after service worker registration', () async {
    var enabled = true;
    var displays = 0;
    final registrationStarted = Completer<void>();
    final registrationGate = Completer<void>();
    final display = showWebNotificationWithRechecks<int>(
      isEnabled: () async => enabled,
      ensurePermission: () async => true,
      register: () async {
        registrationStarted.complete();
        await registrationGate.future;
        return 1;
      },
      showRegistered: (_) async {
        displays += 1;
      },
      showWithOptions: () async {
        displays += 1;
      },
      showTitleOnly: () async {
        displays += 1;
      },
    );

    await registrationStarted.future;
    enabled = false;
    registrationGate.complete();
    await display;

    expect(displays, 0,
        reason: 'turning off during registration prevents all three displays');
  });

  test('account change during web registration suppresses old show', () async {
    final gate = notificationShowGate;
    final generation = gate.capture();
    final registrationStarted = Completer<void>();
    final registrationGate = Completer<void>();
    var displays = 0;
    final display = showWebNotificationWithRechecks<int>(
      isEnabled: () async => true,
      isCurrent: () => gate.isCurrent(generation),
      ensurePermission: () async => true,
      register: () async {
        registrationStarted.complete();
        await registrationGate.future;
        return 1;
      },
      showRegistered: (_) async {
        await gate.show(generation, () async {
          displays += 1;
        });
      },
      showWithOptions: () async {
        await gate.show(generation, () async {
          displays += 1;
        });
      },
      showTitleOnly: () async {
        await gate.show(generation, () async {
          displays += 1;
        });
      },
    );

    await registrationStarted.future;
    gate.invalidate();
    registrationGate.complete();
    await display;

    expect(displays, 0);
    await gate.show(gate.capture(), () async {
      displays += 1;
    });
    expect(displays, 1, reason: 'the next account can still display alerts');
  });

  test('stale failed web registration cannot fall back to another show',
      () async {
    final gate = notificationShowGate;
    final generation = gate.capture();
    final registrationStarted = Completer<void>();
    final registrationGate = Completer<void>();
    var displays = 0;
    final display = showWebNotificationWithRechecks<int>(
      isEnabled: () async => true,
      isCurrent: () => gate.isCurrent(generation),
      ensurePermission: () async => true,
      register: () async {
        registrationStarted.complete();
        await registrationGate.future;
        throw StateError('registration unavailable');
      },
      showRegistered: (_) async {
        await gate.show(generation, () async {
          displays += 1;
        });
      },
      showWithOptions: () async {
        await gate.show(generation, () async {
          displays += 1;
        });
      },
      showTitleOnly: () async {
        await gate.show(generation, () async {
          displays += 1;
        });
      },
    );

    await registrationStarted.future;
    gate.invalidate();
    registrationGate.complete();
    await display;
    expect(displays, 0);
  });

  test('native direct message checks account after preference read', () async {
    final service = PushNotificationService()
      ..permissionGrantedForTesting = true;
    final preferenceStarted = Completer<void>();
    final preferenceGate = Completer<void>();
    var holdPreference = true;
    var displays = 0;
    service.deviceNotificationEnabledForTesting = () async {
      if (holdPreference) {
        holdPreference = false;
        preferenceStarted.complete();
        await preferenceGate.future;
      }
      return true;
    };
    service.localNotificationDisplayForTesting = () async {
      displays += 1;
    };
    addTearDown(() {
      service.deviceNotificationEnabledForTesting = null;
      service.localNotificationDisplayForTesting = null;
    });

    AccountIdentity.setAccountKey('notification-account-a');
    final oldShow = service.showDirectMessageNotification(
      eventId: 'message-a',
      conversationId: 'conversation-a',
      senderName: 'Ana',
      content: 'Old account preview',
    );
    await preferenceStarted.future;

    AccountIdentity.setAccountKey('notification-account-b');
    AccountIdentity.notifyListenersChanged();
    preferenceGate.complete();
    await oldShow;
    await Future<void>.delayed(Duration.zero);

    expect(displays, 0,
        reason: 'A preview cannot appear after identity change');

    await service.showDirectMessageNotification(
      eventId: 'message-b',
      conversationId: 'conversation-b',
      senderName: 'Bina',
      content: 'Current account preview',
    );
    expect(displays, 1);
  });

  test('account notification cleanup closes every registered notification',
      () async {
    final closed = <int>[];
    await closeRegisteredNotifications<int, int>(
      getRegistration: () async => 1,
      getNotifications: (_) async => <int>[11, 12],
      close: closed.add,
    );

    expect(closed, <int>[11, 12]);
  });

  ({String title, String body}) community(
    AppLocalizations l10n,
    String type, {
    String? actorName = 'Ana',
    String? comment,
  }) =>
      PushNotificationService.communityInteractionCopy(
        l10n,
        type: type,
        actorName: actorName,
        comment: comment,
      );

  group('community interaction copy (en)', () {
    test('like names the actor and uses post as the noun', () {
      final copy = community(en, 'like');
      expect(copy.title, 'New like');
      expect(copy.body, 'Ana liked your post');
    });

    test('comment without text does not render a bare fallback label', () {
      final copy = community(en, 'comment', comment: '   ');
      expect(copy.title, 'New comment');
      expect(copy.body, 'Ana commented on your post');
      expect(copy.body, isNot(startsWith('Ana: commented')));
    });

    test('comment with text shows the preview', () {
      final copy = community(en, 'comment', comment: 'Lovely work');
      expect(copy.body, 'Ana: Lovely work');
    });

    test('comment preview is truncated to 60 characters', () {
      final long = 'a' * 80;
      final copy = community(en, 'comment', comment: long);
      expect(copy.body, 'Ana: ${'a' * 59}…');
    });

    test('share, repost and mention use localized copy', () {
      expect(community(en, 'share').body, 'Ana shared your post');
      expect(community(en, 'repost').title, 'New repost');
      expect(community(en, 'repost').body, 'Ana reposted your post');
      expect(community(en, 'mention').title, 'You were mentioned');
      expect(community(en, 'mention').body, 'Ana mentioned you in a post');
    });

    test('unknown types use the generic activity copy', () {
      final copy = community(en, 'unknown-type');
      expect(copy.title, 'New activity');
      expect(copy.body, 'Ana interacted with your post');
    });

    test('missing actor uses the localized Someone fallback', () {
      final copy = community(en, 'like', actorName: '  ');
      expect(copy.body, 'Someone liked your post');
    });
  });

  group('community interaction copy (sl)', () {
    test('every type has Slovenian copy without emoji titles', () {
      for (final type in [
        'like',
        'comment',
        'share',
        'repost',
        'mention',
        'other',
      ]) {
        final copy = community(sl, type, comment: 'Lep');
        expect(copy.title, isNotEmpty, reason: type);
        expect(copy.body, contains('Ana'), reason: type);
        expect(
          copy.title,
          isNot(matches(RegExp(r'[\u{1F300}-\u{1FAFF}]', unicode: true))),
          reason: type,
        );
        expect(copy.title, isNot(contains('❤')), reason: type);
      }
    });

    test('like, comment and repost copy is Slovenian', () {
      final like = community(sl, 'like');
      expect(like.title, 'Nov všeček');
      expect(like.body, 'Ana: všeček za tvojo objavo');

      final comment = community(sl, 'comment', comment: 'Lep');
      expect(comment.title, 'Nov komentar');
      expect(comment.body, 'Ana: Lep');

      final commentNoText = community(sl, 'comment');
      expect(commentNoText.body, 'Ana: nov komentar na tvojo objavo');

      final share = community(sl, 'share');
      expect(share.body, 'Ana: delitev tvoje objave');

      final repost = community(sl, 'repost');
      expect(repost.title, 'Nova ponovna objava');
      expect(repost.body, 'Ana: tvoja objava je znova objavljena');
    });

    test('missing actor uses the Slovenian Someone fallback', () {
      final copy = community(sl, 'repost', actorName: null);
      expect(copy.body, 'Nekdo: tvoja objava je znova objavljena');
    });
  });

  group('follower copy', () {
    test('en and sl name the follower and avoid the hardcoded emoji title', () {
      final enCopy = PushNotificationService.followerNotificationCopy(
        en,
        userName: 'Ana',
      );
      expect(enCopy.title, 'New follower');
      expect(enCopy.body, 'Ana started following you');

      final slCopy = PushNotificationService.followerNotificationCopy(
        sl,
        userName: 'Ana',
      );
      expect(slCopy.title, 'Nov sledilec');
      expect(slCopy.body, 'Ana: zdaj ti sledi');
    });

    test('missing follower name uses the localized fallback', () {
      final copy = PushNotificationService.followerNotificationCopy(
        sl,
        userName: '',
      );
      expect(copy.body, 'Nekdo: zdaj ti sledi');
    });
  });

  group('localized push family copy', () {
    test('nearby, new-post, achievement, and collection copy', () {
      final nearbyEn = PushNotificationService.arArtworkNearbyCopy(
        en,
        artworkTitle: 'Silver study',
        distanceMeters: 12,
      );
      final nearbySl = PushNotificationService.arArtworkNearbyCopy(
        sl,
        artworkTitle: 'Silver study',
        distanceMeters: 12,
      );
      expect(nearbyEn.title, 'AR artwork nearby');
      expect(nearbyEn.body, '“Silver study” is 12 m away.');
      expect(nearbySl.title, 'Umetnina v AR je blizu');
      expect(nearbySl.body, '»Silver study« je 12 m stran.');

      final postEn = PushNotificationService.communityPostCopy(
        en,
        authorName: 'Mira',
        content: 'New work',
      );
      final postSl = PushNotificationService.communityPostCopy(
        sl,
        authorName: 'Mira',
        content: 'New work',
      );
      expect(postEn.title, 'New post from Mira');
      expect(postEn.body, 'New work');
      expect(postSl.title, 'Mira: nova objava');
      expect(postSl.body, 'New work');

      final longPost = PushNotificationService.communityPostCopy(
        sl,
        authorName: 'Mira',
        content: 'a' * 80,
      );
      expect(longPost.body, '${'a' * 59}…');

      final achievementEn = PushNotificationService.achievementCopy(
        en,
        achievementId: 'first_discovery',
        rewardTokens: 7,
      );
      final achievementSl = PushNotificationService.achievementCopy(
        sl,
        achievementId: 'first_discovery',
        rewardTokens: 7,
      );
      expect(achievementEn.title, 'Badge unlocked');
      expect(
        achievementEn.body,
        'Badge: First find (+7 KUB8)',
      );
      expect(achievementSl.title, 'Nova značka');
      expect(
        achievementSl.body,
        'Značka: Prva najdba (+7 KUB8)',
      );

      final added = PushNotificationService.collectionCopy(
        sl,
        type: 'added',
        artworkTitle: 'Silver study',
        collectorName: 'Mira',
      );
      final milestoneZero = PushNotificationService.collectionCopy(
        sl,
        type: 'milestone',
        artworkTitle: '',
        collectorName: '',
        collectionCount: 0,
      );
      final milestoneWithoutCount = PushNotificationService.collectionCopy(
        sl,
        type: 'milestone',
        artworkTitle: '',
        collectorName: '',
      );
      expect(added.title, 'Dodano v zbirko');
      expect(added.body, 'Mira: v zbirki je zdaj tudi »Silver study«.');
      expect(milestoneZero.title, 'Mejnik zbirke');
      expect(milestoneZero.body, 'Umetnine v tvoji zbirki: 0.');
      expect(
        milestoneWithoutCount.body,
        'Tvoja zbirka je dosegla nov mejnik.',
      );
    });

    test('auction, collaboration, and invite variants', () {
      final started = PushNotificationService.auctionCopy(
        sl,
        type: 'started',
        artworkTitle: 'Silver study',
      );
      final bidZero = PushNotificationService.auctionCopy(
        sl,
        type: 'bid_placed',
        artworkTitle: 'Silver study',
        currentBid: 0,
        bidderName: 'Mira',
      );
      final bidWithoutAmount = PushNotificationService.auctionCopy(
        sl,
        type: 'bid_placed',
        artworkTitle: 'Silver study',
        bidderName: 'Mira',
      );
      final outbid = PushNotificationService.auctionCopy(
        sl,
        type: 'outbid',
        artworkTitle: 'Silver study',
      );
      final won = PushNotificationService.auctionCopy(
        sl,
        type: 'won',
        artworkTitle: 'Silver study',
      );
      final ended = PushNotificationService.auctionCopy(
        sl,
        type: 'ended',
        artworkTitle: 'Silver study',
      );
      expect(started.title, 'Obvestilo o dražbi');
      expect(started.body, 'Dražba za »Silver study« se je začela.');
      expect(bidZero.body, 'Mira: nova ponudba v višini 0.0.');
      expect(bidWithoutAmount.body, 'Mira: nova ponudba.');
      expect(outbid.body,
          'Za »Silver study« je na dražbi višja ponudba od tvoje.');
      expect(won.body, 'Na dražbi za »Silver study« je zmagala tvoja ponudba.');
      expect(ended.body, 'Dražba za »Silver study« se je končala.');

      final invited = PushNotificationService.collaborationCopy(
        sl,
        type: 'invited',
        projectTitle: 'River study',
        collaboratorName: 'Mira',
      );
      final contribution = PushNotificationService.collaborationCopy(
        sl,
        type: 'contribution',
        projectTitle: 'River study',
        collaboratorName: 'Mira',
      );
      final completed = PushNotificationService.collaborationCopy(
        sl,
        type: 'completed',
        projectTitle: 'River study',
      );
      expect(invited.title, 'Sodelovanje');
      expect(
        invited.body,
        'Mira te vabi k sodelovanju pri projektu »River study«.',
      );
      expect(
          contribution.body, 'Mira: nov prispevek k projektu »River study«.');
      expect(completed.body, 'Tvoj projekt »River study« je končan.');

      final namedEvent = PushNotificationService.collabInviteCopy(
        sl,
        entityType: 'event',
        inviterName: 'Mira',
        entityTitle: 'Night walk',
      );
      final unnamedExhibition = PushNotificationService.collabInviteCopy(
        sl,
        entityType: 'exhibition',
        inviterName: 'Mira',
      );
      expect(namedEvent.title, 'Novo povabilo');
      expect(
        namedEvent.body,
        'Mira te vabi, da pomagaš upravljati dogodek »Night walk«.',
      );
      expect(
        unnamedExhibition.body,
        'Mira te vabi, da pomagaš upravljati razstavo.',
      );
    });

    test('AR event, challenge, and staking variants', () {
      final arStarting = PushNotificationService.arEventCopy(
        sl,
        type: 'starting_soon',
        eventTitle: 'Night walk',
      );
      final arLive = PushNotificationService.arEventCopy(
        sl,
        type: 'live',
        eventTitle: 'Night walk',
      );
      final arReminder = PushNotificationService.arEventCopy(
        sl,
        type: 'reminder',
        eventTitle: 'Night walk',
      );
      final arEnded = PushNotificationService.arEventCopy(
        sl,
        type: 'ended',
        eventTitle: 'Night walk',
      );
      expect(arStarting.title, 'Dogodek AR');
      expect(arStarting.body, 'Kmalu se začne: Night walk');
      expect(arLive.body, 'Trenutno poteka: Night walk');
      expect(arReminder.body, 'Opomnik: Night walk');
      expect(arEnded.body, 'Dogodek se je končal: Night walk');

      final challengeAvailable = PushNotificationService.challengeCopy(
        sl,
        type: 'available',
        challengeTitle: 'Slow walk',
      );
      final challengeProgress = PushNotificationService.challengeCopy(
        sl,
        type: 'progress',
        challengeTitle: 'Slow walk',
        progress: 0,
        total: 9,
      );
      final challengeWithoutCounts = PushNotificationService.challengeCopy(
        sl,
        type: 'progress',
        challengeTitle: 'Slow walk',
        progress: 2,
      );
      final challengeCompleted = PushNotificationService.challengeCopy(
        sl,
        type: 'completed',
        challengeTitle: 'Slow walk',
      );
      expect(challengeAvailable.title, 'Izziv');
      expect(challengeAvailable.body, 'Nov izziv: Slow walk');
      expect(challengeProgress.body, 'Napredek: 0 od 9.');
      expect(
        challengeWithoutCounts.body,
        'Oglej si svoj napredek pri izzivu.',
      );
      expect(challengeCompleted.body, 'Izziv je zaključen: Slow walk');

      final rewardZero = PushNotificationService.stakingCopy(
        sl,
        type: 'reward',
        rewardAmount: 0,
        poolName: 'North pool',
      );
      final rewardWithoutPool = PushNotificationService.stakingCopy(
        sl,
        type: 'reward',
        rewardAmount: 0,
      );
      final rewardWithoutAmount = PushNotificationService.stakingCopy(
        sl,
        type: 'reward',
        poolName: 'North pool',
      );
      final rewardWithoutDetails = PushNotificationService.stakingCopy(
        sl,
        type: 'reward',
      );
      final unstakeReady = PushNotificationService.stakingCopy(
        sl,
        type: 'unstake_ready',
        poolName: 'North pool',
      );
      final unstakeWithoutPool = PushNotificationService.stakingCopy(
        sl,
        type: 'unstake_ready',
      );
      final poolUpdate = PushNotificationService.stakingCopy(
        sl,
        type: 'pool_update',
        poolName: 'North pool',
      );
      final poolUpdateWithoutName = PushNotificationService.stakingCopy(
        sl,
        type: 'pool_update',
      );
      expect(rewardZero.title, 'Obvestilo o zastavljanju');
      expect(
        rewardZero.body,
        'Nagrada za zastavljanje v skladu »North pool«: 0.0.',
      );
      expect(rewardWithoutPool.body, 'Nagrada za zastavljanje: 0.0.');
      expect(
        rewardWithoutAmount.body,
        'Nagrada za zastavljanje v skladu »North pool«.',
      );
      expect(rewardWithoutDetails.body, 'Tvoja nagrada za zastavljanje.');
      expect(
        unstakeReady.body,
        'Zastavljene žetone lahko zdaj dvigneš iz sklada »North pool«.',
      );
      expect(unstakeWithoutPool.body, 'Zastavljene žetone lahko zdaj dvigneš.');
      expect(poolUpdate.body, 'Novosti v skladu »North pool«.');
      expect(
        poolUpdateWithoutName.body,
        'Novosti v skladu za zastavljanje.',
      );
    });

    test(
        'notification free text fits the title/body budget without clipping numbers',
        () {
      final copy = PushNotificationService.stakingCopy(
        en,
        type: 'reward',
        rewardAmount: 123456789,
        poolName: 'P' * 200,
      );

      expect(copy.body.runes.length, lessThanOrEqualTo(90));
      expect(copy.body, contains('123456789'));
    });
  });

  test('achievement IDs localize and unknown server labels are omitted', () {
    for (final definition in AchievementService.achievementDefinitions.values) {
      expect(
        PushNotificationService.localizedAchievementTitle(en, definition.id),
        isNotNull,
        reason: definition.id,
      );
      expect(
        PushNotificationService.localizedAchievementTitle(sl, definition.id),
        isNotNull,
        reason: definition.id,
      );
    }

    expect(
      PushNotificationService.localizedAchievementTitle(
        sl,
        'achievement:first_discovery',
      ),
      'Prva najdba',
    );
    expect(
      PushNotificationService.localizedAchievementTitle(
        sl,
        'Backend Milestone',
      ),
      isNull,
    );

    final unknown = PushNotificationService.achievementCopy(
      sl,
      achievementId: 'backend_milestone',
      rewardTokens: 7,
    );
    expect(unknown.body, 'Nova značka (+7 KUB8)');
    expect(unknown.body, isNot(contains('backend_milestone')));

    final missingReward = PushNotificationService.achievementCopy(
      sl,
      achievementId: 'first_discovery',
      rewardTokens: null,
    );
    expect(missingReward.body, 'Značka: Prva najdba');
    expect(missingReward.body, isNot(contains('0 KUB8')));
  });

  test('reward copy localizes known reasons and hides unknown raw text', () {
    final english = PushNotificationService.rewardCopy(
      en,
      amount: 5,
      reasonCode: 'first_discovery',
      currency: 'KUB8',
    );
    final slovenian = PushNotificationService.rewardCopy(
      sl,
      amount: 5,
      reasonCode: 'achievement:first_discovery',
      currency: 'KUB8',
    );
    expect(english.body, '+5 KUB8: First find');
    expect(slovenian.body, '+5 KUB8: Prva najdba');

    final unknown = PushNotificationService.rewardCopy(
      sl,
      amount: 5,
      reasonCode: 'You discovered your first artwork',
      currency: 'KUB8',
    );
    expect(unknown.body, '+5 KUB8');
    expect(unknown.body, isNot(contains('You discovered')));

    final noAmount = PushNotificationService.rewardCopy(
      sl,
      amount: null,
      reasonCode: 'first_discovery',
      currency: 'KUB8',
    );
    expect(noAmount.body, 'Prva najdba');
    expect(noAmount.body, isNot(contains('0 KUB8')));
  });

  test('received offers use localized copy and omit an absent amount', () {
    final english = PushNotificationService.tradingReceivedOfferCopy(
      en,
      artworkTitle: 'Silver study',
      amount: 4.5,
      buyerName: null,
    );
    final slovenian = PushNotificationService.tradingReceivedOfferCopy(
      sl,
      artworkTitle: 'Silver study',
      amount: null,
      buyerName: '  ',
    );
    expect(english.title, 'New offer');
    expect(english.body, 'Someone offered 4.5 SOL for “Silver study”.');
    expect(slovenian.title, 'Nova ponudba');
    expect(slovenian.body, 'Za »Silver study« je prispela nova ponudba.');
    expect(slovenian.body, isNot(contains('0 SOL')));

    final missingTitle = PushNotificationService.tradingReceivedOfferCopy(
      sl,
      artworkTitle: '  ',
      amount: null,
    );
    expect(missingTitle.body, 'Za »umetnino« je prispela nova ponudba.');
  });

  test('native trading notifications skip unknown types and show known copy',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    const channel = MethodChannel(
      'dexterous.com/flutter/local_notifications',
    );
    final methodCalls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      methodCalls.add(call);
      return null;
    });

    final service = PushNotificationService();
    service.permissionGrantedForTesting = true;
    service.setAppLanguageCode('en');
    try {
      for (final type in <String?>['unknown-type', 'sale', null]) {
        await service.showTradingNotification(
          tradeId: 'trade-1',
          type: type,
          artworkTitle: 'Silver study',
          amount: 4.5,
        );
      }
      expect(methodCalls.where((call) => call.method == 'show'), isEmpty);

      const knownTypes = <String>[
        'offer_received',
        'offer_accepted',
        'sale_completed',
      ];
      for (final type in knownTypes) {
        await service.showTradingNotification(
          tradeId: 'trade-1',
          type: type,
          artworkTitle: 'Silver study',
          amount: 4.5,
        );
      }

      final showCalls = methodCalls
          .where((call) => call.method == 'show')
          .toList(growable: false);
      final expectedCopies = <({String title, String body})>[
        PushNotificationService.tradingNotificationCopy(
          en,
          type: 'offer_received',
          artworkTitle: 'Silver study',
          amount: 4.5,
        )!,
        PushNotificationService.tradingNotificationCopy(
          en,
          type: 'offer_accepted',
          artworkTitle: 'Silver study',
          amount: 4.5,
        )!,
        PushNotificationService.tradingNotificationCopy(
          en,
          type: 'sale_completed',
          artworkTitle: 'Silver study',
          amount: 4.5,
        )!,
      ];

      expect(showCalls, hasLength(knownTypes.length));
      for (var index = 0; index < showCalls.length; index++) {
        final arguments = showCalls[index].arguments! as Map<Object?, Object?>;
        expect(arguments['title'], expectedCopies[index].title);
        expect(arguments['body'], expectedCopies[index].body);
        expect(arguments['title'], isNotEmpty);
        expect(arguments['body'], isNotEmpty);
      }
    } finally {
      service.permissionGrantedForTesting = false;
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('an account identity change cancels native notifications', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    const channel = MethodChannel(
      'dexterous.com/flutter/local_notifications',
    );
    final methodCalls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      methodCalls.add(call);
      return null;
    });
    try {
      PushNotificationService();
      AccountIdentity.setAccountKey('notification-account-a');
      AccountIdentity.setAccountKey('notification-account-b');
      AccountIdentity.notifyListenersChanged();
      await Future<void>.delayed(Duration.zero);

      expect(
        methodCalls.where((call) => call.method == 'cancelAll'),
        hasLength(1),
      );
    } finally {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test(
      'device alert off suppresses new local alerts but stores the in-app event',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues(<String, Object>{
      'pushNotifications': false,
    });
    await AccountCacheStore.resetForTesting();
    AccountSessionFixture.start(accountId: 'device-alerts-account');

    const channel = MethodChannel(
      'dexterous.com/flutter/local_notifications',
    );
    final methodCalls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      methodCalls.add(call);
      return null;
    });
    final service = PushNotificationService()
      ..permissionGrantedForTesting = true;
    service.setAppLanguageCode('en');
    try {
      await service.showAREventNotification(
        eventId: 'event-while-off',
        eventTitle: 'Night walk',
        type: 'live',
      );
      expect(methodCalls.where((call) => call.method == 'show'), isEmpty);
      final afterDisabledEvent = await service.getInAppNotifications();
      expect(afterDisabledEvent, hasLength(1));
      expect(
          afterDisabledEvent.single['payload']['eventId'], 'event-while-off');

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('pushNotifications', true);
      await service.showAREventNotification(
        eventId: 'event-after-on',
        eventTitle: 'Morning walk',
        type: 'live',
      );
      expect(
        methodCalls.where((call) => call.method == 'show'),
        hasLength(1),
      );
      expect(await service.getInAppNotifications(), hasLength(2));
    } finally {
      service.permissionGrantedForTesting = false;
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
      AccountSessionFixture.end();
      await AccountCacheStore.resetForTesting();
    }
  });

  test('notification amount parsing keeps missing and invalid values absent',
      () {
    expect(NotificationProvider.parseOptionalNonNegativeInt(null), isNull);
    expect(NotificationProvider.parseOptionalNonNegativeInt(''), isNull);
    expect(
      NotificationProvider.parseOptionalNonNegativeInt('not-an-amount'),
      isNull,
    );
    expect(NotificationProvider.parseOptionalNonNegativeInt(0), 0);
    expect(NotificationProvider.parseOptionalNonNegativeInt('2.5'), isNull);
    expect(NotificationProvider.parseOptionalNonNegativeDouble(null), isNull);
    expect(
      NotificationProvider.parseOptionalNonNegativeDouble('not-an-amount'),
      isNull,
    );
    expect(NotificationProvider.parseOptionalNonNegativeDouble(0), 0.0);
  });

  test('missing push details use event copy without inventing values', () {
    final discovery = PushNotificationService.artworkDiscoveryCopy(
      sl,
      artworkTitle: '  ',
      artist: '  ',
    );
    expect(
      discovery.body,
      sl.notificationArtworkDiscoveredTitleOnlyBody(
        sl.recentActivityFallbackArtworkTitle,
      ),
    );

    final unknownMintStatus = PushNotificationService.nftMintingCopy(
      sl,
      artworkTitle: '  ',
      status: 'pending',
    );
    expect(unknownMintStatus.title, sl.recentActivityArchiveObjectUpdateTitle);
    expect(
      unknownMintStatus.body,
      sl.recentActivityArchiveObjectFallbackDescription(
        sl.recentActivityFallbackArtworkTitle,
      ),
    );

    final post = PushNotificationService.communityPostCopy(
      sl,
      authorName: 'Mira',
      content: '  ',
    );
    expect(post.body, sl.pushCommunityNewPostWithoutPreviewBody);

    final collection = PushNotificationService.collectionCopy(
      sl,
      type: 'added',
      artworkTitle: '  ',
      collectorName: '  ',
    );
    expect(
      collection.body,
      sl.pushCollectionAddedBody(
        sl.notificationSomeoneFallback,
        sl.recentActivityFallbackArtworkTitle,
      ),
    );

    final auction = PushNotificationService.auctionCopy(
      sl,
      type: 'bid_placed',
      artworkTitle: '  ',
      currentBid: double.infinity,
    );
    expect(
      auction.body,
      sl.pushAuctionBidPlacedWithoutAmountBody(sl.notificationSomeoneFallback),
    );
    expect(auction.body, isNot(contains('Infinity')));

    final collaboration = PushNotificationService.collaborationCopy(
      sl,
      type: 'invited',
      projectTitle: '  ',
      collaboratorName: 'Mira',
    );
    expect(
      collaboration.body,
      sl.recentActivityCollaborationInvitedWithoutTitleDescription('Mira'),
    );

    final event = PushNotificationService.arEventCopy(
      sl,
      type: 'live',
      eventTitle: '  ',
    );
    expect(event.body, sl.recentActivityArFallbackDescription);

    final challenge = PushNotificationService.challengeCopy(
      sl,
      type: 'available',
      challengeTitle: '  ',
    );
    expect(
      challenge.body,
      sl.recentActivityChallengeAvailableWithoutTitleDescription,
    );

    final staking = PushNotificationService.stakingCopy(
      sl,
      type: 'reward',
      rewardAmount: double.infinity,
    );
    expect(staking.body, sl.pushStakingRewardWithoutDetailsBody);
    expect(staking.body, isNot(contains('Infinity')));

    expect(
      PushNotificationService.tradingSaleCompletedBody(
        sl,
        artworkTitle: 'Silver study',
        amount: null,
      ),
      sl.pushTradeSaleCompletedWithoutAmountBody,
    );
    expect(
      PushNotificationService.tradingSaleCompletedBody(
        en,
        artworkTitle: 'Silver study',
        amount: 0,
      ),
      'You sold "Silver study" for 0.0 SOL',
    );
  });

  test('push copy follows LocaleProvider when the platform language differs',
      () async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.localeTestValue = const ui.Locale('en');
    addTearDown(binding.platformDispatcher.clearLocaleTestValue);
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final appLocale = LocaleProvider();
    addTearDown(appLocale.dispose);
    await appLocale.setLanguageCode('sl');

    final activityProvider = RecentActivityProvider();
    addTearDown(activityProvider.dispose);
    activityProvider.setLanguageCode(appLocale.languageCode);
    addTearDown(() => PushNotificationService().setAppLanguageCode('en'));

    expect(
      PushNotificationService()
          .localizationsForTesting
          .notificationCommunityLikeTitle,
      'Nov všeček',
    );
    expect(
      PushNotificationService()
          .localizationsForTesting
          .pushArArtworkNearbyTitle,
      'Umetnina v AR je blizu',
    );
  });
}
