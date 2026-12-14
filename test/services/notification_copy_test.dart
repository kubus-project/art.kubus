import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final AppLocalizations en = AppLocalizationsEn();
  final AppLocalizations sl = AppLocalizationsSl();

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
        title: 'First discovery',
        description: 'You found a public artwork',
        rewardTokens: 7,
      );
      final achievementSl = PushNotificationService.achievementCopy(
        sl,
        title: 'First discovery',
        description: 'You found a public artwork',
        rewardTokens: 7,
      );
      expect(achievementEn.title, 'Achievement unlocked');
      expect(
        achievementEn.body,
        'First discovery: You found a public artwork (+7 KUB8)',
      );
      expect(achievementSl.title, 'Nov dosežek');
      expect(
        achievementSl.body,
        'First discovery: You found a public artwork (+7 KUB8)',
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
