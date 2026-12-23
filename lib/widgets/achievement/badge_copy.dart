import 'package:intl/intl.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../services/push_notification_service.dart';
import 'badge_board.dart';

/// A badge's name and sentence in the app's language, by its stable id. What the
/// server stores and sends stays as it is, and a badge the app does not know
/// is shown in the server's own words.
String badgeTitle(AppLocalizations l10n, String id, String sent) =>
    PushNotificationService.localizedAchievementTitle(l10n, id) ?? sent;

/// [count] is how many the badge asks for, as its definition records it.
String badgeDescription(
  AppLocalizations l10n,
  String id,
  int count,
  String sent,
) =>
    switch (id.trim().toLowerCase()) {
      'first_discovery' => l10n.achievementDescriptionFirstDiscovery,
      'good_eye' || 'art_explorer' => l10n.achievementDescriptionArtExplorer(
          count,
        ),
      'art_master' => l10n.achievementDescriptionArtMaster(count),
      'art_legend' ||
      'art_museum' =>
        l10n.achievementDescriptionArtLegend(count),
      'first_ar_view' => l10n.achievementDescriptionFirstArView,
      'ar_enthusiast' => l10n.achievementDescriptionArEnthusiast(count),
      'ar_pro' => l10n.achievementDescriptionArPro(count),
      'first_nft_mint' => l10n.achievementDescriptionFirstNftMint,
      'nft_collector' => l10n.achievementDescriptionNftCollector(count),
      'nft_trader' => l10n.achievementDescriptionNftTrader(count),
      'first_post' => l10n.achievementDescriptionFirstPost,
      'influencer' => l10n.achievementDescriptionInfluencer(count),
      'community_builder' => l10n.achievementDescriptionCommunityBuilder(count),
      'first_like' => l10n.achievementDescriptionFirstLike,
      'popular_creator' => l10n.achievementDescriptionPopularCreator(count),
      'first_comment' => l10n.achievementDescriptionFirstComment,
      'commentator' => l10n.achievementDescriptionCommentator(count),
      'first_trade' => l10n.achievementDescriptionFirstTrade,
      'smart_trader' => l10n.achievementDescriptionSmartTrader(count),
      'market_master' => l10n.achievementDescriptionMarketMaster(count),
      'early_adopter' => l10n.achievementDescriptionEarlyAdopter,
      'beta_tester' => l10n.achievementDescriptionBetaTester,
      'art_supporter' => l10n.achievementDescriptionArtSupporter(count),
      'event_attendee' => l10n.achievementDescriptionEventAttendee,
      'gallery_visitor' => l10n.achievementDescriptionGalleryVisitor,
      'workshop_participant' => l10n.achievementDescriptionWorkshopParticipant,
      'street_art_spotter' => l10n.achievementDescriptionStreetArtSpotter,
      'street_art_scout' => l10n.achievementDescriptionStreetArtScout(count),
      'street_art_curator' =>
        l10n.achievementDescriptionStreetArtCurator(count),
      'street_art_patron' => l10n.achievementDescriptionStreetArtPatron(count),
      'first_artwork' => l10n.achievementDescriptionFirstArtwork,
      _ => sent,
    };

/// What an earned badge says of the person who holds it.
String badgeEarnedSentence(
  AppLocalizations l10n,
  String id,
  int count,
  String sent,
) =>
    switch (id.trim().toLowerCase()) {
      'first_discovery' ||
      'good_eye' ||
      'art_explorer' ||
      'art_master' ||
      'art_legend' ||
      'art_museum' =>
        l10n.badgeEarnedFound(count),
      'street_art_spotter' ||
      'street_art_scout' ||
      'street_art_curator' ||
      'street_art_patron' =>
        l10n.badgeEarnedMapped(count),
      'first_ar_view' ||
      'ar_enthusiast' ||
      'ar_pro' =>
        l10n.badgeEarnedSeenInAr(count),
      'first_like' => l10n.badgeEarnedFirstLike,
      'first_comment' => l10n.badgeEarnedFirstComment,
      'first_post' => l10n.badgeEarnedFirstPost,
      'commentator' => l10n.badgeEarnedComments(count),
      'popular_creator' => l10n.badgeEarnedPostLikes(count),
      'influencer' => l10n.badgeEarnedLikes(count),
      'community_builder' => l10n.badgeEarnedFollowers(count),
      'event_attendee' => l10n.badgeEarnedEvent,
      'gallery_visitor' => l10n.badgeEarnedGallery,
      'workshop_participant' => l10n.badgeEarnedWorkshop,
      _ => badgeDescription(l10n, id, count, sent),
    };

/// The rarity in words, by the steps of the plinth.
String badgeRarityName(AppLocalizations l10n, int steps) => switch (steps) {
      2 => l10n.badgeRarityUncommon,
      3 => l10n.badgeRarityRare,
      4 => l10n.badgeRarityExceptional,
      5 => l10n.badgeRarityLegendary,
      _ => l10n.badgeRarityCommon,
    };

/// The name of a series; one the app does not know keeps the server's name.
String badgeSeriesName(AppLocalizations l10n, String category) =>
    switch (category) {
      'discovery' => l10n.badgeSeriesFound,
      'street_art' => l10n.badgeSeriesMapped,
      'ar' => l10n.badgeSeriesSeenInAr,
      'community' => l10n.badgeSeriesTogether,
      'events' => l10n.badgeSeriesAttended,
      'creation' => l10n.badgeSeriesMade,
      'nft' => l10n.userProfileAchievementCategoryNft,
      'trading' => l10n.userProfileAchievementCategoryTrading,
      'social' => l10n.userProfileAchievementCategorySocial,
      'special' => l10n.userProfileAchievementCategorySpecial,
      _ => category.isEmpty
          ? l10n.userProfileAchievementCategorySpecial
          : '${category[0].toUpperCase()}${category.substring(1)}'
              .replaceAll('_', ' '),
    };

String badgeNumber(AppLocalizations l10n, int value) =>
    NumberFormat.decimalPattern(l10n.localeName).format(value);

/// "3 Nov" in a cell, "5 November 2026" on the opened badge.
String badgeDate(AppLocalizations l10n, DateTime at, {bool long = false}) {
  final local = at.toLocal();
  final format = l10n.localeName == 'en'
      ? DateFormat(long ? 'd MMMM y' : 'd MMM', 'en')
      : long
          ? DateFormat.yMMMMd(l10n.localeName)
          : DateFormat.MMMd(l10n.localeName);
  return format.format(local);
}

/// What the badge paid, once the server has recorded it.
String? badgeReward(AchievementBadge badge) => AppConfig.web3Enabled &&
        badge.recorded &&
        badge.definition.kub8Reward >= 0.5
    ? '+${badge.definition.kub8Reward.round()} KUB8'
    : null;

/// The one sentence a screen reader hears for a badge: name, state, rarity.
String badgeSpoken(
  AppLocalizations l10n,
  AchievementBadge badge,
  String name,
) {
  final at = badge.earnedAt;
  final state = !badge.earned
      ? l10n.badgesNotEarned(
          l10n.badgesOnTheWay(
            badgeNumber(l10n, badge.done),
            badgeNumber(l10n, badge.needed),
          ),
        )
      : at == null
          ? l10n.badgesEarned
          : l10n.badgesEarnedOn(badgeDate(l10n, at, long: true));
  return '$name. $state. ${badgeRarityName(l10n, badge.steps)}.';
}
