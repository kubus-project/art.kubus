// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get arNearbyArtworksTitle => 'Nearby artworks';

  @override
  String get homeBoardPeople => 'People';

  @override
  String get homeBoardStudio => 'Studio';

  @override
  String homeBoardDistance(int meters) {
    return '$meters m';
  }

  @override
  String get homeBoardLately => 'Lately';

  @override
  String get homeBoardNumbers => 'Your numbers';

  @override
  String get homeBoardNear => 'Near';

  @override
  String get homeNearLocating => 'Finding your location…';

  @override
  String get homeNearLoading => 'Looking for art within 5 km…';

  @override
  String get homeNearChooseArea =>
      'Use your location or zoom in on the map to see art nearby.';

  @override
  String get homeNearEmpty =>
      'No public artworks found within 5 km. The map also shows venues and events.';

  @override
  String get homeFollowGuest =>
      'Follow people and venues, and their posts and events gather here.';

  @override
  String homeFollowRepostOf(String name) {
    return 'Repost: $name';
  }

  @override
  String get homeFollowRepost => 'Repost';

  @override
  String get homeExploreCommunity => 'Explore the community';

  @override
  String get homeBoardFollow => 'Follow';

  @override
  String get homeBoardOnMap => 'On the map';

  @override
  String get homeBoardFind => 'Find more';

  @override
  String get institutionFollowVenue => 'Follow venue';

  @override
  String get institutionUnfollowVenue => 'Unfollow venue';

  @override
  String get homeFollowedVenueEventsError =>
      'We couldn\'t load events at the venues you follow.';

  @override
  String get homeFollowsPartialNotice =>
      'People you follow may be missing here until they post.';

  @override
  String get homeBoardArrange => 'Arrange home';

  @override
  String get homeBoardWeek => 'This week';

  @override
  String get homeDesktopWeek => 'Week';

  @override
  String get homeBoardTakeALook => 'Take a look';

  @override
  String get homeBoardToday => 'Today';

  @override
  String get homeBoardPast => 'Past';

  @override
  String get homeBoardClosing => 'Closing';

  @override
  String get homeBoardNow => 'On now';

  @override
  String get homeBoardLastDay => 'Last day';

  @override
  String homeBoardAllWeek(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'All $count events this week',
      one: 'All $count event this week',
    );
    return '$_temp0';
  }

  @override
  String get homeBoardNoEvents => 'No events for this choice.';

  @override
  String get homeBoardLabs => 'Labs, on devnet';

  @override
  String get homeBoardLabsShort => 'Labs, devnet';

  @override
  String get homeBoardCollect => 'Archive and collect';

  @override
  String get homeBoardProposals => 'Proposals';

  @override
  String get homeBoardTrending => 'Trending art';

  @override
  String get homeBoardTop => 'Top artists';

  @override
  String get homeBoardPlatform => 'On kubus';

  @override
  String get homeBoardHardware => 'Your hardware on the network';

  @override
  String get homeBoardSearch => 'Search art, artists and places';

  @override
  String get homeBoardUpdates => 'Updates';

  @override
  String get homeBoardNotify => 'What to notify';

  @override
  String get homeBoardEarlier => 'Earlier';

  @override
  String homeBoardUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unread updates',
      one: '$count unread update',
    );
    return '$_temp0';
  }

  @override
  String homeBoardWorks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count works',
      one: '$count work',
    );
    return '$_temp0';
  }

  @override
  String get homeBoardViews => 'views';

  @override
  String get homeBoardLikes => 'likes';

  @override
  String get homeBoardFound => 'found';

  @override
  String get homeBoardInAr => 'in AR';

  @override
  String get homeBoardArtworks => 'artworks';

  @override
  String get homeBoardReady => 'ready for AR';

  @override
  String get homeBoardPosts => 'posts';

  @override
  String get homeBoardGroups => 'active groups';

  @override
  String get homeBoardYesterday => 'yesterday';

  @override
  String homeBoardHours(int count) {
    return '$count h';
  }

  @override
  String get homeBoardSaved => 'events saved';

  @override
  String get homeBoardDiscovered => 'works found';

  @override
  String get homeBoardArFound => 'found in AR';

  @override
  String get homeBoardWorkViews => 'views of your work';

  @override
  String homeBoardGreeting(String greeting, String name) {
    return '$greeting, $name';
  }

  @override
  String homeBoardWallet(String address, String network) {
    return '$address · $network';
  }

  @override
  String get homeBoardAllRead => 'All updates read.';

  @override
  String get homeBoardActionFailed => 'This update is unavailable.';

  @override
  String get appTagline => 'kubus - your art companion.';

  @override
  String get appTaglineSupport =>
      'Discover public art, artists, institutions and community stories on an open cultural map.';

  @override
  String get exploreOnlyAppTitle => 'art.kubus - Explore';

  @override
  String get exploreOnlyConnectWalletAction => 'Connect wallet';

  @override
  String get exploreOnlyModeBanner =>
      'You are exploring the public map. Profiles, community and discovery work without a wallet. Connect one later for digital editions and governance.';

  @override
  String get exploreOnlyDiscoverTitle => 'Discover art';

  @override
  String get exploreOnlyCollectionsTitle => 'Browse collections';

  @override
  String get exploreOnlyCollectionsDescription =>
      'Explore artworks, public-space stories and cultural archive records.';

  @override
  String get exploreOnlyArTitle => 'AR layers';

  @override
  String get exploreOnlyArDescription =>
      'View AR layers when artists or institutions enable them.';

  @override
  String get exploreOnlyCommunityTitle => 'Community';

  @override
  String get exploreOnlyCommunityDescription =>
      'Follow artists, institutions and discussions around public art.';

  @override
  String get exploreOnlyArtifactsTitle => 'Digital editions';

  @override
  String get exploreOnlyArtifactsDescription =>
      'Discover digital editions connected to artworks.';

  @override
  String get walletPromptTitle => 'Connect wallet';

  @override
  String get walletPromptBody =>
      'A wallet supports attribution, digital editions and governance. Discovery and community remain open without it.';

  @override
  String get walletPromptIntro => 'Connect a wallet for:';

  @override
  String get walletPromptFeatureArchiveObjects => 'Digital editions';

  @override
  String get walletPromptFeatureCreateArtworks =>
      'Create and document artworks';

  @override
  String get walletPromptFeatureCommunity =>
      'Participation and governance records';

  @override
  String get walletPromptMaybeLater => 'Maybe later';

  @override
  String get walletPromptSetUpAction => 'Set up wallet';

  @override
  String get walletHomeArchiveObjectFallbackTitle => 'Digital edition';

  @override
  String get walletHomeCollectibleFallbackTitle => 'Digital edition';

  @override
  String get walletHomeConnectWalletToFetchCollectibles =>
      'Connect your wallet to load digital editions.';

  @override
  String get artworkDraftCoverRequired => 'Cover image is required.';

  @override
  String get artworkDraftCoverUploadFailed => 'Failed to upload cover image.';

  @override
  String get artworkDraftGalleryUploadFailed =>
      'Failed to upload a gallery image. Please try again.';

  @override
  String get artworkDraftTitleDescriptionRequired =>
      'Title and description are required.';

  @override
  String get artworkDraftAttendanceUnavailable =>
      'Attendance badges are currently unavailable.';

  @override
  String get artworkDraftAttendanceIdOrUrlRequired =>
      'Enter an attendance event ID or badge URL.';

  @override
  String get artworkDraftCoordinatesRequired =>
      'Please provide both latitude and longitude (or leave both empty).';

  @override
  String get artworkDraftCoordinatesInvalid =>
      'Location coordinates are invalid.';

  @override
  String get artworkDraftAttendanceImageUploadFailed =>
      'Failed to upload the attendance badge image. Please try again.';

  @override
  String get artworkDraftPublishFailed =>
      'Failed to publish artwork. Please try again.';

  @override
  String get archiveObjectCreatedToast => 'Digital edition created.';

  @override
  String get archiveObjectCreateFailed => 'Failed to create digital edition.';

  @override
  String get archiveObjectCreationPleaseWait => 'This may take a few moments.';

  @override
  String archiveObjectSeriesDefaultDescription(
      Object artworkTitle, Object artistName) {
    return 'Digital editions of $artworkTitle by $artistName';
  }

  @override
  String get archiveObjectSeriesCreateFailed =>
      'Failed to create digital edition series';

  @override
  String get archiveObjectSeriesNotFound => 'Digital edition series not found';

  @override
  String get archiveObjectSeriesSoldOut => 'Series is sold out';

  @override
  String archiveObjectCreatedReason(Object artworkTitle, Object tokenId) {
    return 'Created digital edition of \"$artworkTitle\" (edition #$tokenId)';
  }

  @override
  String get artworkCreatorAttendanceRecordUrlOptionalLabel =>
      'Attendance badge URL';

  @override
  String archiveObjectCreateFailedWithError(Object error) {
    return 'Failed to create digital edition: $error';
  }

  @override
  String archiveObjectCreateError(Object error) {
    return 'Error creating digital edition: $error';
  }

  @override
  String communityAchievementUnlockedToast(
      Object title, Object extra, Object amount, Object currency) {
    return 'Badge unlocked\n$title$extra\n+$amount $currency recognition';
  }

  @override
  String get communityViewAchievementsAction => 'View badges';

  @override
  String get markerBadgePromoted => 'Promoted';

  @override
  String get markerBadgeAttendanceRecord => 'Attendance record';

  @override
  String get markerWorkPainting => 'Painting';

  @override
  String get markerWorkMosaic => 'Mosaic';

  @override
  String get artworkCloseByTitle => 'Close by';

  @override
  String get markerWorkMural => 'Mural';

  @override
  String get markerDescriptionSemanticLabel => 'marker description';

  @override
  String get markerInfoDetailKicker => 'Marker information';

  @override
  String get markerInfoDetailNoDescription =>
      'This marker has no description yet.';

  @override
  String get markerInfoDetailUnlinkedNotice =>
      'The linked entry for this marker is not available, so the details below come from the marker itself.';

  @override
  String markerInfoDetailUnlinkedTypedNotice(String subjectType) {
    return 'The linked $subjectType for this marker is not available, so the details below come from the marker itself.';
  }

  @override
  String get recentActivityRecognitionRecordedTitle => 'Recognition recorded';

  @override
  String get recentActivityArchiveObjectUpdateTitle => 'Digital edition update';

  @override
  String recentActivityRecognitionAmountDescription(Object amount) {
    return '+$amount recognition';
  }

  @override
  String recentActivityKub8AmountDescription(Object amount) {
    return '+$amount KUB8';
  }

  @override
  String recentActivityAchievementKub8Description(Object title, Object amount) {
    return '$title (+$amount KUB8)';
  }

  @override
  String get recentActivityNewRecognitionDescription =>
      'You have new recognition';

  @override
  String recentActivityArchiveObjectStatusDescription(
      Object status, Object title) {
    return 'Digital edition $status for $title';
  }

  @override
  String get recentActivityFallbackArtworkTitle => 'an artwork';

  @override
  String get recentActivityArEventTitle => 'In AR';

  @override
  String recentActivitySavedTitle(Object title) {
    return 'Saved $title';
  }

  @override
  String get recentActivityFallbackItemTitle => 'something';

  @override
  String get recentActivityAchievementUnlockedTitle => 'Badge unlocked';

  @override
  String get recentActivitySystemTitle => 'Notice';

  @override
  String recentActivityLikeCommentDescription(Object name) {
    return '$name liked your comment';
  }

  @override
  String recentActivityLikeArtworkDescription(Object name) {
    return '$name liked your artwork';
  }

  @override
  String recentActivityLikeOtherDescription(Object name) {
    return '$name liked something of yours';
  }

  @override
  String get recentActivityArtworkDiscoveredFallbackDescription =>
      'A new artwork was discovered';

  @override
  String recentActivityArchiveObjectFallbackDescription(Object title) {
    return 'Digital edition update for $title';
  }

  @override
  String get recentActivityArFallbackDescription =>
      'News about an AR experience';

  @override
  String recentActivitySavedDescription(Object name, Object title) {
    return '$name saved $title';
  }

  @override
  String get recentActivityAchievementUnlockedDescription =>
      'You unlocked a new badge';

  @override
  String get recentActivitySystemFallbackDescription => 'No details here';

  @override
  String recentActivityArchiveObjectStartedDescription(Object title) {
    return 'A digital edition is being prepared for $title';
  }

  @override
  String recentActivityArchiveObjectSucceededDescription(Object title) {
    return 'A digital edition is ready for $title';
  }

  @override
  String recentActivityArchiveObjectFailedDescription(Object title) {
    return 'Couldn\'t create a digital edition for $title';
  }

  @override
  String recentActivityArEventDescription(Object title) {
    return 'AR update: $title';
  }

  @override
  String recentActivityAchievementUnlockedWithTitleDescription(Object title) {
    return 'New badge: $title';
  }

  @override
  String get recentActivityAuctionUpdateTitle => 'Auction update';

  @override
  String recentActivityAuctionStartedDescription(Object title) {
    return 'Auction started for “$title”';
  }

  @override
  String recentActivityAuctionBidPlacedDescription(
      Object name, Object amount, Object title) {
    return '$name placed a bid of $amount for “$title”';
  }

  @override
  String recentActivityAuctionOutbidDescription(Object title) {
    return 'You were outbid for “$title”';
  }

  @override
  String recentActivityAuctionWonDescription(Object title) {
    return 'You won the auction for “$title”';
  }

  @override
  String recentActivityAuctionEndedDescription(Object title) {
    return 'Auction ended for “$title”';
  }

  @override
  String get recentActivityCollaborationUpdateTitle => 'Collaboration update';

  @override
  String recentActivityCollaborationInvitedDescription(
      Object name, Object title) {
    return '$name invited you to collaborate on “$title”';
  }

  @override
  String recentActivityCollaborationContributionDescription(
      Object name, Object title) {
    return '$name contributed to “$title”';
  }

  @override
  String recentActivityCollaborationCompletedDescription(Object title) {
    return 'The project “$title” is complete';
  }

  @override
  String get recentActivityCollaborationInviteTitle => 'New invite';

  @override
  String recentActivityCollaborationInviteDescription(
      Object name, Object title) {
    return '$name invited you to help manage “$title”';
  }

  @override
  String get recentActivityChallengeTitle => 'Challenge';

  @override
  String recentActivityChallengeAvailableDescription(Object title) {
    return 'New challenge available: $title';
  }

  @override
  String recentActivityChallengeProgressDescription(
      Object title, Object progress, Object total) {
    return 'Progress on the challenge “$title”: $progress/$total';
  }

  @override
  String recentActivityChallengeCompletedDescription(Object title) {
    return 'Challenge completed: $title';
  }

  @override
  String get recentActivityStakingUpdateTitle => 'Staking update';

  @override
  String recentActivityStakingRewardDescription(Object amount, Object pool) {
    return 'You earned $amount from staking in $pool';
  }

  @override
  String recentActivityStakingUnstakeReadyDescription(Object pool) {
    return 'You can now withdraw your staked tokens from $pool';
  }

  @override
  String recentActivityStakingPoolUpdateDescription(Object pool) {
    return 'Staking pool update: $pool';
  }

  @override
  String get recentActivityAuctionStartedWithoutTitleDescription =>
      'An auction has started.';

  @override
  String recentActivityAuctionBidPlacedWithoutTitleDescription(
      Object name, Object amount) {
    return '$name placed a bid of $amount.';
  }

  @override
  String recentActivityAuctionBidPlacedWithoutAmountDescription(
      Object name, Object title) {
    return '$name placed a new bid for “$title”.';
  }

  @override
  String recentActivityAuctionBidPlacedWithoutDetailsDescription(Object name) {
    return '$name placed a new bid.';
  }

  @override
  String get recentActivityAuctionOutbidWithoutTitleDescription =>
      'You were outbid.';

  @override
  String get recentActivityAuctionWonWithoutTitleDescription =>
      'You won the auction.';

  @override
  String get recentActivityAuctionEndedWithoutTitleDescription =>
      'The auction has ended.';

  @override
  String recentActivityCollaborationInvitedWithoutTitleDescription(
      Object name) {
    return '$name invited you to collaborate.';
  }

  @override
  String recentActivityCollaborationContributionWithoutTitleDescription(
      Object name) {
    return '$name contributed to a project.';
  }

  @override
  String get recentActivityCollaborationCompletedWithoutTitleDescription =>
      'The project is complete.';

  @override
  String get recentActivityChallengeAvailableWithoutTitleDescription =>
      'A new challenge is available.';

  @override
  String recentActivityChallengeProgressWithoutTitleDescription(
      Object progress, Object total) {
    return 'Challenge progress: $progress/$total.';
  }

  @override
  String get recentActivityChallengeProgressWithoutCountsDescription =>
      'There’s an update on your challenge progress.';

  @override
  String get recentActivityChallengeCompletedWithoutTitleDescription =>
      'Challenge complete.';

  @override
  String recentActivityStakingRewardWithoutPoolDescription(Object amount) {
    return 'You earned $amount from staking.';
  }

  @override
  String recentActivityStakingRewardWithoutAmountDescription(Object pool) {
    return 'You earned a staking reward in “$pool”.';
  }

  @override
  String get recentActivityStakingRewardWithoutDetailsDescription =>
      'You earned a staking reward.';

  @override
  String get recentActivityStakingUnstakeReadyWithoutPoolDescription =>
      'You can now withdraw your staked tokens.';

  @override
  String get recentActivityStakingPoolUpdateWithoutNameDescription =>
      'There’s an update about a staking pool.';

  @override
  String get notificationSomeoneFallback => 'Someone';

  @override
  String get notificationAchievementFallback => 'Badge';

  @override
  String get notificationCommunityLikeTitle => 'New like';

  @override
  String notificationCommunityLikeBody(Object name) {
    return '$name liked your post';
  }

  @override
  String get notificationCommunityCommentTitle => 'New comment';

  @override
  String notificationCommunityCommentBody(Object name) {
    return '$name commented on your post';
  }

  @override
  String notificationCommunityCommentWithTextBody(Object name, Object comment) {
    return '$name: $comment';
  }

  @override
  String notificationCommunityLikeWithPostTextBody(
      Object name, Object excerpt) {
    return '$name liked your post: $excerpt';
  }

  @override
  String notificationCommunityShareWithPostTextBody(
      Object name, Object excerpt) {
    return '$name shared your post: $excerpt';
  }

  @override
  String notificationCommunityRepostWithPostTextBody(
      Object name, Object excerpt) {
    return '$name reposted your post: $excerpt';
  }

  @override
  String notificationCommunityMentionWithPostTextBody(
      Object name, Object excerpt) {
    return '$name mentioned you in a post: $excerpt';
  }

  @override
  String get notificationCommunityShareTitle => 'Post shared';

  @override
  String notificationCommunityShareBody(Object name) {
    return '$name shared your post';
  }

  @override
  String get notificationCommunityRepostTitle => 'New repost';

  @override
  String notificationCommunityRepostBody(Object name) {
    return '$name reposted your post';
  }

  @override
  String get notificationCommunityMentionTitle => 'You were mentioned';

  @override
  String notificationCommunityMentionBody(Object name) {
    return '$name mentioned you in a post';
  }

  @override
  String get notificationCommunityActivityTitle => 'New activity';

  @override
  String notificationCommunityActivityBody(Object name) {
    return '$name interacted with your post';
  }

  @override
  String get notificationFollowerTitle => 'New follower';

  @override
  String notificationFollowerBody(Object name) {
    return '$name started following you';
  }

  @override
  String get notificationRecognitionRecordedTitle => 'Recognition recorded';

  @override
  String get notificationArtworkDiscoveredTitle => 'Artwork discovered';

  @override
  String notificationArtworkDiscoveredBody(Object title, Object artist) {
    return 'Discovered “$title” by $artist';
  }

  @override
  String notificationArtworkDiscoveredTitleOnlyBody(Object title) {
    return 'Discovered “$title”';
  }

  @override
  String get pushArchiveObjectCreatingTitle => 'Creating digital edition…';

  @override
  String pushArchiveObjectCreatingBody(Object artworkTitle) {
    return 'Creating a digital edition of \"$artworkTitle\"';
  }

  @override
  String get pushArchiveObjectCreatedTitle => 'Digital edition created';

  @override
  String pushArchiveObjectCreatedBody(Object artworkTitle) {
    return 'A digital edition of \"$artworkTitle\" is ready';
  }

  @override
  String get pushArchiveObjectCreationFailedTitle => 'Creation failed';

  @override
  String pushArchiveObjectCreationFailedBody(Object artworkTitle) {
    return 'Could not create a digital edition of \"$artworkTitle\". Please try again.';
  }

  @override
  String get pushArchiveObjectCreationChannelName => 'Digital edition creation';

  @override
  String get pushArchiveObjectCreationChannelDescription =>
      'Notifications for digital edition creation';

  @override
  String get pushRecognitionChannelName => 'Recognition';

  @override
  String get pushRecognitionChannelDescription =>
      'Notifications for contribution recognition';

  @override
  String get analyticsMetricArchiveObjectsCreatedLabel =>
      'Digital editions created';

  @override
  String get analyticsMetricArchiveObjectsCreatedDescription =>
      'Digital editions connected to artworks.';

  @override
  String get analyticsMetricKub8RecognitionLabel => 'KUB8 from badges';

  @override
  String get analyticsMetricKub8RecognitionDescription =>
      'Sum of the KUB8 rewards defined on badges this profile has unlocked. Not income or sales.';

  @override
  String get analyticsPresetArtistSubtitle =>
      'Artwork reach, community response, AR activity, and recognition.';

  @override
  String get analyticsPresetInstitutionSubtitle =>
      'Visitor reach, hosted programs, exhibitions, and recognition.';

  @override
  String get analyticsExportNoDataToast =>
      'No analytics data available to export.';

  @override
  String get analyticsExportFailedToast => 'Unable to export analytics.';

  @override
  String collectiblesLoadFailed(Object error) {
    return 'Failed to load digital editions: $error';
  }

  @override
  String get collectiblesItemNotFound => 'Digital edition not found';

  @override
  String get collectiblesInvalidListingPrice => 'Invalid listing price';

  @override
  String get collectiblesArtworkProviderUnavailable =>
      'Artwork provider is unavailable';

  @override
  String get collectiblesListingUpdateFailed =>
      'Failed to update listing on canonical artwork record';

  @override
  String collectiblesListFailed(Object error) {
    return 'Failed to list digital edition: $error';
  }

  @override
  String collectiblesRemoveListingFailed(Object error) {
    return 'Failed to remove digital edition from sale: $error';
  }

  @override
  String get collectiblesMockDataDisabled =>
      'Mock digital edition data is disabled in canonical mode. Use indexed artwork mint records.';

  @override
  String get appTitle => 'art.kubus';

  @override
  String get appExitConfirmBackHint =>
      'Swipe or press back again to exit the app.';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSignIn => 'Sign in';

  @override
  String get commonReconnect => 'Reconnect';

  @override
  String get commonClear => 'Clear';

  @override
  String get commonClose => 'Close';

  @override
  String get introOfferTitle => 'Finish your profile?';

  @override
  String get introOfferBody =>
      'A few short steps are left. You can also do them later, on your profile.';

  @override
  String get commonContinue => 'Continue';

  @override
  String get noticeToneSuccess => 'Done';

  @override
  String get noticeToneWarning => 'Warning';

  @override
  String get noticeToneError => 'Error';

  @override
  String get goneTitle => 'Oops';

  @override
  String get commonOpenMap => 'Open the map';

  @override
  String get modeUnavailableBody => 'This isn\'t available right now.';

  @override
  String get modeUnavailableSnapshotBody =>
      'This isn\'t available while you are seeing a saved public copy.';

  @override
  String get stateReadFailedTitle => 'This did not load.';

  @override
  String get activationGateSaveArtworkTitle =>
      'Save this artwork to your collection';

  @override
  String get activationGateSaveEventTitle =>
      'Save this event to your collection';

  @override
  String get activationGateSaveInstitutionTitle =>
      'Save this institution to your collection';

  @override
  String get activationGateSaveExhibitionTitle =>
      'Add this place to your collection';

  @override
  String get activationGateSaveCollectionTitle =>
      'Save this collection for later';

  @override
  String get activationGateSavePostTitle => 'Save this post to your collection';

  @override
  String get activationGateLikeArtworkTitle => 'Like this artwork';

  @override
  String get activationGateLikePostTitle => 'Like this post';

  @override
  String get activationGateFollowTitle => 'Follow this artist';

  @override
  String get activationGateFollowVenueTitle =>
      'See this venue’s events in Following';

  @override
  String get activationGateCommentTitle => 'Join this discussion';

  @override
  String get activationGateContributeTitle =>
      'Contribute to the public art map';

  @override
  String get activationGateAddMarkerTitle => 'Add a place to the map';

  @override
  String get activationGateClaimMarkerTitle => 'Claim this place';

  @override
  String get activationGateClaimInstitutionTitle => 'Claim this institution';

  @override
  String activationGateGenericTitle(String action) {
    return 'Create a free account to $action';
  }

  @override
  String get activationGateBody =>
      'Create a free account to save artworks, follow artists and return to places you want to visit.';

  @override
  String get activationGateKeepBrowsingHint =>
      'The public map stays open. An account only adds your own collection.';

  @override
  String get activationGateContinueWithGoogle => 'Continue with Google';

  @override
  String get activationGateContinueWithEmail => 'Continue with email';

  @override
  String get activationGateNotNow => 'Not now';

  @override
  String get activationGateHaveAccount => 'Already have an account? Sign in';

  @override
  String get activationConfirmHeading => 'You\'re all set';

  @override
  String get activationConfirmSaveArtwork => 'Save this artwork?';

  @override
  String get activationConfirmSaveEvent => 'Save this event?';

  @override
  String get activationConfirmSaveInstitution => 'Save this institution?';

  @override
  String get activationConfirmSaveExhibition => 'Save this place?';

  @override
  String get activationConfirmSaveCollection => 'Save this collection?';

  @override
  String get activationConfirmSavePost => 'Save this post?';

  @override
  String get activationConfirmLikeArtwork => 'Like this artwork?';

  @override
  String get activationConfirmLikePost => 'Like this post?';

  @override
  String get activationConfirmFollow => 'Follow this artist?';

  @override
  String get activationConfirmComment => 'Write your comment?';

  @override
  String get activationConfirmClaimInstitution =>
      'Open the institution claim form?';

  @override
  String get activationConfirmClaimMarker => 'Open the marker claim form?';

  @override
  String get activationConfirmAddMarker =>
      'Open the marker form at this place?';

  @override
  String get activationConfirmSupportRequest =>
      'Continue your support request?';

  @override
  String get activationConfirmSupportBug => 'Continue your bug report?';

  @override
  String get activationConfirmSupportReply => 'Continue your reply?';

  @override
  String get activationConfirmContribute => 'Continue your contribution?';

  @override
  String get activationConfirmLikeCta => 'Like';

  @override
  String get activationConfirmContinueCta => 'Continue';

  @override
  String get activationActionSavedToast => 'Saved to your collection';

  @override
  String get activationActionLikedToast => 'Liked';

  @override
  String get activationActionFollowedToast => 'Following';

  @override
  String get activationActionTargetUnavailableToast =>
      'This is no longer available. It may have been removed or made private.';

  @override
  String get entityUnavailableBody =>
      'This could not be loaded right now. Check your connection and try again.';

  @override
  String get activationActionUnauthorizedToast =>
      'You don\'t have permission to do that.';

  @override
  String get activationActionFailedToast =>
      'That didn\'t work. Please try again.';

  @override
  String get activationPromptTitle => 'Build your own art map';

  @override
  String get activationPromptBody =>
      'Save artworks, follow local artists and return to places you want to visit.';

  @override
  String get activationPromptCta => 'Create a free account';

  @override
  String get activationPromptDismiss => 'Dismiss';

  @override
  String get commonOr => 'or';

  @override
  String get commonSkip => 'Skip';

  @override
  String get commonSkipForNow => 'Skip for now';

  @override
  String get commonBack => 'Back';

  @override
  String get commonNext => 'Next';

  @override
  String get commonSave => 'Save';

  @override
  String get eventAddToCalendar => 'Add to calendar';

  @override
  String get commonSavedToast => 'Saved';

  @override
  String get institutionSaveActionTooltip => 'Save institution';

  @override
  String get institutionRemoveSavedActionTooltip =>
      'Remove institution from saved items';

  @override
  String get supportTicketSubmittedToast => 'Support request sent.';

  @override
  String get supportTicketReceiptEmailToast =>
      'Support request sent. We\'ll email a receipt to the address you provided.';

  @override
  String get commonActionFailedToast =>
      'Something went wrong. Please try again.';

  @override
  String get commonNetworkErrorToast => 'Network error. Please try again.';

  @override
  String get commonTitle => 'Title';

  @override
  String get commonDescription => 'Description';

  @override
  String get commonPrice => 'Price';

  @override
  String get commonForSale => 'For sale';

  @override
  String get commonCopy => 'Copy';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonDone => 'Done';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonMore => 'More';

  @override
  String get commonEditedTag => '(edited)';

  @override
  String get commonLink => 'Link';

  @override
  String get commonPublish => 'Publish';

  @override
  String get commonUnpublish => 'Unpublish';

  @override
  String get commonDraft => 'Draft';

  @override
  String get commonPublished => 'Published';

  @override
  String get commonStatus => 'Status';

  @override
  String get commonRename => 'Rename';

  @override
  String get commonCreate => 'Create';

  @override
  String get commonGotIt => 'Got it';

  @override
  String get commonInstall => 'Install';

  @override
  String get commonNavigate => 'Navigate';

  @override
  String get commonFree => 'Free';

  @override
  String get commonOpenOnMap => 'Open on map';

  @override
  String get commonReplace => 'Replace';

  @override
  String get commonSearch => 'Search';

  @override
  String get commonNotifications => 'Notifications';

  @override
  String get desktopNavCollabInvitesTooltip => 'Collaboration invites';

  @override
  String get commonLabLabel => 'Lab';

  @override
  String get commonShare => 'Share';

  @override
  String get shareOptionCreatePost => 'Create community post';

  @override
  String get shareOptionSendMessage => 'Send in message';

  @override
  String get shareOptionShareExternal => 'Share outside app';

  @override
  String get shareLinkCopiedToast => 'Link copied to clipboard';

  @override
  String get shareMessageTitle => 'Send in message';

  @override
  String get shareMessageSearchHint => 'Search profiles';

  @override
  String get shareMessageNoteHint => 'Add a message (optional)';

  @override
  String get shareDmDefaultMessage => 'Check this out on art.kubus';

  @override
  String shareMessageSentToast(String recipient) {
    return 'Sent to $recipient';
  }

  @override
  String get shareMessageFailedToast => 'Failed to send message.';

  @override
  String get commonFeed => 'Feed';

  @override
  String get communityFeedComposerEntry => 'Share what you found';

  @override
  String get communityForYouTab => 'For you';

  @override
  String get communityPostPinnedNote => 'Pinned';

  @override
  String communityPostPinnedOnSurface(Object surface) {
    return 'Pinned: $surface';
  }

  @override
  String get communityPostPromotedNote => 'Promoted';

  @override
  String get communityOpenEventAction => 'Open event';

  @override
  String communityPostContextPlace(Object place) {
    return 'at $place';
  }

  @override
  String communityPostContextPlaceLabel(Object place) {
    return 'Place: $place';
  }

  @override
  String get communityPostCategoryArtDrop => 'Art';

  @override
  String get communityPostCategoryArDrop => 'AR artwork';

  @override
  String get communityPostCategoryAnnouncement => 'Announcement';

  @override
  String get communityPostCategorySuggestion => 'Suggestion';

  @override
  String get communityPostCategoryPoll => 'Poll';

  @override
  String get commonGroup => 'Group';

  @override
  String get commonImage => 'Image';

  @override
  String get commonCoverImage => 'Cover image';

  @override
  String get commonChangeCover => 'Change cover';

  @override
  String get commonVideo => 'Video';

  @override
  String get commonMembers => 'Members';

  @override
  String get commonAdd => 'Add';

  @override
  String get commonUpload => 'Upload';

  @override
  String get uploadCompressionProcessing => 'Preparing media…';

  @override
  String get uploadCompressionImageProcessing => 'Optimizing image…';

  @override
  String get uploadCompressionVideoProcessing => 'Optimizing video…';

  @override
  String get uploadCompressionModelProcessing => 'Optimizing 3D asset…';

  @override
  String get uploadCompressionDone => 'Media ready';

  @override
  String get uploadCompressionSkipped => 'Using original file';

  @override
  String get commonViewInAr => 'View in AR';

  @override
  String get commonViewAll => 'View all';

  @override
  String get commonProceed => 'Proceed';

  @override
  String get commonGetStarted => 'Get started';

  @override
  String get commonCreateAccount => 'Create an account';

  @override
  String get commonDiscoverArt => 'Discover art';

  @override
  String get commonWorking => 'Working…';

  @override
  String get commentHistoryTitle => 'Edit history';

  @override
  String get commentHistoryCurrentLabel => 'Current';

  @override
  String get commentHistoryOriginalLabel => 'Original';

  @override
  String get commentEditTitle => 'Edit comment';

  @override
  String get commentUpdatedToast => 'Comment updated';

  @override
  String get commentEditFailedToast =>
      'Failed to update comment. Please try again.';

  @override
  String get commentDeleteConfirmTitle => 'Delete comment?';

  @override
  String get commentDeleteConfirmMessage =>
      'This will delete the comment and all replies.';

  @override
  String get commentDeletedToast => 'Comment deleted';

  @override
  String get commentDeleteFailedToast =>
      'Failed to delete comment. Please try again.';

  @override
  String get commonEmail => 'Email';

  @override
  String get commonPassword => 'Password';

  @override
  String get commonConfirmPassword => 'Confirm password';

  @override
  String get commonUsernameOptional => 'Username (optional)';

  @override
  String get commonUnlock => 'Unlock';

  @override
  String get commonPinLabel => 'PIN';

  @override
  String get personaOnboardingTitle => 'How should kubus guide you?';

  @override
  String get personaOnboardingSubtitle =>
      'Choose what you are here for. This only changes what we highlight, not what you can access.';

  @override
  String get personaOptionLoverTitle => 'Art lover';

  @override
  String get personaOptionLoverSubtitle =>
      'Discover nearby artworks, exhibitions, public works, and community updates.';

  @override
  String get personaOptionCreatorTitle => 'Artist / collective';

  @override
  String get personaOptionCreatorSubtitle =>
      'Share your practice, add context, publish works, and build community.';

  @override
  String get personaOptionInstitutionTitle => 'Institution / gallery';

  @override
  String get personaOptionInstitutionSubtitle =>
      'Connect programmes, exhibitions, artists, and public archive context.';

  @override
  String get exhibitionCreatorAppBarTitle => 'Create exhibition';

  @override
  String get exhibitionCreatorDisabledAppBarTitle => 'Exhibition';

  @override
  String get exhibitionCreatorDisabledMessage =>
      'Exhibitions are currently disabled.';

  @override
  String get exhibitionCreatorBasicsTitle => 'Basics';

  @override
  String get exhibitionCreatorTitleLabel => 'Title';

  @override
  String get exhibitionCreatorTitleValidation => 'Please enter a title.';

  @override
  String get exhibitionCreatorDescriptionLabel => 'About (optional)';

  @override
  String get exhibitionCreatorLocationLabel => 'Place name (optional)';

  @override
  String get exhibitionCreatorWorksStep => 'Works';

  @override
  String get exhibitionCreatorAttendanceBadge => 'Attendance badge';

  @override
  String get exhibitionCreatorAttendanceHint =>
      'Optional. Visitors confirm on site.';

  @override
  String get exhibitionCreatorBasicsHint => 'Title, about, place name';

  @override
  String get exhibitionCreatorWhenHint => 'Opens, closes, program';

  @override
  String get exhibitionCreatorWorksHint => 'Link artworks';

  @override
  String get exhibitionCreatorPublishHint => 'Draft or visible, cover, badge';

  @override
  String get exhibitionCreatorProgramKinds => 'Openings, talks, tours';

  @override
  String exhibitionCreatorStepCount(int current, int total, String step) {
    return '$current of $total · $step';
  }

  @override
  String exhibitionCreatorNextStep(String step) {
    return 'Next: $step';
  }

  @override
  String get exhibitionCreatorScheduleTitle => 'When';

  @override
  String get exhibitionCreatorStartsLabel => 'Opens';

  @override
  String get exhibitionCreatorEndsLabel => 'Closes';

  @override
  String get exhibitionCreatorNotSetLabel => 'Not set';

  @override
  String get exhibitionCreatorPublishTitle => 'Publish';

  @override
  String get exhibitionCreatorPublishVisible => 'Visible to everyone';

  @override
  String get exhibitionCreatorPublishDraft => 'Save as draft';

  @override
  String get exhibitionCreatorCollabHint =>
      'After creating, you can invite collaborators from the exhibition detail screen.';

  @override
  String get exhibitionDetailInvitesTooltip => 'Invites';

  @override
  String get exhibitionDetailRefreshTooltip => 'Refresh';

  @override
  String get exhibitionDetailOverviewTitle => 'Overview';

  @override
  String get exhibitionDetailArtworksTitle => 'Artworks';

  @override
  String get exhibitionDetailArtworksManageHint =>
      'Link artworks so visitors can discover them from this exhibition.';

  @override
  String get exhibitionDetailArtworksViewHint =>
      'Artworks linked to this exhibition will appear here.';

  @override
  String get exhibitionDetailNoArtworksLinkedYet => 'No artworks linked yet.';

  @override
  String get exhibitionDetailNoArtworksAvailableToLinkToast =>
      'No artworks available to link.';

  @override
  String get exhibitionDetailAddArtworksDialogTitle => 'Add artworks';

  @override
  String get exhibitionDetailArtworksLinkedToast =>
      'Artworks linked to exhibition.';

  @override
  String get exhibitionDetailLinkArtworksFailedToast =>
      'Failed to link artworks. Please try again.';

  @override
  String get exhibitionDetailDeleteDialogTitle => 'Delete exhibition?';

  @override
  String exhibitionDetailDeleteDialogContent(Object title) {
    return 'Exhibition \"$title\" will be deleted. This action cannot be undone.';
  }

  @override
  String get exhibitionDetailDeletedToast => 'Exhibition deleted.';

  @override
  String exhibitionDetailStatusRowLabel(Object status) {
    return 'Status: $status';
  }

  @override
  String get exhibitionDetailBadgeTitle => 'Badge';

  @override
  String get exhibitionDetailBadgeClaimed => 'Claimed';

  @override
  String get exhibitionDetailBadgeNotClaimed => 'Not recorded';

  @override
  String get exhibitionCreatorEndDateAfterStartError =>
      'End date must be after start date.';

  @override
  String get exhibitionCreatorCreateFailed => 'Failed to create exhibition.';

  @override
  String get exhibitionCreatorCreateFailedWithError =>
      'Failed to create exhibition. Please try again.';

  @override
  String get exhibitionCreatorSavedInfoBox =>
      'Exhibition saved. Collaboration is available from the sidebar, and you can keep refining the details below.';

  @override
  String get exhibitionCreatorShellDraftSubtitle =>
      'Curate the exhibition, then save it to unlock collaboration.';

  @override
  String get exhibitionCreatorShellSavedSubtitle =>
      'Exhibition saved. Keep refining or open the detail view from the sidebar.';

  @override
  String get exhibitionCreatorReadyBasicsLabel => 'Basics complete';

  @override
  String get exhibitionCreatorReadyBasicsDescription =>
      'Title, description, and location are filled in.';

  @override
  String get exhibitionCreatorReadyDatesLabel => 'Date range set';

  @override
  String get exhibitionCreatorReadyDatesComplete =>
      'The exhibition has a start and end date.';

  @override
  String get exhibitionCreatorReadyDatesPending =>
      'Set both dates before saving.';

  @override
  String get exhibitionCreatorReadyCoverLabel => 'Cover image added';

  @override
  String get exhibitionCreatorReadyCoverComplete => 'Cover image is ready.';

  @override
  String get exhibitionCreatorReadyCoverPending =>
      'Optional, but it improves the showcase.';

  @override
  String get exhibitionCreatorReadyVisibilityLabel => 'Visibility chosen';

  @override
  String get exhibitionCreatorReadyVisibilityPublic =>
      'Public exhibition will be discoverable.';

  @override
  String get exhibitionCreatorReadyVisibilityPrivate =>
      'Private exhibitions stay restricted.';

  @override
  String get exhibitionCreatorStatusDraftSubtitle => 'Draft in progress';

  @override
  String get exhibitionCreatorStatusSavedSubtitle => 'Saved exhibition';

  @override
  String get exhibitionCreatorSummaryIdLabel => 'Exhibition ID';

  @override
  String get exhibitionCreatorSummaryNotCreatedYet => 'Not created yet';

  @override
  String get exhibitionCreatorSummaryScheduleLabel => 'Schedule';

  @override
  String get exhibitionCreatorSummaryScheduleReady => 'Ready';

  @override
  String get exhibitionCreatorSummaryScheduleIncomplete => 'Incomplete';

  @override
  String get exhibitionCreatorSummaryVisibilityLabel => 'Visibility';

  @override
  String get exhibitionCreatorReadinessTitle => 'Readiness';

  @override
  String get exhibitionCreatorReadinessSubtitle =>
      'A quick sanity check before saving.';

  @override
  String get exhibitionCreatorQuickActionsTitle => 'Quick actions';

  @override
  String get exhibitionCreatorQuickActionsSubtitle =>
      'Stay inside the creator while you work.';

  @override
  String get exhibitionCreatorQuickActionSave => 'Save exhibition';

  @override
  String get exhibitionCreatorQuickActionUpdate => 'Update exhibition';

  @override
  String get exhibitionCreatorQuickActionOpen => 'Open exhibition';

  @override
  String get exhibitionCreatorCollaborationTitle => 'Collaboration';

  @override
  String get exhibitionCreatorCollaborationReadySubtitle =>
      'Invite co-curators without leaving the workspace.';

  @override
  String get exhibitionCreatorCollaborationLockedSubtitle =>
      'Save once to unlock collaboration.';

  @override
  String get exhibitionCreatorCollaborationLockedMessage =>
      'Once saved, collaborators can be invited here so curation stays in context.';

  @override
  String get lockAppLockedTitle => 'App locked';

  @override
  String get lockAppLockedDescription => 'Confirm it\'s you to continue.';

  @override
  String get lockBiometricUnlockReason => 'Use biometrics to unlock the app.';

  @override
  String get lockEnterPinTitle => 'Enter PIN to unlock';

  @override
  String get lockAppUnlockedToast => 'App unlocked';

  @override
  String get lockAuthenticationFailedToast => 'Authentication failed';

  @override
  String get authSignInTitle => 'Sign in to art.kubus';

  @override
  String get authSignInToContinue => 'Sign in to continue.';

  @override
  String get artworkCreatorDraftOnlyUntilApproval =>
      'Draft mode stays on until your account is approved.';

  @override
  String get authSignInSubtitle =>
      'Start with art discovery, artists, institutions and community. Add a wallet later for digital editions or governance.';

  @override
  String get authStoreSubtitle =>
      'Use email or Google to continue. Explore art, places, and community after you sign in.';

  @override
  String get authStoreMethodsHighlight => 'Email or Google';

  @override
  String get authStoreRegisterSubtitle =>
      'Create a profile with email or Google. Your profile brings activity and saved places together.';

  @override
  String get authRegisterTitle => 'Create your account';

  @override
  String get authRegisterSubtitle =>
      'Create a profile first. Discovery, community, and local art access work without a wallet.';

  @override
  String get authHighlightSignInMethods => 'Email, Google, or wallet sign-in';

  @override
  String get authHighlightNoFees => 'No fee is required to sign in';

  @override
  String get authHighlightControl =>
      'Explore art and community without a wallet';

  @override
  String get authStoreMethods => 'Sign in with email or Google';

  @override
  String get authStoreRegistration => 'Create an account with email or Google';

  @override
  String get authRegistrationFree => 'Creating an account is free';

  @override
  String get authStoreDiscovery =>
      'Discover local art, artists and institutions.';

  @override
  String get authStoreCommunity => 'Take part in the community';

  @override
  String get settingsStoreSecurityNote =>
      'Critical account security emails are always enabled.';

  @override
  String get settingsStoreEssentialNote =>
      'These emails protect your account and confirm your actions. You cannot turn them off.';

  @override
  String get authHighlightOnboardingOptions =>
      'Choose email, Google, or a wallet';

  @override
  String get authHighlightKeysLocal => 'Private keys stay with you';

  @override
  String get authHighlightOptionalWeb3 =>
      'Wallet, editions, and governance when needed';

  @override
  String get authSignedInProfileRefreshSoon =>
      'Signed in. Your profile will refresh shortly.';

  @override
  String get postAuthPreparingSession => 'Preparing session';

  @override
  String get postAuthSecuringWallet => 'Securing wallet';

  @override
  String get postAuthSecuringAccount => 'Securing account';

  @override
  String get postAuthLoadingProfile => 'Loading profile';

  @override
  String get postAuthSyncingSavedItems => 'Syncing saved items';

  @override
  String get postAuthCheckingOnboarding => 'Checking onboarding';

  @override
  String get postAuthOpeningWorkspace => 'Opening workspace';

  @override
  String get postAuthPreparingSessionBody =>
      'Finalizing your sign-in and preparing the workspace.';

  @override
  String get postAuthSecuringWalletBody =>
      'Verifying wallet access and device security.';

  @override
  String get postAuthSecuringAccountBody =>
      'Checking your session and account access.';

  @override
  String get postAuthLoadingProfileBody =>
      'Loading your account profile and preferences.';

  @override
  String get postAuthSyncingSavedItemsBody =>
      'Refreshing bookmarks and saved state from the backend.';

  @override
  String get postAuthCheckingOnboardingBody =>
      'Checking whether anything still needs your attention.';

  @override
  String get postAuthOpeningWorkspaceBody => 'Bringing your workspace online.';

  @override
  String get postAuthFailedTitle => 'We couldn\'t finish signing you in.';

  @override
  String get postAuthFailedBody =>
      'Something interrupted the post-auth flow. You can retry or return to sign-in.';

  @override
  String get postAuthRetry => 'Retry';

  @override
  String get postAuthBackToSignIn => 'Back to sign-in';

  @override
  String get authReauthDialogTitle => 'Sign in again';

  @override
  String get authReauthDialogMessage =>
      'Your session has expired. Sign in again to continue.';

  @override
  String get authAccountSuspendedTitle => 'Account suspended';

  @override
  String get authAccountSuspendedMessage =>
      'Access to this account has been suspended, so you have been signed out. Your wallet on this device is not affected. If you think this is a mistake, contact support.';

  @override
  String get authAccountCreatedProfileLoading =>
      'Account created. Loading your profile in the background.';

  @override
  String get authEmailSignInDisabled => 'Email sign-in is disabled.';

  @override
  String get authEmailRegistrationDisabled => 'Email registration is disabled.';

  @override
  String get authGoogleSignInDisabled => 'Google sign-in is disabled.';

  @override
  String get authGoogleUnavailableError =>
      'Google sign-in was cancelled or is unavailable right now.';

  @override
  String get authGoogleConnectingLabel => 'Connecting…';

  @override
  String get authContinueWithGoogleLabel => 'Continue with Google';

  @override
  String get authWalletConnectionDisabled =>
      'Wallet connection is disabled right now.';

  @override
  String get authEnterValidEmailPassword =>
      'Enter a valid email and an 8+ character password.';

  @override
  String get authEnterValidEmailInline => 'Enter a valid email address.';

  @override
  String get authPasswordPolicyError =>
      'Password must be at least 8 characters and include a letter and a number.';

  @override
  String get authPasswordMismatchInline => 'Passwords do not match.';

  @override
  String get authAccountAlreadyExistsToast =>
      'An account with this email already exists. Sign in instead.';

  @override
  String get authSignInLead =>
      'Save places, follow artists, and carry on from any device.';

  @override
  String get authEmailSignInMismatch =>
      'That email and password do not match. Try again, or reset the password.';

  @override
  String get authEmailSignInMismatchWithGoogle =>
      'That email and password do not match. Try again, or reset the password. If you joined with Google, use that button instead.';

  @override
  String get authEmailSignInMismatchWithWalletOnly =>
      'That email and password do not match. Try again, or reset the password. If you joined with a wallet, use that button instead.';

  @override
  String get authEmailSignInMismatchWithWallet =>
      'That email and password do not match. Try again, or reset the password. If you joined with Google or a wallet, use that button instead.';

  @override
  String get postAuthNotYet => 'Not yet';

  @override
  String get authVerifyLinkDeadLead =>
      'This link no longer works. Already confirmed? Sign in. If not, we can send you a new one.';

  @override
  String get postAuthTitle => 'One moment';

  @override
  String get postAuthStepSignIn => 'Signing you in.';

  @override
  String get postAuthStepProfile => 'Getting your profile.';

  @override
  String get postAuthStepSaved => 'Bringing your saved places.';

  @override
  String get postAuthStepNearly => 'Nearly done.';

  @override
  String get authTitleRegister => 'New account';

  @override
  String get authTitleVerify => 'Almost there';

  @override
  String get authTitleNewPassword => 'New password';

  @override
  String get authTitleDone => 'Done';

  @override
  String get authRegisterLead =>
      'Make a profile to save places and follow artists.';

  @override
  String authVerifyEmailSentTo(Object email) {
    return 'We sent a link to $email. Open it to finish.';
  }

  @override
  String get authVerifyEmailOtherAccountBody =>
      'Your email is confirmed. Sign in to use that account.';

  @override
  String get authVerifyLinkOpened => 'I opened the link';

  @override
  String get authSecureAccountChecking => 'Checking your account.';

  @override
  String get authSendAgain => 'Send again';

  @override
  String get authSentAgain => 'Requested again.';

  @override
  String authSendAgainInMinutes(int minutes) {
    return 'Too many requests. Try again in about $minutes min.';
  }

  @override
  String get authEmailSignInFailed => 'Email sign-in failed. Please try again.';

  @override
  String get authTwoStepNeedsUpdate =>
      'This account uses two-step sign-in. Update the app to sign in.';

  @override
  String get authWalletSignInFailed =>
      'Wallet sign-in failed. Please try again.';

  @override
  String get authRegistrationFailed => 'Registration failed. Please try again.';

  @override
  String get authSecureAccountAddRefusedInline =>
      'We could not add that email and password. Check the email, or try a different one.';

  @override
  String get authVerifyEmailRegistrationToast =>
      'Registration successful. Check your email to verify your account.';

  @override
  String get authEmailNotVerifiedToast =>
      'Email not verified. Check your inbox to continue.';

  @override
  String get authEmailNotVerifiedBadge => 'Email not verified';

  @override
  String get authForgotPasswordLink => 'Forgot password?';

  @override
  String get authVerifyEmailTitle => 'Verify your email';

  @override
  String get authVerifyEmailSubtitle =>
      'We sent a verification link. Tap it to finish setting up your account.';

  @override
  String get authVerifyEmailHighlightInbox =>
      'Open your email app and find our message';

  @override
  String get authVerifyEmailHighlightSpam =>
      'Check spam or junk if you don\'t see it.';

  @override
  String get authVerifyEmailHighlightSecure => 'Links expire for security.';

  @override
  String get authVerifyEmailStatusVerifying => 'Verifying…';

  @override
  String get authVerifyEmailStatusVerified => 'Email verified';

  @override
  String get authVerifyEmailStatusPending => 'Waiting for verification';

  @override
  String get authVerifyEmailNotConfirmedYet =>
      'Not confirmed yet. Open the link in the mail, then try again.';

  @override
  String get authVerifyEmailNotSent => 'The mail was not sent. Try again.';

  @override
  String get authVerifyEmailResendButton => 'Resend verification email';

  @override
  String get authVerifyEmailEnterEmailInline =>
      'Enter your email to resend verification.';

  @override
  String get authVerifyEmailResendToast =>
      'If an account exists for this email, a verification email will be sent shortly.';

  @override
  String get authVerifyEmailResendFailedInline =>
      'Could not resend verification email. Please try again.';

  @override
  String get authVerifyEmailFailedInline =>
      'We couldn\'t check just now. Please try again.';

  @override
  String get authVerifyEmailSuccessToast =>
      'Email verified. You can now sign in.';

  @override
  String get authVerifyEmailSignInHint =>
      'After verifying, return here to sign in.';

  @override
  String get authForgotPasswordTitle => 'Reset your password';

  @override
  String get authForgotPasswordSubtitle =>
      'Enter your email and we\'ll send a reset link.';

  @override
  String get authForgotPasswordHighlightOne =>
      'For safety we do not say whether an account exists.';

  @override
  String get authForgotPasswordHighlightTwo => 'Reset links expire quickly.';

  @override
  String get authForgotPasswordEnterEmailInline => 'Enter your email.';

  @override
  String get authForgotPasswordSendButton => 'Send reset link';

  @override
  String get authForgotPasswordSentToast =>
      'If an account exists for this email, a reset link will be sent shortly.';

  @override
  String get authForgotPasswordFailedInline =>
      'Could not request a reset link. Please try again.';

  @override
  String get authResetPasswordTitle => 'Choose a new password';

  @override
  String get authResetPasswordSubtitle =>
      'Create a new password for your account.';

  @override
  String get authResetPasswordHighlightOne => 'Use a strong password.';

  @override
  String get authResetPasswordHighlightTwo => 'A reset link works once.';

  @override
  String get authResetPasswordMissingTokenInline =>
      'This reset link is missing a token.';

  @override
  String get authResetPasswordSubmitButton => 'Reset password';

  @override
  String get authResetPasswordSuccessToast =>
      'Password updated. You can now sign in.';

  @override
  String get authResetPasswordFailedInline =>
      'Could not reset your password. The link may be invalid or expired.';

  @override
  String get authResetPasswordTryAgainInline =>
      'We could not reset your password just now. Try again.';

  @override
  String get authGoogleSignInFailed =>
      'Google sign-in failed. Please try again.';

  @override
  String get authSignerProvisioningFailed =>
      'Unable to prepare wallet access on this device.';

  @override
  String authGoogleRateLimitedRetryIn(Object duration) {
    return 'Google sign-in is temporarily rate limited. Retry in ~$duration.';
  }

  @override
  String get authConnectWalletButton => 'Connect wallet';

  @override
  String get authUseWalletInstead => 'Use wallet';

  @override
  String get authSelfCustodyWalletHint =>
      'Already using a self-custody wallet? Connect it to continue with your existing art.kubus identity.';

  @override
  String get authConnectWalletModalTitle => 'Connect wallet';

  @override
  String get authConnectWalletModalDescriptionSignIn =>
      'Approve a signature to use Wallet on this device. Sign-in itself has no fee.';

  @override
  String get authConnectWalletModalDescriptionRegister =>
      'Approve a signature to use Wallet after creating your profile. No fee is required.';

  @override
  String get authWalletOptionWalletConnect => 'WalletConnect';

  @override
  String get authWalletOptionOtherWallets => 'Other wallets';

  @override
  String get authOrLogInWithEmailOrUsername =>
      'Or sign in with your email or username';

  @override
  String get authOrUseEmail => 'Or use email';

  @override
  String get authNeedAccountRegister => 'Need an account? Register';

  @override
  String get authHaveAccountSignIn => 'Have an account? Sign in';

  @override
  String get authSignInWithEmail => 'Sign in with email';

  @override
  String get authContinueWithEmail => 'Continue with email';

  @override
  String get authContinueWithPasskey => 'Continue with passkey';

  @override
  String get authPasskeySignInFailed => 'Passkey sign-in failed';

  @override
  String get accountPasskeySectionTitle => 'Account sign-in passkeys';

  @override
  String get accountPasskeySectionBody =>
      'Sign in without a password using a passkey on this device or browser.';

  @override
  String get accountPasskeyCreateAction => 'Create a passkey';

  @override
  String get accountPasskeyAddedToast => 'Passkey added';

  @override
  String get accountPasskeyRemovedToast => 'Passkey removed';

  @override
  String get accountPasskeyAddFailedToast => 'Could not add passkey';

  @override
  String get accountPasskeyRemoveFailedToast => 'Could not remove passkey';

  @override
  String get accountPasskeyRemoveAction => 'Remove passkey';

  @override
  String get accountPasskeySignInReadyStatus => 'Passkey sign-in ready';

  @override
  String get accountPasskeyNotConfiguredStatus => 'No passkey sign-in yet';

  @override
  String get passkeyProtectionEnableAction => 'Enable passkey protection';

  @override
  String get passkeyProtectionWalletRecoveryReady =>
      'Wallet recovery with passkey ready';

  @override
  String get passkeyProtectionSignInOnlyMessage =>
      'Passkey sign-in ready. Wallet recovery still needs your recovery password or recovery phrase on this device.';

  @override
  String get passkeyProtectionPrfUnsupportedMessage =>
      'This device supports passkey sign-in, but not passkey wallet recovery.';

  @override
  String get passkeyProtectionWalletRecoveryUnavailable =>
      'Passkey wallet recovery is unavailable';

  @override
  String get authShowOtherOptions => 'Show other options';

  @override
  String get authHideOtherOptions => 'Hide other options';

  @override
  String get authOtherOptionsLabel => 'Other ways to continue';

  @override
  String get authRestoreWalletTitle => 'Restore wallet from encrypted backup';

  @override
  String get authRestoreWalletBeforeSignInDescription =>
      'Enter the recovery password to restore wallet access on this device before sign-in completes.';

  @override
  String get authRestoreWalletForAccountDescription =>
      'Enter the recovery password to restore wallet access for this account on this device.';

  @override
  String get authRestoreWalletAction => 'Restore wallet';

  @override
  String get authSecureAccountTitle => 'Secure your account';

  @override
  String get authSecureAccountButton => 'Secure account';

  @override
  String get authSecureAccountAddPasswordTitle => 'Add a password';

  @override
  String get authSecureAccountAddPasswordButton => 'Add password';

  @override
  String get authSecureAccountPasswordAddedToast =>
      'Password added to your account.';

  @override
  String get authSecureAccountVerificationSentTitle =>
      'Verification email sent';

  @override
  String get authSecureAccountVerificationSentSubtitle =>
      'You\'re still signed in. Verify when you can.';

  @override
  String get authSecureAccountSecuredTitle => 'Account secured';

  @override
  String get authSecureAccountSecuredVerifiedSubtitle =>
      'Your email and password are ready for recovery sign-in.';

  @override
  String get authSecureAccountSecuredUnverifiedSubtitle =>
      'Your password is set, now verify your email.';

  @override
  String get authSecureAccountFormAddPasswordSubtitle =>
      'Your email is already connected. Add a password so you can get in without Google too.';

  @override
  String get authSecureAccountFormDefaultSubtitle =>
      'Add email and password so you can recover this account if you lose your device. You can verify email later.';

  @override
  String get authSecureAccountPromptAddPasswordBody =>
      'Your Google account is ready. Add a password now so you can recover this account even without Google.';

  @override
  String get authSecureAccountBannerAddPasswordSubtitle =>
      'Your email is already attached. Add a password for recovery.';

  @override
  String get authSecureAccountSettingsAddPasswordSubtitle =>
      'Add a password for recovery';

  @override
  String get authSecureAccountSettingsAddEmailPasswordSubtitle =>
      'Add email and password for recovery';

  @override
  String get commonEnable => 'Enable';

  @override
  String get commonFollow => 'Follow';

  @override
  String get commonFollowing => 'Following';

  @override
  String get onboardingFlowVerifyLastBody =>
      'Check your inbox and verify your email to finish creating your account.';

  @override
  String get onboardingStepWalletSetupTitle => 'Set up your wallet';

  @override
  String get onboardingStepWalletSecurityTitle => 'Secure your wallet';

  @override
  String get onboardingFlowWalletBackupIntroRecoveryPhraseLabel =>
      'Recovery phrase';

  @override
  String get onboardingFlowWalletBackupIntroRecoveryPhraseBody =>
      'Copy the recovery phrase and store it safely offline. It is the only way to restore this wallet if you lose the device.';

  @override
  String get onboardingFlowWalletBackupIntroEncryptedBackupLabel =>
      'Encrypted server backup';

  @override
  String get onboardingFlowWalletBackupIntroEncryptedBackupBody =>
      'Create an encrypted server backup as a second recovery path, then store the recovery password separately and just as carefully.';

  @override
  String get onboardingFlowWalletBackupIntroPasskeyLabel =>
      'Passkey protection';

  @override
  String get onboardingFlowWalletBackupIntroPasskeyBody =>
      'On supported browsers, add a passkey after creating the encrypted backup for stronger protection.';

  @override
  String get onboardingFlowWalletBackupNoWallet =>
      'No wallet is available for backup yet.';

  @override
  String get onboardingFlowRoleSaving => 'Saving your role...';

  @override
  String get onboardingFlowRoleSaveFailed =>
      'We could not save your role. Please try again.';

  @override
  String get onboardingFlowPermissionLocation => 'Location';

  @override
  String get onboardingFlowPermissionNotifications => 'Notifications';

  @override
  String get pendingActionSaveFailed =>
      'We couldn\'t save this item. Try again.';

  @override
  String get pendingActionLikeFailed =>
      'We couldn\'t update this like. Try again.';

  @override
  String get pendingActionFollowFailed =>
      'We couldn\'t update this follow. Try again.';

  @override
  String get pendingActionCommentFailed =>
      'We couldn\'t send the comment. Try again.';

  @override
  String get pendingActionClaimInstitutionFailed =>
      'We couldn\'t reopen the institution claim form. Try again.';

  @override
  String get pendingActionClaimMarkerFailed =>
      'We couldn\'t reopen the marker claim form. Try again.';

  @override
  String get pendingActionAddMarkerFailed =>
      'We couldn\'t reopen the marker form. Try again.';

  @override
  String get pendingActionContributeFailed =>
      'We couldn\'t start the contribution. Try again.';

  @override
  String get pendingActionSupportContactFailed =>
      'We couldn\'t send your support message. Try again.';

  @override
  String get pendingActionSupportBugFailed =>
      'We couldn\'t send the report. Try again.';

  @override
  String get pendingActionSupportReplyFailed =>
      'We couldn\'t send your reply. Try again.';

  @override
  String get onboardingFlowVerifyContinue => 'I opened the link';

  @override
  String get onboardingFlowVerifySignInPrompt =>
      'Verified - please enter password to finish signing in';

  @override
  String get onboardingFlowVerifySigningIn => 'Verified - signing you in...';

  @override
  String get onboardingFlowVerifySignedInSuccess =>
      'Verified account signed in successfully.';

  @override
  String get onboardingFlowVerifySessionMismatch =>
      'Sign-in session mismatch. Please sign in with your verified email.';

  @override
  String onboardingFlowVerificationDifferentAccountWarning(Object email) {
    return 'Sign-in used a different account. Use $email to finish verification.';
  }

  @override
  String get onboardingFlowProfileRefreshPending =>
      'Signed in, but profile refresh is still syncing. Please continue.';

  @override
  String get onboardingFlowSignedInFinishing =>
      'Signed in. Finishing onboarding...';

  @override
  String get onboardingFlowVerifyEmailConfirmedHint =>
      'Email confirmed. Continue to finish onboarding.';

  @override
  String get onboardingFlowVerifySignInTitle => 'Sign in to finish';

  @override
  String get onboardingFlowVerifySignInDescription =>
      'Use your verified email and password to finish onboarding.';

  @override
  String get onboardingFlowProfileAvatarPickFailed =>
      'Unable to select avatar right now.';

  @override
  String get onboardingFlowWalletBackupCreateEncryptedTitle =>
      'Create encrypted server backup';

  @override
  String get onboardingFlowWalletBackupCreateEncryptedDescription =>
      'Choose a recovery password and store it separately from your recovery phrase.';

  @override
  String get onboardingFlowWalletBackupCreateEncryptedAction => 'Create backup';

  @override
  String get onboardingFlowWalletBackupEncryptedSaved =>
      'Encrypted server backup saved.';

  @override
  String get onboardingFlowWalletBackupPasskeyDialogTitle => 'Add a passkey';

  @override
  String get onboardingFlowWalletBackupPasskeyDialogLabel => 'Passkey name';

  @override
  String get onboardingFlowWalletBackupPasskeyDialogDescription =>
      'Add a passkey to protect the encrypted server backup on this browser or device.';

  @override
  String get onboardingFlowWalletBackupPasskeyDialogDefaultName =>
      'This device';

  @override
  String get onboardingFlowWalletBackupPasskeyDialogAction => 'Add passkey';

  @override
  String onboardingFlowWalletBackupPasskeyAdded(Object passkeyName) {
    return 'Passkey \"$passkeyName\" added.';
  }

  @override
  String get onboardingFlowDaoReviewCompleteFormError =>
      'Complete the review form before continuing.';

  @override
  String get onboardingWelcomeTitle => 'art.kubus is an open art platform.';

  @override
  String get onboardingWelcomeSubtitle => 'Community-first cultural discovery';

  @override
  String get onboardingWelcomeDescription =>
      'Discover local art, creators, institutions, exhibitions and works in public space. art.kubus combines a community-built art map with public cultural archive infrastructure.';

  @override
  String get onboardingExploreTitle => 'Explore the open art map';

  @override
  String get onboardingExploreSubtitle => 'Discover local and public-space art';

  @override
  String get onboardingExploreDescription =>
      'Use the community-generated cultural map to find artworks, exhibitions, institutions, artists, and public-space stories nearby.';

  @override
  String get onboardingCreateTitle => 'Share art and context';

  @override
  String get onboardingCreateSubtitle => 'Contribute to the cultural archive';

  @override
  String get onboardingCreateDescription =>
      'Publish artworks, document practice, add context, and prepare AR layers when they support the work.';

  @override
  String get onboardingCommunityTitle => 'Join the art community';

  @override
  String get onboardingCommunitySubtitle =>
      'Community, collaboration and governance';

  @override
  String get onboardingCommunityDescription =>
      'Follow artists and institutions, discuss works, collaborate and take part in shaping the platform.';

  @override
  String get onboardingCollectiblesTitle =>
      'Digital editions and attendance records';

  @override
  String get onboardingCollectiblesSubtitle =>
      'Cultural memory, visits and ownership';

  @override
  String get onboardingCollectiblesDescription =>
      'Attendance records can document a visit. Artists can create digital editions connected to an artwork. Discovery and community remain open without a wallet.';

  @override
  String get onboardingGrantPermissions => 'Grant permissions';

  @override
  String get onboardingSkipPermissions => 'Skip permissions';

  @override
  String get permissionsChecking => 'Checking permissions…';

  @override
  String get permissionsSkipAll => 'Skip all';

  @override
  String get permissionsBenefitsTitle => 'What you can do:';

  @override
  String get permissionsPrivacyNote =>
      'Your privacy matters. Permissions are used only for the features you enable, and you can change them anytime.';

  @override
  String get permissionsGrantedLabel => 'Permission granted';

  @override
  String get permissionsGetStarted => 'Get started';

  @override
  String get permissionsNextPermission => 'Next permission';

  @override
  String get permissionsGrantPermission => 'Grant permission';

  @override
  String get permissionsSkipThisPermission => 'Skip this permission';

  @override
  String permissionsPermissionGrantedToast(Object permission) {
    return 'Permission granted: $permission';
  }

  @override
  String get permissionsPermissionRequiredTitle => 'Permission required';

  @override
  String permissionsOpenSettingsDialogContent(Object permission) {
    return 'To enable $permission, open Settings and grant the permission.';
  }

  @override
  String get permissionsOpenSettings => 'Open settings';

  @override
  String get permissionsLocationTitle => 'Find art near you';

  @override
  String get permissionsLocationSubtitle => 'Nearby artworks and places';

  @override
  String get permissionsLocationDescription =>
      'We use your location to show nearby artworks, markers, and exhibitions. You can still browse without it.';

  @override
  String get permissionsLocationBenefit1 => 'Find artworks near you';

  @override
  String get permissionsLocationBenefit2 =>
      'Discover local galleries and exhibitions';

  @override
  String get permissionsLocationBenefit3 => 'Get updates about nearby events';

  @override
  String get permissionsLocationBenefit4 => 'Track your exploration journey';

  @override
  String get permissionsCameraTitle => 'Camera for AR layers';

  @override
  String get permissionsCameraSubtitle => 'AR pilots in development';

  @override
  String get permissionsCameraDescription =>
      'Camera access supports AR layers in development, including previews, placement, and capture when pilots are available.';

  @override
  String get permissionsCameraBenefit1 =>
      'Preview AR layers when pilots are available';

  @override
  String get permissionsCameraBenefit2 => 'Prepare virtual placements';

  @override
  String get permissionsCameraBenefit3 => 'Take photos to share';

  @override
  String get permissionsCameraBenefit4 => 'Scan QR codes to unlock content';

  @override
  String get permissionsNotificationsTitle => 'Notifications';

  @override
  String get permissionsNotificationsSubtitle => 'Stay connected';

  @override
  String get permissionsNotificationsDescription =>
      'Get updates about new artworks, exhibitions, events, community activity and participation records.';

  @override
  String get permissionsNotificationsBenefit1 => 'New artwork updates';

  @override
  String get permissionsNotificationsBenefit2 => 'Progress and recognition';

  @override
  String get permissionsNotificationsBenefit3 =>
      'Participation records and exhibition updates';

  @override
  String get permissionsNotificationsBenefit4 => 'Community event reminders';

  @override
  String get permissionsPhotosTitle => 'Photo library access';

  @override
  String get permissionsPhotosSubtitle => 'Save your creations';

  @override
  String get permissionsPhotosDescription =>
      'Save AR pilot screenshots and downloads to your photo library when those features are available.';

  @override
  String get permissionsPhotosBenefit1 =>
      'Save AR pilot screenshots to your photos';

  @override
  String get permissionsPhotosBenefit2 => 'Download artwork images';

  @override
  String get permissionsPhotosBenefit3 => 'Export creations to share';

  @override
  String get permissionsPhotosBenefit4 => 'Keep your collection accessible';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsLanguageTitle => 'Language';

  @override
  String get languageSlovenian => 'Slovene';

  @override
  String get languageEnglish => 'English';

  @override
  String get commonOn => 'On';

  @override
  String get commonOff => 'Off';

  @override
  String get commonEnabled => 'Enabled';

  @override
  String get commonDisabled => 'Disabled';

  @override
  String get commonAvailable => 'Available';

  @override
  String get commonNotAvailable => 'Not available';

  @override
  String get desktopSettingsProfileSectionSubtitle =>
      'Update your profile information visible to other users';

  @override
  String get desktopSettingsDisplayNameLabel => 'Display name';

  @override
  String get desktopSettingsDisplayNameHint => 'Enter your name';

  @override
  String get desktopSettingsUsernameLabel => 'Username';

  @override
  String get desktopSettingsUsernameHint => '@username';

  @override
  String get desktopSettingsBioLabel => 'Bio';

  @override
  String get desktopSettingsBioHint => 'Tell us about yourself';

  @override
  String get desktopSettingsWebsiteLabel => 'Website';

  @override
  String get desktopSettingsWebsiteHint => 'https://';

  @override
  String get desktopSettingsLocationLabel => 'Location';

  @override
  String get desktopSettingsLocationHint => 'City, Country';

  @override
  String get desktopSettingsViewWalletButton => 'View wallet';

  @override
  String get desktopSettingsDisconnectWalletDialogTitle => 'Disconnect wallet';

  @override
  String get desktopSettingsDisconnectWalletDialogBody =>
      'Disconnect your wallet from this device? You can reconnect anytime.';

  @override
  String get desktopSettingsWalletDisconnectedToast => 'Wallet disconnected';

  @override
  String get desktopSettingsDisconnectButton => 'Disconnect';

  @override
  String get desktopSettingsExportingDataToast => 'Exporting data…';

  @override
  String get desktopSettingsPlatformSubtitle =>
      'Check which capabilities are available on this device';

  @override
  String get desktopSettingsShowAchievementsTitle => 'Show badges';

  @override
  String get desktopSettingsAllowMessagesTitle => 'Allow messages';

  @override
  String get desktopSettingsAllowMessagesSubtitle =>
      'Allow others to message you';

  @override
  String get desktopSettingsAchievementsTitle => 'Badges & recognition';

  @override
  String get desktopSettingsAchievementsSubtitle =>
      'Track milestones and signals of participation without presenting them as financial incentives';

  @override
  String get desktopSettingsAchievementsStatArtworksDiscovered =>
      'Artworks discovered';

  @override
  String get desktopSettingsAchievementsStatArViews => 'AR views';

  @override
  String get desktopSettingsAchievementsStatEventsAttended => 'Events attended';

  @override
  String get achievementsStatKub8Earned => 'KUB8 earned from badges';

  @override
  String get achievementUnlockedLabel => 'Unlocked';

  @override
  String get desktopSettingsAchievementFirstDiscoveryTitle => 'First discovery';

  @override
  String get desktopSettingsAchievementFirstDiscoveryDescription =>
      'Discover your first public artwork';

  @override
  String get desktopSettingsAchievementArtCollectorTitle => 'Art explorer';

  @override
  String get desktopSettingsAchievementArtCollectorDescription =>
      'Discover 10 artworks or AR layers.';

  @override
  String get desktopSettingsAchievementCommunityMemberTitle =>
      'Community member';

  @override
  String get desktopSettingsAchievementCommunityMemberDescription =>
      'Join 3 community groups';

  @override
  String get desktopSettingsAchievementEventExplorerTitle => 'Event explorer';

  @override
  String get desktopSettingsAchievementEventExplorerDescription =>
      'Attend 5 art events';

  @override
  String get desktopSettingsAchievementNftCreatorTitle =>
      'First digital edition';

  @override
  String get desktopSettingsAchievementNftCreatorDescription =>
      'Create your first digital edition';

  @override
  String get desktopSettingsFaqTileTitle => 'FAQ';

  @override
  String get desktopSettingsFaqTileSubtitle => 'Frequently asked questions';

  @override
  String get desktopSettingsContactSupportTileSubtitle =>
      'Get help from our team';

  @override
  String get desktopSettingsReportBugTileTitle => 'Report a bug';

  @override
  String get desktopSettingsReportBugTileSubtitle => 'Help us improve the app';

  @override
  String get desktopSettingsOpeningBugReportToast => 'Opening bug report form…';

  @override
  String get desktopSettingsAboutSubtitle =>
      'Open art platform connecting artists, institutions, and public space';

  @override
  String get desktopSettingsFeaturesSectionTitle => 'Features';

  @override
  String get desktopSettingsFeatureArDiscoveryTitle =>
      'AR layers in development';

  @override
  String get desktopSettingsFeatureArDiscoveryDescription =>
      'Prepare AR previews as pilots become available.';

  @override
  String get desktopSettingsFeatureWeb3IntegrationTitle =>
      'Wallet and Web3 access';

  @override
  String get desktopSettingsFeatureWeb3IntegrationDescription =>
      'Connect a wallet for attribution, digital editions or future participation tools. Basic discovery and community do not require it.';

  @override
  String get desktopSettingsFeatureNftMintingTitle => 'Digital editions';

  @override
  String get desktopSettingsFeatureNftMintingDescription =>
      'Create and manage digital editions connected to artworks.';

  @override
  String get desktopSettingsFeatureCommunityTitle => 'Community';

  @override
  String get desktopSettingsFeatureCommunityDescription =>
      'Connect with artists, institutions, and art lovers';

  @override
  String get desktopSettingsFeatureInstitutionsTitle => 'Institutions';

  @override
  String get desktopSettingsFeatureInstitutionsDescription =>
      'Partner with galleries and museums';

  @override
  String get settingsNoWalletConnected => 'No wallet connected';

  @override
  String get settingsReduceEffectsTitle => 'Reduce effects';

  @override
  String get settingsReduceEffectsSubtitle =>
      'Disable blur, animations and other effects';

  @override
  String get settingsReduceEffectsAutoSubtitle =>
      'Automatically enabled for this device';

  @override
  String get settingsShowGang => 'Show the gang';

  @override
  String get settingsThemeModeTitle => 'Theme mode';

  @override
  String get settingsThemeModeLight => 'Light';

  @override
  String get settingsThemeModeDark => 'Dark';

  @override
  String get settingsThemeModeSystem => 'System';

  @override
  String get settingsPlatformFeaturesSectionTitle => 'Platform features';

  @override
  String settingsRunningOnPlatform(Object platform) {
    return 'Running on $platform';
  }

  @override
  String get settingsAvailableFeaturesLabel => 'Available features:';

  @override
  String get settingsDeveloperToolsSectionTitle => 'Developer tools';

  @override
  String get settingsDeveloperClearQuickActionsTitle => 'Clear quick actions';

  @override
  String get settingsDeveloperClearQuickActionsSubtitle =>
      'Reset recently visited screens';

  @override
  String get settingsDeveloperQuickActionsClearedToast =>
      'Quick actions cleared';

  @override
  String get settingsCapabilityCamera => 'Camera access (QR scanner, AR)';

  @override
  String get settingsCapabilityAr => 'Augmented reality features';

  @override
  String get settingsCapabilityNfc => 'NFC communication';

  @override
  String get settingsCapabilityGps => 'Location services';

  @override
  String get settingsCapabilityBiometrics => 'Biometric authentication';

  @override
  String get settingsCapabilityNotifications => 'Push notifications';

  @override
  String get settingsCapabilityFileSystem => 'File system access';

  @override
  String get settingsCapabilityBluetooth => 'Bluetooth connectivity';

  @override
  String get settingsCapabilityVibration => 'Haptic feedback';

  @override
  String get settingsCapabilityOrientation => 'Device orientation';

  @override
  String get settingsCapabilityBackground => 'Background processing';

  @override
  String get settingsProfileSectionTitle => 'Profile settings';

  @override
  String get settingsSecuritySettingsTileTitle => 'Security settings';

  @override
  String get settingsEditProfileTileTitle => 'Edit profile';

  @override
  String get settingsEditProfileTileSubtitle =>
      'Update your username, bio, and avatar';

  @override
  String get settingsAccountManagementTileTitle => 'Account management';

  @override
  String settingsAccountSummary(Object notificationsState) {
    return 'Notifications: $notificationsState';
  }

  @override
  String get settingsRoleArtistTitle => 'Artist profile';

  @override
  String get settingsRoleArtistSubtitle =>
      'Show artist sections (artworks, collections)';

  @override
  String get settingsRoleInstitutionTitle => 'Institution profile';

  @override
  String get settingsRoleInstitutionSubtitle =>
      'Show institution sections (events, collections)';

  @override
  String get settingsWalletSectionTitle => 'Wallet';

  @override
  String get settingsWalletConnectionTileTitle => 'Wallet connection';

  @override
  String get settingsWalletConnectionConnected => 'Connected';

  @override
  String get settingsWalletConnectionNotConnected => 'Not connected';

  @override
  String get walletSessionAccountSignedIn => 'Signed in';

  @override
  String get walletSessionAccountSignedOut => 'Signed out';

  @override
  String get walletSessionSignerReady => 'Signing available';

  @override
  String get walletSessionSignerMissing => 'Signing unavailable on this device';

  @override
  String walletSessionStatusSummary(
      Object accountStatus, Object walletStatus, Object signerStatus) {
    return 'Account: $accountStatus · Wallet: $walletStatus · Access: $signerStatus';
  }

  @override
  String get walletActionSignInRequiredToast => 'Sign in to continue.';

  @override
  String get walletActionConnectWalletRequiredToast =>
      'Connect a wallet to continue with this wallet-linked action.';

  @override
  String get walletActionAccountShellNeedsWalletToast =>
      'Your account is signed in without a wallet. Connect one to continue with this action.';

  @override
  String get walletActionEncryptedBackupRestoreToast =>
      'An encrypted backup is available. Restore wallet access on this device before continuing.';

  @override
  String get walletActionRecoveryNeededToast =>
      'Reconnect your wallet or import your recovery phrase on this device before continuing.';

  @override
  String get walletActionReadOnlyReconnectToast =>
      'Reconnect with your wallet provider or import your recovery phrase on this device before continuing.';

  @override
  String get walletBackupStatusUnavailableHint =>
      'Backup status is unavailable right now. Try again in a moment.';

  @override
  String get settingsNetworkDevnetTitle => 'Network';

  @override
  String get settingsNetworkDevnetSubtitle =>
      'Devnet. kubus web3 runs on a test network only.';

  @override
  String get settingsTransactionHistoryTileTitle => 'Transaction history';

  @override
  String get settingsTransactionHistoryTileSubtitle => 'View all transactions';

  @override
  String get settingsBackupSettingsTileTitle => 'Backup protection';

  @override
  String settingsAutoBackupSummary(Object status) {
    return 'Auto-backup: $status';
  }

  @override
  String get settingsBackupStatusNoWallet => 'No wallet connected yet';

  @override
  String get settingsBackupStatusChecking => 'Checking wallet status…';

  @override
  String get settingsBackupStatusWalletless =>
      'No wallet linked to this account';

  @override
  String get settingsBackupStatusNoBackup =>
      'No backup protection configured yet';

  @override
  String get settingsBackupStatusRecoveryPhraseRequired =>
      'Recovery phrase backup still required';

  @override
  String get settingsBackupStatusEncryptedServerBackup =>
      'Encrypted server backup configured';

  @override
  String get settingsBackupStatusPasskeyProtection =>
      'Passkey-protected server backup configured';

  @override
  String get settingsBackupStatusReadOnly =>
      'Read-only wallet session on this device';

  @override
  String get settingsBackupStatusEncryptedBackupRestoreAvailable =>
      'Encrypted backup available to restore signing on this device';

  @override
  String get settingsExportRecoveryPhraseTileTitle => 'Export recovery phrase';

  @override
  String get settingsImportWalletTileTitle =>
      'Import existing wallet (advanced)';

  @override
  String get settingsImportWalletTileSubtitle =>
      'Use a recovery phrase you already have';

  @override
  String get settingsSecurityPrivacySectionTitle => 'Security & privacy';

  @override
  String get settingsBiometricTileTitle => 'Biometric authentication';

  @override
  String get settingsBiometricTileSubtitle => 'Use fingerprint or face unlock';

  @override
  String get settingsUseBiometricsOnUnlockTitle => 'Use biometrics on unlock';

  @override
  String get settingsUseBiometricsOnUnlockSubtitle =>
      'Prefer biometrics when unlocking the app';

  @override
  String get settingsRequirePinTileTitle => 'Require PIN';

  @override
  String get settingsRequirePinTileSubtitle => 'Require PIN to unlock the app';

  @override
  String get settingsSetPinTileTitle => 'Set app PIN';

  @override
  String get settingsAutoLockTileTitle => 'Auto-lock';

  @override
  String get settingsAutoLockTileSubtitle => 'Lock app after inactivity';

  @override
  String get settingsAutoLockNotSignOutHint =>
      'This locks the app. It does not sign you out.';

  @override
  String get settingsDataAnalyticsSectionTitle => 'Data & analytics';

  @override
  String get settingsAnalyticsTileTitle => 'Analytics';

  @override
  String get settingsAnalyticsTileSubtitle => 'Help improve the app';

  @override
  String get settingsSkipOnboardingTileTitle => 'Skip onboarding';

  @override
  String get settingsSkipOnboardingTileSubtitle =>
      'Skip welcome screens for returning users';

  @override
  String get settingsDataExportTileTitle => 'Request a copy of my data';

  @override
  String get settingsDataExportTileSubtitle =>
      'One file with the data your account holds';

  @override
  String get settingsAboutSectionTitle => 'About';

  @override
  String get settingsGroupAccount => 'Account';

  @override
  String get settingsGroupExperience => 'Experience';

  @override
  String get settingsGroupInfrastructure => 'Infrastructure';

  @override
  String get settingsAboutVersionTileTitle => 'Version';

  @override
  String get settingsAboutTermsTileTitle => 'Terms of service';

  @override
  String get settingsAboutTermsTileSubtitle => 'Read our terms';

  @override
  String get settingsAboutPrivacyTileTitle => 'Privacy policy';

  @override
  String get settingsAboutPrivacyTileSubtitle => 'Read our privacy policy';

  @override
  String get settingsAboutSupportTileTitle => 'Support';

  @override
  String get settingsAboutSupportTileSubtitle => 'Get help or report issues';

  @override
  String get settingsAboutLicensesTileTitle => 'Open source licenses';

  @override
  String get settingsAboutLicensesTileSubtitle => 'View third-party licenses';

  @override
  String get settingsDangerZoneSectionTitle => 'Danger zone';

  @override
  String get settingsLogoutTileTitle => 'Sign out';

  @override
  String get settingsLogoutTileSubtitle =>
      'Sign out and clear this device session';

  @override
  String get settingsResetAppTileTitle => 'Reset the app';

  @override
  String get settingsDeleteAccountTileTitle => 'Delete account';

  @override
  String get settingsConnectWalletFirstToast =>
      'Please connect your wallet first';

  @override
  String get settingsBackupWalletDialogTitle => 'Back up recovery phrase';

  @override
  String get settingsBackupWalletDialogIntro =>
      'This will reveal your recovery phrase. Anyone who sees it can control this wallet.';

  @override
  String get settingsSecurityWarningBullets =>
      '• Make sure you are in a private place\n• Never share your recovery phrase or recovery password\n• Store them separately and safely offline';

  @override
  String get settingsConnectOrCreateWalletFirstToast =>
      'Connect or create a wallet first.';

  @override
  String get settingsAutoLockImmediately => 'Immediately';

  @override
  String get settingsAutoLock10Seconds => '10 seconds';

  @override
  String get settingsAutoLock30Seconds => '30 seconds';

  @override
  String get settingsAutoLock1Minute => '1 minute';

  @override
  String get settingsAutoLock5Minutes => '5 minutes';

  @override
  String get settingsAutoLock15Minutes => '15 minutes';

  @override
  String get settingsAutoLock30Minutes => '30 minutes';

  @override
  String get settingsAutoLock1Hour => '1 hour';

  @override
  String get settingsAutoLock3Hours => '3 hours';

  @override
  String get settingsAutoLock6Hours => '6 hours';

  @override
  String get settingsAutoLock12Hours => '12 hours';

  @override
  String get settingsAutoLock1Day => '1 day';

  @override
  String get settingsAutoLockNever => 'Never';

  @override
  String get settingsAutoLockTimerDialogTitle => 'Auto-lock timer';

  @override
  String settingsAutoLockSetToToast(Object value) {
    return 'Auto-lock set to $value';
  }

  @override
  String get settingsBiometricUnavailableToast =>
      'Biometric unlock not available on this device.';

  @override
  String get settingsBiometricFailedToast => 'Biometric authentication failed.';

  @override
  String get biometricIdentityPromptReason => 'Authenticate to continue';

  @override
  String get settingsExportRecoveryPhraseDialogTitle =>
      'Export recovery phrase';

  @override
  String get settingsExportRecoveryPhraseDialogBody =>
      'Only view your phrase in private. We never store it, and anyone with it can move your assets.';

  @override
  String get settingsExportRecoveryPhraseDialogConfirm =>
      'Confirm you are ready before revealing the words.';

  @override
  String get settingsShowPhraseButton => 'Show phrase';

  @override
  String get settingsImportWalletDialogTitle => 'Import existing wallet';

  @override
  String get settingsImportWalletDialogBody =>
      'Only paste a recovery phrase from a trusted source. Avoid public Wi-Fi, shared screens, and anyone looking over your shoulder while importing.';

  @override
  String get settingsImportWalletDialogConfirm =>
      'We never store your recovery phrase. The wallet and its recovery stay in your hands.';

  @override
  String get settingsSetPinDialogTitle => 'Set app PIN';

  @override
  String get settingsConfirmPinLabel => 'Confirm PIN';

  @override
  String get settingsPinClearedToast => 'PIN cleared';

  @override
  String get settingsClearPinButton => 'Clear PIN';

  @override
  String get settingsPinMinLengthError => 'PIN must be at least 4 digits';

  @override
  String get settingsPinMismatchError => 'PINs do not match';

  @override
  String get settingsPinSetSuccessToast => 'PIN set successfully';

  @override
  String get settingsPinSetFailedToast => 'Failed to set PIN';

  @override
  String get settingsPinInvalidFormatError => 'A PIN must be 4 to 12 digits';

  @override
  String get settingsPinClearFailedToast => 'Could not remove the PIN';

  @override
  String get settingsExportDataDialogTitle => 'Download a copy of my data';

  @override
  String get settingsExportDataDialogBody =>
      'Creates one file with the data this account holds: profile, posts, comments, collections, artworks, saved items, notifications, messages you sent, support requests and upload records. Passwords, sign-in tokens and staff notes are not included. For anything else, contact support@kubus.site.';

  @override
  String settingsDataExportedToast(Object count) {
    return 'Data exported: $count categories';
  }

  @override
  String get settingsExportButton => 'Open request form';

  @override
  String get settingsResetAppDialogTitle => 'Reset the app?';

  @override
  String get settingsResetAppDialogBody =>
      'You’ll be signed out on this device. The app will clear your settings on this device and restart setup.';

  @override
  String get settingsAppResetSuccessToast =>
      'App data was reset on this device.';

  @override
  String get settingsDeleteAccountDialogTitle => 'Delete your account?';

  @override
  String get settingsDeleteAccountDialogBody =>
      'You’ll lose access when we accept your request. We may need to review or keep some data.';

  @override
  String get settingsFinalConfirmationTitle => 'Send the deletion request?';

  @override
  String get settingsDeleteAccountFinalConfirmationBody =>
      'Once your account is closed, you can’t reopen it.';

  @override
  String get settingsDeleteAccountBackendFailedToast =>
      'Closure could not be confirmed. Check its status before trying again.';

  @override
  String get settingsDeleteAccountBusy =>
      'Deleting your account. This can take a moment.';

  @override
  String get settingsDeleteAccountPendingToast =>
      'Account closure is being processed. You have been signed out. Its status is shown here.';

  @override
  String get settingsDeleteAccountNotStartedToast =>
      'Account closure did not start. Nothing was deleted. You can try again.';

  @override
  String get settingsDeleteAccountRefusedToast =>
      'The server declined the closure. Nothing was deleted and you are still signed in. You can try again.';

  @override
  String get settingsAccountDeletedToast =>
      'Account closure requested. Some data may require further review or be retained.';

  @override
  String get settingsEnableNotificationsInSystemToast =>
      'Enable notifications in system settings to receive alerts.';

  @override
  String get settingsLogoutDialogTitle => 'Sign out on this device?';

  @override
  String get settingsLogoutDialogBody =>
      'Disconnect your wallet and clear your session on this device?';

  @override
  String get settingsLogoutDialogBodyAccountOnly =>
      'Clear your session on this device?';

  @override
  String get settingsLogoutButton => 'Log out';

  @override
  String get settingsBrowserLogoutPending =>
      'You are signed out on this device. The browser could not confirm server sign-out; it will retry before restoring a session.';

  @override
  String get browserSessionRestoreUnavailable =>
      'We couldn\'t restore your browser session. Sign in again to continue.';

  @override
  String get browserSessionLogoutUnresolved =>
      'We couldn\'t confirm that your earlier browser session ended. Sign out again when the connection is back.';

  @override
  String get settingsTransactionHistoryDialogTitle => 'Transaction history';

  @override
  String get settingsRecentTransactionsTitle => 'Recent transactions';

  @override
  String get settingsNoTransactionsTitle => 'No transactions found';

  @override
  String get settingsNoTransactionsDescription =>
      'Your transaction history will appear here when you start making transactions.';

  @override
  String get settingsTxReceivedLabel => 'Received';

  @override
  String get settingsTxSentLabel => 'Sent';

  @override
  String get settingsTxFromLabel => 'From';

  @override
  String get settingsTxToLabel => 'To';

  @override
  String settingsTxFromToLabel(Object directionLabel, Object addressPrefix) {
    return '$directionLabel: $addressPrefix...';
  }

  @override
  String get settingsAppVersionDialogTitle => 'App version';

  @override
  String settingsVersionValue(Object version) {
    return 'Version: $version';
  }

  @override
  String settingsBuildValue(Object build) {
    return 'Build: $build';
  }

  @override
  String get settingsAllRightsReserved => 'All rights reserved.';

  @override
  String get settingsTermsDialogTitle => 'Terms of service';

  @override
  String get settingsTermsDialogBody =>
      'By using art.kubus, you agree to these terms:\n\n1. art.kubus is an open art platform and research-development prototype.\n2. You are responsible for protecting any wallet, recovery phrase, and recovery passwords you choose to use.\n3. Wallet-based actions can be final and irreversible.\n4. Discovery, community participation, and public cultural access should be used responsibly.\n5. If you hold rights in something shown here, or you appear in it, you can ask us to remove it: write to support@kubus.site (any content, no account needed) or use the report control on a post or profile. It costs nothing and needs no legal action. A person reads each notice, we may hide the content while we review it, and we tell you what we decided.\n6. We may update these terms over time.\n\nFor the complete terms, visit our website.';

  @override
  String get settingsTermsDialogBodyStore =>
      'By using art.kubus, you agree to these terms:\n\n1. art.kubus is an open art platform.\n2. Discovery, community participation, and public cultural access should be used responsibly.\n3. If you hold rights in something shown here, or you appear in it, you can ask us to remove it: write to support@kubus.site (any content, no account needed) or use the report control on a post or profile. It costs nothing and needs no legal action. A person reads each notice, we may hide the content while we review it, and we tell you what we decided.\n4. We may update these terms over time.\n\nFor the complete terms, visit our website.';

  @override
  String get settingsPrivacyPolicyDialogTitle => 'Privacy policy';

  @override
  String get settingsPrivacyPolicyDialogBody =>
      'Your privacy matters to us:\n\n• We only collect personal data when it is needed, with your consent or on another legal basis set out in the full policy\n• Your wallet keys and recovery phrase stay under your control\n• We may collect anonymous usage statistics to improve the app\n• We do not sell your data. We share it only with service providers that process it for us and with authorities where the law requires it\n• You can turn analytics off in Settings, under Data and storage\n• A takedown notice holds your name, contact details and explanation. Moderators and support staff read it. The providers that run our email and servers process it on our behalf. The person concerned sees our decision and reasons, not who you are or what you wrote, unless disclosure is necessary to deal with a counter-notice or the law requires it. We keep it as long as needed to handle it, any appeal and any later claim about the same content; no fixed period is set yet\n\nFor our complete privacy policy, visit our website.';

  @override
  String get settingsPrivacyPolicyDialogBodyStore =>
      'Your privacy matters to us:\n\n• We only collect personal data when it is needed, with your consent or on another legal basis set out in the full policy\n• With your consent we collect usage statistics to improve the app. While you are signed in they are linked to your account\n• When something fails, the app sends us a technical error report so that we can fix it\n• We do not sell your data. We share it only with service providers that process it for us and with authorities where the law requires it\n• You can turn analytics off in Settings, under Data and storage\n• A takedown notice holds your name, contact details and explanation. Moderators and support staff read it. The providers that run our email and servers process it on our behalf. The person concerned sees our decision and reasons, not who you are or what you wrote, unless disclosure is necessary to deal with a counter-notice or the law requires it. We keep it as long as needed to handle it, any appeal and any later claim about the same content; no fixed period is set yet\n\nFor our complete privacy policy, visit our website.';

  @override
  String get settingsLegalOpenFullTerms => 'Read full terms';

  @override
  String get settingsLegalOpenFullPrivacy => 'Read full privacy policy';

  @override
  String get settingsLegalOpenTakedown => 'How notice and takedown works';

  @override
  String settingsLegalOpenFailed(String url) {
    return 'Could not open $url';
  }

  @override
  String get settingsSupportDialogBody => 'Need help? Choose an option:';

  @override
  String get settingsOpeningFaqToast => 'Opening FAQ…';

  @override
  String get settingsViewFaqButton => 'View FAQ';

  @override
  String get settingsOpeningEmailClientToast => 'Opening email client…';

  @override
  String get settingsContactSupportButton => 'Contact support';

  @override
  String get settingsLicensesDialogTitle => 'Open source licenses';

  @override
  String get settingsLicensesDialogBody =>
      'This app uses the following open source libraries:\n\n• Flutter SDK (BSD License)\n• Material Design Icons (Apache 2.0)\n• SharedPreferences (BSD License)\n• HTTP (BSD License)\n• Path Provider (BSD License)\n\nFull license texts are available in the app repository.';

  @override
  String get settingsPrivacySettingsDialogTitle => 'Privacy settings';

  @override
  String get settingsAutoLockTimeTitle => 'Auto-lock time';

  @override
  String get settingsAutoLockTimeSubtitle => 'Lock app after inactivity';

  @override
  String get settingsAccountManagementDialogTitle => 'Account management';

  @override
  String get settingsPasswordResetTileTitle => 'Reset password by email';

  @override
  String get settingsPasswordResetTileSubtitle =>
      'Opens a form. Send your email address there to get a password reset link.';

  @override
  String get settingsPrivacySettingsTileSubtitle =>
      'Choose what appears on your profile and who can contact you.';

  @override
  String get settingsLegacyPrivateProfileRowSubtitle =>
      'Review the private profile choice you made earlier on this device.';

  @override
  String get settingsLegacyPrivateProfileNotice =>
      'You chose a private profile on this device before, but that choice never reached your account. Your profile is public.';

  @override
  String get settingsLegacyPrivateProfileMakePrivateButton => 'Make it private';

  @override
  String get settingsLegacyPrivateProfileKeepPublicButton => 'Keep it public';

  @override
  String get settingsPreferenceSaving => 'Saving your change…';

  @override
  String get settingsPreferenceUpdatedToast => 'Setting updated.';

  @override
  String get settingsPreferenceUpdateFailedToast =>
      'Could not save this setting. Try again.';

  @override
  String get settingsAppResetSessionPendingToast =>
      'App data was reset on this device. Browser sign-out is still pending.';

  @override
  String get settingsRequestDeletionButton => 'Request deletion';

  @override
  String get settingsOpenWalletBackupProtectionButton =>
      'Open wallet backup protection';

  @override
  String get settingsPushNotificationsTitle => 'Device notifications';

  @override
  String get settingsPushNotificationsSubtitle =>
      'Show alerts on this device. Turning this off stops new alerts here and clears the scheduled ones. Your notifications stay in the app.';

  @override
  String get settingsEmailPreferencesSectionTitle => 'Email preferences';

  @override
  String get settingsEmailPreferencesLoadFailed =>
      'Your email settings could not be loaded.';

  @override
  String get settingsEmailPreferencesTransactionalNote =>
      'Critical account and wallet security emails are always enabled.';

  @override
  String get settingsEmailPreferencesProductUpdatesTitle => 'Product updates';

  @override
  String get settingsEmailPreferencesProductUpdatesSubtitle =>
      'Occasional announcements about new features';

  @override
  String get settingsEmailPreferencesNewsletterTitle => 'Newsletter';

  @override
  String get settingsEmailPreferencesNewsletterSubtitle =>
      'News and highlights from art.kubus';

  @override
  String get settingsEmailPreferencesCommunityDigestTitle => 'Community digest';

  @override
  String get settingsEmailPreferencesCommunityDigestSubtitle =>
      'Periodic summary of community activity';

  @override
  String get settingsEmailPreferencesActivityArtTitle => 'Artwork activity';

  @override
  String get settingsEmailPreferencesActivityArtSubtitle =>
      'Updates about your artworks, collections, and related activity';

  @override
  String get settingsEmailPreferencesActivityCommunityTitle =>
      'Community activity';

  @override
  String get settingsEmailPreferencesActivityCommunitySubtitle =>
      'Replies, mentions, and updates from community spaces';

  @override
  String get settingsEmailPreferencesActivityDaoTitle => 'Governance activity';

  @override
  String get settingsEmailPreferencesActivityDaoSubtitle =>
      'Updates about governance review, proposals, and community participation';

  @override
  String get settingsEmailPreferencesActivityArtistHubTitle =>
      'Artist Hub activity';

  @override
  String get settingsEmailPreferencesActivityArtistHubSubtitle =>
      'Updates from Artist Hub features and workflows';

  @override
  String get settingsEmailPreferencesActivityInstitutionHubTitle =>
      'Institution Hub activity';

  @override
  String get settingsEmailPreferencesActivityInstitutionHubSubtitle =>
      'Updates from Institution Hub features and collaborations';

  @override
  String get settingsEmailPreferencesActivityPromotionTitle =>
      'Promotion activity';

  @override
  String get settingsEmailPreferencesActivityPromotionSubtitle =>
      'Status changes and lifecycle updates for your promotions';

  @override
  String get settingsEmailPreferencesSecurityAlertsTitle => 'Security alerts';

  @override
  String get settingsEmailPreferencesSecurityAlertsSubtitle =>
      'Important account security notifications';

  @override
  String get settingsEmailPreferencesCriticalAccountSecurityTitle =>
      'Critical account security';

  @override
  String get settingsEmailPreferencesCriticalAccountSecuritySubtitle =>
      'Account security alerts and suspicious activity notices (always on)';

  @override
  String get settingsEmailPreferencesCriticalWalletSecurityTitle =>
      'Critical wallet security';

  @override
  String get settingsEmailPreferencesCriticalWalletSecuritySubtitle =>
      'Wallet and custody security alerts (always on)';

  @override
  String get settingsEmailPreferencesTransactionalTitle => 'Account emails';

  @override
  String get settingsEmailPreferencesTransactionalSubtitle =>
      'Transactional emails (verification, reset, and recovery) are always enabled';

  @override
  String get settingsEmailGroupMarketing => 'Marketing';

  @override
  String get settingsEmailGroupActivity => 'Activity';

  @override
  String get settingsEmailGroupEssential => 'Essential';

  @override
  String get settingsEmailGroupEssentialNote =>
      'Always on. These emails protect your account and wallet and confirm what you do, so they cannot be turned off.';

  @override
  String get settingsAppNotificationsSectionTitle => 'App notifications';

  @override
  String get settingsAppNotificationsSectionSubtitle =>
      'Push and in-app alerts on this device';

  @override
  String get settingsInAppNotificationsMasterTitle => 'All app notifications';

  @override
  String get settingsInAppNotificationsMasterSubtitle =>
      'Master switch for in-app and push notification categories.';

  @override
  String get settingsInAppNotificationsArtTitle => 'Art notifications';

  @override
  String get settingsInAppNotificationsArtSubtitle =>
      'In-app notifications for artwork activity and badges.';

  @override
  String get settingsInAppNotificationsCommunityTitle =>
      'Community notifications';

  @override
  String get settingsInAppNotificationsCommunitySubtitle =>
      'In-app notifications for comments, likes, follows, and shares.';

  @override
  String get settingsInAppNotificationsDaoTitle => 'Governance notifications';

  @override
  String get settingsInAppNotificationsDaoSubtitle =>
      'In-app notifications for governance review and platform decisions.';

  @override
  String get settingsInAppNotificationsArtistHubTitle =>
      'Artist hub notifications';

  @override
  String get settingsInAppNotificationsArtistHubSubtitle =>
      'In-app notifications for artist workflow and studio updates.';

  @override
  String get settingsInAppNotificationsInstitutionHubTitle =>
      'Institution hub notifications';

  @override
  String get settingsInAppNotificationsInstitutionHubSubtitle =>
      'In-app notifications for institution workflow and review updates.';

  @override
  String get settingsInAppNotificationsAccountTitle => 'Account notifications';

  @override
  String get settingsInAppNotificationsAccountSubtitle =>
      'In-app notifications for security, access, and account updates.';

  @override
  String get settingsInAppNotificationsPromotionTitle =>
      'Promotion notifications';

  @override
  String get settingsInAppNotificationsPromotionSubtitle =>
      'In-app notifications for promotion outcomes and upcoming campaign milestones.';

  @override
  String get settingsProfilePrivacySectionTitle => 'Profile privacy';

  @override
  String get settingsPrivateProfileTitle => 'Private profile';

  @override
  String get settingsPrivateProfileSubtitle =>
      'Only approved followers can see your posts';

  @override
  String get settingsShowActivityStatusTitle => 'Show when you’re online';

  @override
  String get settingsShowActivityStatusSubtitle =>
      'Let others see when you\'re online';

  @override
  String get settingsShareLastVisitedLocationTitle =>
      'Share the last place you visited';

  @override
  String get settingsShareLastVisitedLocationSubtitle =>
      'Let others see what you last visited';

  @override
  String get settingsShowCollectionTitle => 'Show digital editions';

  @override
  String get settingsShowCollectionSubtitle =>
      'Show your digital editions publicly on your profile';

  @override
  String get settingsAllowMessagesTitle => 'Allow direct messages';

  @override
  String get settingsAllowMessagesSubtitle =>
      'Receive direct messages from others';

  @override
  String commonStepOfTotal(Object current, Object total) {
    return '$current of $total';
  }

  @override
  String get web3OnboardingKeyFeaturesTitle => 'Platform tools:';

  @override
  String get web3FeatureWeb3Title => 'Wallet and archive tools';

  @override
  String get web3FeatureMarketplaceTitle => 'Digital editions';

  @override
  String get web3FeatureArtistStudioTitle => 'Artist studio';

  @override
  String get web3FeatureInstitutionHubTitle => 'Institution hub';

  @override
  String get web3FeatureGovernanceTitle => 'Community governance';

  @override
  String get web3DaoP1Title => 'Community governance';

  @override
  String get web3DaoP1Description =>
      'Take part in experimental community decision-making that helps shape art.kubus. It is participation infrastructure, not a financial product.';

  @override
  String get web3DaoP1Feature1 => 'Review community proposals';

  @override
  String get web3DaoP1Feature2 => 'Submit ideas with context';

  @override
  String get web3DaoP1Feature3 => 'Receive recognition for participation';

  @override
  String get web3DaoP1Feature4 => 'Discuss and collaborate with others';

  @override
  String get web3DaoP2Title => 'Participation signals';

  @override
  String get web3DaoP2Description =>
      'Participation signals can reflect Season 0 recognition. They acknowledge contribution and visibility, not financial value.';

  @override
  String get web3DaoP2Feature1 => 'Signals can follow KUB8 recognition';

  @override
  String get web3DaoP2Feature2 => 'Participate in active proposals';

  @override
  String get web3DaoP2Feature3 => 'See results as they update';

  @override
  String get web3DaoP2Feature4 => 'Track your participation history';

  @override
  String get web3DaoP3Title => 'Submit community proposals';

  @override
  String get web3DaoP3Description =>
      'Have an idea for the platform or community? Submit a proposal with clear context, goals, and impact.';

  @override
  String get web3DaoP3Feature1 => 'Write clear proposals with context';

  @override
  String get web3DaoP3Feature2 => 'Choose voting duration and requirements';

  @override
  String get web3DaoP3Feature3 => 'Gather community support';

  @override
  String get web3DaoP3Feature4 => 'Follow status and discussion';

  @override
  String get web3DaoP4Title => 'Ready to contribute';

  @override
  String get web3DaoP4Description =>
      'Review proposals, follow the discussion, and participate when you are ready.';

  @override
  String get web3DaoP4Feature1 => 'Browse and vote on proposals';

  @override
  String get web3DaoP4Feature2 => 'Review your voting history';

  @override
  String get web3DaoP4Feature3 => 'See governance activity';

  @override
  String get web3DaoP4Feature4 => 'Collaborate with the community';

  @override
  String get web3ArtistStudioP1Title => 'Welcome to artist studio';

  @override
  String get web3ArtistStudioP1Description =>
      'Your workspace for managing artworks, creating AR markers, and tracking your progress.';

  @override
  String get web3ArtistStudioP1Feature1 => 'Manage your artwork collection';

  @override
  String get web3ArtistStudioP1Feature2 => 'Create interactive AR markers';

  @override
  String get web3ArtistStudioP1Feature3 => 'Track performance insights';

  @override
  String get web3ArtistStudioP1Feature4 =>
      'Showcase and share with the community';

  @override
  String get web3ArtistStudioP2Title => 'Artwork gallery';

  @override
  String get web3ArtistStudioP2Description =>
      'Present artworks and digital editions. Upload, organise and describe your practice.';

  @override
  String get web3ArtistStudioP2Feature1 => 'Upload and organize artworks';

  @override
  String get web3ArtistStudioP2Feature2 => 'Add titles and descriptions';

  @override
  String get web3ArtistStudioP2Feature3 => 'Choose visibility and availability';

  @override
  String get web3ArtistStudioP2Feature4 => 'Track views and engagement';

  @override
  String get web3ArtistStudioP3Title => 'AR marker creator';

  @override
  String get web3ArtistStudioP3Description =>
      'Turn artworks into AR experiences. Place markers in real-world locations for others to discover.';

  @override
  String get web3ArtistStudioP3Feature1 => 'Create geo-located markers';

  @override
  String get web3ArtistStudioP3Feature2 => 'Attach artworks to places';

  @override
  String get web3ArtistStudioP3Feature3 => 'Add recognition for discoveries';

  @override
  String get web3ArtistStudioP3Feature4 => 'Monitor marker interactions';

  @override
  String get web3ArtistStudioP4Title => 'Insights dashboard';

  @override
  String get web3ArtistStudioP4Description =>
      'Track performance with insights on views, discoveries, and community engagement.';

  @override
  String get web3ArtistStudioP4Feature1 => 'Monitor artwork performance';

  @override
  String get web3ArtistStudioP4Feature2 => 'Track contribution recognition';

  @override
  String get web3ArtistStudioP4Feature3 => 'See discovery patterns';

  @override
  String get web3ArtistStudioP4Feature4 => 'Export reports';

  @override
  String get web3ArtistStudioP5Title => 'Start creating';

  @override
  String get web3ArtistStudioP5Description =>
      'Your studio is ready. Upload your first artwork or create an AR marker to share with the community.';

  @override
  String get web3ArtistStudioP5Feature1 => 'Upload your first artwork';

  @override
  String get web3ArtistStudioP5Feature2 => 'Create your first AR marker';

  @override
  String get web3ArtistStudioP5Feature3 => 'Explore community creations';

  @override
  String get web3ArtistStudioP5Feature4 => 'Build contribution recognition';

  @override
  String get web3InstitutionHubP1Title => 'Welcome to institution hub';

  @override
  String get web3InstitutionHubP1Description =>
      'Manage events, exhibitions, and educational programs. Connect your institution with the art community.';

  @override
  String get web3InstitutionHubP1Feature1 => 'Create and manage events';

  @override
  String get web3InstitutionHubP1Feature2 => 'Host exhibitions';

  @override
  String get web3InstitutionHubP1Feature3 => 'Engage with the community';

  @override
  String get web3InstitutionHubP1Feature4 => 'Track reach and engagement';

  @override
  String get web3InstitutionHubP2Title => 'Event management';

  @override
  String get web3InstitutionHubP2Description =>
      'Organize exhibitions, workshops, and events. Manage scheduling, registrations, and updates.';

  @override
  String get web3InstitutionHubP2Feature1 =>
      'Schedule exhibitions and workshops';

  @override
  String get web3InstitutionHubP2Feature2 => 'Manage registrations';

  @override
  String get web3InstitutionHubP2Feature3 => 'Send updates to attendees';

  @override
  String get web3InstitutionHubP2Feature4 => 'Track attendance and engagement';

  @override
  String get web3InstitutionHubP3Title => 'Event creation tools';

  @override
  String get web3InstitutionHubP3Description =>
      'Create event pages with rich descriptions and media to help people join.';

  @override
  String get web3InstitutionHubP3Feature1 => 'Design event pages with media';

  @override
  String get web3InstitutionHubP3Feature2 => 'Set capacity and registration';

  @override
  String get web3InstitutionHubP3Feature3 => 'Create promotional materials';

  @override
  String get web3InstitutionHubP3Feature4 => 'Integrate with calendars';

  @override
  String get web3InstitutionHubP4Title => 'Analytics & insights';

  @override
  String get web3InstitutionHubP4Description =>
      'Measure success with insights on attendance, engagement, and community impact.';

  @override
  String get web3InstitutionHubP4Feature1 => 'Track attendance and engagement';

  @override
  String get web3InstitutionHubP4Feature2 => 'Monitor community interest';

  @override
  String get web3InstitutionHubP4Feature3 => 'Analyze participant feedback';

  @override
  String get web3InstitutionHubP4Feature4 => 'Export reports';

  @override
  String get web3InstitutionHubP5Title => 'Launch your events';

  @override
  String get web3InstitutionHubP5Description =>
      'Ready to connect with the art community? Create your first event or explore ongoing exhibitions.';

  @override
  String get web3InstitutionHubP5Feature1 => 'Create your first event';

  @override
  String get web3InstitutionHubP5Feature2 => 'Explore community events';

  @override
  String get web3InstitutionHubP5Feature3 => 'Connect with other institutions';

  @override
  String get web3InstitutionHubP5Feature4 => 'Build your cultural network';

  @override
  String get institutionHubHelpTooltip => 'Help';

  @override
  String get institutionHubInvitesTooltip => 'Invites';

  @override
  String get institutionHubTabExhibitions => 'Exhibitions';

  @override
  String get institutionHubTabCreate => 'Create';

  @override
  String get institutionHubTabAnalytics => 'Analytics';

  @override
  String get institutionHubSeparateWalletsTip =>
      'Tip: Use separate wallets for artist and institution roles to keep governance review contexts clear.';

  @override
  String get institutionHubApprovedToolsMessage =>
      'Congratulations! Approved for institution tools.';

  @override
  String get institutionHubRejectedResubmitMessage =>
      'Your last submission was rejected. You can resubmit with updates.';

  @override
  String get web3MarketplaceP1Title => 'Digital editions';

  @override
  String get web3MarketplaceP1Description =>
      'Digital editions connect artworks with provenance.';

  @override
  String get web3MarketplaceP1Feature1 => 'Browse digital editions';

  @override
  String get web3MarketplaceP1Feature2 => 'See artist and artwork context';

  @override
  String get web3MarketplaceP1Feature3 => 'Understand provenance';

  @override
  String get web3MarketplaceP1Feature4 => 'Keep ownership tools clear';

  @override
  String get web3MarketplaceP2Title => 'Discover with context';

  @override
  String get web3MarketplaceP2Description =>
      'Explore digital editions through artists, institutions, exhibitions and public-space stories.';

  @override
  String get web3MarketplaceP2Feature1 => 'Filter by category and rarity';

  @override
  String get web3MarketplaceP2Feature2 => 'View detailed artwork info';

  @override
  String get web3MarketplaceP2Feature3 => 'Check provenance and authenticity';

  @override
  String get web3MarketplaceP2Feature4 => 'Save favorites to a wishlist';

  @override
  String get web3MarketplaceP3Title => 'Support artists carefully';

  @override
  String get web3MarketplaceP3Description =>
      'When enabled, offers and listings support artist projects and cultural archiving. They are not the core app experience.';

  @override
  String get web3MarketplaceP3Feature1 => 'Upload your digital artwork';

  @override
  String get web3MarketplaceP3Feature2 => 'Add descriptions and tags';

  @override
  String get web3MarketplaceP3Feature3 => 'Set price and availability';

  @override
  String get web3MarketplaceP3Feature4 => 'Track interest and activity';

  @override
  String get web3MarketplaceP4Title => 'Digital editions';

  @override
  String get web3MarketplaceP4Description =>
      'Collecting is a supporting layer. You can use art.kubus for discovery, community, and cultural access without collecting.';

  @override
  String get web3MarketplaceP4Feature1 => 'Explore featured collections';

  @override
  String get web3MarketplaceP4Feature2 => 'Make your first purchase';

  @override
  String get web3MarketplaceP4Feature3 => 'List an item for sale';

  @override
  String get web3MarketplaceP4Feature4 => 'Join the art community';

  @override
  String get web3FeaturesP1Title => 'Wallet account';

  @override
  String get web3FeaturesP1Description =>
      'A wallet can support long-term access, attribution, digital ownership, and future participation. Basic discovery and community do not start with Wallet.';

  @override
  String get web3FeaturesP1Feature1 => 'Long-term account continuity';

  @override
  String get web3FeaturesP1Feature2 =>
      'Digital editions, visit proofs, and future rights research';

  @override
  String get web3FeaturesP1Feature3 => 'Keys stay with you';

  @override
  String get web3FeaturesP1Feature4 => 'Access you can restore and move';

  @override
  String get web3FeaturesP2Title => 'Digital edition catalog';

  @override
  String get web3FeaturesP2Description =>
      'Browse digital editions connected to artists, artworks, institutions and provenance.';

  @override
  String get web3FeaturesP2Feature1 => 'Browse featured digital editions';

  @override
  String get web3FeaturesP2Feature2 => 'Search by artist, artwork, or context';

  @override
  String get web3FeaturesP2Feature3 => 'View details and provenance';

  @override
  String get web3FeaturesP2Feature4 => 'Support artists when enabled';

  @override
  String get web3FeaturesP2Feature5 => 'Save favorites for later';

  @override
  String get web3FeaturesP3Title => 'Artist studio';

  @override
  String get web3FeaturesP3Description =>
      'Create and manage artworks, build your portfolio, and publish digital editions when a project calls for them.';

  @override
  String get web3FeaturesP3Feature1 => 'Upload and organize artworks';

  @override
  String get web3FeaturesP3Feature2 => 'Create AR markers';

  @override
  String get web3FeaturesP3Feature3 => 'Publish digital editions';

  @override
  String get web3FeaturesP3Feature4 => 'Track discovery and response';

  @override
  String get web3FeaturesP3Feature5 => 'Collaborate with other creators';

  @override
  String get web3FeaturesP4Title => 'Future community governance';

  @override
  String get web3FeaturesP4Description =>
      'Governance is developing as a transparent way for the community to help shape platform priorities. It is not required for discovery.';

  @override
  String get web3FeaturesP4Feature1 => 'Review proposals';

  @override
  String get web3FeaturesP4Feature2 => 'Submit suggestions with context';

  @override
  String get web3FeaturesP4Feature3 => 'Receive recognition for participation';

  @override
  String get web3FeaturesP4Feature4 => 'Follow discussions and outcomes';

  @override
  String get web3FeaturesP4Feature5 => 'Help shape community guidelines';

  @override
  String get web3FeaturesP5Title => 'Institution hub';

  @override
  String get web3FeaturesP5Description =>
      'Work with galleries and cultural institutions on events, exhibitions, and longer-term programs.';

  @override
  String get web3FeaturesP5Feature1 => 'Partner with verified institutions';

  @override
  String get web3FeaturesP5Feature2 => 'Host events and exhibitions';

  @override
  String get web3FeaturesP5Feature3 => 'Curate collections together';

  @override
  String get web3FeaturesP5Feature4 => 'Professional networking tools';

  @override
  String get web3FeaturesP5Feature5 => 'Tools built for institutions';

  @override
  String get web3FeaturesP6Title => 'Contribution recognition';

  @override
  String get web3FeaturesP6Description =>
      'KUB8 records Season 0 participation and recognition. They are not money, not a tradable asset, and not a live payment promise.';

  @override
  String get web3FeaturesP6Feature1 => 'Record participation and discoveries';

  @override
  String get web3FeaturesP6Feature2 =>
      'Track contribution progress over the season';

  @override
  String get web3FeaturesP6Feature3 =>
      'Unlock badges and community recognition';

  @override
  String get web3FeaturesP6Feature4 =>
      'Recognition comes through access and visibility';

  @override
  String get web3FeaturesP6Feature5 => 'Non-transferable participation records';

  @override
  String get commonApply => 'Apply';

  @override
  String get commonView => 'View';

  @override
  String get commonViewDetails => 'View details';

  @override
  String get commonContinueExploring => 'Continue exploring';

  @override
  String commonByArtist(Object artist) {
    return 'by $artist';
  }

  @override
  String commonKub8PointsReward(Object points) {
    return '+$points KUB8 recognition';
  }

  @override
  String commonDistanceKm(Object value) {
    return '$value km';
  }

  @override
  String commonDistanceM(Object value) {
    return '$value m';
  }

  @override
  String commonPercentComplete(Object percent) {
    return '$percent% complete';
  }

  @override
  String get commonCollapse => 'Collapse';

  @override
  String get commonExpand => 'Expand';

  @override
  String get detailShowMore => 'Show more';

  @override
  String get detailShowLess => 'Show less';

  @override
  String get mapNearbyRadiusTitle => 'Nearby radius';

  @override
  String mapNearbyRadiusTooltip(Object radiusKm) {
    return 'Nearby radius ($radiusKm km)';
  }

  @override
  String get mapArArtworkNearbyTitle => 'Artwork nearby';

  @override
  String mapArArtworkNearbySubtitle(Object name, Object distanceMeters) {
    return '$name · ${distanceMeters}m away';
  }

  @override
  String get mapFailedToLaunchAr => 'Failed to launch AR.';

  @override
  String get mapMarkerCreatedToast => 'Marker created successfully!';

  @override
  String get mapMarkerCreateFailedToast =>
      'Failed to create marker. Please try again.';

  @override
  String get mapLocationUnavailableToast =>
      'Unable to determine your location. Turn on location or search for a place.';

  @override
  String get mapTargetMarkerUnavailableToast =>
      'No map marker is available for this item. Showing its saved location instead.';

  @override
  String get mapTargetNotFoundToast => 'This item is not available on the map.';

  @override
  String get mapMarkerCreateWalletRequired =>
      'To add a place, set up your wallet first.';

  @override
  String get mapAddPlaceGateWalletNote =>
      'Adding a place also needs a wallet. After you sign in, you can make one in one step.';

  @override
  String get mapMarkerWalletNotHere =>
      'Your wallet is not set up on this device. Restore it, then add the place.';

  @override
  String get mapMarkerEditWalletRequired =>
      'To change a place, set up your wallet first.';

  @override
  String get mapMarkerEditWalletNotHere =>
      'Your wallet is not set up on this device. Restore it, then try again.';

  @override
  String get mapMarkerSignNotConfirmed =>
      'We could not confirm your wallet. Try again.';

  @override
  String get mapMarkerCreateNoArArtworks =>
      'No map-ready artworks are linked to this account yet. Create an artwork first, then place it on the open art map.';

  @override
  String get mapMarkerDialogTitle => 'Add to open art map';

  @override
  String get mapMarkerDialogRefreshSubjectsTooltip => 'Refresh subjects';

  @override
  String get mapMarkerDialogAttachHint =>
      'Attach an existing artwork, institution, exhibition, or AR asset to this location.';

  @override
  String get mapMarkerDialogSubjectTypeLabel => 'Subject type';

  @override
  String mapMarkerDialogSubjectRequiredLabel(Object subject) {
    return '$subject *';
  }

  @override
  String mapMarkerDialogMarkerForTitle(Object title) {
    return 'Marker for $title';
  }

  @override
  String mapMarkerDialogNoSubjectsAvailable(Object subjectType) {
    return 'Nothing to link yet.';
  }

  @override
  String get mapMarkerDialogMiscHint =>
      'Misc markers do not need a linked subject. Provide a custom title and description below.';

  @override
  String get mapMarkerDialogLinkedArAssetTitle => 'Linked AR asset';

  @override
  String get mapMarkerDialogNoArEnabledArtworksHint =>
      'No AR-enabled artworks available. Create one first.';

  @override
  String get mapMarkerDialogMarkerTitleLabel => 'Marker title *';

  @override
  String get mapMarkerDialogDescriptionLabel => 'Description *';

  @override
  String get mapMarkerDialogCategoryLabel => 'Category';

  @override
  String get mapMarkerDialogMarkerLayerLabel => 'Marker layer';

  @override
  String get mapMarkerDialogPublicMarkerTitle => 'Public cultural marker';

  @override
  String get mapMarkerDialogPublicMarkerSubtitle =>
      'Visible to all explorers on the map';

  @override
  String get mapMarkerDialogLatitudeLabel => 'Latitude *';

  @override
  String get mapMarkerDialogLongitudeLabel => 'Longitude *';

  @override
  String get mapMarkerDialogUseMapCenterButton => 'Use map center';

  @override
  String get mapMarkerDialogCreateButton => 'Create marker';

  @override
  String get mapMarkerDialogSelectSubjectToast =>
      'Select a subject to continue';

  @override
  String get mapMarkerDialogSelectArArtworkToast =>
      'Select an AR-enabled artwork to link';

  @override
  String get mapMarkerDialogEnterTitleError => 'Please enter a title';

  @override
  String mapMarkerDialogTitleMinLengthError(Object min) {
    return 'Title must be at least $min characters';
  }

  @override
  String get mapMarkerDialogEnterDescriptionError =>
      'Please enter a description';

  @override
  String mapMarkerDialogDescriptionMinLengthError(Object min) {
    return 'Description must be at least $min characters';
  }

  @override
  String get mapMarkerDialogValidLatitudeError => 'Enter a valid latitude';

  @override
  String get mapMarkerDialogValidLongitudeError => 'Enter a valid longitude';

  @override
  String get mapMarkerDialogStreetArtHint =>
      'Street art markers do not need a linked subject. Add a title and description for the public artwork you found.';

  @override
  String get mapMarkerDialogCoverImageTitle => 'Cover image *';

  @override
  String get mapMarkerDialogUploadCover => 'Upload cover';

  @override
  String get mapMarkerDialogChangeCover => 'Change cover';

  @override
  String get mapMarkerDialogRemoveCoverTooltip => 'Remove cover';

  @override
  String get mapMarkerDialogStreetArtCoverRequiredHint =>
      'Street art markers require a cover image.';

  @override
  String get mapMarkerDialogStreetArtCoverRequiredError =>
      'Add a cover image for this street art marker.';

  @override
  String get mapMarkerDialogAttributionSectionTitle => 'Attribution';

  @override
  String get mapMarkerDialogArtistNameLabel => 'Artist name';

  @override
  String get mapMarkerDialogArtistNameHint => 'Who created this artwork?';

  @override
  String get mapMarkerDialogImageAuthorLabel => 'Photo author';

  @override
  String get mapMarkerDialogImageAuthorHint => 'Who took the photo?';

  @override
  String get mapMarkerDialogImageAuthorRequiredError =>
      'Photo author is required for street art.';

  @override
  String get mapMarkerDialogImageLicenseLabel => 'Photo license';

  @override
  String get mapMarkerDialogImageLicenseHint => 'e.g. CC BY-SA 4.0';

  @override
  String get mapMarkerDialogImageLicenseRequiredError =>
      'Photo license is required for street art.';

  @override
  String get markerAttributionArtistLabel => 'Artist';

  @override
  String get markerAttributionPhotoLabel => 'Photo';

  @override
  String get markerAttributionSourceLabel => 'Source';

  @override
  String get mapMarkerCommunityLabel => 'Community';

  @override
  String get mapMarkerClaimButton => 'Claim';

  @override
  String get mapMarkerClaimsDialogTitle => 'Public art ownership requests';

  @override
  String get mapMarkerClaimSubmitTitle => 'Submit request';

  @override
  String get mapMarkerClaimReasonLabel => 'Reason *';

  @override
  String get mapMarkerClaimEvidenceUrlLabel => 'Evidence URL (optional)';

  @override
  String get mapMarkerClaimProfileNameLabel => 'Profile name (optional)';

  @override
  String get mapMarkerClaimSubmitButton => 'Submit request';

  @override
  String get mapMarkerClaimLoading => 'Loading requests...';

  @override
  String get mapMarkerClaimNoClaims => 'No requests yet.';

  @override
  String get mapMarkerClaimOwnerReviewActionsTitle => 'Owner review';

  @override
  String get mapMarkerClaimDaoReviewActionsTitle => 'Governance review';

  @override
  String get mapMarkerClaimActionApprove => 'Approve';

  @override
  String get mapMarkerClaimActionReject => 'Reject';

  @override
  String get mapMarkerClaimActionEscalate => 'Escalate to governance review';

  @override
  String get mapMarkerClaimActionApproveDao => 'Approve (community)';

  @override
  String get mapMarkerClaimActionRejectDao => 'Reject (community)';

  @override
  String get mapMarkerClaimNoteLabel => 'Note (optional)';

  @override
  String get mapMarkerClaimSubmittedToast =>
      'Street art ownership request submitted.';

  @override
  String get mapMarkerClaimActionSuccessToast => 'Claim updated.';

  @override
  String get mapMarkerClaimNotEligibleToast =>
      'Only verified artists can submit ownership requests.';

  @override
  String get mapMarkerClaimAlreadyActiveToast =>
      'You already have an active request for this marker.';

  @override
  String mapMarkerClaimReasonMinError(Object min) {
    return 'Reason must be at least $min characters';
  }

  @override
  String get mapMarkerClaimStatusPendingOwnerReview => 'Pending owner review';

  @override
  String get mapMarkerClaimStatusPendingDaoReview =>
      'Pending governance review';

  @override
  String get mapMarkerClaimStatusApproved => 'Approved';

  @override
  String get mapMarkerClaimStatusRejectedOwner => 'Rejected by owner';

  @override
  String get mapMarkerClaimStatusRejectedDao => 'Rejected by governance review';

  @override
  String get mapMarkerClaimStageOwnerReview => 'Owner review';

  @override
  String get mapMarkerClaimStageDaoReview => 'Governance review';

  @override
  String get mapMarkerClaimStageResolved => 'Resolved';

  @override
  String get mapMarkerSubjectTypeArtwork => 'Artwork';

  @override
  String get mapMarkerSubjectTypeStreetArt => 'Street Art';

  @override
  String get mapMarkerSubjectTypeExhibition => 'Exhibition';

  @override
  String get mapMarkerSubjectTypeInstitution => 'Institution';

  @override
  String get mapMarkerSubjectTypeEvent => 'Event';

  @override
  String get mapMarkerSubjectTypeGroup => 'Group';

  @override
  String get mapMarkerSubjectTypeMisc => 'Misc';

  @override
  String get mapMarkerLayerArtwork => 'Artwork';

  @override
  String get mapMarkerLayerStreetArt => 'Street Art';

  @override
  String get mapMarkerLayerInstitution => 'Institution';

  @override
  String get mapMarkerLayerEvent => 'Event';

  @override
  String get mapMarkerLayerResidency => 'Residency';

  @override
  String get mapMarkerLayerDropReward => 'Drop/Reward';

  @override
  String get mapMarkerLayerArExperience => 'AR experience';

  @override
  String get mapMarkerLayerOther => 'Other';

  @override
  String get mapArtDiscoveredTitle => 'Artwork discovered';

  @override
  String get desktopMapTitleDiscover => 'Discover';

  @override
  String get mapSearchHint => 'Search artworks, artists, institutions…';

  @override
  String get mapClearSearchTooltip => 'Clear search';

  @override
  String get mapHideFiltersTooltip => 'Hide filters';

  @override
  String get mapShowFiltersTooltip => 'Show filters';

  @override
  String get mapSearchMinCharsHint => 'Type at least 2 characters to search';

  @override
  String get mapNoSuggestions => 'No suggestions';

  @override
  String get commonNoResultsFound => 'No results found';

  @override
  String get mapFiltersTitle => 'Filters';

  @override
  String get mapFilterAll => 'All';

  @override
  String get mapFilterNearby => 'Nearby';

  @override
  String get mapFilterAllNearby => 'All nearby';

  @override
  String mapFilterWithinRadiusKm(Object radiusKm) {
    return 'Within $radiusKm km';
  }

  @override
  String get mapFilterDiscovered => 'Discovered';

  @override
  String get mapFilterUndiscovered => 'Undiscovered';

  @override
  String get mapFilterArEnabled => 'AR ready';

  @override
  String get mapFilterFavorites => 'Favorites';

  @override
  String get mapFilterScopeTitle => 'Area';

  @override
  String get mapFilterScopeCurrentViewport => 'Map area';

  @override
  String get mapFilterScopeNearMe => 'Near me';

  @override
  String get mapFilterDiscoveryStatusTitle => 'Discovery status';

  @override
  String get mapFilterAttributesTitle => 'Attributes';

  @override
  String get mapFilterContentLayersTitle => 'Content layers';

  @override
  String mapFilterNearMeRadiusLabel(Object radiusKm) {
    return 'Radius: $radiusKm km';
  }

  @override
  String mapFilterActiveCountLabel(int count) {
    return 'Active filters: $count';
  }

  @override
  String mapFilterVisibleLayerCountLabel(int visible, int total) {
    return '$visible of $total visible';
  }

  @override
  String get mapConstraintsLabel => 'Active map restrictions';

  @override
  String mapConstraintRadius(Object radiusKm) {
    return 'Within $radiusKm km of you';
  }

  @override
  String mapConstraintRadiusNoLocation(Object radiusKm) {
    return 'Within $radiusKm km of you, location needed';
  }

  @override
  String mapConstraintQuery(Object query) {
    return 'Search: $query';
  }

  @override
  String mapConstraintHiddenLayers(int count) {
    return 'Hidden types: $count';
  }

  @override
  String mapConstraintClear(Object label) {
    return 'Clear $label';
  }

  @override
  String get mapConstraintResetAll => 'Reset all';

  @override
  String get mapLayersTitle => 'Map layers';

  @override
  String get mapDiscoveryPathTitle => 'Discovery path';

  @override
  String get mapDiscoveryPathIdleSubtitle => 'Explore nearby art';

  @override
  String get mapDiscoveryPathIdleHint => 'Start a route from the map';

  @override
  String get mapShowListViewTooltip => 'Show list view';

  @override
  String get mapShowGridViewTooltip => 'Show grid view';

  @override
  String get mapSortResultsTooltip => 'Sort results';

  @override
  String get mapCenterOnMeTooltip => 'Center on me';

  @override
  String get mapCenterOnMeLocating => 'Finding your location…';

  @override
  String get mapCenterOnMePermissionDenied =>
      'Allow location access to center the map on you.';

  @override
  String get mapCenterOnMePermissionBlocked =>
      'Location access is blocked for art.kubus. Enable it in app settings to center the map on you.';

  @override
  String get mapCenterOnMePermissionBlockedBrowser =>
      'Location is blocked in this browser. You can allow it in the site settings.';

  @override
  String get mapCenterOnMeServicesDisabled =>
      'Turn on location services to center the map on you.';

  @override
  String get mapCenterOnMeTimedOut =>
      'Finding your location took too long. Try again.';

  @override
  String get mapAddMapMarkerTooltip => 'Add map marker';

  @override
  String get mapToolsTitle => 'Map tools';

  @override
  String get mapAttributionsTitle => 'Map attributions';

  @override
  String get mapZoomInTooltip => 'Zoom in';

  @override
  String get mapIsometricViewEnableTooltip => 'Enable isometric view';

  @override
  String get mapIsometricViewDisableTooltip => 'Disable isometric view';

  @override
  String get mapResetBearingTooltip => 'Point north';

  @override
  String get mapExhibitionsUnavailableToast =>
      'Exhibitions are currently unavailable.';

  @override
  String get mapTutorialStepMapTitle => 'Open art map';

  @override
  String get mapTutorialStepMapBody =>
      'Discover public-space art, exhibitions, institutions, and artist stories on a community-generated cultural map.';

  @override
  String get mapTutorialStepMarkersTitle => 'Cultural markers';

  @override
  String get mapTutorialStepMarkersBody =>
      'Markers can represent artworks, exhibitions, events, institutions, and more. Colors/icons help you spot what\'s what.';

  @override
  String get mapTutorialStepCreateMarkerTitle => 'Add a marker';

  @override
  String get mapTutorialStepCreateMarkerBody =>
      'Tap this to add a marker at the current location (or the last long-press point).';

  @override
  String get mapTutorialStepNearbyTitle => 'Nearby art and places';

  @override
  String get mapTutorialStepNearbyBody =>
      'Browse artworks near you. The list updates as you move and as filters change.';

  @override
  String get mapTutorialStepNearbyDesktopBody =>
      'Open the Nearby panel to browse results near your current area and see details faster.';

  @override
  String get mapTutorialStepTypesTitle => 'Marker types';

  @override
  String get mapTutorialStepTypesDesktopBody =>
      'Use these chips to quickly focus on a category (artworks, events, institutions…).';

  @override
  String get mapTutorialStepFiltersTitle => 'Filters';

  @override
  String get mapTutorialStepFiltersBody =>
      'Use filters to narrow down what you see on the map and in the list.';

  @override
  String get mapTutorialStepFiltersDesktopBody =>
      'Open the Filters panel to refine results (type, distance, discovery status, and more).';

  @override
  String get mapTutorialStepRecenterTitle => 'Recenter';

  @override
  String get mapTutorialStepRecenterBody =>
      'Tap to jump back to your location and keep following you.';

  @override
  String get mapTutorialStepSearchTitle => 'Search';

  @override
  String get mapTutorialStepSearchBody =>
      'Search for artworks, artists, institutions, or places to jump to them quickly.';

  @override
  String get mapNearbyArtTitle => 'Nearby art and places';

  @override
  String mapResultsDiscoveredLabel(Object count, Object percent) {
    return '$count results · $percent% discovered';
  }

  @override
  String get mapEmptyZoomOutAction => 'Zoom out';

  @override
  String get mapEmptyAdjustFiltersAction => 'Adjust filters';

  @override
  String get mapNoLinkedArtworkForMarker =>
      'No linked artwork found for this marker yet.';

  @override
  String get mapCreateMarkerHereTooltip => 'Create marker here';

  @override
  String get mapMarkerDuplicateToast => 'A marker already exists here.';

  @override
  String get mapDistanceHere => 'Here';

  @override
  String get mapDistanceAwaySuffix => ' away';

  @override
  String get commonGetDirections => 'Get directions';

  @override
  String get desktopMapNoArAssetToast =>
      'No AR asset available for this artwork.';

  @override
  String get desktopMapArtworkTypeTitle => 'Artwork type';

  @override
  String get desktopMapArtworkTypeArArt => 'AR art';

  @override
  String get desktopMapArtworkTypeNfts => 'Digital editions';

  @override
  String get desktopMapArtworkTypeModels3d => '3D models';

  @override
  String get desktopMapArtworkTypeSculptures => 'Sculptures';

  @override
  String get desktopMapSortByTitle => 'Sort by';

  @override
  String get desktopMapSortDistance => 'Distance';

  @override
  String get desktopMapSortPopularity => 'Popularity';

  @override
  String get desktopMapSortNewest => 'Newest';

  @override
  String get desktopMapSortRating => 'Rating';

  @override
  String desktopMapDiscoveriesCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count discoveries',
      one: '$count discovery',
    );
    return '$_temp0';
  }

  @override
  String get mapMarkerTypeArtworks => 'Artworks';

  @override
  String get mapMarkerTypeInstitutions => 'Institutions';

  @override
  String get mapMarkerTypeEvents => 'Events';

  @override
  String get mapMarkerTypeResidencies => 'Residencies';

  @override
  String get mapMarkerTypeDrops => 'Drops';

  @override
  String get mapMarkerTypeExperiences => 'Experiences';

  @override
  String get mapMarkerTypeMisc => 'Misc';

  @override
  String get mapMarkerTypeStreetArt => 'Street Art';

  @override
  String get mapSortNearest => 'Nearest';

  @override
  String get mapSortNewest => 'Newest';

  @override
  String get mapSortHighestRewards => 'Most recognition';

  @override
  String get mapSortRarity => 'Rarity';

  @override
  String get mapSortMostViewed => 'Most viewed';

  @override
  String get mapArReadyChipLabel => 'AR ready';

  @override
  String get mapAlreadyDiscoveredTooltip => 'Already discovered';

  @override
  String get mapMarkAsDiscoveredTooltip => 'Mark as discovered';

  @override
  String get arModeScanName => 'Discover';

  @override
  String get arModePlaceName => 'Place';

  @override
  String get arModeViewName => 'Archive';

  @override
  String get arModeCreateName => 'Capture';

  @override
  String get arModeScanDescription =>
      'Identify and discover nearby physical art.';

  @override
  String get arModePlaceDescription =>
      'Place digital artworks into your space.';

  @override
  String get arModeViewDescription =>
      'Explore an existing spatial or 3D archive.';

  @override
  String get arModeCreateDescription =>
      'Document a physical artwork spatially on your device.';

  @override
  String arMarkerNearbyToast(Object name) {
    return 'Marker nearby: $name';
  }

  @override
  String get arInitializingTitle => 'Initializing AR…';

  @override
  String get arReadyStatus => 'AR is ready';

  @override
  String get arSettingUpStatus => 'Setting things up…';

  @override
  String get arNoArtworksYetTitle => 'No artworks yet';

  @override
  String get arNoArtworksYetDescription =>
      'Scan a marker or place an artwork to start building your AR view.';

  @override
  String get arModelLoadedToast => 'AR model loaded';

  @override
  String get arModelLoadFailedToast =>
      'Failed to load AR model. Please try again.';

  @override
  String arPlacingTitle(Object title) {
    return 'Placing: $title';
  }

  @override
  String get arPlacingInstruction => 'Move your device to find a flat surface.';

  @override
  String arModePreviewTitle(Object mode) {
    return '$mode mode';
  }

  @override
  String get arPlaceArtworkFailedToast =>
      'Failed to place artwork. Please try again.';

  @override
  String get arActionPlace => 'Place artwork here';

  @override
  String get arArtworkPlacedToast => 'Artwork placed successfully!';

  @override
  String get arWorksTitle => 'Works in AR';

  @override
  String get arNoWorksInAr => 'No works in AR yet.';

  @override
  String arPlacedLink(Object count) {
    return 'Placed ($count)';
  }

  @override
  String arSelectedArtworkToast(Object title) {
    return 'Selected: $title';
  }

  @override
  String get arNoPlacedArtworksToast =>
      'No artworks placed yet. Try placing some first!';

  @override
  String arPlacedArtworksTitle(Object count) {
    return 'Placed artworks ($count)';
  }

  @override
  String get arArtworkRemovedToast => 'Artwork removed';

  @override
  String get arLocationUnavailableToast =>
      'Current location unavailable. Move your device to calibrate AR tracking.';

  @override
  String get arUnableToReadFileError =>
      'Unable to read file data. Please try another file.';

  @override
  String get arFileSelectionFailedError =>
      'File selection failed. Please try again.';

  @override
  String get arSelectSubjectBeforeMarkerToast =>
      'Select a subject before creating the marker.';

  @override
  String get arAttach3dModelError => 'Attach a 3D model before continuing.';

  @override
  String get arSelectedArtworkUnavailableToast =>
      'Selected artwork is no longer available. Refresh data and try again.';

  @override
  String get arUploadFailedToast => 'Upload failed. Please try again.';

  @override
  String get arMarkerCreatedSwitchToPlaceToast =>
      'AR asset uploaded and marker created. Switching to Place mode.';

  @override
  String get arCreateMarkerFailedToast =>
      'The AR marker was not created. Check your connection and that you can add one to this artwork, then try again.';

  @override
  String arShareText(Object title, Object artist) {
    return 'Check out this artwork on art.kubus!\n\n\"$title\"\nby $artist\n\nAR layers are in development.';
  }

  @override
  String get arShareSuccessToast => 'Artwork shared successfully!';

  @override
  String get arShareFailedToast => 'Share failed. Please try again.';

  @override
  String get commonActions => 'Actions';

  @override
  String get subjectActionsSocialHeading => 'Social';

  @override
  String get subjectActionsSpatialHeading => 'Place and movement';

  @override
  String get subjectActionsMoreHeading => 'More actions';

  @override
  String get subjectActionsProvenanceHeading => 'Provenance';

  @override
  String get subjectSpatialArchiveEmpty => 'No spatial record yet.';

  @override
  String get artworkProvenanceImageCreator => 'Image creator';

  @override
  String get artworkProvenanceLicense => 'Image license';

  @override
  String get artworkProvenanceCredit => 'Image credit';

  @override
  String get artworkProvenanceSource => 'Image source';

  @override
  String get commonCurrentlyOn => 'Currently ON';

  @override
  String get commonCurrentlyOff => 'Currently OFF';

  @override
  String get commonOk => 'OK';

  @override
  String get commonDidNotLoad => 'This did not load.';

  @override
  String get commonOffline => 'You are offline.';

  @override
  String get homeNothingCounted => 'Nothing counted yet.';

  @override
  String get homeGuestNotCounted =>
      'Without an account there is nothing to count here yet.';

  @override
  String get homeNumbersNotCounted =>
      'Your numbers are not counted for this account yet.';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonJustNow => 'Just now';

  @override
  String commonMinutesAgo(num minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '${minutes}m ago',
      one: '1m ago',
    );
    return '$_temp0';
  }

  @override
  String commonHoursAgo(num hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '${hours}h ago',
      one: '1h ago',
    );
    return '$_temp0';
  }

  @override
  String commonDaysAgo(num days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '${days}d ago',
      one: '1d ago',
    );
    return '$_temp0';
  }

  @override
  String commonWeeksAgo(num weeks) {
    String _temp0 = intl.Intl.pluralLogic(
      weeks,
      locale: localeName,
      other: '${weeks}w ago',
      one: '1w ago',
    );
    return '$_temp0';
  }

  @override
  String get commonTba => 'TBA';

  @override
  String get commonUntitled => 'Untitled';

  @override
  String get commonDigital => 'Digital';

  @override
  String get commonArtwork => 'Artwork';

  @override
  String get commonEvent => 'Event';

  @override
  String get commonUndo => 'Undo';

  @override
  String get savedItemsArtworkLabel => 'artworks';

  @override
  String get savedItemsEventLabel => 'events';

  @override
  String get savedItemsCollectionLabel => 'collections';

  @override
  String get savedItemsExhibitionLabel => 'exhibitions';

  @override
  String get savedItemsPostLabel => 'posts';

  @override
  String get savedItemsArtistLabel => 'artists';

  @override
  String get savedItemsInstitutionLabel => 'institutions';

  @override
  String get savedItemsFilterPlaces => 'Places';

  @override
  String get savedItemsGroupLabel => 'groups';

  @override
  String get savedItemsMarkerLabel => 'markers';

  @override
  String get savedItemsLoadMoreButton => 'Load more';

  @override
  String get messagesTitle => 'Messages';

  @override
  String get messagesAttachTooltip => 'Attach a file';

  @override
  String get messagesGroupNoOwner => 'The group has no owner now.';

  @override
  String get messagesNewTitle => 'New message';

  @override
  String get messagesNewTitleShort => 'New';

  @override
  String get messagesToLabel => 'To';

  @override
  String get messagesToHint => 'Name or username';

  @override
  String get messagesStartConversation => 'Start conversation';

  @override
  String get messagesCreateGroup => 'Create group';

  @override
  String get messagesNeedsMember => 'Add a name or username first.';

  @override
  String get messagesNotSentRetry => 'Not sent. Try again';

  @override
  String get messagesWriteFirst => 'Write the first message.';

  @override
  String get messagesDayYesterday => 'Yesterday';

  @override
  String messagesUnreadCount(int count) {
    return '$count unread';
  }

  @override
  String get messagesGuestTitle => 'Sign in to write to people';

  @override
  String get messagesGuestDescription =>
      'You can write to artists, institutions and other members once you are signed in.';

  @override
  String get messagesLoadFailed => 'Your messages did not load.';

  @override
  String get messagesEmptyNoConversationsDescription =>
      'Your private conversations with artists, institutions and other members appear here.';

  @override
  String get messagesEmptyStartChatAction => 'Start a chat';

  @override
  String get messagesFallbackGroupTitle => 'Group';

  @override
  String get messagesFallbackConversationTitle => 'Conversation';

  @override
  String get messagesCreateConversationTitleOptionalLabel => 'Title (optional)';

  @override
  String get messagesCreateConversationGroupAvatarOptionalLabel =>
      'Group picture (optional)';

  @override
  String get messagesCreateConversationIsGroupLabel => 'Group';

  @override
  String messagesReplyingToLabel(Object name) {
    return 'Replying to $name';
  }

  @override
  String get messagesCreatedNewGroupChatToast => 'Created a new group chat.';

  @override
  String get messagesUploadingAvatarToast => 'Uploading avatar…';

  @override
  String get messagesAvatarUpdatedToast => 'Avatar updated.';

  @override
  String get messagesUpdateAvatarFailedToast =>
      'Unable to update avatar right now.';

  @override
  String get messagesMenuAddMember => 'Add member';

  @override
  String get messagesMenuRenameConversation => 'Rename conversation';

  @override
  String get messagesMenuChangeGroupAvatar => 'Change group avatar';

  @override
  String get messagesMenuDeleteConversation => 'Delete conversation';

  @override
  String get messagesMessageCopiedToClipboardToast =>
      'Message copied to clipboard';

  @override
  String get messagesDeleteConversationTitle => 'Delete conversation';

  @override
  String get messagesDeleteConversationBody =>
      'It is deleted for you only. The other person keeps it, and what they write there will not reach you.';

  @override
  String get messagesDeleteConversationSuccessToast => 'Conversation deleted.';

  @override
  String get messagesDeleteConversationFailedToast =>
      'Unable to delete conversation right now.';

  @override
  String get messagesAttachmentDefaultFilename => 'attachment';

  @override
  String get messagesAttachmentFailedToLoadImage => 'Failed to load image';

  @override
  String get messagesAttachmentVideoLabel => 'Video';

  @override
  String get messagesAttachmentPlayVideoButton => 'Play Video';

  @override
  String get messagesAttachmentDownloadButton => 'Download';

  @override
  String get messagesTypeMessageHint => 'Type a message…';

  @override
  String get messagesConversationRemoved =>
      'This conversation is no longer available.';

  @override
  String get messagesLeaveGroup => 'Leave group';

  @override
  String get messagesLeaveGroupConfirm =>
      'You will get no more of its messages, and the group goes from your list. If the group is yours, you hand it over to another member first.';

  @override
  String get messagesOnlyOwner => 'Only the group owner can do that.';

  @override
  String get messagesNotGroup => 'This is not a group.';

  @override
  String get messagesMemberGone => 'That person is no longer in the group.';

  @override
  String get messagesHandOverFirst =>
      'Hand the group over to someone else before you leave.';

  @override
  String get messagesMemberActionUnavailable =>
      'That is not possible right now. Nothing changed.';

  @override
  String get messagesOlderLoading => 'Loading earlier messages…';

  @override
  String get messagesOlderRetry => 'Earlier messages did not load. Try again';

  @override
  String get messagesTypeMessageShort => 'Message';

  @override
  String get messagesAddMemberDialogTitle => 'Add member';

  @override
  String get messagesAddMemberDialogLoadFailedTitle => 'Unable to load member';

  @override
  String get messagesAddMemberDialogLoadFailedBody =>
      'We couldn\'t load this user right now. Please try again.';

  @override
  String get messagesConversationMembersTitle => 'Conversation members';

  @override
  String get messagesMemberLabel => 'Member';

  @override
  String get messagesMemberOptionsTitle => 'Member options';

  @override
  String messagesMemberOptionsBody(Object displayName) {
    return 'What would you like to do with $displayName?';
  }

  @override
  String get messagesTransferOwnershipAction => 'Transfer ownership';

  @override
  String get messagesRemoveMemberAction => 'Remove member';

  @override
  String get messagesTransferOwnershipTitle => 'Transfer ownership';

  @override
  String messagesTransferOwnershipBody(Object displayName) {
    return 'Transfer ownership to $displayName?';
  }

  @override
  String get messagesOwnershipTransferredToast => 'Ownership transferred.';

  @override
  String get messagesTransferFailedToast => 'Transfer failed.';

  @override
  String get messagesManageMemberAction => 'Manage';

  @override
  String get messagesRenameConversationTitle => 'Rename conversation';

  @override
  String get messagesRenameConversationHint => 'Enter a new name';

  @override
  String get messagesRenameConversationFieldLabel => 'Conversation name';

  @override
  String get userProfileTitle => 'Profile';

  @override
  String get userProfileNotFound => 'User not found';

  @override
  String get userProfileNotFoundDescription =>
      'This profile may have been deleted or doesn\'t exist.';

  @override
  String get userProfileShareTooltip => 'Share';

  @override
  String get userProfileMoreTooltip => 'More';

  @override
  String get userProfileSharedToast => 'Profile shared!';

  @override
  String userProfileJoinedLabel(Object date) {
    return 'Joined $date';
  }

  @override
  String get userProfileJoinedRecentlyLabel => 'Joined recently';

  @override
  String get userProfileMessageButtonLabel => 'Message';

  @override
  String get userProfileArtistPortfolioTitle => 'Artist portfolio';

  @override
  String get userProfileInstitutionHighlightsDesktopSubtitle =>
      'Featured exhibitions and programs';

  @override
  String get userProfileArtistPortfolioDesktopSubtitle =>
      'Latest artworks and collections';

  @override
  String get userProfileNoCreatorContentTitle => 'No content available';

  @override
  String get userProfileNoInstitutionContentDescription =>
      'No exhibitions or programs to display yet';

  @override
  String get userProfileNoArtistContentDescription =>
      'No artworks or collections to display yet';

  @override
  String get userProfileFollowButton => 'Follow';

  @override
  String get userProfileFollowingButton => 'Following';

  @override
  String get userProfileSignInToFollowToast =>
      'Please sign in to follow creators.';

  @override
  String get userProfileFollowUpdateFailedToast =>
      'Could not update follow status. Please try again.';

  @override
  String userProfileNowFollowingToast(Object name) {
    return 'Following $name';
  }

  @override
  String userProfileUnfollowedToast(Object name) {
    return 'Unfollowed $name';
  }

  @override
  String get userProfilePostsStatLabel => 'Posts';

  @override
  String get userProfileFollowersStatLabel => 'Followers';

  @override
  String get userProfileFollowingStatLabel => 'Following';

  @override
  String get profileViewedFollowingCountLabel => 'Following';

  @override
  String get userProfileNoFollowersTitle => 'No followers yet';

  @override
  String get userProfileNoFollowersDescription =>
      'Share your profile to gain followers';

  @override
  String get userProfileFollowersLoadFailedMessage =>
      'Failed to load followers.';

  @override
  String get userProfileNoFollowingTitle => 'Not following anyone';

  @override
  String get userProfileNoFollowingDescription =>
      'Discover artists in the Community tab';

  @override
  String get userProfileFollowingLoadFailedMessage =>
      'Failed to load following.';

  @override
  String get userProfileMessageLoginRequiredToast =>
      'Please log in to message this user.';

  @override
  String get userProfileConversationOpenFailedToast =>
      'Could not open conversation.';

  @override
  String get messagingRecipientUnavailableToast =>
      'You cannot message this account.';

  @override
  String get userProfileConversationOpenGenericErrorToast =>
      'Failed to open conversation. Please try again.';

  @override
  String get userProfileAchievementsTitle => 'Badges';

  @override
  String get profileBadgesVerificationTitle => 'Profile badges';

  @override
  String get walletBadgesVerificationTitle => 'Wallet badges';

  @override
  String get walletBadgesVerificationSubtitle =>
      'Badges linked to this wallet and its activity on art.kubus.';

  @override
  String get profileAchievementsPreviewTitle => 'Badges';

  @override
  String get profileAchievementsPreviewSubtitle =>
      'Milestones recognized through activity across art.kubus.';

  @override
  String userProfileAchievementsProgressLabel(Object completed, Object total) {
    return '$completed of $total unlocked';
  }

  @override
  String userProfileAchievementsEmptyTitle(Object name) {
    return '$name hasn\'t unlocked any badges yet.';
  }

  @override
  String get userProfileAchievementsEmptyDescription =>
      'Start exploring to unlock badges';

  @override
  String get userProfileAchievementCompletedLabel => 'Completed';

  @override
  String get userProfilePostsTitle => 'Posts';

  @override
  String userProfileRecentActivitySubtitle(Object name) {
    return 'Recent activity from $name';
  }

  @override
  String get userProfilePostsLoadFailedTitle => 'Could not load posts';

  @override
  String get userProfilePostsLoadFailedDescription => 'Failed to load posts.';

  @override
  String get userProfilePostsLoadMoreFailedDescription =>
      'Failed to load more posts.';

  @override
  String get userProfileNoPostsTitle => 'No posts yet';

  @override
  String userProfileNoPostsDescription(Object name) {
    return '$name hasn\'t shared any posts so far.';
  }

  @override
  String get userProfileNoMorePostsLabel => 'No more posts';

  @override
  String get userProfileViewAllPostsLabel => 'View all posts';

  @override
  String get userProfileArtistHighlightsTitle => 'Artist highlights';

  @override
  String userProfileArtistHighlightsSubtitle(Object name) {
    return 'Latest drops from $name.';
  }

  @override
  String get userProfileInstitutionHighlightsTitle => 'Institution highlights';

  @override
  String userProfileInstitutionHighlightsSubtitle(Object name) {
    return 'Programs and collections curated by $name.';
  }

  @override
  String get userProfileArtworksTitle => 'Artworks';

  @override
  String get profilePublicArtAddedTitle => 'Public art added';

  @override
  String get profilePublicArtAddedSubtitle =>
      'Artworks this profile documented on the map. They are credited to their own artists.';

  @override
  String get profileAuthoredArtworksCountLabel => 'Authored artworks';

  @override
  String get userProfileCollectionsTitle => 'Collections';

  @override
  String get userProfileEventsTitle => 'Events';

  @override
  String userProfileEventsSubtitleFeaturing(Object name) {
    return 'Upcoming experiences featuring $name.';
  }

  @override
  String userProfileNoUpcomingEventsYetLabel(Object name) {
    return 'No upcoming events from $name just yet.';
  }

  @override
  String userProfileNoArtworksYetLabel(Object name) {
    return '$name hasn\'t published any artworks yet.';
  }

  @override
  String userProfileNoCollectionsYetLabel(Object name) {
    return '$name hasn\'t curated collections yet.';
  }

  @override
  String userProfileNoItemsTitle(Object title) {
    return 'No $title';
  }

  @override
  String userProfileLikesLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count likes',
      one: '1 like',
    );
    return '$_temp0';
  }

  @override
  String userProfileArtworksCountLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count artworks',
      one: '1 artwork',
    );
    return '$_temp0';
  }

  @override
  String userProfileCuratedByLabel(Object name) {
    return 'Curated by $name';
  }

  @override
  String get userProfileCollectionFallbackTitle => 'Collection';

  @override
  String get userProfileEventFallbackTitle => 'Event';

  @override
  String get collectionSettingsTitle => 'Collection Settings';

  @override
  String get artistStudioCreatePrompt => 'What would you like to create?';

  @override
  String get artistStudioCreateOptionArtworkTitle => 'Create artwork';

  @override
  String get artistStudioCreateOptionArtworkSubtitle =>
      'Upload media, set details, and publish.';

  @override
  String get artworkCreatorInviteSentSingular =>
      'Artwork created. 1 invite sent.';

  @override
  String artworkCreatorInviteSentPlural(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Artwork created. $count invites sent.',
      one: 'Artwork created. $count invite sent.',
    );
    return '$_temp0';
  }

  @override
  String get artworkCreatorInviteFailedSingular =>
      'Artwork created. 1 invite could not be sent.';

  @override
  String artworkCreatorInviteFailedPlural(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Artwork created. $count invites could not be sent.',
      one: 'Artwork created. $count invite could not be sent.',
    );
    return '$_temp0';
  }

  @override
  String artworkCreatorInvitePartialResult(int sent, int failed) {
    return 'Artwork created. $sent invite(s) sent, $failed failed.';
  }

  @override
  String get artworkCreatorCollaborationQueuedSubtitle =>
      'Queue invites before publishing.';

  @override
  String get artworkCreatorCollaborationManageSubtitle =>
      'Manage collaborators without leaving the creator.';

  @override
  String get artworkCreatorCollaborationUnavailableSubtitle =>
      'Collaboration is unavailable.';

  @override
  String get artworkCreatorCollaborationLockedMessage =>
      'Once the artwork is saved, collaborators can be invited here without leaving the creator.';

  @override
  String get artworkCreatorOpenArSetup => 'Open AR setup';

  @override
  String get artworkCreatorSaveFirstToUnlockAr => 'Save first to unlock AR';

  @override
  String get artworkCreatorDraftSavedBadge => 'Draft saved';

  @override
  String get artworkCreatorSavedWorkspaceSubtitle =>
      'Draft saved. Collaboration and AR are available in-context.';

  @override
  String get artworkCreatorArSetupAction => 'AR setup';

  @override
  String get artworkCreatorShellDraftSubtitle =>
      'Compose the artwork, then unlock collaboration and AR from the sidebar.';

  @override
  String get artworkCreatorLiveWorkspaceSubtitle =>
      'The artwork is live and can still be refined from this workspace.';

  @override
  String get artistStudioCreateOptionCollectionTitle => 'Create collection';

  @override
  String get artistStudioCreateOptionCollectionSubtitle =>
      'Curate a set of artworks into a collection.';

  @override
  String get collectionCreatorTitle => 'Create collection';

  @override
  String get collectionCreatorNameRequiredError =>
      'Collection name is required';

  @override
  String get collectionCreatorCreateFailed => 'Failed to create collection.';

  @override
  String get collectionCreatorCreateFailedWithError =>
      'Failed to create collection. Please try again.';

  @override
  String get collectionCreatorShellDraftSubtitle =>
      'Shape the collection, then save it to unlock collaboration.';

  @override
  String get collectionCreatorShellSavedSubtitle =>
      'Collection saved. Keep curating or invite collaborators in-context.';

  @override
  String get collectionCreatorReadyBasicsLabel => 'Basics complete';

  @override
  String get collectionCreatorReadyBasicsDescription =>
      'Name and description are filled in.';

  @override
  String get collectionCreatorReadyCoverLabel => 'Cover image added';

  @override
  String get collectionCreatorReadyCoverComplete =>
      'Collection cover is ready.';

  @override
  String get collectionCreatorReadyCoverPending =>
      'Optional, but strongly recommended on desktop.';

  @override
  String get collectionCreatorReadySelectionLabel => 'Artwork selection ready';

  @override
  String collectionCreatorReadySelectionComplete(int count) {
    return '$count artwork(s) selected.';
  }

  @override
  String get collectionCreatorReadySelectionPending =>
      'Choose artworks to anchor the collection.';

  @override
  String get collectionCreatorReadyVisibilityLabel => 'Visibility chosen';

  @override
  String get collectionCreatorReadyVisibilityPublic =>
      'Public collection visible to everyone.';

  @override
  String get collectionCreatorReadyVisibilityPrivate =>
      'Private collection is still available to collaborators.';

  @override
  String get collectionCreatorStatusSavedSubtitle => 'Saved collection';

  @override
  String get collectionCreatorStatusDraftSubtitle => 'Draft in progress';

  @override
  String get collectionCreatorSummaryIdLabel => 'Collection ID';

  @override
  String get collectionCreatorSummaryNotCreatedYet => 'Not created yet';

  @override
  String get collectionCreatorSummarySelectedArtworksLabel =>
      'Selected artworks';

  @override
  String get collectionCreatorSummaryVisibilityLabel => 'Visibility';

  @override
  String get collectionCreatorReadinessTitle => 'Readiness';

  @override
  String get collectionCreatorReadinessSubtitle =>
      'A quick sanity check before saving.';

  @override
  String get collectionCreatorQuickActionsTitle => 'Quick actions';

  @override
  String get collectionCreatorQuickActionsSubtitle =>
      'Keep the workflow in this creator.';

  @override
  String get collectionCreatorQuickActionUpdate => 'Update collection';

  @override
  String get collectionCreatorQuickActionSave => 'Save collection';

  @override
  String get collectionCreatorQuickActionOpen => 'Open collection';

  @override
  String get collectionCreatorCollaborationReadySubtitle =>
      'Invite co-curators without leaving the workspace.';

  @override
  String get collectionCreatorCollaborationLockedSubtitle =>
      'Save once to unlock collaboration.';

  @override
  String get collectionCreatorCollaborationLockedMessage =>
      'Once saved, collaborators can be invited here so curation stays in context.';

  @override
  String get collectionCreatorSavedInfoBox =>
      'Collection saved. Collaboration is available from the sidebar, and you can keep refining the selection below.';

  @override
  String get collectionCreatorPartialSuccessToast =>
      'The collection may have been created, but it could not be resolved locally yet. Refresh your collections before adding artworks.';

  @override
  String get collectionCreatorPartialSuccessInfoBox =>
      'The server accepted the collection, but no collection ID was returned. Check your collections or refresh before attaching artworks.';

  @override
  String get collectionCreatorPartialSuccessArtworkAttachmentInfo =>
      'Selected artworks were not attached because the collection ID is not available yet.';

  @override
  String get collectionCreatorPartialSuccessArtworkAttachmentFailedToast =>
      'Collection saved, but selected artworks could not be attached. Open the collection and try adding them again.';

  @override
  String get collectionCreatorConnectWalletLabel =>
      'Connect a wallet to load and curate your artwork library inside this collection creator.';

  @override
  String get collectionCreatorArtworkLibraryLoadingLabel =>
      'Your artwork library is still loading. If the backend is slow, you can keep editing the collection basics and come back here.';

  @override
  String get collectionCreatorArtworkLibraryPlaceholderLabel =>
      'Load your artwork library to select pieces for this collection. This keeps the first open lighter and avoids unnecessary API calls.';

  @override
  String get collectionCreatorLoadingLibraryLabel => 'Loading library…';

  @override
  String get collectionCreatorLoadArtworkLibraryLabel => 'Load artwork library';

  @override
  String get collectionCreatorArtworkSelectedLabel => 'Selected';

  @override
  String get collectionCreatorArtworkAddLabel => 'Add';

  @override
  String get collectionCreatorNoArtworksAvailable =>
      'No artworks available matching your search.';

  @override
  String get collectionCreatorSearchArtworksLabel => 'Search';

  @override
  String get collectionCreatorSearchArtworksHint =>
      'Find artworks by title or description...';

  @override
  String get collectionCreatorAddArtworksTitle =>
      'Add artworks to your collection';

  @override
  String get collectionDetailLoadFailedMessage =>
      'Failed to load collection details. Please try again.';

  @override
  String get collectionDetailNoArtworksYet => 'No artworks yet.';

  @override
  String get collectionDetailAddArtwork => 'Add Artwork';

  @override
  String get collectionDetailManage => 'Manage';

  @override
  String get collectionDetailArtworks => 'Artworks';

  @override
  String get collectionDetailDescription => 'Description';

  @override
  String get collectionDetailByYou => 'by You';

  @override
  String get collectionDetailSharingToast => 'Sharing collection...';

  @override
  String get collectionDetailOpeningEditorToast =>
      'Opening collection editor...';

  @override
  String get collectionDetailAddArtworkFailedToast =>
      'Failed to add artwork to collection. Please try again.';

  @override
  String get collectionDetailRemoveArtworkFailedToast =>
      'Failed to remove artwork from collection. Please try again.';

  @override
  String get collectionSettingsBasicInfo => 'Basic Information';

  @override
  String get collectionSettingsName => 'Collection Name';

  @override
  String get collectionSettingsNameHint => 'Enter collection name';

  @override
  String get collectionSettingsDescriptionLabel => 'Description';

  @override
  String get collectionSettingsDescriptionHint => 'Describe your collection...';

  @override
  String get collectionSettingsCategory => 'Category';

  @override
  String get collectionSettingsPrivacy => 'Privacy Settings';

  @override
  String get collectionSettingsPublic => 'Public Collection';

  @override
  String get collectionSettingsPublicSubtitle =>
      'Make this collection visible to everyone';

  @override
  String get collectionSettingsCollaboration => 'Collaboration';

  @override
  String get collectionSettingsAllowContributions => 'Allow Contributions';

  @override
  String get collectionSettingsAllowContributionsSubtitle =>
      'Let other artists contribute to this collection';

  @override
  String get collectionSettingsNotifications => 'Notifications';

  @override
  String get collectionSettingsUpdates => 'Collection Updates';

  @override
  String get collectionSettingsUpdatesSubtitle =>
      'Get notified when artworks are added or removed';

  @override
  String get collectionSettingsDangerZone => 'Danger Zone';

  @override
  String get collectionSettingsDeleteTitle => 'Delete Collection';

  @override
  String get collectionSettingsDeleteWarning =>
      'Once you delete a collection, there is no going back. This action cannot be undone.';

  @override
  String get collectionSettingsDeleteButton => 'Delete Collection';

  @override
  String collectionSettingsSavedToast(Object name) {
    return 'Collection settings saved for \"$name\"';
  }

  @override
  String get collectionSettingsSaveFailedToast =>
      'Failed to save collection settings. Please try again.';

  @override
  String get collectionSettingsDeleteDialogTitle => 'Delete Collection';

  @override
  String collectionSettingsDeleteDialogContent(Object name) {
    return 'Are you sure you want to delete \"$name\"? This action cannot be undone.';
  }

  @override
  String get collectionSettingsDeletedToast => 'Collection deleted';

  @override
  String get userProfileMoreOptionsBlockUser => 'Block user';

  @override
  String get userProfileMoreOptionsReportUser => 'Report user';

  @override
  String get userProfileMoreOptionsCopyLink => 'Copy profile link';

  @override
  String get userProfileLinkCopiedToast => 'Profile link copied to clipboard';

  @override
  String userProfileBlockDialogTitle(Object name) {
    return 'Block $name?';
  }

  @override
  String get userProfileBlockDialogDescription =>
      'Their posts will be hidden from your feed on this device.';

  @override
  String get userProfileUnableToBlockToast => 'Unable to block user.';

  @override
  String get userProfileBlockFailedToast =>
      'Failed to block user. Please try again.';

  @override
  String userProfileBlockedToast(Object name) {
    return 'Blocked $name';
  }

  @override
  String get userProfileBlockButtonLabel => 'Block';

  @override
  String userProfileReportDialogTitle(Object name) {
    return 'Report $name';
  }

  @override
  String get userProfileReportDialogQuestion =>
      'Why are you reporting this user?';

  @override
  String get userProfileReportReasonSpam => 'Spam';

  @override
  String get userProfileReportReasonInappropriate => 'Inappropriate content';

  @override
  String get userProfileReportReasonHarassment => 'Harassment';

  @override
  String get userProfileReportReasonOther => 'Other';

  @override
  String get userProfileReportSubmittedToast =>
      'Report submitted. Thank you for your feedback.';

  @override
  String get arDetailModelLabel => 'Model';

  @override
  String get arDetailScaleLabel => 'Scale';

  @override
  String get arDetailPlacedLabel => 'Placed';

  @override
  String get arShareButtonLabel => 'Share';

  @override
  String get arLikeButtonLabel => 'Like';

  @override
  String get arLikedButtonLabel => 'Liked';

  @override
  String get arSaveButtonLabel => 'Save';

  @override
  String get arSavedButtonLabel => 'Saved';

  @override
  String get arLikeAddedToast => 'Added to your likes!';

  @override
  String get arLikeRemovedToast => 'Removed from likes';

  @override
  String get arSaveAddedToast => 'Saved to your collection!';

  @override
  String get arSaveRemovedToast => 'Removed from saved items';

  @override
  String get arNotSupportedTitle => 'AR not supported';

  @override
  String get arNotSupportedMessage =>
      'Your device does not support AR features.';

  @override
  String get arPermissionHeading => 'AR needs your camera.';

  @override
  String get arPermissionBody =>
      'art.kubus uses it to read codes and to place works around you.';

  @override
  String get arPermissionAllow => 'Allow camera';

  @override
  String get arPermissionOpenSettings => 'Open phone settings';

  @override
  String get arPermissionRestricted =>
      'This device does not let apps use the camera.';

  @override
  String get arUnsupportedHeading => 'This device cannot show AR.';

  @override
  String get arUnsupportedBody => 'You can still find the works on the map.';

  @override
  String get arInitializationFailedTitle => 'AR did not start.';

  @override
  String get arInitializationFailedMessage =>
      'Check that art.kubus may use the camera, then try again.';

  @override
  String get arSessionStoppedTitle => 'AR stopped.';

  @override
  String get arSessionStoppedMessage => 'Try again.';

  @override
  String get commonRequired => 'required';

  @override
  String commonFileSizeKb(String value) {
    return '$value KB';
  }

  @override
  String commonFileSizeMb(String value) {
    return '$value MB';
  }

  @override
  String get arCreateUploadTitle => 'Upload AR asset';

  @override
  String get arCreateUploadSubtitle =>
      'Link an existing artwork, upload a 3D model (GLB/GLTF/USDZ), and we\'ll enrich its AR marker.';

  @override
  String get arCreateSubjectTypeLabel => 'Subject type';

  @override
  String arCreateSubjectLabel(String subjectType) {
    return '$subjectType *';
  }

  @override
  String arCreateDefaultDescription(String title) {
    return 'Marker for $title';
  }

  @override
  String arCreateNoSubjectsAvailable(String subjectTypeLower) {
    return 'No ${subjectTypeLower}s available. Use the respective module to create one first.';
  }

  @override
  String get arCreateMarkerTitleLabel => 'Marker title *';

  @override
  String get arCreateTitleRequiredError => 'Title is required';

  @override
  String get arCreateTitleMinLengthError =>
      'Title must be at least 3 characters';

  @override
  String get arCreateDescriptionLabel => 'Description *';

  @override
  String get arCreateDescriptionRequiredError => 'Description is required';

  @override
  String get arCreateDescriptionMinLengthError =>
      'Describe the experience in at least 10 characters';

  @override
  String get arCreateCategoryLabel => 'Category';

  @override
  String get arCreateAttach3dAssetTitle => 'Attach 3D asset';

  @override
  String get arCreateSelectModelButton => 'Select GLB / GLTF / USDZ';

  @override
  String get arCreateReplaceModelButton => 'Replace model';

  @override
  String get arCreatePublicMarkerTitle => 'Public marker';

  @override
  String get arCreatePublicMarkerSubtitle => 'Visible to nearby explorers';

  @override
  String get arCreateUploadingLabel => 'Uploading…';

  @override
  String get arCreateUploadAndCreateButton => 'Upload & create marker';

  @override
  String get arSettingsTitle => 'AR settings';

  @override
  String get arFlashControlTitle => 'Flash control';

  @override
  String get arFlashNotAvailableToast =>
      'Flash is not available on this device.';

  @override
  String arModelScaleLabel(Object percent) {
    return 'Model scale: $percent%';
  }

  @override
  String get arClearAllArtworksTitle => 'Clear all artworks';

  @override
  String get arAllArtworksClearedToast => 'All artworks cleared';

  @override
  String get arResetSessionTitle => 'Reset AR session';

  @override
  String get arResetSessionSubtitle => 'Restart AR tracking';

  @override
  String get arSessionResetToast => 'AR session reset';

  @override
  String get connectWalletSecureAccessTitle => 'Secure your wallet';

  @override
  String get connectWalletChooseTitle => 'Connect wallet';

  @override
  String get connectWalletChooseDescription =>
      'Choose how to set up your account wallet. Create or import a local recovery phrase, or connect an external wallet for signing.';

  @override
  String get connectWalletOptionWalletConnectTitle => 'Connect external wallet';

  @override
  String get connectWalletOptionWalletConnectDescription =>
      'Use Phantom, Solflare, Backpack, or another compatible Solana wallet without importing a recovery phrase';

  @override
  String get connectWalletOptionSignInTitle => 'Sign in';

  @override
  String get connectWalletOptionSignInDescription =>
      'Sign in with your e-mail and password';

  @override
  String get connectWalletOptionRegisterTitle => 'Register account';

  @override
  String get connectWalletOptionRegisterDescription =>
      'Register with your e-mail or Google account';

  @override
  String get connectWalletHybridHelpLink => 'What\'s WalletConnect?';

  @override
  String get connectWalletLinkExistingTitle => 'Link existing wallet';

  @override
  String get connectWalletAdvancedBadge => 'Advanced';

  @override
  String get connectWalletImportTitle => 'Import wallet';

  @override
  String get connectWalletImportDescription =>
      'Enter the 12-word recovery phrase to restore a wallet from another device and reconnect your art.kubus account.';

  @override
  String get connectWalletImportHint => 'Enter 12 words separated by spaces';

  @override
  String get connectWalletImportWarning =>
      'Never share your recovery phrase. Anyone with it can take control of your wallet and the access tied to it.';

  @override
  String get connectWalletImportButton => 'Import wallet';

  @override
  String get connectWalletImportEmptyMnemonicError =>
      'Please enter your recovery phrase';

  @override
  String connectWalletImportInvalidMnemonicWordCountError(Object count) {
    return 'Expected 12 words, got $count.';
  }

  @override
  String connectWalletImportSuccessToast(Object prefix) {
    return 'Wallet imported: $prefix…';
  }

  @override
  String get connectWalletImportFailedToast =>
      'Wallet import failed. Please try again.';

  @override
  String get connectWalletCreateTitle => 'Create a new wallet';

  @override
  String get connectWalletCreateDescription =>
      'We will create a new wallet you control on this device for your art.kubus account. Back up the recovery phrase right away to protect long-term access.';

  @override
  String get connectWalletCreateMissingBackupError =>
      'Created wallet is missing backup details.';

  @override
  String get connectWalletCreateInfoTitle => 'Important';

  @override
  String get connectWalletCreateInfoBody =>
      'Write down the recovery phrase and store it safely offline. It is essential for restoring this wallet, and we cannot recover it for you.';

  @override
  String get connectWalletCreateWarning =>
      'By continuing, you confirm that you understand how important the recovery phrase is.';

  @override
  String get connectWalletCreateGenerateButton => 'Generate wallet';

  @override
  String get connectWalletCreateAlreadyHaveWalletPrefix =>
      'Already have a wallet?';

  @override
  String get connectWalletCreateAlreadyHaveWalletLink => 'Import it';

  @override
  String get connectWalletCreateSuccessToast =>
      'Wallet created and profile set up.';

  @override
  String get connectWalletCreateFailedToast =>
      'Failed to create wallet. Please try again.';

  @override
  String get connectWalletMnemonicDialogTitle => 'Save your recovery phrase';

  @override
  String get connectWalletMnemonicDialogWarning =>
      'Write this down and keep it safe!';

  @override
  String get connectWalletMnemonicDialogConfirmPrompt =>
      'Confirm by typing your recovery phrase:';

  @override
  String get connectWalletMnemonicDialogConfirmHint =>
      'Paste or type your recovery phrase';

  @override
  String connectWalletMnemonicDialogAddressLabel(Object address) {
    return 'Your wallet address: $address';
  }

  @override
  String get connectWalletMnemonicDialogConfirmButton => 'I\'ve saved it';

  @override
  String get connectWalletConnectedTitle => 'Wallet connected';

  @override
  String get connectWalletConnectedDescription =>
      'Your account wallet is now connected to art.kubus. It supports long-term access, digital ownership, and upcoming features for artists, institutions, and community participation.';

  @override
  String get connectWalletConnectedStartExploringButton => 'Start exploring';

  @override
  String get connectWalletConnectedDisconnectButton => 'Disconnect wallet';

  @override
  String get connectWalletWeb3GuideTitle => 'What\'s a wallet?';

  @override
  String get connectWalletWeb3GuideDescription =>
      'Your account wallet keeps access and ownership in your hands. It also enables features that need proof of ownership, without giving your keys to us:';

  @override
  String get connectWalletWeb3GuideFeatureSecureTitle => 'You stay in control';

  @override
  String get connectWalletWeb3GuideFeatureSecureDescription =>
      'You control the keys, not us';

  @override
  String get connectWalletWeb3GuideFeatureNftsTitle => 'Digital editions';

  @override
  String get connectWalletWeb3GuideFeatureNftsDescription =>
      'Collect and keep digital works connected to artists and places';

  @override
  String get connectWalletWeb3GuideFeatureGovernanceTitle => 'Community';

  @override
  String get connectWalletWeb3GuideFeatureGovernanceDescription =>
      'Take part in community decisions and future platform rights';

  @override
  String get connectWalletWeb3GuideFeatureDefiTitle => 'Portable access';

  @override
  String get connectWalletWeb3GuideFeatureDefiDescription =>
      'Use the same wallet across future art.kubus and compatible ecosystem features';

  @override
  String get connectWalletWeb3GuideGotItButton => 'Got it!';

  @override
  String get connectWalletWalletConnectTitle => 'Connect external wallet';

  @override
  String get connectWalletWalletConnectDescription =>
      'Connect a Solana wallet for signing. On web, compatible browser wallets are preferred automatically before falling back to the full Reown wallet list.';

  @override
  String get connectWalletWalletConnectSupportedTitle => 'Supported wallets';

  @override
  String get connectWalletWalletConnectSupportedList =>
      'Phantom, Solflare, Backpack, and other compatible Solana wallets';

  @override
  String get connectWalletWalletConnectHowToTitle => 'How it works';

  @override
  String get connectWalletWalletConnectStep1 => 'Choose your wallet';

  @override
  String get connectWalletWalletConnectStep2 => 'Approve the Solana connection';

  @override
  String get connectWalletWalletConnectStep3 => 'Return to art.kubus to finish';

  @override
  String get connectWalletBrowserWalletChooserTitle =>
      'Choose a browser wallet';

  @override
  String get connectWalletBrowserWalletChooserDescription =>
      'Compatible Solana extensions are preferred automatically on web. If none are available, continue with the all-wallets flow.';

  @override
  String get connectWalletBrowserWalletChooserLocalDescription =>
      'Choose a compatible Solana wallet detected in this browser.';

  @override
  String connectWalletBrowserWalletAutoPrompt(Object walletName) {
    return 'Opening $walletName in your browser. Approve the connection in the extension, or continue with the all-wallets flow instead.';
  }

  @override
  String connectWalletBrowserWalletAutoPromptLocal(String walletName) {
    return 'Opening $walletName in your browser. Approve the connection in the extension.';
  }

  @override
  String get connectWalletBrowserWalletNoWalletTitle =>
      'No compatible browser wallet detected';

  @override
  String get connectWalletBrowserWalletNoWalletDescription =>
      'Install Phantom or another compatible Solana browser wallet, or continue with the all-wallets flow.';

  @override
  String get connectWalletBrowserWalletNoWalletLocalDescription =>
      'Install or enable MetaMask, Phantom, or another compatible Solana browser wallet, then rescan.';

  @override
  String get connectWalletBrowserWalletFallbackButton => 'Open all wallets';

  @override
  String get connectWalletBrowserWalletRescanButton => 'Rescan browser wallets';

  @override
  String get connectWalletReownUnavailableDescription =>
      'The all-wallets QR flow is not configured in this build. Use a compatible browser wallet on web, or choose another wallet setup option.';

  @override
  String get connectWalletWalletConnectConnectingLabel => 'Connecting…';

  @override
  String get connectWalletWalletConnectQuickConnectLabel =>
      'Open wallet picker';

  @override
  String get connectWalletWalletConnectUriHint => 'External wallet session';

  @override
  String get connectWalletWalletConnectSecurityNote =>
      'External wallets sign in their own app. The encrypted backup supports recovery; it is not custody.';

  @override
  String get connectWalletWalletConnectScanQrButton => 'Scan QR code';

  @override
  String get connectWalletWalletConnectConnectButton => 'Connect';

  @override
  String get connectWalletWalletConnectNoWalletPrefix =>
      'Don\'t have a wallet yet?';

  @override
  String get connectWalletWalletConnectNoWalletLink => 'Create one';

  @override
  String get connectWalletWalletConnectScanQrTitle =>
      'Scan WalletConnect QR code';

  @override
  String get connectWalletWalletConnectScanQrHint =>
      'Position the QR code within the frame';

  @override
  String get connectWalletWalletConnectUriRequiredToast =>
      'Please enter a WalletConnect URI';

  @override
  String get connectWalletWalletConnectInvalidUriToast =>
      'Invalid WalletConnect URI';

  @override
  String get connectWalletWalletConnectNeedsLocalWalletToast =>
      'Choose an external wallet to continue';

  @override
  String connectWalletWalletConnectConnectedToast(Object address) {
    return 'Connected to $address';
  }

  @override
  String get connectWalletWalletConnectConnectionErrorToast =>
      'Connection error. Please try again.';

  @override
  String get connectWalletWalletConnectWaitingApprovalToast =>
      'Waiting for external wallet approval…';

  @override
  String get walletReloadRequired =>
      'A newer version is ready. Reload to continue.';

  @override
  String get connectWalletWalletConnectFailedToast =>
      'Failed to connect external wallet';

  @override
  String get walletHomeTitle => 'Wallet';

  @override
  String get walletHomeEditionsAction => 'Editions';

  @override
  String get walletHomeDigitalEditionsLabel => 'Digital editions';

  @override
  String get walletHomeSafetyHeading => 'Is it safe?';

  @override
  String get walletHomeSafetySignLabel => 'This device can sign';

  @override
  String get walletHomeSafetyBackupLabel => 'Backup copy';

  @override
  String get walletHomeLatelyHeading => 'Lately';

  @override
  String get walletHomeAllActivity => 'All activity';

  @override
  String get walletHomeTestNetworkLabel => 'Test network';

  @override
  String get walletHomeHideBalancesAction => 'Hide balances';

  @override
  String get walletHomeShowBalancesAction => 'Show balances';

  @override
  String get walletHomeConnectAnotherAction => 'Connect another wallet';

  @override
  String get walletHomeLoadingLabel => 'Loading your wallet…';

  @override
  String get walletHomeNoWalletDescription =>
      'Connect or restore a wallet when you need digital ownership, attribution, or participation tools.';

  @override
  String get walletHomeSignedOutTitle => 'Wallet not connected';

  @override
  String get walletHomeSignedOutDescription =>
      'Sign in to use your profile. Connect or restore a wallet when you want balances, digital editions, or wallet-protected actions.';

  @override
  String get walletHomeAccountShellTitle =>
      'Account active, no wallet connected';

  @override
  String get walletHomeAccountShellDescription =>
      'Your account works without a wallet. Connect one only for wallet-based ownership and participation actions.';

  @override
  String get walletHomeRestoreWalletAction => 'Restore wallet';

  @override
  String get walletHomeCreateWalletAction => 'Create wallet';

  @override
  String get walletHomeImportWalletAction => 'Import wallet';

  @override
  String get walletHomeAlreadyConnectedToast => 'Wallet is already connected.';

  @override
  String get walletHomeTotalBalanceLabel => 'Wallet balance';

  @override
  String get walletHomeDesktopSurfaceLabel => 'Desktop wallet';

  @override
  String walletHomeAddressLabel(Object address) {
    return 'Address: $address';
  }

  @override
  String get walletHomeAddressCopiedToast => 'Address copied to clipboard!';

  @override
  String get walletHomeActionSend => 'Send';

  @override
  String get walletHomeActionReceive => 'Receive';

  @override
  String get walletHomeActionSwap => 'Swap';

  @override
  String get walletHomeActionNfts => 'Digital Editions';

  @override
  String get walletHomeQuickActionsTitle => 'Wallet actions';

  @override
  String get walletHomeQuickActionsSubtitle =>
      'Send, receive, swap, or open digital editions from one place when wallet tools are enabled.';

  @override
  String get walletHomeSendAction => 'Send';

  @override
  String get walletHomeReceiveAction => 'Receive';

  @override
  String get walletHomeSwapAction => 'Swap';

  @override
  String get walletHomeDesktopSendSubtitle => 'Transfer tokens';

  @override
  String get walletHomeDesktopReceiveSubtitle => 'Get your address';

  @override
  String get walletHomeDesktopSwapSubtitle => 'Exchange tokens';

  @override
  String get walletHomeDesktopNftsSubtitle =>
      'Open digital editions and account-linked pieces';

  @override
  String get walletHomeDesktopRailSubtitle =>
      'Wallet status, activity, and balances stay visible while you work.';

  @override
  String get walletHomeSecureWalletAction => 'Secure wallet';

  @override
  String get availabilityNodeTitle => 'kubus Node';

  @override
  String get availabilityNodeNavTitle => 'kubus Node';

  @override
  String get availabilityNodeNavSubtitle =>
      'Public archive, local processing and verified contribution.';

  @override
  String get availabilityNodeSubtitle =>
      'Run part of the art.kubus network on hardware you control.';

  @override
  String get kubusNodeHeroTitle =>
      'Run part of the art.kubus network on hardware you control.';

  @override
  String get kubusNodeHeroBody =>
      'kubus Node keeps public cultural records available, serves archive files through the network and can process spatial captures locally. Private source files stay on your hardware; publishing adds only selected processed variants.';

  @override
  String get kubusNodePrivacyBody =>
      'Your source capture stays local. Only the spatial archive you choose to publish is added to the public network.';

  @override
  String get kubusNodeOverview => 'Overview';

  @override
  String get kubusNodeArchive => 'Archive';

  @override
  String get kubusNodeSpatial => 'Spatial';

  @override
  String get kubusNodeRewards => 'Contribution';

  @override
  String get kubusNodeSecuritySetup => 'Security / Setup';

  @override
  String get kubusNodeOnline => 'Online';

  @override
  String get kubusNodeOffline => 'Offline';

  @override
  String get kubusNodeNotPaired => 'No local kubus Node paired';

  @override
  String get kubusNodeUnavailable => 'Node unavailable';

  @override
  String get kubusNodeAvailable => 'Available';

  @override
  String get kubusNodeArchiveTitle => 'Keep public art available';

  @override
  String get kubusNodeArchiveBody =>
      'Store verified public archive records and help other people retrieve them when they explore art.kubus.';

  @override
  String get kubusNodeBytesStored => 'Stored';

  @override
  String get kubusNodeRecords => 'Public records';

  @override
  String get kubusNodeRetrievalHealth => 'Retrieval health';

  @override
  String get kubusNodeSpatialTitle => 'Process spatial archives locally';

  @override
  String get kubusNodeSpatialBody =>
      'Turn a capture into an optimized spatial record without uploading the source material to a processing server.';

  @override
  String get kubusNodeWorker => 'Spatial worker';

  @override
  String get kubusNodeGpu => 'GPU capability';

  @override
  String get kubusNodeRunningJobs => 'Running jobs';

  @override
  String get kubusNodeLocalCaptures => 'Local captures';

  @override
  String get kubusNodeRewardsTitle => 'Verified contribution';

  @override
  String get kubusNodeRewardsBody =>
      'KUB8 contribution records are calculated from verified archive availability, uptime and successful retrieval, not simply from running the software.';

  @override
  String get kubusNodeSettledKub8 => 'Settled KUB8';

  @override
  String get kubusNodePendingBody =>
      'Calculated from verified archive availability. Settlement is not yet active.';

  @override
  String get kubusNodePairTitle => 'Pair this device';

  @override
  String get kubusNodePairBody =>
      'Open Devices in your kubus Node interface and scan the code it shows. This device receives only a limited local credential.';

  @override
  String get kubusNodePairingPayload => 'Pairing payload';

  @override
  String get kubusNodePairAction => 'Pair kubus Node';

  @override
  String get kubusNodeUnpairAction => 'Forget paired node';

  @override
  String get kubusNodePairedToast => 'kubus Node paired';

  @override
  String get kubusNodePairFailed => 'Pairing failed';

  @override
  String get kubusNodeStateContributing => 'Contributing';

  @override
  String get kubusNodeStateContributingBody =>
      'Archive participation is active.';

  @override
  String get kubusNodeStateJoining => 'Joining network';

  @override
  String get kubusNodeStateJoiningBody =>
      'kubus Node is synchronising and verifying its public archive contribution.';

  @override
  String get kubusNodeStateDegraded => 'Connection interrupted';

  @override
  String get kubusNodeStateDegradedBody =>
      'This previously verified node is in a temporary grace period. Processing locks if archive participation is not restored before grace expires.';

  @override
  String get kubusNodeStateLocked => 'Network participation required';

  @override
  String get kubusNodeStateLockedBody =>
      'Spatial processing becomes available when this kubus Node is actively contributing to the public archive.';

  @override
  String get kubusNodeStateUnconfigured => 'Setup required';

  @override
  String get kubusNodeStateUnconfiguredBody =>
      'Connect this node to your art.kubus operator account to begin.';

  @override
  String get kubusNodeStateOffline => 'Node unavailable';

  @override
  String get kubusNodeStateOfflineBody =>
      'The app cannot reach this kubus Node right now. It stays paired and reconnects automatically.';

  @override
  String get kubusNodeReciprocity =>
      'kubus Node gives you local spatial processing while your node contributes storage and availability to the shared public archive.';

  @override
  String get kubusNodeCheckStatusAction => 'Check node status';

  @override
  String get kubusNodeWorkerReady => 'Ready';

  @override
  String get kubusNodeWorkerReadyBody => 'Gaussian reconstruction available.';

  @override
  String get kubusNodeWorkerNoGpu => 'Unavailable';

  @override
  String get kubusNodeWorkerNoGpuBody => 'No compatible NVIDIA GPU detected.';

  @override
  String get kubusNodeWorkerDown => 'Worker unavailable';

  @override
  String get kubusNodeWorkerDownBody =>
      'GPU detected, but the spatial worker is not responding.';

  @override
  String get kubusNodeEntryTitle => 'kubus Node';

  @override
  String get kubusNodeEntrySubtitle =>
      'Run part of the art.kubus network on hardware you control.';

  @override
  String get kubusNodeEntryFeatureArchive =>
      'Keep the public archive available';

  @override
  String get kubusNodeEntryFeatureSpatial => 'Process spatial captures locally';

  @override
  String get kubusNodeEntryFeatureNetwork =>
      'Use network GPU capacity when needed';

  @override
  String get kubusNodeEntryFeatureContribution =>
      'Receive verified KUB8 contribution records';

  @override
  String get kubusNodeEntryConnectCta => 'Connect or set up a kubus Node';

  @override
  String get kubusNodeEntryOpenCta => 'Open kubus Node';

  @override
  String get kubusNodeEntryAttention => 'Node needs attention';

  @override
  String get kubusNodeScanTitle => 'Scan the pairing code';

  @override
  String get kubusNodeScanBody =>
      'Open Devices in your kubus Node interface and scan the code it shows.';

  @override
  String get kubusNodeScanManualAction => 'Enter code manually';

  @override
  String get kubusNodeScanPermission =>
      'Camera access is needed to scan the pairing code.';

  @override
  String get kubusNodeScanInvalid => 'That is not a kubus Node pairing code.';

  @override
  String get kubusNodeConfirmTitle => 'Connect to this node?';

  @override
  String get kubusNodeConfirmBody =>
      'This device will be allowed to use the node for spatial processing. You can disconnect it at any time from the node.';

  @override
  String get kubusNodeConfirmAction => 'Connect';

  @override
  String get kubusNodeConnectedTitle => 'Connected';

  @override
  String kubusNodeConnectedBody(Object label) {
    return 'This device can now use $label for spatial processing.';
  }

  @override
  String get kubusNodeFingerprintLabel => 'Fingerprint';

  @override
  String get kubusNodeEmptyCapturesTitle => 'No spatial captures yet';

  @override
  String get kubusNodeEmptyCapturesBody =>
      'Document an artwork spatially to create its first 3D archive.';

  @override
  String get kubusNodeEmptyContributionTitle => 'No verified contribution yet';

  @override
  String get kubusNodeEmptyContributionBody =>
      'Contribution appears after the network verifies archive availability or completed compute jobs.';

  @override
  String get kubusNodeEmptyProvidersTitle =>
      'No compatible network GPUs are available right now';

  @override
  String get kubusNodeEmptyProvidersBody =>
      'Keep the capture locally or process it later.';

  @override
  String get kubusNodeNoNodeTitle => 'No kubus Node connected';

  @override
  String get kubusNodeStoredLabel => 'Stored';

  @override
  String get kubusNodeCoverageLabel => 'Coverage';

  @override
  String get kubusNodePublicRecordsLabel => 'Public records';

  @override
  String get kubusNodeContribution => 'Contribution';

  @override
  String get kubusNodeHowCalculated => 'How contribution is calculated';

  @override
  String get kubusNodeAdvancedDetails => 'Technical details';

  @override
  String get kubusNodeTitle => 'Node';

  @override
  String kubusNodeStatusPaired(String name) {
    return '$name · paired';
  }

  @override
  String get kubusNodeAbout => 'About the node';

  @override
  String get kubusNodeSettings => 'Node settings';

  @override
  String get kubusNodeJobsCube => 'Jobs';

  @override
  String get kubusNodeNodesCube => 'Nodes';

  @override
  String get kubusNodePairCube => 'Pair';

  @override
  String get kubusNodePairLink => 'Pair a node';

  @override
  String get kubusNodeSpatialHeading => 'Spatial processing';

  @override
  String kubusNodeRunningCount(int count) {
    return '$count running';
  }

  @override
  String get kubusNodeCaptureJob => '3D capture';

  @override
  String get kubusNodeOptimiseJob => '3D optimisation';

  @override
  String get kubusNodePreviewJob => '3D preview';

  @override
  String get kubusNodeChecking => 'Checking your node…';

  @override
  String get kubusNodeTryAgain => 'Try again';

  @override
  String get kubusNodeJobQueued => 'Queued';

  @override
  String kubusNodeStorageUsed(String used, String total) {
    return '$used of $total';
  }

  @override
  String get kubusNodeRemoteHeading => 'Graphics card';

  @override
  String get kubusNodeCapturesNote =>
      'Captures are processed on your node. They leave it only if you choose network processing, as an encrypted copy for another node.';

  @override
  String get kubusNodePublishNote =>
      'Publishing adds only the spatial archive you choose to the public network.';

  @override
  String get kubusNodeSettingsFailed =>
      'The node did not save that setting. Try again.';

  @override
  String get kubusNodeUnpairBody =>
      'This device forgets the paired node. The node and what it stores stay as they are.';

  @override
  String kubusNodesOnAccount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nodes on this account',
      one: '1 node on this account',
    );
    return '$_temp0';
  }

  @override
  String get kubusNodeAddTitle => 'Add';

  @override
  String get kubusNodePairRefused =>
      'We could not pair this node. Check the code and try again.';

  @override
  String get kubusNodeOfferRemoteGpu => 'Offer your graphics card to others';

  @override
  String get kubusNodeOfferRemoteGpuHint =>
      'Optional. Your own jobs come first.';

  @override
  String get kubusNodeJobRunning => 'Running';

  @override
  String get kubusNodeOtherData => 'Node data';

  @override
  String get kubusNodeAboutCaptures => 'Your captures';

  @override
  String get kubusNodeAboutPublishing => 'Publishing';

  @override
  String get kubusNodeAboutRewards => 'Rewards';

  @override
  String get kubusNodeAboutArchiveBody =>
      'Your node keeps verified public records available, so others can open them in art.kubus.';

  @override
  String get kubusNodeAboutCapturesBody =>
      'They are processed on your node. They leave it only if you choose network processing, as an encrypted copy for another node.';

  @override
  String get kubusNodeAboutPublishingBody =>
      'Only the spatial archive you choose is added to the public network.';

  @override
  String get kubusNodeAboutGpuBody =>
      'Offering it to others is optional. Your own jobs come first, and your part in the archive is still required.';

  @override
  String get kubusNodeAboutRewardsBody =>
      'Verified jobs done for others can count towards your KUB8 reward record.';

  @override
  String get kubusNodeCopiedToast => 'Copied';

  @override
  String get spatialStagePreparing => 'Preparing';

  @override
  String get spatialStageProcessingLocally => 'Processing locally';

  @override
  String get spatialStageOptimising => 'Optimising';

  @override
  String get spatialStageCreatingPreview => 'Creating preview';

  @override
  String get spatialStageComplete => 'Complete';

  @override
  String get spatialStageEncrypting => 'Encrypting';

  @override
  String get spatialStageSending => 'Sending to node';

  @override
  String get spatialStageWaitingForGpu => 'Waiting for GPU';

  @override
  String get spatialStageProcessing => 'Processing';

  @override
  String get spatialStagePreparingArchive => 'Preparing spatial archive';

  @override
  String get spatialStageReceiving => 'Receiving result';

  @override
  String get spatialStageVerifying => 'Verifying';

  @override
  String get spatialProgressLocalBody => 'Processing on your kubus Node.';

  @override
  String get spatialProgressRemoteBody => 'Processing on the kubus network.';

  @override
  String get spatialProgressLeaveHint =>
      'You can leave this screen. Processing continues on your kubus Node.';

  @override
  String get spatialFailedTitle => 'Processing stopped';

  @override
  String get spatialFailedRemoteBody =>
      'The provider node became unavailable before reconstruction finished. Your original capture is still available.';

  @override
  String get spatialFailedLocalBody =>
      'Processing did not finish. Your original capture is still available on your kubus Node.';

  @override
  String get spatialFailedTryAnother => 'Try another node';

  @override
  String get spatialFailedProcessLocally => 'Process locally';

  @override
  String get spatialFailedKeepForLater => 'Keep for later';

  @override
  String get spatialErrorParticipation => 'Network participation required';

  @override
  String get spatialErrorNoProvider =>
      'No compatible network GPU is currently available.';

  @override
  String get spatialErrorExpired =>
      'This processing request expired before a node accepted it.';

  @override
  String get spatialErrorRetrieval =>
      'The processing node could not retrieve the encrypted capture.';

  @override
  String get spatialErrorSignIn =>
      'Sign in to art.kubus to use network processing.';

  @override
  String get spatialErrorGeneric =>
      'Something went wrong while processing this capture.';

  @override
  String get spatialProcessLocallyAction => 'Process locally';

  @override
  String get spatialProcessNetworkAction => 'Use network GPU';

  @override
  String get kubusNodeAdvancedOperatorSetup => 'Advanced operator setup';

  @override
  String get kubusNodeAdvancedOperatorSetupBody =>
      'Optional network identity, operator token and environment configuration.';

  @override
  String get availabilityNodeWhatIsTitle => 'What this does';

  @override
  String get availabilityNodeIntro =>
      'This token lets your node register, send heartbeats, commit to CIDs, and read recognition status. It does not control your wallet or spend funds.';

  @override
  String get availabilityNodeDescription =>
      'Availability nodes let trusted operators report backend availability from their own infrastructure.';

  @override
  String get availabilityNodeWalletLabel => 'Operator wallet';

  @override
  String get availabilityNodeSecurityNote =>
      'Store it like a password. You can revoke it at any time.';

  @override
  String get availabilityNodeCreateTitle => 'Create operator token';

  @override
  String get availabilityNodeDefaultLabel => 'Home server node';

  @override
  String get availabilityNodeLabel => 'Token label';

  @override
  String get availabilityNodeExpiry => 'Expiry';

  @override
  String availabilityNodeExpiryDaysOption(Object days) {
    return '$days days';
  }

  @override
  String get availabilityNodeExistingTokensTitle => 'Existing tokens';

  @override
  String get availabilityNodeEmptyState => 'No operator tokens yet.';

  @override
  String get availabilityNodeExpiresLabel => 'expires';

  @override
  String get availabilityNodeLastUsedLabel => 'last used';

  @override
  String get availabilityNodeCreatedTitle => 'Operator token created';

  @override
  String get availabilityNodeCreatedBody =>
      'Copy the token now. You will not be able to see it again.';

  @override
  String get availabilityNodeEnvSnippetLabel => '.env snippet';

  @override
  String get availabilityNodeCopyTokenButton => 'Copy token';

  @override
  String get availabilityNodeCopySnippetButton => 'Copy .env snippet';

  @override
  String get availabilityNodeTokenCopiedToast => 'Operator token copied';

  @override
  String get availabilityNodeSnippetCopiedToast => '.env snippet copied';

  @override
  String get availabilityNodeCreateFailedToast =>
      'Failed to create operator token';

  @override
  String get availabilityNodeConnectWalletToast => 'Connect a wallet first';

  @override
  String get availabilityNodeSigningRequiredToast =>
      'A wallet-signed session is required to create an operator token.';

  @override
  String get availabilityNodeRevokeTitle => 'Revoke token?';

  @override
  String availabilityNodeRevokeBody(Object label) {
    return 'Revoke \"$label\"? This token will stop working immediately.';
  }

  @override
  String get availabilityNodeStatusTitle => 'My node status';

  @override
  String get availabilityNodeNoNodeTitle => 'No node is registered yet.';

  @override
  String get availabilityNodeRunNodeCta =>
      'Run a node to start contributing to the public art archive.';

  @override
  String get availabilityNodeUptimeTodayLabel => 'Uptime today';

  @override
  String get availabilityNodePublicCoverageLabel => 'Public archive coverage';

  @override
  String get availabilityNodeContributionScoreLabel => 'Contribution score';

  @override
  String get availabilityNodePendingKub8Label => 'Pending KUB8';

  @override
  String get availabilityNodePublicCidsPinnedLabel =>
      'Public archive records pinned';

  @override
  String get availabilityNodeRewardableCidsPinnedLabel =>
      'Priority archive records pinned';

  @override
  String get availabilityNodeFormulaExplanation =>
      'Public archive replication is the base contribution. Priority archive records add bonus weight. Rewards are pending records until settlement exists.';

  @override
  String get availabilityNodeCopyGuiUrlButton => 'Copy node GUI URL';

  @override
  String get walletHomeSecurityTitle => 'Secure your wallet';

  @override
  String get walletHomeSecuritySubtitle =>
      'Backup, wallet access, and recovery status stay together here.';

  @override
  String get walletHomeYourTokensTitle => 'Wallet tokens';

  @override
  String get walletHomeYourTokensSubtitle =>
      'Balances currently associated with this wallet.';

  @override
  String get walletHomeNoTokensTitle => 'No tokens yet';

  @override
  String get walletHomeNoTokensDescription =>
      'Token balances will appear if this wallet receives assets.';

  @override
  String get walletHomeRecentTransactionsTitle => 'Wallet activity';

  @override
  String get walletHomeRecentTransactionsSubtitle =>
      'Latest wallet activity and confirmations.';

  @override
  String get walletHomeDesktopRecentActivityTitle => 'Recent activity';

  @override
  String get walletHomeDesktopTabAssets => 'Assets';

  @override
  String get walletHomeDesktopTabActivity => 'Activity';

  @override
  String get walletHomeDesktopTabNfts => 'Owned Editions';

  @override
  String get walletHomeDesktopTabStaking => 'Staking';

  @override
  String get walletHomeNftLoadFailedTitle => 'Could not load digital editions';

  @override
  String get walletHomeNoCollectiblesDescription =>
      'Digital editions will appear here when they are linked to this wallet.';

  @override
  String walletHomeCollectibleByline(Object creator) {
    return 'by $creator';
  }

  @override
  String get walletHomeRewardsTitle => 'KUB8 recognition';

  @override
  String walletHomeRewardsDescription(Object balance) {
    return '$balance KUB8 recorded from badges';
  }

  @override
  String get walletHomeStakeTitle => 'Fee support setup';

  @override
  String get walletHomeStakeDescription =>
      'Prepare SOL for future transaction fees when publishing or digital edition actions require it.';

  @override
  String get walletHomeStakeAction => 'Set up support';

  @override
  String get walletHomeRefreshRatesAction => 'Refresh rates';

  @override
  String walletHomeApproxTotalValue(Object value) {
    return 'Approx. $value';
  }

  @override
  String walletHomeTimeAgoDays(Object count) {
    return '${count}d ago';
  }

  @override
  String walletHomeTimeAgoHours(Object count) {
    return '${count}h ago';
  }

  @override
  String walletHomeTimeAgoMinutes(Object count) {
    return '${count}m ago';
  }

  @override
  String get walletHomeTxSwapLabel => 'Swapped';

  @override
  String get walletHomeTxStakeLabel => 'Staked';

  @override
  String get walletHomeTxUnstakeLabel => 'Unstaked';

  @override
  String get walletHomeTxGovernanceVoteLabel => 'Governance vote';

  @override
  String get receiveTokenTitle => 'Receive tokens';

  @override
  String get receiveTokenSelectTokenTitle => 'Select token to receive';

  @override
  String receiveTokenBalanceLabel(Object amount) {
    return 'Bal. $amount';
  }

  @override
  String get receiveTokenQrError => 'QR error\nGeneration failed';

  @override
  String get receiveTokenQrRequiresWallet =>
      'Create or import a wallet\nto generate a QR code';

  @override
  String receiveTokenScanToSend(Object token) {
    return 'Scan to send $token';
  }

  @override
  String receiveTokenAnyoneCanSend(Object token) {
    return 'Anyone can send $token to this address';
  }

  @override
  String get receiveTokenFinishSetupToShare =>
      'Finish wallet setup to share your address';

  @override
  String receiveTokenYourAddressTitle(Object token) {
    return 'Your $token address';
  }

  @override
  String get receiveTokenShareAddressTooltip => 'Share address';

  @override
  String get receiveTokenCopyAddressTooltip => 'Copy address';

  @override
  String get receiveTokenRequiresWalletToReceive =>
      'Create or import a wallet to receive tokens';

  @override
  String get receiveTokenCopyAddressButton => 'Copy address';

  @override
  String receiveTokenHowToReceiveTitle(Object token) {
    return 'How to receive $token';
  }

  @override
  String get receiveTokenStep1Title => 'Share your address';

  @override
  String receiveTokenStep1Description(Object token) {
    return 'Send your wallet address to the person who wants to send you $token';
  }

  @override
  String get receiveTokenStep2Title => 'Or show QR code';

  @override
  String get receiveTokenStep2Description =>
      'Let them scan the QR code above with their wallet app';

  @override
  String get receiveTokenStep3Title => 'Receive tokens';

  @override
  String get receiveTokenStep3Description =>
      'Tokens will appear in your wallet once the transaction is confirmed';

  @override
  String receiveTokenWarningOnlySend(Object token) {
    return 'Only send $token and compatible tokens to this address';
  }

  @override
  String get receiveTokenNoWalletAddressToast =>
      'No wallet address available yet';

  @override
  String receiveTokenShareText(Object token, Object address, Object payload) {
    return 'Send $token to $address\n$payload';
  }

  @override
  String get receiveTokenNoTokensMessage =>
      'Connect or import a wallet to display available tokens.';

  @override
  String get receiveTokenSidebarShareTitle => 'Share your receive details';

  @override
  String get receiveTokenSidebarShareSubtitle =>
      'Copy the address or share the QR-ready payload.';

  @override
  String get receiveTokenSidebarShareAction => 'Share';

  @override
  String get receiveTokenSidebarActivityTitle => 'Recent inbound';

  @override
  String get receiveTokenSidebarActivitySubtitle =>
      'Recent counterparties can be reused or verified here.';

  @override
  String get receiveTokenSidebarNoActivityTitle => 'No inbound activity';

  @override
  String get receiveTokenSidebarNoActivityDescription =>
      'Incoming transfers will appear here once this wallet receives funds.';

  @override
  String receiveTokenSidebarTransferSubtitle(
      Object token, Object amount, Object date) {
    return '$token · $amount · $date';
  }

  @override
  String get sendTokenTitle => 'Send token';

  @override
  String get sendTokenScanQrTooltip => 'Scan QR code';

  @override
  String get sendTokenQrScannerUnavailableTooltip => 'QR scanner not available';

  @override
  String get sendTokenSelectTokenTitle => 'Select token';

  @override
  String get sendTokenRecipientAddressTitle => 'Recipient address';

  @override
  String get sendTokenRecipientAddressHint => 'Enter recipient address';

  @override
  String get sendTokenAmountTitle => 'Amount';

  @override
  String get sendTokenAmountPlaceholder => '0.0';

  @override
  String get sendTokenMaxButton => 'MAX';

  @override
  String sendTokenAvailableLabel(Object amount, Object token) {
    return 'Available: $amount $token';
  }

  @override
  String get sendTokenTransactionSummaryTitle => 'Transaction summary';

  @override
  String get sendTokenSidebarRecipientsTitle => 'Recent recipients';

  @override
  String get sendTokenSidebarRecipientsSubtitle =>
      'Reuse recent destinations without leaving this flow.';

  @override
  String get sendTokenSidebarNoRecipientsTitle => 'No recent recipients';

  @override
  String get sendTokenSidebarNoRecipientsDescription =>
      'Recent send destinations will appear here after you transfer tokens.';

  @override
  String sendTokenSidebarRecipientSubtitle(
      Object token, Object amount, Object date) {
    return '$token · $amount · $date';
  }

  @override
  String get sendTokenSidebarSummaryTitle => 'Send context';

  @override
  String get sendTokenSidebarSummarySubtitle =>
      'Review available balance, fee estimate, and destination at a glance.';

  @override
  String get sendTokenSidebarSecuritySubtitle =>
      'Wallet access and recovery status for this transfer.';

  @override
  String get sendTokenSummaryAmountLabel => 'Amount';

  @override
  String sendTokenSummaryFeesLabel(Object percent) {
    return 'kubus fees (~$percent%)';
  }

  @override
  String get sendTokenSummaryEstimatedDebitLabel => 'Estimated token debit';

  @override
  String get sendTokenSummaryUsdValueLabel => 'USD value';

  @override
  String get sendTokenSummaryNetworkFeeLabel => 'Network fee';

  @override
  String get sendTokenNetworkFeeNote =>
      'Network fees are paid in SOL. Keep a small SOL balance for gas.';

  @override
  String get sendTokenNoTokensMessage =>
      'Connect or create a wallet to select tokens for sending.';

  @override
  String get walletTokenMissing =>
      'This token is not in your wallet. Choose another token.';

  @override
  String get walletFeeIncomplete =>
      'The transaction was submitted, but part of the fee failed. Do not send it again.';

  @override
  String get walletAmountPrecision =>
      'Enter an amount this token can represent exactly.';

  @override
  String get walletSubmissionUnknown =>
      'The transaction may have gone through. Check your wallet activity before sending again.';

  @override
  String get walletSplitBalance =>
      'Your balance is split across accounts. Enter a smaller amount or use MAX.';

  @override
  String get walletEarlierPaymentArrived =>
      'The earlier transaction did go through, so nothing was sent now. To send the same amount once more, enter it again.';

  @override
  String get walletFeeUnknown =>
      'Your transfer was submitted. Part of the fee may also have gone through. Check your activity and do not send the transfer again.';

  @override
  String sendTokenButtonLabel(Object token) {
    return 'Send $token';
  }

  @override
  String get sendTokenAddressRequiredError => 'Address is required';

  @override
  String get sendTokenAddressInvalidError => 'Enter a valid Solana address';

  @override
  String get sendTokenAmountRequiredError => 'Amount is required';

  @override
  String get sendTokenAmountGreaterThanZeroError =>
      'Amount must be greater than 0';

  @override
  String get sendTokenInsufficientBalanceError => 'Insufficient balance';

  @override
  String get sendTokenNoBalanceToast => 'No balance available for this token';

  @override
  String get sendTokenMaxAmountComputeFailedToast =>
      'Unable to compute max amount. Keep some balance for fees.';

  @override
  String get sendTokenQrScannerUnsupportedWeb =>
      'QR code scanning is not available on web browsers. Please use the mobile or desktop app for this feature.';

  @override
  String get sendTokenQrScannerUnsupportedDesktop =>
      'QR code scanning is not available on desktop platforms. Please use the mobile app for this feature.';

  @override
  String get sendTokenQrScannerUnsupportedPlatform =>
      'QR code scanning is not supported on this platform.';

  @override
  String get sendTokenQrUnreadableToast => 'Unable to read QR code payload.';

  @override
  String get sendTokenQrInvalidAddressToast =>
      'QR code did not include a valid address.';

  @override
  String get sendTokenQrScannedAddressLabel => 'Address scanned';

  @override
  String sendTokenQrScannedTokenLabel(Object token) {
    return 'Token: $token';
  }

  @override
  String sendTokenQrScannedAmountLabel(Object amount) {
    return 'Amount: $amount';
  }

  @override
  String get sendTokenQrScanErrorToast =>
      'Error scanning QR code. Please try again.';

  @override
  String sendTokenSendSuccessToast(Object amount, Object token) {
    return 'Sent $amount $token successfully';
  }

  @override
  String sendTokenSendSuccessWithSignatureToast(
      Object amount, Object token, Object signature) {
    return '$amount $token submitted. Tx: $signature';
  }

  @override
  String get sendTokenSendFailedToast =>
      'Failed to send tokens. Please try again.';

  @override
  String get sendTokenInsufficientAfterFeesToast =>
      'Insufficient balance after protocol fees. Reduce the amount or top up your wallet.';

  @override
  String get sendTokenNoKeypairToast =>
      'No wallet keypair available. Reconnect or re-import your wallet.';

  @override
  String get sendTokenInvalidAddressBeforeSendToast =>
      'Enter a valid Solana address before sending.';

  @override
  String get sendTokenConnectWalletBeforeSendToast =>
      'Connect your wallet before sending tokens.';

  @override
  String get qrScannerTitle => 'Scan QR code';

  @override
  String get qrScannerWebUnavailableTitle => 'QR scanner not available';

  @override
  String get qrScannerWebUnavailableDescription =>
      'Camera-based QR scanning is not supported on web browsers. Please paste or type the address manually instead.';

  @override
  String get qrScannerGoBackButton => 'Go back';

  @override
  String get qrScannerPreparingCameraLabel => 'Preparing camera…';

  @override
  String get qrScannerPermissionNeededTitle => 'Camera permission needed';

  @override
  String get qrScannerPermissionNeededDescription =>
      'Enable camera access to scan wallet QR codes securely.';

  @override
  String get qrScannerOpenSettingsButton => 'Open settings';

  @override
  String get qrScannerGrantCameraAccessButton => 'Grant camera access';

  @override
  String get qrScannerCameraErrorTitle => 'Camera error';

  @override
  String get qrScannerCameraErrorDescription =>
      'Unable to start camera. Please check permissions and try again.';

  @override
  String get qrScannerStatusAddressCapturedTitle => 'Address captured';

  @override
  String get qrScannerStatusUnsupportedQrTitle => 'Unsupported QR code';

  @override
  String get qrScannerStatusUnsupportedQrDescription =>
      'This QR code does not include a valid Solana address.';

  @override
  String get qrScannerStatusReadyTitle => 'Ready to scan';

  @override
  String get qrScannerStatusReadyDescription =>
      'Align the QR code inside the frame to capture a Solana address.';

  @override
  String get qrScannerMetaAmountLabel => 'Amount';

  @override
  String get qrScannerMetaMintLabel => 'Mint';

  @override
  String get qrScannerInvalidQrToast => 'Please scan a Solana wallet QR code.';

  @override
  String get qrScannerTorchNotSupportedToast =>
      'Torch toggle not supported on this device.';

  @override
  String get qrScannerSwitchCameraFailedToast => 'Unable to switch camera.';

  @override
  String get qrScannerTorchOnTooltip => 'Turn on flashlight';

  @override
  String get qrScannerTorchOffTooltip => 'Turn off flashlight';

  @override
  String get qrScannerSwitchCameraTooltip => 'Switch camera';

  @override
  String get commentLikeTooltip => 'Like comment';

  @override
  String get commentUnlikeTooltip => 'Unlike comment';

  @override
  String get artworkNotFound => 'Artwork not found';

  @override
  String get publicEntityNotFoundMessage =>
      'Oops, this is no longer on kubus. But there is a lot of art that is. Come and find some.';

  @override
  String get web3DashboardComingSoon => 'Web3 dashboard - coming soon';

  @override
  String get artDetailLoadingTitle => 'Loading artwork';

  @override
  String get artDetailTitle => 'Artwork';

  @override
  String get artDetailLoadFailedMessage => 'We couldn’t load this artwork.';

  @override
  String get artDetailArStatusReady => 'AR: Ready';

  @override
  String get artDetailArStatusDraft => 'AR: Draft';

  @override
  String get artDetailArStatusNeedsAttention => 'AR: Needs attention';

  @override
  String get artDetailArStatusNotSet => 'AR: Not set';

  @override
  String get artDetailScanArAction => 'Scan AR';

  @override
  String get artDetailFinishArSetupAction => 'Finish AR setup';

  @override
  String artDetailNavigateToTitle(Object title) {
    return 'Navigate to $title';
  }

  @override
  String get artDetailNavigationInApp => 'In-app walking navigation';

  @override
  String get artDetailNavigationInDevelopment => 'In development';

  @override
  String get walkingNavigationBeta => 'Beta';

  @override
  String walkingNavigationPreviewNotice(int km) {
    return 'Walking directions cover destinations up to $km km away in a straight line. Routes may be incomplete. Stay aware of your surroundings.';
  }

  @override
  String get walkingNavigationWaitingForLocation => 'Finding your location…';

  @override
  String get walkingNavigationRequestingPermission =>
      'Requesting location access…';

  @override
  String get walkingNavigationCalculating =>
      'Calculating a pedestrian route on this device…';

  @override
  String get walkingNavigationRerouting => 'Updating your walking route…';

  @override
  String get walkingNavigationArrived => 'You have arrived';

  @override
  String get walkingNavigationRouteUnavailable =>
      'A walkable route could not be calculated.';

  @override
  String get walkingNavigationPermissionDenied =>
      'Location access is needed to start walking navigation.';

  @override
  String get walkingNavigationPermissionDeniedPermanently =>
      'Location access is blocked for art.kubus. Enable it in app settings.';

  @override
  String get walkingNavigationServicesDisabled =>
      'Turn on location services to start walking navigation.';

  @override
  String get walkingNavigationLocationUnavailable =>
      'A live location fix is not available yet.';

  @override
  String get walkingNavigationLocationTimedOut =>
      'Finding your live location took too long.';

  @override
  String get walkingNavigationNoRoute =>
      'No connected pedestrian route was found.';

  @override
  String walkingNavigationRouteTooLong(int km) {
    return 'This destination is more than $km km away in a straight line. For directions, open it in another maps app.';
  }

  @override
  String get walkingNavigationRouteSourceTimeout =>
      'The walking route source timed out.';

  @override
  String get walkingNavigationRouteNetworkFailure =>
      'The walking route source could not be reached.';

  @override
  String get walkingNavigationRouteMalformed =>
      'The walking route source returned an invalid response.';

  @override
  String get walkingNavigationOutOfCoverage =>
      'Walking directions aren\'t available in this area yet.';

  @override
  String get walkingNavigationRetry => 'Retry';

  @override
  String get walkingNavigationResume => 'Resume';

  @override
  String get walkingNavigationEnd => 'End';

  @override
  String get walkingNavigationAllowLocation => 'Allow location';

  @override
  String get walkingNavigationOpenAppSettings => 'Open app settings';

  @override
  String get walkingNavigationOpenLocationSettings => 'Open location settings';

  @override
  String get walkingNavigationOpenInMapsApp =>
      'Open the destination in another maps app';

  @override
  String get walkingNavigationViewDestination => 'View destination';

  @override
  String get walkingNavigationContinue => 'Continue on the route';

  @override
  String get walkingNavigationTurnLeft => 'Turn left';

  @override
  String get walkingNavigationTurnRight => 'Turn right';

  @override
  String get walkingNavigationDepart => 'Start walking';

  @override
  String walkingNavigationRemaining(String distance, String minutes) {
    return '$distance · $minutes';
  }

  @override
  String get walkingNavigationRouteAttribution =>
      'Route data © OpenStreetMap contributors, ODbL';

  @override
  String get walkingNavigationRouteAttributionHint =>
      'Opens the OpenStreetMap copyright page in your browser';

  @override
  String get artDetailNavigationGoogleMaps => 'Google Maps';

  @override
  String get artDetailShowOnMap => 'Show on map';

  @override
  String get artDetailNavigationAppleMaps => 'Apple Maps';

  @override
  String get artDetailNavigationOtherMaps => 'Other Maps';

  @override
  String get artDetailNavigationCopyCoordinates => 'Copy coordinates';

  @override
  String get artDetailNavigationCouldNotCopyCoordinates =>
      'Could not copy coordinates';

  @override
  String get artDetailNavigationCouldNotOpenGoogleMaps =>
      'Could not open Google Maps';

  @override
  String get artDetailNavigationCouldNotOpenAppleMaps =>
      'Could not open Apple Maps';

  @override
  String get artDetailNavigationCouldNotOpenMaps =>
      'Could not open maps application';

  @override
  String artDetailNavigationErrorOpeningGoogleMaps(Object error) {
    return 'Error opening Google Maps: $error';
  }

  @override
  String artDetailNavigationErrorOpeningAppleMaps(Object error) {
    return 'Error opening Apple Maps: $error';
  }

  @override
  String artDetailNavigationErrorOpeningMaps(Object error) {
    return 'Error opening maps: $error';
  }

  @override
  String artDetailCoordinatesCopiedToast(Object coordinates) {
    return 'Coordinates copied to clipboard: $coordinates';
  }

  @override
  String get artDetailNavigationErrorTitle => 'Navigation error';

  @override
  String get artworkDetailLike => 'Like';

  @override
  String get artworkDetailLiked => 'Liked';

  @override
  String get artworkDetailHideComments => 'Hide comments';

  @override
  String get artworkDetailMintNft => 'Create digital edition';

  @override
  String get eventCreatorNoInstitutionAvailableMessage =>
      'There are no institutions to choose from for this event.';

  @override
  String get eventCreatorInstitutionLabel => 'Event location on the map';

  @override
  String get eventCreatorSelectDateLabel => 'Select date';

  @override
  String get eventCreatorSelectTimeLabel => 'Select time';

  @override
  String get eventCreatorNotSelectedLabel => 'Not selected';

  @override
  String get eventCreatorEventTypeWorkshop => 'Workshop';

  @override
  String get eventCreatorEventTypeTalk => 'Talk';

  @override
  String get eventCreatorEventTypePerformance => 'Performance';

  @override
  String get eventCreatorEventTypeConference => 'Conference';

  @override
  String get eventCreatorEventTypeGalleryOpening => 'Gallery opening';

  @override
  String get eventCreatorEventTypeAuction => 'Auction';

  @override
  String get eventCreatorEventTypeExhibition => 'Exhibition';

  @override
  String get eventCreatorCategoryDigitalArt => 'Digital art';

  @override
  String get eventCreatorCategoryPhotography => 'Photography';

  @override
  String get eventCreatorCategorySculpture => 'Sculpture';

  @override
  String get eventCreatorCategoryMixedMedia => 'Mixed media';

  @override
  String get eventCreatorCategoryInstallation => 'Installation';

  @override
  String get eventCreatorCategoryArt => 'Art';

  @override
  String get eventCreatorHelpTitle => 'Event creator help';

  @override
  String get eventCreatorHelpBody =>
      'Fill in the basics, choose the date and time, then review everything before saving. Collaboration unlocks after the event is created.';

  @override
  String get eventCreatorCapacityLabel => 'Capacity';

  @override
  String get eventCreatorCapacityHint => 'Enter capacity';

  @override
  String get eventCreatorCapacityRequiredError => 'Event capacity is required';

  @override
  String get eventCreatorPriceLabel => 'Price';

  @override
  String get eventCreatorPriceHint => 'Optional ticket price';

  @override
  String get eventCreatorPublicEventTitle => 'Public event';

  @override
  String get eventCreatorPublicEventSubtitle =>
      'Make this event visible to everyone';

  @override
  String get eventCreatorAllowRegistrationTitle => 'Allow registration';

  @override
  String get eventCreatorAllowRegistrationSubtitle =>
      'Let attendees register for this event';

  @override
  String get eventCreatorReviewTitle => 'Review';

  @override
  String get eventCreatorSavedCollaborationHint =>
      'Event saved. You can now manage collaboration from the sidebar.';

  @override
  String get eventCreatorReviewNotice =>
      'Please review all details before saving.';

  @override
  String get eventCreatorBasicsTitle => 'Basics';

  @override
  String get eventCreatorTitleHint => 'Enter event title';

  @override
  String get eventCreatorTitleRequiredError => 'Event title is required';

  @override
  String get eventCreatorDescriptionHint => 'Describe the event...';

  @override
  String get eventCreatorDescriptionRequiredError =>
      'Event description is required';

  @override
  String get eventCreatorTitleLabel => 'Title';

  @override
  String get eventCreatorDescriptionPlaceholder => 'Describe the event...';

  @override
  String get eventCreatorEventTypeLabel => 'Event type';

  @override
  String get eventCreatorCategoryLabel => 'Category';

  @override
  String get eventCreatorDateTimeTitle => 'Date & time';

  @override
  String get eventCreatorStartDateLabel => 'Start date';

  @override
  String get eventCreatorStartTimeLabel => 'Start time';

  @override
  String get eventCreatorEndDateLabel => 'End date';

  @override
  String get eventCreatorEndTimeLabel => 'End time';

  @override
  String get eventCreatorLocationHint => 'Enter event location';

  @override
  String get eventCreatorLocationRequiredError => 'Event location is required';

  @override
  String get eventCreatorDetailsTitle => 'Details';

  @override
  String get eventCreatorReviewTypeLabel => 'Type';

  @override
  String get eventCreatorReviewCategoryLabel => 'Category';

  @override
  String get eventCreatorReviewLocationLabel => 'Location';

  @override
  String get eventCreatorLocationLabel => 'Location';

  @override
  String get eventCreatorReviewDateLabel => 'Date';

  @override
  String get eventCreatorReviewTimeLabel => 'Time';

  @override
  String get eventCreatorReviewCapacityLabel => 'Capacity';

  @override
  String get eventCreatorReviewPriceLabel => 'Price';

  @override
  String get eventCreatorReviewPublicLabel => 'Public';

  @override
  String get eventCreatorReviewRegistrationLabel => 'Registration';

  @override
  String get eventCreatorStartDateMissing => 'Choose the start date.';

  @override
  String get eventCreatorStartTimeMissing => 'Choose the start time.';

  @override
  String get eventCreatorEndDateMissing => 'Choose the end date.';

  @override
  String get eventCreatorEndTimeMissing => 'Choose the end time.';

  @override
  String get eventCreatorEndOptional => 'The end can be left empty.';

  @override
  String get eventCreatorSaveSignedOut =>
      'Your sign-in has expired. Sign in again, then save.';

  @override
  String get eventCreatorSaveNotAllowed =>
      'This account is not allowed to save this event.';

  @override
  String get artworkDraftPublishSignedOut =>
      'Your sign-in has expired. Sign in again, then publish.';

  @override
  String get artworkDraftPublishNotAllowed =>
      'This account cannot publish artworks. It needs an artist profile.';

  @override
  String get eventCreatorSelectStartEndDatesToast =>
      'Please select start and end dates';

  @override
  String get eventCreatorEnterCapacityToast => 'Please enter event capacity';

  @override
  String get eventCreatorNoInstitutionAvailableToast =>
      'No institutions to choose from';

  @override
  String get eventCreatorSelectedInstitutionNotFoundToast =>
      'That institution is no longer available';

  @override
  String get eventCreatorEndTimeAfterStartToast =>
      'End time must be after start time';

  @override
  String get eventCreatorUnresolvedVenueTime =>
      'Choose a different time. The venue’s clocks change around this time.';

  @override
  String get eventCreatorEventUpdatedTitle => 'Event updated';

  @override
  String get eventCreatorEventCreatedTitle => 'Event created';

  @override
  String get eventCreatorEventUpdatedBody =>
      'Your event has been updated successfully.';

  @override
  String get eventCreatorEventCreatedBody =>
      'Your event has been created successfully.';

  @override
  String get eventCreatorCreateAnotherButton => 'Create another';

  @override
  String get eventCreatorSaveFailedToast =>
      'Failed to save event. Please try again.';

  @override
  String get eventCreatorShellEditTitle => 'Edit event';

  @override
  String get eventCreatorShellCreateTitle => 'Create New Event';

  @override
  String get eventCreatorShellDraftSubtitle =>
      'Complete the wizard here, then save to unlock collaboration.';

  @override
  String get eventCreatorShellSavedSubtitle =>
      'Event saved. Keep refining or open collaboration from the sidebar.';

  @override
  String eventCreatorStepBadge(int step) {
    return 'Step $step of 4';
  }

  @override
  String get eventCreatorHelpTooltip => 'Help';

  @override
  String get eventCreatorReadyInstitutionLabel => 'Event location on the map';

  @override
  String eventCreatorReadyInstitutionComplete(Object institutionName) {
    return 'We\'ll use $institutionName only to place your event on the map. The event will be saved to your account.';
  }

  @override
  String get eventCreatorReadyInstitutionPending =>
      'Choose an institution to place your event on the map.';

  @override
  String get eventCreatorReadyBasicsLabel => 'Basics complete';

  @override
  String get eventCreatorReadyBasicsDescription =>
      'Title, description, and event type are in place.';

  @override
  String get eventCreatorReadyDatesLabel => 'Dates selected';

  @override
  String get eventCreatorReadyDatesComplete => 'Start and end dates are set.';

  @override
  String get eventCreatorReadyDatesPending => 'Pick both dates before saving.';

  @override
  String get eventCreatorReadyCapacityLabel => 'Capacity set';

  @override
  String get eventCreatorReadyCapacityComplete =>
      'Registration limit is ready.';

  @override
  String get eventCreatorReadyCapacityPending =>
      'Add a capacity to complete the setup.';

  @override
  String get eventCreatorStatusDraftSubtitle => 'Draft in progress';

  @override
  String get eventCreatorStatusSavedSubtitle => 'Saved event';

  @override
  String get eventCreatorSummaryEventId => 'Event ID';

  @override
  String get eventCreatorSummaryNotCreatedYet => 'Not created yet';

  @override
  String get eventCreatorSummaryEventType => 'Event type';

  @override
  String get eventCreatorSummaryRegistration => 'Registration';

  @override
  String get eventCreatorReadinessTitle => 'Readiness';

  @override
  String get eventCreatorReadinessSubtitle =>
      'A quick sanity check before saving.';

  @override
  String get eventCreatorQuickActionsTitle => 'Quick actions';

  @override
  String get eventCreatorQuickActionsSubtitle =>
      'Keep the whole workflow in one workspace.';

  @override
  String get eventCreatorQuickActionNextStep => 'Next step';

  @override
  String get eventCreatorQuickActionCreateEvent => 'Create event';

  @override
  String get eventCreatorQuickActionUpdateEvent => 'Update event';

  @override
  String get eventCreatorQuickActionOpenEvent => 'Open event';

  @override
  String get eventCreatorCollaborationReadySubtitle =>
      'Invite collaborators without leaving the creator.';

  @override
  String get eventCreatorCollaborationLockedSubtitle =>
      'Save once to unlock collaboration.';

  @override
  String get eventCreatorCollaborationLockedMessage =>
      'Once saved, collaborators can be invited here so event planning stays in context.';

  @override
  String eventCreatorStepLabel(int step) {
    return 'Step $step of 4';
  }

  @override
  String get activityNavigationUnableToOpenToast =>
      'Unable to open this activity right now.';

  @override
  String navigationUnableToNavigateToScreen(Object screenName) {
    return 'Unable to navigate to $screenName';
  }

  @override
  String get arMarkerScannerDefaultArtworkTitle => 'AR artwork';

  @override
  String get arMarkerScannerInvalidQrFormatToast => 'Invalid QR code format';

  @override
  String get arMarkerScannerMissingModelUrlToast => 'QR code missing model URL';

  @override
  String arMarkerScannerByArtist(Object artist) {
    return 'By $artist';
  }

  @override
  String get arMarkerScannerLaunchViewerPrompt => 'Launch AR viewer?';

  @override
  String get arMarkerScannerLaunchFailedInstallPrompt =>
      'Failed to launch AR viewer. Install Google ARCore?';

  @override
  String get arMarkerScannerProcessingFailedToast =>
      'Failed to process QR code. Please try again.';

  @override
  String get arMarkerScannerProcessingQrLabel => 'Processing QR code…';

  @override
  String get arMarkerScannerPointCameraLabel =>
      'Point camera at QR code to discover AR artwork';

  @override
  String get arMarkerScannerLaunchingViewerLabel => 'Launching AR viewer…';

  @override
  String get artistGalleryTitle => 'Your gallery';

  @override
  String artistGalleryArtworkCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count artworks',
      one: '1 artwork',
    );
    return '$_temp0';
  }

  @override
  String get artistGalleryStatActiveLabel => 'Active';

  @override
  String get artistGalleryStatViewsLabel => 'Views';

  @override
  String get artistGalleryStatLikesLabel => 'Likes';

  @override
  String get artistGalleryFilterAll => 'All';

  @override
  String get artistGalleryFilterActive => 'Active';

  @override
  String get artistGalleryFilterDraft => 'Draft';

  @override
  String get artistGalleryFilterSold => 'Sold';

  @override
  String get artistGallerySortByTitle => 'Sort by';

  @override
  String get artistGallerySortNewest => 'Newest';

  @override
  String get artistGallerySortOldest => 'Oldest';

  @override
  String get artistGallerySortMostViews => 'Most views';

  @override
  String get artistGallerySortMostLikes => 'Most likes';

  @override
  String get artistGallerySearchTitle => 'Search artworks';

  @override
  String get artistGallerySearchHint => 'Enter artwork title…';

  @override
  String get artistGalleryCreateNewTitle => 'Create new artwork';

  @override
  String get artistGalleryCreateNewDescription =>
      'Navigate to the Create tab to upload and create your new artwork.';

  @override
  String get artistGalleryGoToCreateButton => 'Go to Create';

  @override
  String get artistGalleryEmptyTitle => 'No artworks yet';

  @override
  String get artistGalleryEmptyDescription =>
      'Create your first artwork to get started.';

  @override
  String artistGalleryEditingToast(Object title) {
    return 'Editing $title';
  }

  @override
  String artistGallerySharingToast(Object title) {
    return 'Sharing $title';
  }

  @override
  String artistGalleryPublishSuccessToast(Object title) {
    return '\"$title\" published';
  }

  @override
  String artistGalleryUnpublishSuccessToast(Object title) {
    return '\"$title\" moved to draft';
  }

  @override
  String artistGalleryPublishFailedToast(Object title) {
    return 'Failed to publish \"$title\". Please try again.';
  }

  @override
  String artistGalleryUnpublishFailedToast(Object title) {
    return 'Failed to unpublish \"$title\". Please try again.';
  }

  @override
  String artistGalleryDeletedToast(Object title) {
    return '“$title” deleted.';
  }

  @override
  String get artistGalleryDeleteArtworkTitle => 'Delete artwork';

  @override
  String get artistGalleryPromoteUnavailableToast =>
      'Only active public artworks can be promoted.';

  @override
  String artistGalleryDeleteConfirmBody(Object title) {
    return 'Delete “$title”? You can’t undo this.';
  }

  @override
  String get artistCreatorCreateArtworkButton => 'Create artwork';

  @override
  String get artistCreatorCoverSelectedToast => 'Cover selected';

  @override
  String get artistCreatorPickImageFailedToast =>
      'Failed to pick an image. Please try again.';

  @override
  String get artistCreatorModelSelectedToast => '3D model selected';

  @override
  String get artistCreatorPickModelFailedToast =>
      'Failed to pick a 3D model. Please try again.';

  @override
  String get artistCreatorSelectImageToast => 'Please select an image';

  @override
  String get artistCreatorConnectWalletToPublishToast =>
      'Connect a wallet to publish wallet-linked artwork.';

  @override
  String get artistCreatorSelectCoverImageToast =>
      'Please select a cover image.';

  @override
  String get artistCreatorUploadModelToEnableArToast =>
      'Upload a 3D model to enable AR.';

  @override
  String get artistCreatorEnterLatLngOrDisableToast =>
      'Enter both latitude and longitude or disable coordinates.';

  @override
  String get artistCreatorInvalidCoordinatesToast =>
      'Coordinates must be valid latitude/longitude values.';

  @override
  String get artistCreatorCoverUrlMissingToast =>
      'Upload succeeded but cover URL is missing.';

  @override
  String get artistCreatorSubmittedPendingToast =>
      'Artwork submitted. Backend response pending.';

  @override
  String get artistCreatorSuccessTitle => 'Success!';

  @override
  String get artistCreatorSuccessBody =>
      'Your artwork has been created successfully!';

  @override
  String get artistCreatorViewGalleryButton => 'View gallery';

  @override
  String get artistCreatorCreateFailedToast =>
      'Failed to create artwork. Please try again.';

  @override
  String get artistCreatorHelpTitle => 'AR marker creation';

  @override
  String get artistCreatorHelpBody =>
      'Follow the 4-step process to create your AR artwork:\n\n1. Upload: Select your artwork image\n2. Details: Enter title, description, and pricing\n3. Settings: Configure location and features\n4. Review: Confirm and publish your artwork';

  @override
  String get artistStudioPageTitle => 'Studio';

  @override
  String get artistStudioArStatLabel => 'in AR';

  @override
  String artistStudioWorksCountLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count works',
      one: '1 work',
    );
    return '$_temp0';
  }

  @override
  String get artistStudioAccountPortfolioInvalid =>
      'Enter a valid web address, for example example.com.';

  @override
  String get artistPromotionRequiresWalletReason =>
      'Connect an approved artist wallet to request profile promotion.';

  @override
  String get artistPromotionConflictWithInstitutionReason =>
      'Institution wallets cannot self-serve artist promotion. Use a dedicated artist wallet.';

  @override
  String get artistPromotionRequiresApprovalReason =>
      'Profile promotion is available only for approved artist wallets.';

  @override
  String get artistStudioPromoteAction => 'Promote';

  @override
  String get artistStudioPromoteTooltip => 'Promote artist profile';

  @override
  String get artistStudioPromoteArtwork => 'Promote artwork';

  @override
  String get artistStudioPromoteProfile => 'Promote profile';

  @override
  String get artistStudioPromoteCollection => 'Promote collection';

  @override
  String get artistStudioPromoteComingSoon =>
      'Promotion tools are coming soon.';

  @override
  String get artistStudioTabGallery => 'Gallery';

  @override
  String get artistStudioTabExhibitions => 'Exhibitions';

  @override
  String get artistStudioTabAnalytics => 'Analytics';

  @override
  String get artistStudioUnlocksAfterDaoApprovalToast =>
      'Artist Studio unlocks once your application is approved.';

  @override
  String get artistStudioLockedTitle => 'Artist Studio is locked';

  @override
  String get artistStudioLockedDescription =>
      'Apply as an artist to unlock tools for publishing, showcasing and tracking your work.';

  @override
  String get institutionHubLockedTitle => 'Institution Hub is locked';

  @override
  String get institutionHubLockedDescription =>
      'Claim your institution or request a new presence to unlock tools for events, exhibitions and programme analytics.';

  @override
  String get artistStudioSettingsTitle => 'Studio Settings';

  @override
  String get artistStudioApplicationFieldPortfolioLabel =>
      'Portfolio or website';

  @override
  String get artistStudioApplicationFieldMediumLabel =>
      'Primary medium or focus';

  @override
  String get artistStudioApplicationFieldStatementLabel => 'Artist statement';

  @override
  String get artistStudioApplicationValidationPortfolio =>
      'Please provide a link to your work';

  @override
  String get artistStudioApplicationValidationMedium =>
      'Let reviewers know what you create';

  @override
  String artistStudioApplicationValidationStatementMinChars(Object min) {
    return 'Share at least $min characters about your work';
  }

  @override
  String get artistStudioApplicationSubmitButton => 'Submit application';

  @override
  String get desktopArtistStudioOverviewTitle => 'Studio Overview';

  @override
  String get desktopArtistStudioQuickActionsTitle => 'Quick Actions';

  @override
  String get desktopArtistStudioQuickActionInvitesTitle => 'Invites';

  @override
  String get desktopArtistStudioQuickActionInvitesSubtitle =>
      'View collaboration invites';

  @override
  String get desktopArtistStudioQuickActionInvitesPendingSubtitle =>
      'You have pending collaboration invites';

  @override
  String get desktopArtistStudioQuickActionCollaborationInvitesTitle =>
      'Collaboration Invites';

  @override
  String get desktopArtistStudioQuickActionExhibitionsTitle => 'My Exhibitions';

  @override
  String get desktopArtistStudioQuickActionExhibitionsSubtitle =>
      'View exhibitions you collaborate on';

  @override
  String get desktopArtistStudioQuickActionCreateArtworkTitle =>
      'Create Artwork';

  @override
  String get desktopArtistStudioQuickActionCreateArtworkSubtitle =>
      'Upload and publish new work';

  @override
  String get desktopArtistStudioQuickActionMyGalleryTitle => 'My Gallery';

  @override
  String get desktopArtistStudioQuickActionMyGallerySubtitle =>
      'View all artworks';

  @override
  String get desktopArtistStudioQuickActionAnalyticsTitle => 'Analytics';

  @override
  String get desktopArtistStudioQuickActionAnalyticsSubtitle =>
      'View performance stats';

  @override
  String get desktopArtistStudioStatisticsTitle => 'Studio Statistics';

  @override
  String get desktopArtistStudioRecentActivityTitle => 'Recent Activity';

  @override
  String get desktopArtistStudioNoRecentActivityLabel => 'No recent activity';

  @override
  String get desktopArtistStudioPromoteProfileTitle => 'Promote Profile';

  @override
  String get desktopArtistStudioPromoteProfileSubtitle =>
      'Boost profile visibility with priority placement';

  @override
  String get desktopArtistStudioCreatorWorkspaceSubtitle =>
      'Open a dedicated creator workspace and stay in flow.';

  @override
  String get desktopArtistStudioMyProfile => 'my profile';

  @override
  String get desktopArtistStudioVerificationNotAppliedTitle => 'Not Applied';

  @override
  String get desktopArtistStudioVerificationNotAppliedDescription =>
      'Apply for artist verification';

  @override
  String get desktopArtistStudioVerificationLoadingTitle => 'Loading…';

  @override
  String get desktopArtistStudioVerificationLoadingDescription =>
      'Checking verification status';

  @override
  String get desktopArtistStudioVerificationApprovedTitle => 'Verified artist';

  @override
  String get desktopArtistStudioVerificationApprovedDescription =>
      'Your studio is verified';

  @override
  String get desktopArtistStudioVerificationPendingTitle => 'Pending Review';

  @override
  String get desktopArtistStudioVerificationPendingDescription =>
      'Application under review';

  @override
  String get desktopArtistStudioVerificationRejectedTitle =>
      'Application Rejected';

  @override
  String get desktopArtistStudioVerificationRejectedDescription =>
      'Please resubmit with improvements';

  @override
  String get desktopArtistStudioApplyForVerificationButton =>
      'Apply for Verification';

  @override
  String get desktopArtistStudioStatArtworks => 'Artworks';

  @override
  String get desktopArtistStudioStatViews => 'Views';

  @override
  String get desktopArtistStudioStatLikes => 'Likes';

  @override
  String get desktopArtistStudioStatSales => 'Sales';

  @override
  String get desktopInstitutionPromotionWalletRequiredReason =>
      'Connect a wallet to create promotions.';

  @override
  String get desktopInstitutionPromotionRequiresApprovalReason =>
      'Institution approval is required before creating promotions.';

  @override
  String get desktopInstitutionPromoteProfileTitle => 'Promote Institution';

  @override
  String get desktopInstitutionPromoteProfileSubtitle =>
      'Boost institution visibility with priority placement';

  @override
  String get desktopInstitutionCreatorWorkspaceSubtitle =>
      'Launch institution creator workspaces as dedicated desktop flows.';

  @override
  String get desktopInstitutionCreateEventTitle => 'Create Event';

  @override
  String get desktopInstitutionCreateEventSubtitle =>
      'Save a draft or publish an event';

  @override
  String get desktopInstitutionCreateExhibitionSubtitle =>
      'Create a curated exhibition experience';

  @override
  String get desktopInstitutionManageEventsTitle => 'Manage Events';

  @override
  String get desktopInstitutionManageEventsSubtitle =>
      'Edit upcoming events and attendance details';

  @override
  String get desktopInstitutionMyExhibitionsTitle => 'My Exhibitions';

  @override
  String get desktopInstitutionMyExhibitionsSubtitle =>
      'Review and update institution exhibitions';

  @override
  String get desktopInstitutionStatsTitle => 'Institution Stats';

  @override
  String get desktopInstitutionVerificationNotAppliedTitle => 'Not Applied';

  @override
  String get desktopInstitutionVerificationNotAppliedDescription =>
      'Apply for institution verification';

  @override
  String get desktopInstitutionVerificationApprovedDescription =>
      'Your institution is verified';

  @override
  String get desktopInstitutionVerificationPendingDescription =>
      'Application under review';

  @override
  String get desktopInstitutionVerificationApplyHint =>
      'Verification unlocks institution publishing tools and promotions.';

  @override
  String get desktopInstitutionStatVisitors => 'Visitors';

  @override
  String get desktopInstitutionStatRevenue => 'Revenue';

  @override
  String get desktopInstitutionNoUpcomingEventsLabel => 'No upcoming events';

  @override
  String get commonRemove => 'Remove';

  @override
  String get commonNow => 'Now';

  @override
  String get commonNotAvailableShort => '–';

  @override
  String get eventManagerWord => 'Manage';

  @override
  String get eventManagerTitle => 'Event manager';

  @override
  String eventManagerCountEvents(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n events',
      one: '$n event',
    );
    return '$_temp0';
  }

  @override
  String get eventManagerCountEventsLabel => 'Events';

  @override
  String get eventManagerCountOnNow => 'On now';

  @override
  String get eventManagerStartingSoon => 'Starting soon';

  @override
  String get eventManagerDraft => 'Draft';

  @override
  String get eventManagerNoDate => 'No date';

  @override
  String get eventManagerNothingFound => 'Nothing found.';

  @override
  String eventManagerMoreActions(Object actions) {
    return 'More: $actions';
  }

  @override
  String get eventManagerEmptyTitle => 'Nothing here.';

  @override
  String get eventManagerEmptyDescription => 'You have no events yet.';

  @override
  String get eventManagerFilterAll => 'All';

  @override
  String get eventManagerFilterUpcoming => 'Upcoming';

  @override
  String get eventManagerFilterActive => 'On now';

  @override
  String get eventManagerFilterCompleted => 'Done';

  @override
  String get eventManagerOptionsSubtitle => 'Choose what to do with this event';

  @override
  String eventManagerStartsSoonAlert(Object title, String time) {
    return '“$title” starts in $time';
  }

  @override
  String get eventManagerSearchHint => 'Enter event name or keyword...';

  @override
  String get eventManagerDeleteTitle => 'Delete Event';

  @override
  String eventManagerDeleteBody(Object title) {
    return 'Delete \"$title\"? This cannot be undone.';
  }

  @override
  String eventManagerDeletedToast(Object title) {
    return '$title deleted';
  }

  @override
  String get collabRoleLabel => 'Role';

  @override
  String get collabRoleViewer => 'Viewer';

  @override
  String get collabRoleCurator => 'Curator';

  @override
  String get collabRoleEditor => 'Editor';

  @override
  String get collabRolePublisher => 'Publisher';

  @override
  String get collabRoleAdmin => 'Admin';

  @override
  String get exhibitionListDisabledTitle => 'Exhibitions are not enabled';

  @override
  String get exhibitionListDisabledSubtitle =>
      'This feature is currently disabled.';

  @override
  String get exhibitionListTitle => 'Exhibitions';

  @override
  String exhibitionListMoreActions(String actions) {
    return 'More: $actions.';
  }

  @override
  String exhibitionListCounts(int mine, int others) {
    return '$mine yours · $others with others';
  }

  @override
  String get exhibitionListOnNow => 'on now';

  @override
  String exhibitionListEnded(String date) {
    return 'Ended $date';
  }

  @override
  String get exhibitionListMyExhibitionsTab => 'Mine';

  @override
  String get exhibitionListCollaboratingTab => 'With others';

  @override
  String get exhibitionListCreateTitle => 'Create Exhibition';

  @override
  String get exhibitionListCreateSubtitle =>
      'Curate artworks and invite collaborators';

  @override
  String get exhibitionListCreateNewButton => 'New';

  @override
  String get exhibitionListEmptyMineTitle => 'No exhibitions yet';

  @override
  String get exhibitionListEmptyMineDescriptionCanCreate =>
      'Create your first exhibition to showcase artworks and invite collaborators.';

  @override
  String get exhibitionListEmptyMineDescriptionReadonly =>
      'Your hosted exhibitions will appear here.';

  @override
  String get exhibitionListRoleHost => 'Host';

  @override
  String get exhibitionListEmptyCollaboratingTitle => 'No collaborations yet';

  @override
  String get exhibitionListEmptyCollaboratingDescription =>
      'When someone invites you to collaborate on an exhibition, it will appear here.';

  @override
  String get exhibitionListRoleCollaborator => 'Collaborator';

  @override
  String get collabPanelNoInvitePermission =>
      'You do not have permission to invite collaborators.';

  @override
  String get collabPanelEnterUsernameOrEmail => 'Enter a username or email.';

  @override
  String get collabPanelUseUsernameOrEmail =>
      'Use a username or email to invite someone.';

  @override
  String get collabPanelInviteSent => 'Invite sent.';

  @override
  String get collabPanelInviteFailed => 'Could not send invite. Try again.';

  @override
  String get collabPanelRoleUpdated => 'Role updated.';

  @override
  String get collabPanelRoleUpdateFailed => 'Could not update role.';

  @override
  String get collabPanelRemoveConfirmTitle => 'Remove collaborator?';

  @override
  String collabPanelRemoveConfirmBody(Object name) {
    return '$name will lose access.';
  }

  @override
  String get collabPanelGenericUser => 'this person';

  @override
  String get collabPanelRemoved => 'Removed.';

  @override
  String get collabPanelRemoveFailed => 'Could not remove collaborator.';

  @override
  String get collabPanelLoadFailed => 'Could not load collaborators.';

  @override
  String get collabPanelNoCollaborators => 'No collaborators yet.';

  @override
  String get collabPanelInviteTitle => 'Invite someone';

  @override
  String get collabPanelUsernameOrEmailHint => 'Username or email';

  @override
  String get collabPanelInviteHint =>
      'Invite collaborators by username or email.';

  @override
  String marketplaceNetworkLabel(Object network) {
    return 'Network: $network';
  }

  @override
  String marketplaceWalletLabel(Object wallet) {
    return 'Wallet: $wallet';
  }

  @override
  String get marketplaceConnectWalletTitle => 'Wallet connection';

  @override
  String get marketplaceConnectWalletDescription =>
      'Connect a Solana wallet to view digital editions linked to your account.';

  @override
  String get marketplaceSettingsShowArOnlyTitle => 'Show AR-only collections';

  @override
  String get marketplaceSettingsShowArOnlyDescription =>
      'Filter collections that require AR interaction.';

  @override
  String get marketplaceFeaturedTab => 'Featured';

  @override
  String get marketplaceTrendingTab => 'Trending';

  @override
  String get marketplaceMyListingsTab => 'My listings';

  @override
  String get marketplaceFeaturedCollectionsTitle => 'Featured collections';

  @override
  String get marketplaceFeaturedCollectionsSubtitle =>
      'Curated digital editions and AR-ready series from the community.';

  @override
  String get marketplaceNoMintedNftsTitle =>
      'No digital editions available yet';

  @override
  String get marketplaceNoMintedNftsDescription =>
      'Listings appear once an artwork has a digital edition.';

  @override
  String get marketplaceTrendingThisWeekTitle => 'Active this week';

  @override
  String get marketplaceTrendingThisWeekSubtitle =>
      'Digital editions with recent community attention.';

  @override
  String get marketplaceNoTrendingNftsTitle => 'No active digital editions yet';

  @override
  String get marketplaceNoTrendingNftsDescription =>
      'Check back later as digital edition activity grows.';

  @override
  String get marketplaceMyCollectionTitle => 'My digital editions';

  @override
  String marketplaceMyCollectionCount(Object count) {
    return '$count digital editions';
  }

  @override
  String get marketplaceListedForSaleTitle => 'Available listing';

  @override
  String get marketplaceListNftForSaleTitle => 'List digital edition';

  @override
  String get marketplacePriceKub8Label => 'Price (KUB8)';

  @override
  String get marketplaceDetailCollectionLabel => 'Collection';

  @override
  String get marketplaceDetailArtworkLabel => 'Artwork';

  @override
  String get marketplaceTokenIdLabel => 'Token ID';

  @override
  String get marketplaceMintedLabel => 'Issued as digital edition';

  @override
  String get marketplaceTotalSupplyLabel => 'Total supply';

  @override
  String get marketplaceRarityLabel => 'Rarity';

  @override
  String get marketplaceOwnedNftStatus => 'Owned digital edition';

  @override
  String get marketplaceOwnedNftListedStatus => 'Owned digital edition, listed';

  @override
  String get marketplaceEmptyCollectionTitle => 'No digital editions yet';

  @override
  String get marketplaceEmptyCollectionDescription =>
      'Create digital editions from artworks and keep them here.';

  @override
  String get marketplaceExploreArArtButton => 'Explore art map';

  @override
  String get marketplaceListForSaleButton => 'List digital edition';

  @override
  String get marketplaceListForSaleSuccessToast => 'Listed for sale.';

  @override
  String get marketplaceListForSaleFailedToast =>
      'Unable to list this digital edition right now.';

  @override
  String get marketplaceRemoveFromSaleTitle => 'Remove from sale';

  @override
  String get marketplaceRemoveFromSaleConfirmBody =>
      'Remove this digital edition from listings?';

  @override
  String get marketplaceRemoveFromSaleSuccessToast =>
      'Digital edition removed from listing.';

  @override
  String get marketplaceMintConnectWalletTitle =>
      'Wallet required for digital editions';

  @override
  String get marketplaceMintConnectWalletDescription =>
      'Connect a wallet only if you want to create digital editions from artworks.';

  @override
  String get marketplaceMintSuccessTitle => 'Digital edition created';

  @override
  String get marketplaceMintSuccessDescription =>
      'Your digital edition is ready. You can view it in your wallet.';

  @override
  String get marketplaceViewInWalletButton => 'View in wallet';

  @override
  String get marketplaceMintFailedTitle => 'Creation failed';

  @override
  String get marketplaceMintFailedDescription =>
      'The digital edition could not be created right now. Please try again.';

  @override
  String get marketplaceArBadgeLabel => 'AR';

  @override
  String get marketplaceListedForLabel => 'Listed for';

  @override
  String get marketplaceOwnedLabel => 'Owned';

  @override
  String get marketplacePropertiesTitle => 'Properties';

  @override
  String get marketplaceSoldOutBadgeLabel => 'SOLD OUT';

  @override
  String get marketplaceCardActionListed => 'Listed';

  @override
  String get marketplaceCardActionMint => 'Create edition';

  @override
  String get marketplaceCardActionView => 'View';

  @override
  String get marketplaceNftArtworkStatus => 'Digital edition artwork';

  @override
  String get marketplaceNftArtworkStatusArEnabled =>
      'Digital edition artwork - AR enabled';

  @override
  String get marketplaceMintUnavailableLabel => 'Edition creation unavailable';

  @override
  String get marketplaceSoldOutLabel => 'Sold out';

  @override
  String get marketplacePrimarySoldOutLabel => 'Primary sold out';

  @override
  String get marketplaceMintNftButtonLabel => 'Create digital edition';

  @override
  String get marketplaceArRequiredTitle => 'Location visit required';

  @override
  String get marketplaceArRequiredDescription =>
      'This digital edition requires interaction with the artwork’s location. Visit the artwork and use the AR scanner if the artist enabled it.';

  @override
  String get marketplaceGoToArButton => 'Go to AR';

  @override
  String get marketplaceMintDialogTitle => 'Create digital edition';

  @override
  String marketplaceMintConfirmCollectionDescription(Object collection) {
    return 'You are creating a digital edition from the \"$collection\" collection.';
  }

  @override
  String get marketplaceMintPriceLabel => 'Edition price:';

  @override
  String get marketplaceConfirmMintButton => 'Create digital edition';

  @override
  String marketplaceTokenNumberLabel(String tokenId) {
    return 'Token #$tokenId';
  }

  @override
  String get marketplaceHelpTooltip => 'Marketplace help';

  @override
  String get marketplaceSettingsTooltip => 'Marketplace settings';

  @override
  String marketplaceOpenSeriesDetailsSemantic(Object title) {
    return 'Open details for $title';
  }

  @override
  String marketplaceOpenCollectibleDetailsSemantic(
      Object title, Object tokenId) {
    return 'Open details for $title, token $tokenId';
  }

  @override
  String get marketplaceShareTooltip => 'Share collection';

  @override
  String get marketplaceListForSaleTooltip => 'List for sale';

  @override
  String get marketplaceRemoveFromSaleTooltip => 'Remove from sale';

  @override
  String get marketplaceRemoveFromSaleFailedToast =>
      'Unable to remove this digital edition from listing right now.';

  @override
  String get marketplaceValueNotListedLabel => 'Not listed';

  @override
  String get marketplaceValueLastSaleLabel => 'Last sale';

  @override
  String get marketplaceValueMintPriceLabel => 'Edition price';

  @override
  String get marketplaceOwnedCollectionTitle => 'Owned collection';

  @override
  String get marketplaceOwnedCollectionSubtitle =>
      'Digital editions currently held by this wallet.';

  @override
  String get marketplaceListedForSaleSubtitle =>
      'Digital editions currently visible to marketplace buyers.';

  @override
  String get marketplaceArOnlyFilterActiveLabel => 'AR only';

  @override
  String get marketplaceArOnlyFilterInactiveLabel => 'All editions';

  @override
  String marketplaceListingDialogDescription(Object title) {
    return 'Set a KUB8 sale price for $title.';
  }

  @override
  String get marketplacePriceRequiredError => 'Enter a price.';

  @override
  String get marketplacePriceInvalidError => 'Enter a price greater than 0.';

  @override
  String get marketplacePropertyMintTimestampLabel => 'Issued at';

  @override
  String get marketplacePropertyMintedByLabel => 'Issued by';

  @override
  String get marketplaceNftCollectibleLabel => 'Digital edition';

  @override
  String get collectibleRarityCommon => 'Common';

  @override
  String get collectibleRarityUncommon => 'Uncommon';

  @override
  String get collectibleRarityRare => 'Rare';

  @override
  String get collectibleRarityEpic => 'Epic';

  @override
  String get collectibleRarityLegendary => 'Legendary';

  @override
  String get collectibleRarityMythic => 'Mythic';

  @override
  String get collectibleStatusMinted => 'Issued as digital edition';

  @override
  String get collectibleStatusListed => 'Listed';

  @override
  String get collectibleStatusSold => 'Sold';

  @override
  String get collectibleStatusTransferred => 'Transferred';

  @override
  String get collectibleStatusBurned => 'Burned';

  @override
  String get communityPostingFeatureLabel => 'Posting';

  @override
  String get daoProposalCategoryLabel => 'Category';

  @override
  String get daoCategoryPlatformUpdate => 'Platform update';

  @override
  String get daoCategoryNewFeature => 'New feature';

  @override
  String get daoCategoryPolicyChange => 'Policy change';

  @override
  String get daoCategoryTreasuryAllocation => 'Treasury allocation';

  @override
  String get daoCategoryCommunityInitiative => 'Community initiative';

  @override
  String get daoCategoryTechnicalImprovement => 'Technical improvement';

  @override
  String get daoProposalTypePlatformUpdate => 'Platform update';

  @override
  String get daoProposalTypeRewards => 'Rewards';

  @override
  String get daoProposalTypeFeatureRequest => 'Feature request';

  @override
  String get daoProposalTypeGovernance => 'Governance';

  @override
  String get daoProposalTypeCommunity => 'Community';

  @override
  String get daoProposalRequirementsTitle => 'Proposal Requirements';

  @override
  String get daoProposalRequirementWalletConnected =>
      'Wallet connection required to submit';

  @override
  String get daoProposalRequirementClearlyDefined =>
      'Proposal must be clearly defined';

  @override
  String get daoProposalRequirementVotingPeriod => 'Voting period: 3-14 days';

  @override
  String get daoProposalRequirementQuorumTargets =>
      'Quorum targets are enforced by DAO config';

  @override
  String get daoProposalFillRequiredFieldsToast =>
      'Please fill in all required fields';

  @override
  String get daoProposalWalletRequiredToast =>
      'Connect a wallet to submit proposals.';

  @override
  String get daoProposalSubmittedToast => 'Proposal submitted to DAO';

  @override
  String get daoProposalSubmitFailedToast =>
      'Unable to submit proposal right now.';

  @override
  String get daoQuorumReached => 'Quorum reached';

  @override
  String get daoQuorumPending => 'Quorum pending';

  @override
  String get daoVoteWalletRequiredToast => 'Connect a wallet before voting.';

  @override
  String get daoVoteSubmittedYesToast => 'Vote Yes submitted';

  @override
  String get daoVoteSubmittedNoToast => 'Vote No submitted';

  @override
  String get daoVoteSubmitFailedToast => 'Unable to submit vote right now.';

  @override
  String get daoVoteYesButton => 'Vote Yes';

  @override
  String get daoVoteNoButton => 'Vote No';

  @override
  String daoProposalVotesYesLabel(Object count) {
    return 'Yes: $count';
  }

  @override
  String daoProposalVotesNoLabel(Object count) {
    return 'No: $count';
  }

  @override
  String daoProposalVotesAbstainLabel(Object count) {
    return 'Abstain: $count';
  }

  @override
  String get daoVotingHistoryUnknownProposal => 'Unknown Proposal';

  @override
  String get daoVoteChoiceYes => 'Yes';

  @override
  String get daoVoteChoiceNo => 'No';

  @override
  String get daoVoteChoiceAbstain => 'Abstain';

  @override
  String get daoVotingResultPassing => 'Passing';

  @override
  String get daoVotingResultNotPassing => 'Not Passing';

  @override
  String daoVotingHistoryYourPowerLabel(Object power) {
    return 'Your power: $power';
  }

  @override
  String get daoVotingHistoryEmptyTitle => 'No voting history yet';

  @override
  String get daoVotingHistoryEmptyDescription =>
      'Cast your first vote on an active proposal';

  @override
  String get daoActiveProposalsEmptyTitle => 'No active proposals';

  @override
  String get daoActiveProposalsEmptyDescription =>
      'Submit a proposal or review to get governance moving.';

  @override
  String get daoTreasuryTitle => 'DAO Treasury';

  @override
  String get daoTreasurySubtitle =>
      'Community-controlled funds for platform development';

  @override
  String get daoTreasuryInflowLabel => 'Inflow';

  @override
  String get daoTreasuryOutflowLabel => 'Outflow';

  @override
  String get daoTreasuryProposalsLabel => 'Proposals';

  @override
  String get daoRecentTransactionsTitle => 'Recent Transactions';

  @override
  String get daoRecentTransactionsEmptyTitle => 'No recent transactions';

  @override
  String get daoRecentTransactionsEmptyDescription => '';

  @override
  String commonTimeAgoDays(Object count) {
    return '${count}d ago';
  }

  @override
  String commonTimeAgoHours(Object count) {
    return '${count}h ago';
  }

  @override
  String commonTimeAgoMinutes(Object count) {
    return '${count}m ago';
  }

  @override
  String get daoTreasuryProposalsEmptyTitle => 'No treasury proposals yet';

  @override
  String get daoTreasuryProposalsEmptyDescription =>
      'Create a treasury request to allocate KUB8 to initiatives.';

  @override
  String get daoTreasuryProposalsTitle => 'Treasury Proposals';

  @override
  String get daoCreateProposalButton => 'Create proposal';

  @override
  String get daoVoteDelegationTitle => 'Vote Delegation';

  @override
  String get daoVoteDelegationSubtitle =>
      'Delegate your voting power to trusted community members';

  @override
  String get daoTopDelegatesTitle => 'Top Delegates';

  @override
  String get daoTopDelegatesEmptyTitle => 'No delegates yet';

  @override
  String get daoTopDelegatesEmptyDescription =>
      'No delegates have been registered yet.';

  @override
  String get daoDelegateActiveLabel => 'Active';

  @override
  String get daoTapToDelegateHint => 'Tap to delegate';

  @override
  String get daoDelegationActionsTitle => 'Delegation Actions';

  @override
  String get daoDelegationActionsSubtitle =>
      'Choose how to use your voting power';

  @override
  String get daoDelegateToTrustedMembersButton => 'Delegate to Trusted Members';

  @override
  String get daoSelfDelegateButton => 'Self Delegate';

  @override
  String get daoRevokeButton => 'Revoke';

  @override
  String get daoDelegateVotingPowerDialogTitle => 'Delegate Voting Power';

  @override
  String daoDelegateVotingPowerDialogBody(
      Object votingPower, Object delegateName) {
    return 'Are you sure you want to delegate your $votingPower voting power to $delegateName?';
  }

  @override
  String get daoDelegationBenefitsTitle => 'Delegation Benefits';

  @override
  String get daoDelegationBenefitsBody =>
      '• Your delegate will vote on your behalf\n• You can revoke delegation anytime\n• Your voting power remains yours';

  @override
  String get daoConfirmDelegationButton => 'Confirm Delegation';

  @override
  String daoDelegationSuccessToast(Object delegateName) {
    return 'Voting power successfully delegated to $delegateName';
  }

  @override
  String get daoDelegationFailedToast =>
      'Unable to save the delegation. Try again.';

  @override
  String get daoViewDelegationDetailsAction => 'View Details';

  @override
  String get daoDelegationActiveTitle => 'Delegation Active';

  @override
  String get daoDelegationDetailDelegateLabel => 'Delegate';

  @override
  String get daoDelegationDetailVotingPowerLabel => 'Voting Power';

  @override
  String get daoDelegationDetailStatusLabel => 'Status';

  @override
  String get daoDelegationDetailStartedLabel => 'Started';

  @override
  String get daoDelegationStatusActive => 'Active';

  @override
  String get daoDelegationStartedJustNow => 'Just now';

  @override
  String get daoRevokeDelegationButton => 'Revoke Delegation';

  @override
  String get daoDelegationRevokedToast => 'Delegation revoked successfully';

  @override
  String get daoSelfDelegationEnabledToast => 'Self-delegation enabled';

  @override
  String get commonPost => 'Post';

  @override
  String get commonComments => 'Comments';

  @override
  String get postDetailRepliesTitle => 'Replies';

  @override
  String get commonLikes => 'Likes';

  @override
  String get commonReply => 'Reply';

  @override
  String get commonSend => 'Send';

  @override
  String get commonYou => 'You';

  @override
  String get profilePublicViewLabel => 'Public view';

  @override
  String get profilePublicViewNotice => 'This is what others see.';

  @override
  String get profileExitPublicViewLabel => 'Exit preview';

  @override
  String get profileAddCoverLabel => 'Add a cover';

  @override
  String get profileFiguresLabel => 'Figures';

  @override
  String profileCollectionKindLine(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count works',
      one: '1 work',
    );
    return 'Collection · $_temp0';
  }

  @override
  String get commonUnknown => 'Unknown';

  @override
  String get commonUnnamed => 'Unnamed';

  @override
  String get commonOwner => 'Owner';

  @override
  String get commonJoined => 'Joined';

  @override
  String get commonJoin => 'Join';

  @override
  String get commonPublic => 'Public';

  @override
  String get commonPrivate => 'Private';

  @override
  String get commonRefresh => 'Refresh';

  @override
  String commonMembersCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count members',
      one: '1 member',
    );
    return '$_temp0';
  }

  @override
  String commonCommentsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count comments',
      one: '1 comment',
    );
    return '$_temp0';
  }

  @override
  String communityPostLikesCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count likes',
      one: '1 like',
    );
    return '$_temp0';
  }

  @override
  String communityPostRepostsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reposts',
      one: '1 repost',
    );
    return '$_temp0';
  }

  @override
  String commonDistanceKmAway(Object value) {
    return '$value km away';
  }

  @override
  String commonTimeAgoWeeks(Object count) {
    return '${count}w ago';
  }

  @override
  String get commonTimeAgoJustNow => 'Just now';

  @override
  String get presenceOnlineLabel => 'Online';

  @override
  String presenceLastSeenLabel(Object timeAgo) {
    return 'Last seen $timeAgo';
  }

  @override
  String presenceLastSeenAtLabel(Object location) {
    return 'Last seen at $location';
  }

  @override
  String get postDetailLoadPostFailedMessage => 'Failed to load post.';

  @override
  String get postDetailMoreOptionsReportAction => 'Report';

  @override
  String get postDetailReportPostDialogTitle => 'Report post';

  @override
  String get postDetailReportPostDialogQuestion =>
      'Why are you reporting this post?';

  @override
  String get postDetailEditPostTitle => 'Edit post';

  @override
  String get postDetailPostUpdatedToast => 'Post updated';

  @override
  String get postDetailUpdatePostFailedToast => 'Failed to update post.';

  @override
  String get postDetailDeletePostTitle => 'Delete post';

  @override
  String get postDetailDeletePostBody =>
      'Are you sure you want to delete this post? This action cannot be undone.';

  @override
  String get postDetailPostDeletedToast => 'Post deleted';

  @override
  String get postDetailDeletePostFailedToast => 'Failed to delete post.';

  @override
  String get postDetailPostLikedToast => 'Post liked';

  @override
  String get postDetailLikeRemovedToast => 'Like removed';

  @override
  String get postDetailUndoLikeFailedToast => 'Failed to undo like.';

  @override
  String get postDetailUpdateLikeFailedToast => 'Failed to update like.';

  @override
  String get postDetailRetryLikeFailedToast => 'Retry failed.';

  @override
  String get postDetailCommentAddedToast => 'Comment added';

  @override
  String get postDetailAddCommentFailedToast => 'Failed to add comment.';

  @override
  String get postDetailCommentSendUnconfirmed =>
      'We could not confirm that your comment was sent. Check the comments before you send it again.';

  @override
  String get postDetailUpdateCommentLikeFailedToast => 'Failed to update like.';

  @override
  String get postDetailLoadLikesFailedMessage => 'Failed to load likes.';

  @override
  String get postDetailNoLikesTitle => 'No likes yet';

  @override
  String get postDetailNoLikesDescription => 'Be the first to like this';

  @override
  String get postDetailSharePostTitle => 'Share post';

  @override
  String get postDetailSearchProfilesHint => 'Search for profiles…';

  @override
  String get postDetailCopyLink => 'Copy link';

  @override
  String get postDetailLinkCopiedToast => 'Link copied to clipboard';

  @override
  String get postDetailShareViaEllipsis => 'Share via…';

  @override
  String get postDetailNoProfilesFoundTitle => 'No profiles found';

  @override
  String get postDetailNoProfilesFoundDescription =>
      'Try a different search term';

  @override
  String get postDetailShareDmDefaultMessage => 'Check out this post!';

  @override
  String postDetailShareSuccessToast(Object username) {
    return 'Shared post with @$username';
  }

  @override
  String get postDetailShareFailedToast => 'Failed to share.';

  @override
  String get postDetailRepostTitle => 'Repost';

  @override
  String get postDetailRepostButton => 'Repost';

  @override
  String get postDetailRepostSuccessToast => 'Reposted!';

  @override
  String get postDetailRepostWithCommentSuccessToast =>
      'Reposted with comment!';

  @override
  String get postDetailRepostFailedToast => 'Failed to repost.';

  @override
  String get postDetailRepostThoughtsHint => 'Add your thoughts (optional)';

  @override
  String get postDetailRepostingLabel => 'Reposting:';

  @override
  String get postDetailNoCommentsTitle => 'No comments yet';

  @override
  String get postDetailNoCommentsDescription =>
      'Be the first to start the conversation';

  @override
  String postDetailReplyingToLabel(Object author) {
    return 'Replying to $author';
  }

  @override
  String get postDetailWriteCommentHint => 'Write a comment…';

  @override
  String get postDetailLinkedArtworkLabel => 'Linked artwork';

  @override
  String get postDetailOriginalUnavailableMessage =>
      'Original post is no longer available';

  @override
  String get communityGroupsRefreshFailedToast => 'Could not refresh groups.';

  @override
  String get communityGroupsLoadFailed => 'Could not load groups.';

  @override
  String get communityCommentsLoadFailed => 'Could not load comments.';

  @override
  String get communityGroupMembershipUpdateFailedToast =>
      'Could not update group membership.';

  @override
  String get communityGroupNoDescription => 'No description provided.';

  @override
  String get communityGroupLatestPostLabel => 'Latest post';

  @override
  String get communityOpenGroupFeedButton => 'Open group feed';

  @override
  String get communityLocationEnableServicesToast =>
      'Enable location services to attach your location.';

  @override
  String get communityLocationPermissionRequiredToast =>
      'Location permission is required.';

  @override
  String get communityLocationUnableToDetermineToast =>
      'Unable to determine your location. Turn on location and try again.';

  @override
  String get communityLocationUnableToAccessToast =>
      'Unable to access your location.';

  @override
  String get communityArtFeedLocationPermissionRequiredError =>
      'Location permission is required for the art feed.';

  @override
  String get communityArtFeedLoadFailedError => 'Unable to load the art feed.';

  @override
  String get communityArtFeedLoadFailedToast =>
      'Unable to load the art feed right now.';

  @override
  String get communityFollowingFeedUnavailableToast =>
      'Following feed is unavailable. Please try again later.';

  @override
  String get communityDiscoverFeedUnavailableToast =>
      'Your feed is unavailable. Please try again later.';

  @override
  String get communityScreenTitle => 'Community';

  @override
  String get communityFollowingTab => 'Following';

  @override
  String get communityGroupsTab => 'Groups';

  @override
  String get communityArtTab => 'Art';

  @override
  String get communityFeedEmptyTitle => 'No posts yet';

  @override
  String get communityFeedEmptyDescription =>
      'Follow artists, institutions, and groups to see updates here.';

  @override
  String get communityUpdatesSignIn => 'Sign in to see your updates.';

  @override
  String get communityDiscoverEmptyTitle => 'Nothing to discover yet';

  @override
  String get communityDiscoverEmptyDescription =>
      'New discussions, artworks, and cultural updates will appear here.';

  @override
  String communityNewPostsBanner(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new posts',
      one: '1 new post',
    );
    return 'Show $_temp0';
  }

  @override
  String get communityGroupsEmptyTitle => 'No groups yet';

  @override
  String get communityGroupsEmptyDescription =>
      'Create a group or join one to start collaborating.';

  @override
  String communityGroupsEmptySearchDescription(Object query) {
    return 'No groups found for \"$query\".';
  }

  @override
  String get communityGroupsEndOfDirectory => 'End of directory';

  @override
  String get communityGroupsSearchHint => 'Search community groups';

  @override
  String get communityGroupsDirectoryTitle => 'Group directory';

  @override
  String get communityGroupsDirectoryDescription =>
      'Find focused spaces for critiques, exhibitions, public art, events, and collaborations.';

  @override
  String get communityGroupsJoinedSectionTitle => 'Your groups';

  @override
  String get communityGroupsDiscoverSectionTitle => 'Discover public groups';

  @override
  String get communityClearSearchTooltip => 'Clear search';

  @override
  String get communityFabNewPost => 'New post';

  @override
  String get communityFabCreateGroup => 'Create group';

  @override
  String get communityFabGroupPost => 'Group post';

  @override
  String get communityFabArtDrop => 'Share artwork';

  @override
  String get communityFabPostReview => 'Write a review';

  @override
  String get communityGroupIntro =>
      'Start a group for people who make or follow art together.';

  @override
  String get communityGroupNext => 'What happens next';

  @override
  String get communityGroupOwnership => 'You own the group';

  @override
  String get communityGroupOwnerHint => 'You can write the first post.';

  @override
  String get communityGroupPublicHeading => 'Public groups';

  @override
  String get communityGroupPrivateHeading => 'Private groups';

  @override
  String get communityCreateGroupTitle => 'Create Group';

  @override
  String get communityCreateGroupNameLabel => 'Group Name';

  @override
  String get communityCreateGroupNameHint => 'e.g. Ljubljana creators';

  @override
  String get communityCreateGroupDescriptionLabel => 'Description';

  @override
  String get communityCreateGroupDescriptionHint => 'What is this group about?';

  @override
  String get communityCreateGroupPublicLabel => 'Public Group';

  @override
  String get communityCreateGroupPublicHint => 'Anyone can join and see posts.';

  @override
  String get communityCreateGroupPrivateHint =>
      'Only the owner and members can see the group and its posts.';

  @override
  String get communityCreateGroupButton => 'Create group';

  @override
  String get communityCreateGroupFailedToast =>
      'Unable to create group right now.';

  @override
  String communityGroupCreatedToast(Object name) {
    return 'Group \"$name\" created.';
  }

  @override
  String get communityViewPostButton => 'View post';

  @override
  String get communitySearchTypeProfiles => 'Profiles';

  @override
  String get communitySearchTypeArtworks => 'Artworks';

  @override
  String get communitySearchTypeInstitutions => 'Institutions';

  @override
  String get communitySearchTypeScreens => 'Screens';

  @override
  String get communitySearchTypePosts => 'Posts';

  @override
  String get communitySearchTypeEvents => 'Events';

  @override
  String get communitySearchTypeExhibitions => 'Exhibitions';

  @override
  String get communitySearchTypePlaces => 'Places';

  @override
  String get searchResultsSemanticLabel => 'Search results';

  @override
  String get communitySearchHintProfiles => 'Search people…';

  @override
  String get communitySearchHintArtworks => 'Search artworks…';

  @override
  String get communitySearchHintInstitutions => 'Search institutions…';

  @override
  String get communitySearchHintScreens => 'Search screens…';

  @override
  String get communitySearchHintPosts => 'Search posts…';

  @override
  String get communitySearchEmptyStartTyping => 'Start typing to search';

  @override
  String get communitySearchEmptyNoResults => 'No results found';

  @override
  String get communitySearchSheetHintTags => 'Search tags…';

  @override
  String get communitySearchSheetHintProfiles =>
      'Search users by name or @handle…';

  @override
  String get communitySearchSheetHintArtworks => 'Search artworks…';

  @override
  String get communitySearchSheetHintDefault => 'Search…';

  @override
  String get communitySearchUsersTitle => 'Search users';

  @override
  String get communitySearchAddNewTag => 'Add as new tag';

  @override
  String communitySearchTagUses(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count uses',
      one: '1 use',
    );
    return '$_temp0';
  }

  @override
  String get communitySearchFallbackInstitution => 'Institution';

  @override
  String get communitySearchFallbackScreen => 'Screen';

  @override
  String get communityPopularTagsTitle => 'Popular tags';

  @override
  String get communitySuggestionsTitle => 'Suggestions';

  @override
  String get communityComposerTitle => 'Compose';

  @override
  String get communityComposerTextLabel => 'Your post';

  @override
  String get communityComposerPageTitle => 'Post';

  @override
  String get communityComposerSendFailedInline =>
      'Post could not be sent. Your draft is still here.';

  @override
  String get communityComposerTextHint =>
      'Share what you are discovering, making, documenting, or discussing...';

  @override
  String get communityComposerTagsLabel => 'Tags';

  @override
  String get communityComposerTagsHint =>
      'Add topic (e.g. public-art, archive)';

  @override
  String get communityComposerMentionsLabel => 'Mentions';

  @override
  String get communityComposerMentionsHint => 'Add @handle';

  @override
  String communityComposerNoChipsYet(Object label) {
    return 'No $label yet';
  }

  @override
  String communityComposerLocationDropLabel(Object lat, Object lng) {
    return 'Drop at $lat, $lng';
  }

  @override
  String get communityComposerCurrentLocationLabel => 'Current location';

  @override
  String get communityComposerTargetGroupLabel => 'Post in a group';

  @override
  String get communityComposerGroupOptionalHelper =>
      'Optional - Join a group to unlock focused community discussions.';

  @override
  String communityComposerPostingInGroupHelper(Object groupName) {
    return 'Posting in $groupName. Tap to change or clear.';
  }

  @override
  String get communityComposerRemoveGroupTooltip => 'Remove group';

  @override
  String get communityComposerLinkArtworkTitle => 'Link artwork';

  @override
  String get communityComposerLinkArtworkDescription =>
      'Choose an artwork to attach to your post.';

  @override
  String communityComposerArtworkAttachedDescription(Object title) {
    return 'Attached artwork: $title';
  }

  @override
  String get communityComposerRemoveArtworkTooltip => 'Remove artwork';

  @override
  String get communityComposerAttachCurrentLocationButton =>
      'Attach current location';

  @override
  String get communityComposerAttachedLocationLabel => 'Attached location';

  @override
  String get communityComposerRemoveLocationTooltip => 'Remove location';

  @override
  String get communityComposerSubmitPostButton => 'Post';

  @override
  String get communityOpenScreenSubtitle => 'Open screen';

  @override
  String get communityBookmarkAddedToast => 'Post bookmarked!';

  @override
  String get communityBookmarkRemovedToast => 'Bookmark removed!';

  @override
  String get communityBookmarkUpdateFailedToast => 'Could not update bookmark.';

  @override
  String get communityComposerCategoryPostLabel => 'Post';

  @override
  String get communityComposerCategoryPostDescription =>
      'Share an update with the art community';

  @override
  String get communityComposerCategoryArtDropLabel => 'Share artwork';

  @override
  String get communityComposerCategoryArtDropDescription =>
      'Share an artwork, exhibition or collection';

  @override
  String get communityComposerCategoryArtReviewLabel => 'Art review';

  @override
  String get communityComposerCategoryArtReviewDescription =>
      'Share a review, context, or critique';

  @override
  String get communityComposerCategoryEventLabel => 'Event';

  @override
  String get communityComposerCategoryEventDescription =>
      'Announce an exhibition, workshop, or public event';

  @override
  String get communityComposerCategoryQuestionLabel => 'Question';

  @override
  String get communityComposerKindLabel => 'Kind';

  @override
  String get communityComposerCategoryQuestionDescription =>
      'Ask the community';

  @override
  String get communityGroupFeedEmptyTitle => 'No posts in this group yet';

  @override
  String get communityGroupFeedEmptyDescription =>
      'Be the first to start the conversation.';

  @override
  String communityGroupFeedShareText(Object authorName, Object groupName) {
    return 'Check out $authorName\'s post in $groupName on art.kubus.';
  }

  @override
  String get communityArtFeedHeaderTitle => 'Community art feed';

  @override
  String communityArtFeedRadiusSubtitle(Object radius) {
    return 'Radius: $radius';
  }

  @override
  String communityArtFeedCenterSubtitle(Object lat, Object lng) {
    return 'Center: $lat, $lng';
  }

  @override
  String get communityArtFeedEnablePreciseLocationHint =>
      'Enable precise location for better results.';

  @override
  String get communityArtFeedLocationNeededTitle => 'Location needed';

  @override
  String get communityArtFeedLocationNeededDescription =>
      'Enable location to see public art and activations near you.';

  @override
  String get communityArtFeedNoNearbyActivationsTitle =>
      'No nearby public art activations';

  @override
  String get communityArtFeedNoNearbyActivationsDescription =>
      'Try refreshing your location or increasing the radius.';

  @override
  String get communityArtFeedRefreshLocationButton => 'Refresh location';

  @override
  String get communityArtFeedAboutTitle => 'About the art feed';

  @override
  String get communityArtFeedAboutBody =>
      'The art feed shows location-based artworks, exhibitions, and cultural activations shared by the community near you.';

  @override
  String get communityArtFeedAboutButton => 'About';

  @override
  String communityArtFeedShareText(Object authorName) {
    return 'Check out $authorName\'s art activation on art.kubus.';
  }

  @override
  String get communityNameThisPlaceTitle => 'Name this place';

  @override
  String get communityNamePlaceHint => 'e.g. City park';

  @override
  String get communityConnectWalletFirstToast =>
      'Sign in first; wallet access is only needed for wallet-linked actions.';

  @override
  String get communityPostingNeedsWalletToast =>
      'Publishing community posts needs a connected wallet. You can connect one in Wallet.';

  @override
  String get communityUnableToAuthenticateToast =>
      'Unable to authenticate. Please try again.';

  @override
  String get communityComposerAddContentToast =>
      'Add text, an image, or a video.';

  @override
  String communityComposerSharedInGroupToast(Object groupName) {
    return 'Posted in $groupName';
  }

  @override
  String get communityGroupFallbackName => 'this group';

  @override
  String get communityGroupPickerTitle => 'Select group';

  @override
  String get communityGroupPickerJoinFirstToast =>
      'Join a group to target your drop.';

  @override
  String get communityComposerPostCreatedToast => 'Post created';

  @override
  String get communityComposerCreatePostFailedToast => 'Failed to create post.';

  @override
  String communityUploadRateLimitedSeconds(int seconds) {
    return 'Upload limit reached. Try again in $seconds seconds.';
  }

  @override
  String communityUploadRateLimitedMinutes(int minutes) {
    return 'Upload limit reached. Try again in about $minutes minutes.';
  }

  @override
  String get communityUploadRateLimitedGeneric =>
      'Too many uploads right now. Wait a moment and try again.';

  @override
  String get communityComposerMediaAddPhotos => 'Photos';

  @override
  String get communityComposerMediaAddVideo => 'Video';

  @override
  String communityComposerMediaLimitReached(int max) {
    return 'You can add up to $max items to a post.';
  }

  @override
  String communityComposerMediaTrimmed(int added, int picked, int max) {
    return 'Added $added of $picked files. A post holds up to $max items.';
  }

  @override
  String get communityComposerValidationRejected =>
      'The server did not accept this post. You still have your draft.';

  @override
  String communityComposerContentRange(String maximum) {
    return 'Use 1 to $maximum characters for your post. You still have your draft.';
  }

  @override
  String get communityComposerFileTooLarge =>
      'Choose a smaller file. You still have your draft.';

  @override
  String communityComposerMediaCount(int count, int max) {
    return '$count of $max selected';
  }

  @override
  String get communityComposerMediaMoveEarlier => 'Move earlier';

  @override
  String get communityComposerMediaMoveLater => 'Move later';

  @override
  String get communityComposerMediaRetry => 'Retry upload';

  @override
  String communityComposerMediaUploadFailed(int count) {
    return '$count files could not be uploaded. Your draft is kept, so you can retry.';
  }

  @override
  String get communityComposerMediaStatusPending => 'Waiting to upload';

  @override
  String get communityComposerMediaStatusUploading => 'Uploading…';

  @override
  String get communityComposerMediaStatusFailed => 'Upload failed';

  @override
  String get communityComposerMediaStatusDone => 'Uploaded';

  @override
  String communityComposerCharactersRemaining(int count) {
    return '$count characters left';
  }

  @override
  String communityComposerCharacterLimitExceeded(int max) {
    return 'Posts can be up to $max characters. Shorten your text to publish.';
  }

  @override
  String get communityPostShowMore => 'more';

  @override
  String get communityPostShowLess => 'less';

  @override
  String communityMediaCarouselPosition(int index, int total) {
    return 'Media $index of $total';
  }

  @override
  String get communityMediaPrevious => 'Previous media';

  @override
  String get communityMediaNext => 'Next media';

  @override
  String get communityMediaVideoPlay => 'Play video';

  @override
  String get communityMediaVideoPause => 'Pause video';

  @override
  String get communityMediaVideoMute => 'Mute video';

  @override
  String get communityMediaVideoUnmute => 'Unmute video';

  @override
  String get communityMediaVideoUnavailable =>
      'This video cannot be played here.';

  @override
  String get communityMediaVideoPreviewUnavailable => 'Preview unavailable';

  @override
  String get communityMediaVideoReplay => 'Replay video';

  @override
  String get communityMediaVideoRetry => 'Try again';

  @override
  String get communityMediaVideoLoading => 'Loading video';

  @override
  String get communityMediaVideoBuffering => 'Buffering';

  @override
  String get communityMediaVideoSeek => 'Video position';

  @override
  String communityMediaVideoTime(String position, String duration) {
    return '$position of $duration';
  }

  @override
  String get communityMediaVideoVolume => 'Volume';

  @override
  String get communityMediaVideoFullscreen => 'Full screen';

  @override
  String get communityMediaVideoExitFullscreen => 'Exit full screen';

  @override
  String get communityMediaVideoControls => 'Video player';

  @override
  String get communityMediaImageUnavailable => 'Image unavailable';

  @override
  String get communityPostOpenOriginal => 'View original post';

  @override
  String get communityToggleLikeFailedToast => 'Failed to update like.';

  @override
  String get communityPostLikesTitle => 'Post likes';

  @override
  String get communityCommentLikesTitle => 'Comment likes';

  @override
  String get communityReplyingToCommentLabel => 'Replying…';

  @override
  String get communityCommentAuthRequiredToast => 'Sign in to comment.';

  @override
  String get communityRepostedByTitle => 'Reposted by';

  @override
  String get communityRepostsLoadFailedMessage => 'Failed to load reposts.';

  @override
  String get communityNoRepostsTitle => 'No reposts yet';

  @override
  String get communityNoRepostsDescription => 'Be the first to repost this';

  @override
  String get communityUnrepostAction => 'Unrepost';

  @override
  String get communityUnrepostTitle => 'Remove repost?';

  @override
  String get communityUnrepostConfirmBody => 'Remove your repost of this post?';

  @override
  String get communityRepostRemovedToast => 'Repost removed';

  @override
  String get communityUnrepostFailedToast => 'Failed to remove repost.';

  @override
  String get commonSomethingWentWrong => 'Something went wrong. Try again.';

  @override
  String get commonGreetingMorning => 'Good morning';

  @override
  String get commonGreetingAfternoon => 'Good afternoon';

  @override
  String get commonGreetingEvening => 'Good evening';

  @override
  String get commonWeekdayMonShort => 'Mon';

  @override
  String get commonWeekdayTueShort => 'Tue';

  @override
  String get commonWeekdayWedShort => 'Wed';

  @override
  String get commonWeekdayThuShort => 'Thu';

  @override
  String get commonWeekdayFriShort => 'Fri';

  @override
  String get commonWeekdaySatShort => 'Sat';

  @override
  String get commonWeekdaySunShort => 'Sun';

  @override
  String get commonIosLabel => 'iOS';

  @override
  String get commonAndroidLabel => 'Android';

  @override
  String downloadAppCouldNotOpenStoreToast(Object url) {
    return 'Could not open the page. Please visit: $url';
  }

  @override
  String get downloadAppContinueBrowsingButton => 'Continue browsing';

  @override
  String get homeDefaultDisplayName => 'there';

  @override
  String get activityUnreadSemanticLabel => 'Unread';

  @override
  String get homeGuestHeaderTitle => 'Welcome';

  @override
  String get homeWelcomeSubtitle =>
      'Open art platform for discovery, artists, institutions, and community.';

  @override
  String get homeIntroExploreMapAction => 'Explore the map';

  @override
  String get homeExploreWeb3Button => 'Wallet and Web3 access';

  @override
  String get homeQuickActionsTitle => 'Start here';

  @override
  String get homeRecentlyUsedLabel => 'Recently Used';

  @override
  String get homeQuickActionsEmptyDescription =>
      'Start exploring and kubus will keep your useful shortcuts here.';

  @override
  String get homeYourStatsTitle => 'Your Cultural Activity';

  @override
  String get homeNoStatsAvailableTitle => 'Start discovering local art.';

  @override
  String get homeNoStatsAvailableDescription =>
      'Open the art map, follow artists, or explore institutions to build your cultural activity.';

  @override
  String get homeStatArtworks => 'Artworks shared';

  @override
  String get homeStatFollowers => 'Followers';

  @override
  String get homeStatViews => 'Views';

  @override
  String get homeStatLikes => 'Likes';

  @override
  String get homeStatVisitors => 'Visitors';

  @override
  String get homeStatEventsHosted => 'Events Hosted';

  @override
  String get homeStatExhibitions => 'Exhibitions';

  @override
  String get homeStatProgramViews => 'Program Views';

  @override
  String get homeStatDiscovered => 'Discovered';

  @override
  String get homeStatArSessions => 'AR layers';

  @override
  String get homeStatFollowing => 'Following';

  @override
  String get homeStatLikesGiven => 'Likes Given';

  @override
  String homeStatsDialogTitle(Object statName) {
    return '$statName Details';
  }

  @override
  String homeStatsTrendTitle(Object statName) {
    return '$statName Trend';
  }

  @override
  String get homeViewAdvancedButton => 'View details';

  @override
  String get homeRecentMilestonesTitle => 'Recent Recognition';

  @override
  String get homeStatsNoMilestonesYet => 'No milestones yet';

  @override
  String get homeStatsMilestoneArtworks1 => '1st artwork created';

  @override
  String get homeStatsMilestoneArtworks2 => '5 artworks created';

  @override
  String get homeStatsMilestoneArtworks3 => '10 artworks created';

  @override
  String get homeStatsMilestoneFollowers1 => 'First follower';

  @override
  String get homeStatsMilestoneFollowers2 => '10 followers';

  @override
  String get homeStatsMilestoneFollowers3 => '50 followers';

  @override
  String get homeStatsMilestoneViews1 => '100 views';

  @override
  String get homeStatsMilestoneViews2 => '500 views';

  @override
  String get homeStatsMilestoneViews3 => '1,000 views';

  @override
  String get homeRecentActivityTitle => 'Recent Activity';

  @override
  String get homeNoRecentActivityTitle => 'Start with the open art map.';

  @override
  String get homeNoRecentActivityDescription =>
      'Discover local art, follow artists, and contribute to the community archive.';

  @override
  String get homeFeaturedArtworksTitle => 'Featured Artworks and Places';

  @override
  String get homeNoFeaturedArtworksTitle => 'No featured artworks';

  @override
  String get homeNoFeaturedArtworksDescription =>
      'Check back soon for curated picks.';

  @override
  String get homeActivityTitle => 'Community Activity';

  @override
  String get homeMarkAllReadButton => 'Mark all read';

  @override
  String get homeUnableToLoadNotificationsTitle =>
      'Unable to load notifications';

  @override
  String get homeNotificationsMayBeOutOfDate =>
      'You might not see the latest notifications here yet.';

  @override
  String get homeNoNotificationsTitle => 'No notifications';

  @override
  String get homeAllCaughtUpDescription => 'You\'re all caught up.';

  @override
  String get homeMockNotificationNewArtworkTitle => 'New artwork added';

  @override
  String get homeMockNotificationNewArtworkBody =>
      'A new piece has been added to the gallery.';

  @override
  String get homeMockNotificationCommunityTitle => 'Community update';

  @override
  String get homeMockNotificationCommunityBody =>
      'New posts are waiting in the community.';

  @override
  String get homeMockNotificationRewardsTitle => 'New recognition';

  @override
  String get homeMockNotificationRewardsBody =>
      'You have new participation recognition to review.';

  @override
  String get commonExplore => 'Explore';

  @override
  String get searchFailed => 'Search did not work.';

  @override
  String get searchTryAgain => 'Try again';

  @override
  String get searchNothingHint => 'Try another word, or look around the map.';

  @override
  String get searchOpenMap => 'Open the map';

  @override
  String searchNothingFor(String query) {
    return 'Nothing found for “$query”.';
  }

  @override
  String get commonNoSuggestions => 'No suggestions';

  @override
  String get commonArShort => 'AR';

  @override
  String get desktopHomeWelcomeFallbackName => 'Welcome to art.kubus';

  @override
  String get desktopHomeDiscoverArtTitle => 'Open art platform.';

  @override
  String get desktopHomeDiscoverArtDescription =>
      'Discover artworks, places, creators, and institutions across public space and online. Wallet tools are available when needed, and AR layers are in development.';

  @override
  String get desktopHomeYourActivityTitle => 'Your Activity';

  @override
  String get desktopHomeYourActivitySubtitle =>
      'Track your progress and engagement';

  @override
  String get desktopHomeStatArtworksDiscovered => 'Artworks Discovered';

  @override
  String get desktopHomeStatArSessions => 'AR Sessions';

  @override
  String get desktopHomeStatNftsCollected => 'Digital editions';

  @override
  String get desktopHomeStatKub8Earned => 'KUB8 recognition';

  @override
  String get desktopHomeQuickActionsSubtitle => 'Based on your recent visits';

  @override
  String get desktopHomeQuickActionsEmptySubtitle =>
      'Start exploring to see your recent screens here';

  @override
  String get desktopHomeQuickActionsEmptyTitle => 'No recent visits yet';

  @override
  String get desktopHomeQuickActionsEmptyDescription =>
      'Navigate to different screens and they\'ll appear here for quick access. Cards disappear after 24 hours of inactivity.';

  @override
  String get desktopHomeFeaturedArtworksSubtitle =>
      'Discover featured art and future AR layers';

  @override
  String get desktopHomeWeb3HubTitle => 'Wallet features';

  @override
  String get desktopHomeWeb3HubSubtitle =>
      'Wallet access, continuity, and future participation';

  @override
  String get desktopHomeTrendingArtTitle => 'Trending Art';

  @override
  String get desktopHomeTrendingArtLoadFailed => 'Unable to load trending art.';

  @override
  String get desktopHomeTrendingArtEmpty =>
      'Trending artworks will appear here';

  @override
  String get desktopHomeTopCreatorsTitle => 'Top Artists';

  @override
  String get desktopHomeTopCreatorsLoadFailed => 'Unable to load artists.';

  @override
  String get desktopHomeTopCreatorsEmpty => 'Top artists will appear here';

  @override
  String get desktopHomeCreatorFallbackName => 'Artist';

  @override
  String get homeRailsWarmingTitle => 'Discovery rails are warming up';

  @override
  String get homeRailArtworksTitle => 'Artworks';

  @override
  String get homeRailArtistsTitle => 'Artists';

  @override
  String get homeRailInstitutionsTitle => 'Institutions';

  @override
  String get homeRailEventsTitle => 'Events';

  @override
  String get homeRailExhibitionsTitle => 'Exhibitions';

  @override
  String desktopHomePostsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count posts',
      one: '1 post',
    );
    return '$_temp0';
  }

  @override
  String get desktopHomePlatformStatsTitle => 'Platform Stats';

  @override
  String get desktopHomePlatformStatsLoadFailed =>
      'Unable to load community stats.';

  @override
  String get desktopHomePlatformStatsTotalArtworks => 'Total Artworks';

  @override
  String get desktopHomePlatformStatsArEnabled => 'AR Enabled';

  @override
  String get desktopHomePlatformStatsCommunityPosts => 'Community Posts';

  @override
  String get desktopHomePlatformStatsActiveGroups => 'Active Groups';

  @override
  String get desktopHomeUnreadNotificationsLabel => 'unread notifications';

  @override
  String get homeWeb3SectionTitle => 'Wallet and Web3 access';

  @override
  String get homeAccountRequiredLabel => 'Wallet';

  @override
  String get homeWeb3DaoTitle => 'Community governance';

  @override
  String get homeWeb3DaoSubtitle => 'Community proposals';

  @override
  String get homeWeb3ArtistTitle => 'Artist Studio';

  @override
  String get homeWeb3ArtistSubtitle => 'Publish and document';

  @override
  String get homeWeb3InstitutionTitle => 'Institution';

  @override
  String get homeWeb3InstitutionSubtitle => 'Programs and exhibitions';

  @override
  String get homeWeb3MarketplaceTitle => 'Digital editions';

  @override
  String get homeWeb3MarketplaceSubtitle => 'Archive and collect';

  @override
  String get homeMockNotificationFriendRequestTitle => 'New friend request';

  @override
  String get homeMockNotificationFriendRequestBody =>
      'Someone sent you a friend request.';

  @override
  String get homeMockNotificationFeaturedTitle => 'Featured today';

  @override
  String get homeMockNotificationFeaturedBody =>
      'Check out today\'s featured artwork.';

  @override
  String get commonReset => 'Reset';

  @override
  String get season0BannerTitle => 'Season 0, Ljubljana (beta)';

  @override
  String get season0BannerTap => 'Read more about the launch program';

  @override
  String get season0ScreenTitle => 'Season 0';

  @override
  String get season0ScreenSubtitle => 'Ljubljana beta launch';

  @override
  String get season0ScreenDescription =>
      'Join the founding program of art.kubus in Ljubljana. Apply as an artist or institution to shape the first season of the platform.';

  @override
  String get season0ApplyArtistCta => 'Apply as artist';

  @override
  String get season0ApplyArtistSubtitle => 'Join as a creator or collective';

  @override
  String get season0ApplyInstitutionCta => 'Apply as institution';

  @override
  String get season0ApplyInstitutionSubtitle =>
      'Register your gallery or space';

  @override
  String get season0NewsletterCta => 'Subscribe to newsletter';

  @override
  String get season0NewsletterSubtitle => 'Get updates on progress and events';

  @override
  String get season0PointsLabel => 'KUB8 recognition';

  @override
  String get season0PointsTooltip => 'Off-chain progress points';

  @override
  String get season0OnChainNote =>
      'On-chain features available on dev-net for now';

  @override
  String get mnemonicRevealPageTitle => 'Your words';

  @override
  String get mnemonicRevealTitle => 'Reveal Recovery Phrase';

  @override
  String get mnemonicRevealPrivacyWarning =>
      'Your recovery phrase (keep it private)';

  @override
  String get mnemonicRevealBiometricUnavailable =>
      'Biometric unlock unavailable. Enter PIN to reveal your recovery phrase.';

  @override
  String get mnemonicRevealPinError => 'PIN must be at least 4 digits';

  @override
  String mnemonicRevealPinLockedError(Object seconds) {
    return 'PIN locked for $seconds seconds';
  }

  @override
  String securityPinAttemptsRemaining(Object remaining, Object max) {
    return 'Attempts remaining: $remaining / $max';
  }

  @override
  String get mnemonicRevealIncorrectPinError => 'Incorrect PIN';

  @override
  String get mnemonicRevealCopiedToast => 'Mnemonic copied to clipboard';

  @override
  String get mnemonicRevealShowButton => 'Show';

  @override
  String get mnemonicRevealEnterPinDialogTitle => 'Enter PIN';

  @override
  String get walletBackupConfirmAction => 'I backed it up safely';

  @override
  String get walletBackupMarkedCompleteToast =>
      'Recovery phrase backup marked as complete.';

  @override
  String get walletBackupProtectionNoWalletHeadline =>
      'No wallet is connected on this device yet.';

  @override
  String get walletBackupProtectionNoWalletBody =>
      'Connect a wallet on this device before managing backup protection.';

  @override
  String get walletBackupProtectionCheckingHeadline =>
      'Checking wallet status…';

  @override
  String get walletBackupProtectionCheckingBody =>
      'This device is checking whether a wallet is linked to your account. Backup options appear when the check finishes.';

  @override
  String get walletBackupProtectionWalletlessHeadline =>
      'No wallet is linked to this account.';

  @override
  String get walletBackupProtectionWalletlessBody =>
      'A wallet is optional. Connect one from the Wallet screen when you need wallet-based ownership or participation.';

  @override
  String get walletBackupProtectionNoBackupHeadline =>
      'No encrypted server backup is configured yet.';

  @override
  String get walletBackupProtectionNoBackupBody =>
      'Create an encrypted server backup if you want a server-side recovery option, and store its recovery password separately from the recovery phrase.';

  @override
  String get walletBackupProtectionRecoveryPhraseHeadline =>
      'Recovery phrase backup is still required.';

  @override
  String get walletBackupProtectionRecoveryPhraseBody =>
      'Store the recovery phrase offline so you do not lose access to this wallet, account continuity, digital editions, points, and future rights tied to it.';

  @override
  String get walletBackupProtectionEncryptedHeadline =>
      'Encrypted server backup is configured.';

  @override
  String get walletBackupProtectionEncryptedBody =>
      'Keep the encrypted backup recovery password stored separately from the recovery phrase so both recovery paths remain usable.';

  @override
  String get walletBackupProtectionEncryptedRestoreHeadline =>
      'Encrypted backup is available, but signing is not restored on this device.';

  @override
  String get walletBackupProtectionEncryptedRestoreBody =>
      'Use the encrypted backup to restore wallet access on this device before transfers and other wallet-protected actions.';

  @override
  String get walletBackupProtectionPasskeyHeadline =>
      'Passkey-protected server backup is configured.';

  @override
  String get walletBackupProtectionPasskeyBody =>
      'This encrypted server backup is protected with a passkey on web. Keep the recovery password stored separately from the recovery phrase.';

  @override
  String get walletBackupProtectionReadOnlyHeadline =>
      'This device has read-only wallet access.';

  @override
  String get walletBackupProtectionReadOnlyBody =>
      'Reconnect your wallet provider, or import your recovery phrase, before using transfers and other wallet-protected actions on this device.';

  @override
  String get walletSessionStateAccountShellOnly => 'Account shell only';

  @override
  String get walletSessionStateWalletReadOnly => 'Wallet identity, read-only';

  @override
  String get walletSessionStateLocalSignerReady =>
      'Wallet access ready on this device';

  @override
  String get walletSessionStateExternalWalletReady => 'External wallet ready';

  @override
  String get walletSessionStateRecoveryNeeded => 'Recovery needed';

  @override
  String get walletSessionStateEncryptedBackupAvailable =>
      'Encrypted backup available';

  @override
  String get walletSecurityStatusTitle => 'Wallet security status';

  @override
  String get walletSecuritySignInMethodLabel => 'Account sign-in';

  @override
  String get walletSecurityWalletAddressLabel => 'Wallet address';

  @override
  String get walletSecuritySignerStatusLabel => 'Wallet access status';

  @override
  String get walletSecurityLocalSignerLabel => 'Wallet access on this device';

  @override
  String get walletSecurityExternalWalletLabel => 'External wallet';

  @override
  String get walletSecurityEncryptedBackupLabel => 'Encrypted backup';

  @override
  String get walletSecurityPasskeyLabel => 'Passkey';

  @override
  String get walletSecurityRecoveryNeededLabel => 'Recovery';

  @override
  String get walletSecurityBackendBackupClarifier =>
      'Email or Google sign-in can restore account access only. Transfers still require Wallet access on this device or a connected external wallet. Encrypted backend backup supports recovery and never gives the backend control of your wallet.';

  @override
  String get walletSecuritySignedOutMethod => 'Signed out';

  @override
  String get walletSecuritySignInMethodEmail => 'Email';

  @override
  String walletSecuritySignInMethodEmailWithAddress(Object email) {
    return 'Email ($email)';
  }

  @override
  String get walletSecuritySignInMethodGoogle => 'Google';

  @override
  String walletSecuritySignInMethodGoogleWithAddress(Object email) {
    return 'Google ($email)';
  }

  @override
  String get walletSecuritySignInMethodWallet => 'Wallet signature';

  @override
  String get walletSecuritySignInMethodUnknown => 'Signed in';

  @override
  String get walletSecurityNotAvailable => 'Not available';

  @override
  String get walletSecurityAvailable => 'Available';

  @override
  String get walletSecurityUnavailable => 'Unavailable';

  @override
  String get walletSecurityUnknown => 'Unknown';

  @override
  String get walletSecurityConnected => 'Connected';

  @override
  String get walletSecurityDisconnected => 'Disconnected';

  @override
  String get walletSecurityConfigured => 'Configured';

  @override
  String get walletSecurityNotConfigured => 'Not configured';

  @override
  String get walletSecurityLocalSignerReadyValue => 'Present and ready';

  @override
  String get walletSecurityLocalSignerMissingValue =>
      'Not restored on this device';

  @override
  String get walletSecuritySignerLocalReadyValue =>
      'Wallet access ready on this device';

  @override
  String get walletSecuritySignerExternalReadyValue => 'External wallet ready';

  @override
  String get walletSecuritySignerRestoreAvailableValue =>
      'Restore available from encrypted backup';

  @override
  String get walletSecuritySignerMissingValue => 'Wallet access missing';

  @override
  String walletSecurityExternalWalletConnectedValue(Object walletName) {
    return 'Connected: $walletName';
  }

  @override
  String get walletSecurityRecoveryNeededValue => 'Needed';

  @override
  String get walletSecurityRecoveryNotNeededValue => 'Not needed';

  @override
  String get walletSecurityRestoreSignerAction => 'Restore wallet access';

  @override
  String get walletSecurityConnectExternalAction => 'Connect external wallet';

  @override
  String get walletBackupRecoveryPasswordLabel => 'Recovery password';

  @override
  String get walletBackupPasswordTooShortError => 'Use at least 8 characters.';

  @override
  String get walletBackupPasswordsMismatchError => 'Passwords do not match.';

  @override
  String walletBackupPromptRequiredError(Object field) {
    return '$field is required.';
  }

  @override
  String walletBackupPromptTooLongError(Object field) {
    return '$field must be 120 characters or less.';
  }

  @override
  String get walletBackupProtectionTitle => 'Protect your web3 wallet';

  @override
  String get walletBackupProtectionFeatureLabel => 'Wallet backup';

  @override
  String get walletBackupProtectionUnavailableTitle =>
      'Wallet backup unavailable';

  @override
  String get walletBackupProtectionCurrentWalletLabel => 'Current wallet';

  @override
  String get walletBackupProtectionOfflineReminder =>
      'Back up the recovery phrase offline and store the encrypted backup recovery password separately.';

  @override
  String walletBackupProtectionLastVerifiedLabel(Object date) {
    return 'Last verified: $date';
  }

  @override
  String get walletBackupProtectionCreateBackupTitle =>
      'Create encrypted backup';

  @override
  String get walletBackupProtectionCreateBackupDescription =>
      'Choose a recovery password. This password decrypts the wallet backup on a new device.';

  @override
  String get walletBackupProtectionCreateBackupAction => 'Create backup';

  @override
  String get walletBackupProtectionBackupSavedToast =>
      'Encrypted wallet backup saved.';

  @override
  String get walletBackupProtectionVerifyBackupTitle =>
      'Verify encrypted backup';

  @override
  String get walletBackupProtectionVerifyBackupDescription =>
      'Enter the recovery password to verify the encrypted backup can be decrypted locally.';

  @override
  String get walletBackupProtectionVerifyBackupAction =>
      'Verify encrypted backup';

  @override
  String get walletBackupProtectionBackupVerifiedToast =>
      'Encrypted backup verified.';

  @override
  String get walletBackupProtectionDeleteBackupTitle =>
      'Delete encrypted backup?';

  @override
  String get walletBackupProtectionDeleteBackupBody =>
      'This removes the encrypted server backup for the current wallet. Make sure you still have the recovery phrase stored safely offline.';

  @override
  String get walletBackupProtectionDeleteBackupAction =>
      'Delete encrypted backup';

  @override
  String get walletBackupProtectionBackupDeletedToast =>
      'Encrypted wallet backup deleted.';

  @override
  String get walletBackupProtectionRestoreSignerTitle =>
      'Restore wallet access';

  @override
  String get walletBackupProtectionRestoreSignerDescription =>
      'Restore signing access on this device. Passkey recovery is tried first when available; recovery password is the fallback.';

  @override
  String get walletBackupProtectionRestoreSignerAction =>
      'Restore wallet access';

  @override
  String get walletBackupProtectionSignerRestoredToast =>
      'Wallet access restored on this device.';

  @override
  String get walletBackupProtectionSignerRestoredWithPasskeyToast =>
      'Wallet access restored with passkey.';

  @override
  String get walletBackupProtectionSignerRestoredWithPasswordToast =>
      'Wallet access restored with recovery password.';

  @override
  String get walletBackupProtectionSignerStillMissingToast =>
      'Wallet access is still read-only on this device.';

  @override
  String get walletBackupProtectionRecoveryCancelledToast =>
      'Wallet recovery cancelled.';

  @override
  String get walletBackupProtectionSignerRestoreFailedToast =>
      'Unable to restore wallet access.';

  @override
  String get walletBackupProtectionUpdateEncryptedBackupButton =>
      'Update encrypted backup';

  @override
  String get walletBackupProtectionCreateEncryptedBackupButton =>
      'Create encrypted backup';

  @override
  String get walletBackupProtectionRevealRecoveryPhraseButton =>
      'Reveal and copy recovery phrase';

  @override
  String get walletBackupProtectionPasskeysTitle => 'Passkeys';

  @override
  String get walletBackupProtectionPasskeysBody =>
      'On web, passkeys are tried first for wallet recovery. Recovery password remains available as a fallback.';

  @override
  String get securityHubAccountSecurity => 'Account security';

  @override
  String get securityHubTitle => 'Security hub';

  @override
  String get securityHubPinLocalLock => 'PIN / local lock';

  @override
  String get securityHubAccountSignInGroup => 'Account sign-in';

  @override
  String get securityHubSignInLengthTitle => 'Sign in again after';

  @override
  String get securityHubSignInLengthDescription =>
      'After this time, every device asks you to sign in again. This is not the app lock.';

  @override
  String get securityHubSignInLengthStandard => 'Standard';

  @override
  String get securityHubSignInLengthStandardHint =>
      '7 days in the app. In a browser: 7 days without use, 30 days at most.';

  @override
  String get securityHubSignInLengthStandardChangeHint =>
      'Switching back takes 24 hours. Until then, the 1-day limit applies.';

  @override
  String get securityHubSignInLength1Day => '1 day';

  @override
  String get securityHubSignInLength1DayHint =>
      'A sign-in lasts up to 24 hours.';

  @override
  String get securityHubSignInLengthShortenTitle => 'Use a 1-day sign-in?';

  @override
  String get securityHubSignInLengthShortenConfirm =>
      'Devices that signed in more than a day ago, this one included, will ask you to sign in again.';

  @override
  String get securityHubSignInEmailsTitle => 'New sign-in emails';

  @override
  String get securityHubSignInEmailsDescription =>
      'We email you when your account is used on a device we haven\'t seen before.';

  @override
  String securityHubSignInEmailsStopsAt(String date) {
    return 'These emails stop on $date.';
  }

  @override
  String get securityHubSignInEmailsUnavailable =>
      'Add and confirm an email to get these.';

  @override
  String get settingsActivityHistoryTitle => 'Activity history';

  @override
  String get settingsActivityHistorySubtitle =>
      'Choose how long we keep what you opened and the notifications you have read.';

  @override
  String get settingsActivityHistoryKeep => 'Until I delete my account';

  @override
  String get settingsActivityHistory2Years => '2 years';

  @override
  String get settingsActivityHistory1Year => '1 year';

  @override
  String get settingsActivityHistory6Months => '6 months';

  @override
  String get settingsActivityHistory3Months => '3 months';

  @override
  String get settingsActivityHistoryCovers =>
      'We remove the artworks and posts you opened and the notifications you have read. We disconnect activity records from your account. On our server and on this device.';

  @override
  String get settingsActivityHistoryNotCovers =>
      'This does not touch what you published, messages, your discoveries and saved items, unread and moderation notices, or the records we keep to protect accounts.';

  @override
  String get settingsActivityHistoryCountsNote =>
      'The numbers on your profile stay the same.';

  @override
  String get settingsActivityHistoryBackups =>
      'Copies in our backups disappear when those backups are replaced.';

  @override
  String get settingsActivityHistoryDelayNote =>
      'A shorter time starts after 24 hours, so you can still change your mind.';

  @override
  String get settingsActivityHistoryMailNote =>
      'We email you when you choose one.';

  @override
  String settingsActivityHistoryStartsAt(String date) {
    return 'From $date we remove older activity.';
  }

  @override
  String settingsActivityHistoryConfirmTitle(String period) {
    String _temp0 = intl.Intl.selectLogic(
      period,
      {
        'm3': '3 months',
        'm6': '6 months',
        'y1': '1 year',
        'other': '2 years',
      },
    );
    return 'Remove activity older than $_temp0?';
  }

  @override
  String get settingsActivityHistoryConfirmBody => 'This can\'t be undone.';

  @override
  String settingsActivityHistoryLastCleaned(String date) {
    return 'Last cleaned $date';
  }

  @override
  String get settingsActivityHistoryTooMany =>
      'You changed this several times. Try again in an hour.';

  @override
  String get viewHistoryClearOnDevice => 'Clear history on this device';

  @override
  String get viewHistoryClearOnDeviceConfirmTitle =>
      'Clear the history on this device?';

  @override
  String get settingsActivityHistoryConfirmDelayBody =>
      'It starts in 24 hours. Until then you can change your mind; after that it cannot be undone.';

  @override
  String get settingsActivityHistoryConfirmAction => 'Remove older';

  @override
  String get settingsActivityHistoryGroup => 'Your history';

  @override
  String securityHubSignInLengthPending(Object date) {
    return 'Standard starts on $date. Until then the 1-day limit applies.';
  }

  @override
  String get securityHubAccountSecurityLoadFailed =>
      'Could not load sign-in security settings.';

  @override
  String get securityHubAccountSecurityChangeFailed =>
      'Could not update sign-in settings. The last confirmed setting is shown.';

  @override
  String get securityHubSignOutEverywhereAction => 'Sign out everywhere';

  @override
  String get securityHubSignOutEverywhereConfirmTitle =>
      'Sign out on every device?';

  @override
  String get securityHubSignOutEverywhereConfirmBody =>
      'We sign you out here and on every other phone, computer and browser. You can sign in again right away.';

  @override
  String get securityHubSignOutEverywherePasskeysNote =>
      'Your passkeys stay. Remove any you don\'t recognise.';

  @override
  String get securityHubSignOutEverywherePasskeysUnknownNote =>
      'If you have passkeys, they stay. Remove any you don\'t recognise.';

  @override
  String get securityHubSignOutEverywhereFailed =>
      'Could not sign out everywhere. This device is still signed in.';

  @override
  String get securityHubSigningOut => 'Signing out';

  @override
  String get securityHubSignedOutHereUnconfirmed =>
      'Signed out on this device. We could not confirm the other devices.';

  @override
  String get securityHubSignOutEverywherePasskeysNoteElsewhere =>
      'Your passkeys stay. Remove any you don\'t recognise at app.kubus.site, in a browser that supports passkeys.';

  @override
  String get securityHubSignOutEverywherePasskeysUnknownNoteElsewhere =>
      'If you have passkeys, they stay. Remove any you don\'t recognise at app.kubus.site, in a browser that supports passkeys.';

  @override
  String get securityHubAccountSignInPasskey => 'Account sign-in passkey';

  @override
  String get securityHubWalletRecoveryPasskey =>
      'Wallet recovery / unlock passkey';

  @override
  String get securityHubEncryptedServerBackup => 'Encrypted server backup';

  @override
  String get securityHubRecoveryPhrase => 'Recovery phrase';

  @override
  String get securityHubAddWalletRecoveryPasskey =>
      'Add wallet recovery passkey';

  @override
  String get securityHubManageWalletRecoveryPasskeys =>
      'Manage wallet recovery passkeys';

  @override
  String get securityHubRemoveWalletRecoveryPasskeyTitle =>
      'Remove wallet recovery passkey?';

  @override
  String get securityHubWalletRecoveryPasskeyRemovedToast =>
      'Wallet recovery passkey removed.';

  @override
  String get securityHubWalletRecoveryPasskeyRemoveFailedToast =>
      'Could not remove wallet recovery passkey. Try again.';

  @override
  String get securityHubPasskeyAlreadyRegistered =>
      'This passkey is already registered.';

  @override
  String get securityHubBrowserPromptCancelledOrTimedOut =>
      'Browser prompt cancelled or timed out.';

  @override
  String get securityHubPasskeyOriginNotAllowed =>
      'This app address is not allowed for passkeys. Open the official app and try again.';

  @override
  String get securityHubPasskeySetupIncomplete =>
      'Passkey setup details are incomplete. Try again.';

  @override
  String get securityHubPasskeyRequestExpired =>
      'The passkey request expired. Start again.';

  @override
  String get securityHubPasskeyCredentialNotFound =>
      'This passkey is no longer registered for the account.';

  @override
  String get securityHubPasskeyVerificationFailed =>
      'The passkey could not be verified. Try again.';

  @override
  String get securityHubPasskeyTemporarilyUnavailable =>
      'Passkey service is temporarily unavailable. Try again shortly.';

  @override
  String get securityHubStatusSecured => 'Secured';

  @override
  String get securityHubStatusRecommended => 'Recommended';

  @override
  String get securityHubStatusFailed => 'Failed';

  @override
  String get securityHubStatusDestructive => 'Destructive';

  @override
  String get securityHubStatusActive => 'Active';

  @override
  String get securityHubStatusMissing => 'Missing';

  @override
  String get securityHubStatusLinked => 'Linked';

  @override
  String get securityHubStatusChecked => 'Checked';

  @override
  String get securityHubStatusReady => 'Ready';

  @override
  String get securityHubStatusReadOnly => 'Read-only';

  @override
  String get securityHubBackUpOffline => 'Back up offline';

  @override
  String get securityHubEnableBiometrics => 'Enable biometrics';

  @override
  String get securityHubVerifyBackup => 'Verify';

  @override
  String get securityHubSavePin => 'Save PIN';

  @override
  String get securityHubSetPin => 'Set PIN';

  @override
  String get securityHubSetLocalPin => 'Set local PIN';

  @override
  String get securityHubBiometricUnlock => 'Biometric unlock';

  @override
  String get securityHubBiometricUnlockEnabled => 'Biometric unlock enabled.';

  @override
  String get securityHubBiometricsUnavailable => 'Biometrics unavailable.';

  @override
  String get securityHubBiometricApprovalFailed => 'Biometric approval failed.';

  @override
  String get securityHubAuthenticationFailed => 'Authentication failed.';

  @override
  String get securityHubActionFailed => 'Action failed. Try again.';

  @override
  String get securityHubWalletAccess => 'Wallet access';

  @override
  String get securityHubWalletAccessState => 'Wallet access state';

  @override
  String get securityHubLocalSigner => 'Local signer';

  @override
  String get securityHubLocalSignerReady => 'Local signer ready';

  @override
  String get securityHubSecurityKey => 'Security key';

  @override
  String get securityHubSetUpBackupFirst => 'Set up backup first';

  @override
  String get securityHubUpdateBackup => 'Update backup';

  @override
  String get securityHubSaveEncryptedBackup => 'Save encrypted backup';

  @override
  String get securityHubRestoreAccess => 'Restore access';

  @override
  String get securityHubAddAccountPasskey => 'Add account passkey';

  @override
  String get securityHubAccountPasskeyAdded => 'Account sign-in passkey added.';

  @override
  String get securityHubAccountPasskeyRemoved =>
      'Account sign-in passkey removed.';

  @override
  String get securityHubRemoveAccountPasskeyTitle =>
      'Remove account sign-in passkey?';

  @override
  String get securityHubSecureThisDevice => 'Secure this device';

  @override
  String get securityHubConfirmRequired => 'Confirm required';

  @override
  String get securityHubNever => 'Never';

  @override
  String get securityHubLastUsedNever => 'Last used never';

  @override
  String get securityHubLinkedDevice => 'Linked device';

  @override
  String get securityHubRecoveryAvailable => 'Recovery available';

  @override
  String get securityHubAccountOnly => 'Account only';

  @override
  String get securityHubCurrentAccountWallet => 'Current account wallet';

  @override
  String get securityHubNoWallet => 'No wallet';

  @override
  String get securityHubLocalSecuritySettingsUnavailable =>
      'Local security settings are temporarily unavailable.';

  @override
  String get securityHubWalletSecurityStatusRefreshFailed =>
      'Wallet security status could not be refreshed.';

  @override
  String get securityHubEncryptedBackupStatusRefreshFailed =>
      'Encrypted wallet backup status could not be refreshed.';

  @override
  String get securityHubAccountPasskeyStatusUnavailable =>
      'Account passkey status is temporarily unavailable.';

  @override
  String get securityHubWalletRecoveryPasskeyDefaultName =>
      'Wallet recovery passkey';

  @override
  String get securityHubWalletRecoveryPasskeyDescription =>
      'Used to restore local wallet access from encrypted backup.';

  @override
  String get securityHubAccountSignInDescription =>
      'Use it to sign in without email, Google, or a wallet signature.';

  @override
  String get securityHubAccountSignInStoreDescription =>
      'Use it to sign in without email or Google.';

  @override
  String get securityHubPinDescription =>
      'Protects sensitive account and wallet actions on this device.';

  @override
  String get securityHubPinStoreDescription =>
      'Protects sensitive account actions on this device.';

  @override
  String get securityHubCreateBackupDescription =>
      'Choose a recovery password. It decrypts the wallet backup on a new device.';

  @override
  String get securityHubVerifyBackupDescription =>
      'Enter the recovery password to verify this backup can be decrypted locally.';

  @override
  String get securityHubBiometricUnlockPromptDescription =>
      'Enable biometric unlock on this device, or skip it for now.';

  @override
  String get securityHubEncryptedBackupDescription =>
      'Create a password-protected encrypted backup for recovery.';

  @override
  String get securityHubRecoveryPhraseOfflineDescription =>
      'Store the recovery phrase offline before you rely on this wallet.';

  @override
  String get securityHubDeleteBackupRowDescription =>
      'Removes the encrypted server backup for the current wallet.';

  @override
  String get securityHubDeleteBackupDialogBody =>
      'This removes the encrypted server backup for the current wallet. Keep the recovery phrase stored safely offline.';

  @override
  String get securityHubRemoveWalletRecoveryPasskeyBody =>
      'This device passkey will no longer unlock the encrypted wallet backup.';

  @override
  String get securityHubRemoveRecoveryPasskeyAction =>
      'Remove recovery passkey';

  @override
  String get securityHubRemoveAccountPasskeyBody =>
      'This passkey will no longer sign into art.kubus on this account.';

  @override
  String get securityHubRestoreSigningBeforeTransfers =>
      'Restore signing before transfers';

  @override
  String get securityHubEncryptedBackupRestoreDescription =>
      'Encrypted backup can restore local wallet access.';

  @override
  String get securityHubEncryptedBackupAvailableDescription =>
      'Encrypted wallet backup is available for recovery.';

  @override
  String get securityHubEncryptedBackupDisabledDescription =>
      'Encrypted wallet backup is disabled in this build.';

  @override
  String get securityHubSetUpLocalUnlockDescription =>
      'Set up local unlock before sensitive wallet and account actions.';

  @override
  String get securityHubSetUpLocalUnlockStepsDescription =>
      'Set up local unlock, passkeys, and wallet recovery before you continue.';

  @override
  String get securityHubSummaryDescription =>
      'Manage account sign-in, device unlock, wallet access, encrypted backups, and recovery credentials in one place.';

  @override
  String get securityHubLocalWalletCanSign => 'Local wallet can sign';

  @override
  String get securityHubLocalWalletSignerAvailable =>
      'Local wallet signer is available on this device.';

  @override
  String get securityHubNoLocalSignerAvailable =>
      'No local signer is available on this device.';

  @override
  String get securityHubNoExternalSignerConnected =>
      'No external wallet signer is connected.';

  @override
  String get securityHubNoRecoveryPhraseActionRequired =>
      'No recovery phrase action is currently required.';

  @override
  String get securityHubNoWalletConnectedOnDevice =>
      'No wallet is connected on this device.';

  @override
  String get securityHubNoWalletRecoveryPasskeys =>
      'No wallet recovery passkeys are registered.';

  @override
  String get securityHubPinStaysOnDevice =>
      'PIN stays on this device and protects sensitive wallet actions.';

  @override
  String get securityHubPrfSupported => 'PRF supported';

  @override
  String get securityHubPrfNotSupported => 'PRF not supported';

  @override
  String get securityHubRecoveryMaterialEncrypted =>
      'Recovery material encrypted';

  @override
  String get securityHubNoEncryptedRecoveryMaterial =>
      'No encrypted recovery material';

  @override
  String get securityHubWalletRecoveryPasskeyUnfinished =>
      'This passkey was not finished and cannot open the backup.';

  @override
  String get securityHubSignInRecoverySeparate =>
      'Sign-in and wallet recovery are managed separately';

  @override
  String get securityHubPrfUnsupportedBrowser =>
      'This browser does not expose wallet-recovery PRF support.';

  @override
  String get securityHubThisDeviceCanSign =>
      'This device can sign wallet actions.';

  @override
  String get securityHubWalletAccessReadOnlyOrNotConnected =>
      'Wallet access is read-only or not connected.';

  @override
  String securityHubWalletRecoveryPasskeyAdded(Object passkeyName) {
    return 'Wallet recovery passkey \"$passkeyName\" added.';
  }

  @override
  String securityHubCreatedOn(Object date) {
    return 'Created $date';
  }

  @override
  String securityHubCreatedAndLastUsed(
      Object createdDate, Object lastUsedDate) {
    return 'Created $createdDate. Last used $lastUsedDate.';
  }

  @override
  String securityHubLastUsedOn(Object date) {
    return 'Last used $date';
  }

  @override
  String securityHubLastVerifiedOn(Object date) {
    return 'Last verified $date';
  }

  @override
  String securityHubPasskeyStatusSummary(
      Object lastActivity, Object prfLabel, Object recoveryMaterial) {
    return '$lastActivity. $prfLabel. $recoveryMaterial.';
  }

  @override
  String securityHubPasskeyCounts(int accountCount, int recoveryCount) {
    return '$accountCount account / $recoveryCount recovery';
  }

  @override
  String securityHubRegisteredCount(int count) {
    return '$count registered';
  }

  @override
  String securityHubPasskeyPurpose(Object purpose) {
    return 'Purpose: $purpose';
  }

  @override
  String securityHubPasskeyPurposePrfCapable(Object purpose) {
    return 'Purpose: $purpose - PRF capable';
  }

  @override
  String securityHubExternalWalletHelper(Object walletName) {
    return 'External wallet: $walletName';
  }

  @override
  String get securityHubExternalWalletConnected => 'External wallet connected.';

  @override
  String get securityHubExternalSignerConnected => 'External signer connected';

  @override
  String get securityHubDeleteBackupAction => 'Delete backup';

  @override
  String get securityHubBiometricUnlockDescription =>
      'Uses this device biometric prompt after a local PIN exists.';

  @override
  String get walletRecoveryFallbackTitle => 'Restore wallet access';

  @override
  String get walletRecoveryPasskeyFailedTitle => 'Passkey recovery failed';

  @override
  String get walletRecoveryPasskeyUnavailableTitle =>
      'Passkey recovery unavailable';

  @override
  String get walletRecoveryPasswordFailedTitle => 'Recovery password failed';

  @override
  String get walletRecoveryNoBackupTitle => 'No encrypted backup found';

  @override
  String get walletRecoveryFallbackDescription =>
      'Choose another way to restore wallet signing on this device.';

  @override
  String get walletRecoveryPasskeyUnavailableDeviceDescription =>
      'Passkey recovery is unavailable on this device. Use the recovery password or recovery phrase to restore wallet access.';

  @override
  String get walletRecoveryUsePasswordAction => 'Use recovery password';

  @override
  String get walletRecoveryImportPhraseAction => 'Import recovery phrase';

  @override
  String get walletRecoveryContinueReadOnlyAction => 'Continue without wallet';

  @override
  String get walletRecoveryReadOnlyDescription =>
      'You can still browse your account, but wallet actions will stay locked until you restore the signer.';

  @override
  String get walletRecoveryPhraseMustMatchDescription =>
      'The imported recovery phrase must match your account wallet.';

  @override
  String get walletRecoveryPhraseOtherWalletDescription =>
      'This recovery phrase belongs to a different wallet.';

  @override
  String get walletRecoveryPhraseLabel => 'Recovery phrase';

  @override
  String get walletBackupProtectionAddPasskeyTitle => 'Add a passkey';

  @override
  String get walletBackupProtectionPasskeyNameLabel => 'Passkey name';

  @override
  String get walletBackupProtectionAddPasskeyDescription =>
      'Give this passkey a label so you can recognize the device or browser later.';

  @override
  String get walletBackupProtectionDefaultPasskeyName => 'This device';

  @override
  String get walletBackupProtectionAddPasskeyAction => 'Add passkey';

  @override
  String walletBackupProtectionPasskeyAddedToast(Object passkey) {
    return 'Passkey \"$passkey\" added.';
  }

  @override
  String get walletBackupProtectionStoredPasskeyLabel => 'Stored passkey';

  @override
  String walletBackupProtectionPasskeyTransports(Object transports) {
    return 'Transports: $transports';
  }

  @override
  String get walletBackupBannerTitle => 'Back up your recovery phrase';

  @override
  String get walletBackupBannerSubtitle =>
      'Store it safely offline. You need it to restore this wallet and keep long-term access.';

  @override
  String get walletBackupBannerAction => 'Back up now';

  @override
  String get walletReconnectSuccessToast => 'Wallet session restored.';

  @override
  String get walletReconnectReadOnlyToast =>
      'Session refreshed. Signing is still unavailable on this device.';

  @override
  String get walletReconnectManualRequiredToast =>
      'Reconnect with your wallet provider to enable signing.';

  @override
  String get walletSwapTitle => 'Token swap';

  @override
  String get walletSwapTemporarilyDisabledTitle =>
      'Swap is temporarily unavailable';

  @override
  String get walletSwapTemporarilyDisabledDescription =>
      'Token swapping is turned off in this app build. You can still use Send and Receive, and the full swap flow can be restored later.';

  @override
  String get walletSwapSwitchTokensTooltip => 'Switch tokens';

  @override
  String get walletSwapNoTokensTitle => 'No tradable tokens yet';

  @override
  String get walletSwapNoTokensDescription =>
      'Add funds or receive tokens to enable swaps. Once you hold supported assets they will appear here automatically.';

  @override
  String get walletSwapYouPayLabel => 'You pay';

  @override
  String get walletSwapYouReceiveLabel => 'You receive';

  @override
  String get walletSwapMaxAction => 'MAX';

  @override
  String get walletSwapAmountPlaceholder => '0.0';

  @override
  String get walletSwapSelectTokenAction => 'Select';

  @override
  String walletSwapBalanceLabel(Object balance) {
    return 'Balance: $balance';
  }

  @override
  String get walletSwapInvalidAmountTitle => 'Invalid amount';

  @override
  String get walletSwapRouteUnavailableTitle => 'Unable to fetch route';

  @override
  String get walletSwapSearchingRouteLabel =>
      'Searching best route on Jupiter…';

  @override
  String get walletSwapEnterAmountTitle => 'Enter an amount';

  @override
  String get walletSwapEnterAmountDescription =>
      'We will fetch live quotes with fees and minimum received once you type an amount.';

  @override
  String get walletSwapQuotePreviewTitle => 'Quote preview';

  @override
  String get walletSwapQuoteSidebarTitle => 'Quote details';

  @override
  String get walletSwapQuoteSidebarSubtitle =>
      'Route, slippage, and output update with every amount change.';

  @override
  String get walletSwapRecentPairsTitle => 'Recent pairs';

  @override
  String get walletSwapRecentPairsSubtitle =>
      'Jump back into recent routes without rebuilding the form.';

  @override
  String walletSwapRecentPairSubtitle(Object amount, Object date) {
    return '$amount · $date';
  }

  @override
  String get walletSwapSecuritySubtitle =>
      'Swap execution still depends on wallet access and recovery status.';

  @override
  String get walletSwapEstimatedOutputLabel => 'Estimated output';

  @override
  String get walletSwapMinReceivedLabel => 'Min received (after slippage)';

  @override
  String get walletSwapPriceImpactLabel => 'Price impact';

  @override
  String get walletSwapSlippageLabel => 'Slippage';

  @override
  String get walletSwapProtocolFeeLabel => 'Protocol fee';

  @override
  String walletSwapProtocolFeeValue(Object percent) {
    return '$percent% applied to output token';
  }

  @override
  String get walletSwapRouteFallbackLabel => 'Route';

  @override
  String get walletSwapSlippageToleranceLabel => 'Slippage tolerance';

  @override
  String get walletSwapEnterAmountCta => 'Enter amount';

  @override
  String walletSwapSubmitLabel(Object fromToken, Object toToken) {
    return 'Swap $fromToken ? $toToken';
  }

  @override
  String get walletSwapNoHistoryTitle => 'No swaps yet';

  @override
  String get walletSwapNoHistoryDescription =>
      'Executed swaps will appear here with detailed status once completed.';

  @override
  String get walletSwapPositiveAmountError => 'Enter a positive amount';

  @override
  String get walletSwapPositiveAmountDetailedError =>
      'Enter an amount greater than zero';

  @override
  String get walletSwapSelectTokensError => 'Select both tokens to continue';

  @override
  String get walletSwapDifferentTokensError => 'Choose two different tokens';

  @override
  String walletSwapSubmittedToast(Object fromToken, Object toToken) {
    return 'Swap submitted: $fromToken ? $toToken';
  }

  @override
  String walletSwapSubmittedToastWithSignature(
      Object fromToken, Object toToken, Object signature) {
    return 'Swap submitted: $fromToken → $toToken. Tx: $signature';
  }

  @override
  String walletTransactionConfirmationsLabel(int count) {
    return '$count confirmations';
  }

  @override
  String get walletTransactionExplorerAction => 'Open explorer';

  @override
  String get walletTransactionSignatureLabel => 'Transaction ID';

  @override
  String get walletTransactionFromLabel => 'From';

  @override
  String get walletTransactionToLabel => 'To';

  @override
  String get walletTransactionCounterpartyLabel => 'Counterparty';

  @override
  String get walletTransactionSlotLabel => 'Slot';

  @override
  String get walletTransactionFinalityLabel => 'Finality';

  @override
  String get walletTransactionNetworkFeeLabel => 'Network fee';

  @override
  String get walletTransactionAssetChangesLabel => 'Asset changes';

  @override
  String get walletTransactionRelatedActionsLabel => 'Related actions';

  @override
  String get walletTransactionCopiedToast => 'Transaction ID copied.';

  @override
  String get walletTransactionExplorerUnavailableToast =>
      'Unable to open explorer.';

  @override
  String get walletTransactionFeeTransferTitle => 'Fee transfer';

  @override
  String get walletTransactionMovedTitle => 'Moved';

  @override
  String walletTransactionSwapSubtitle(Object fromToken, Object toToken) {
    return '$fromToken to $toToken';
  }

  @override
  String get walletTransactionStatusSubmitted => 'Submitted';

  @override
  String get walletTransactionStatusPending => 'Pending';

  @override
  String get walletTransactionStatusConfirmed => 'Confirmed';

  @override
  String get walletTransactionStatusFinalized => 'Finalized';

  @override
  String get walletTransactionStatusFailed => 'Failed';

  @override
  String get walletTransactionFinalityUnknown => 'Unknown';

  @override
  String get walletTransactionFinalityProcessed => 'Processed';

  @override
  String get walletTransactionFinalityConfirmed => 'Confirmed';

  @override
  String get walletTransactionFinalityFinalized => 'Finalized';

  @override
  String get walletTransactionCopySignatureTooltip => 'Copy transaction ID';

  @override
  String walletSwapFailedToast(Object message) {
    return 'Swap failed: $message';
  }

  @override
  String walletSwapTokenOptionSubtitle(Object symbol, Object balance) {
    return '$symbol · Balance $balance';
  }

  @override
  String get manageMarkersTitle => 'Markers';

  @override
  String get manageMarkersCardSubtitle =>
      'Create, publish, and edit your map markers';

  @override
  String get manageMarkersQuickActionSubtitle =>
      'Create, publish, and edit markers';

  @override
  String get manageMarkersSearchHint => 'Search markers';

  @override
  String get manageMarkersDrawingOnMap => 'Drawing on the map';

  @override
  String get manageMarkersNotLinked => 'Not linked. Choose one.';

  @override
  String manageMarkersDrawingNumber(int number) {
    return 'Drawing $number';
  }

  @override
  String get manageMarkersRefreshTooltip => 'Refresh';

  @override
  String get manageMarkersStatusDraft => 'Draft';

  @override
  String get manageMarkersStatusPublic => 'Public';

  @override
  String get manageMarkersStatusPrivate => 'Private';

  @override
  String get manageMarkersEmptyTitle => 'No markers yet';

  @override
  String get manageMarkersEmptySubtitle =>
      'Put a work, a place or an event on the map.';

  @override
  String get manageMarkersSelectTitle => 'Select a marker';

  @override
  String get manageMarkersSelectSubtitle =>
      'Pick a marker from the list or create a new one.';

  @override
  String get manageMarkersLoadFailedTitle => 'Couldn\'t load markers';

  @override
  String get manageMarkersLoadFailedSubtitle =>
      'Check your connection and try again.';

  @override
  String get manageMarkersRetryButton => 'Retry';

  @override
  String get manageMarkersNewButton => 'New marker';

  @override
  String get manageMarkersEditTitle => 'Edit marker';

  @override
  String get manageMarkersCloseTooltip => 'Close';

  @override
  String get manageMarkersCreateButton => 'Create';

  @override
  String get manageMarkersSaveButton => 'Save';

  @override
  String get manageMarkersSaveFailed => 'Failed to save marker';

  @override
  String get manageMarkersCreatedToast => 'Marker created';

  @override
  String get manageMarkersUpdatedToast => 'Marker updated';

  @override
  String get manageMarkersDeleteConfirmTitle => 'Delete marker?';

  @override
  String get manageMarkersDeleteConfirmBody => 'This can\'t be undone.';

  @override
  String get manageMarkersDeleteButton => 'Delete';

  @override
  String get manageMarkersCancelButton => 'Cancel';

  @override
  String get manageMarkersDeleteFailed => 'Failed to delete marker';

  @override
  String get manageMarkersDeletedToast => 'Marker deleted';

  @override
  String get manageMarkersActivationRadiusLabel => 'Activation radius (m)';

  @override
  String get manageMarkersPublishedToggleTitle => 'Published';

  @override
  String get manageMarkersRequiresProximityTitle => 'Requires proximity';

  @override
  String get manageMarkersRequiresProximitySubtitle =>
      'Require users to be near the marker to activate AR';

  @override
  String get manageMarkersSearchNoResults => 'No results';

  @override
  String get manageMarkersPickArtworkSentence => 'Choose an artwork.';

  @override
  String get manageMarkersPickStreetArtSentence => 'Choose a street artwork.';

  @override
  String get manageMarkersPickExhibitionSentence => 'Choose an exhibition.';

  @override
  String get manageMarkersPickInstitutionSentence => 'Choose an institution.';

  @override
  String get manageMarkersPickEventSentence => 'Choose an event.';

  @override
  String get manageMarkersPickGroupSentence => 'Choose a group.';

  @override
  String get manageMarkersPickMiscSentence => 'Choose another place.';

  @override
  String get manageMarkersSearchSubjectsHint => 'Search subjects';

  @override
  String get manageMarkersPickArAssetTitle => 'Pick AR asset';

  @override
  String get manageMarkersSearchArAssetsHint => 'Search AR assets';

  @override
  String get manageMarkersClearSelectionTooltip => 'Clear selection';

  @override
  String get artworkCommentAddButton => 'Add Comment';

  @override
  String get artworkCommentAddTitle => 'Add Comment';

  @override
  String get artworkCommentAddHint =>
      'Share your thoughts about this artwork...';

  @override
  String get artworkCommentPostButton => 'Post Comment';

  @override
  String get artworkCommentAddedToast => 'Comment added successfully!';

  @override
  String get profilePostsEmptySentence => 'No posts yet.';

  @override
  String get profileFieldOfWorkLabel => 'Field of work';

  @override
  String get profileYearsActiveLabel => 'Years active';

  @override
  String profileYearsActiveValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count years',
      one: '$count year',
    );
    return '$_temp0';
  }

  @override
  String get manageMarkersPickArAssetPlaceholder => 'Select an AR asset';

  @override
  String get commonExhibition => 'Exhibition';

  @override
  String get commonCollection => 'Collection';

  @override
  String get commonInstitution => 'Institution';

  @override
  String get badgeArtistLabel => 'Artist';

  @override
  String get badgeInstitutionLabel => 'Institution';

  @override
  String get commonDetails => 'Details';

  @override
  String communitySubjectLinkedLabel(Object subjectType) {
    return 'Linked $subjectType';
  }

  @override
  String get communitySubjectSelectTitle => 'Link a subject';

  @override
  String get communitySubjectSelectPrompt => 'Link a subject';

  @override
  String get communitySubjectRemoveTooltip => 'Remove subject';

  @override
  String get communitySubjectNoneLabel => 'No subject';

  @override
  String get communitySubjectPickerTitle => 'Select subject';

  @override
  String get communitySubjectPickerSearchHint => 'Search by name';

  @override
  String get communitySubjectPickerSearchPrompt =>
      'Start typing to search institutions';

  @override
  String get communitySubjectPickerLoadFailed => 'Unable to load subjects.';

  @override
  String get communitySubjectPickerEmptyArtwork => 'No artworks found.';

  @override
  String get communitySubjectPickerEmptyExhibition => 'No exhibitions found.';

  @override
  String get communitySubjectPickerEmptyCollection => 'No collections found.';

  @override
  String get communitySubjectPickerEmptyInstitution => 'No institutions found.';

  @override
  String get supportSectionTitle => 'Support';

  @override
  String get supportSectionSubtitle =>
      'Help us keep building art.kubus. Every donation helps.';

  @override
  String get supportSectionMoreInfo => 'More info';

  @override
  String get supportMethodKofi => 'Ko-fi';

  @override
  String get supportMethodKofiHint => 'Coffee-sized support';

  @override
  String get supportMethodPaypal => 'PayPal';

  @override
  String get supportMethodPaypalHint => 'Donate via PayPal';

  @override
  String get supportMethodGithubSponsors => 'GitHub Sponsors';

  @override
  String get supportMethodGithubSponsorsHint => 'Support via GitHub';

  @override
  String get supportDialogTitle => 'What your support enables';

  @override
  String get supportDialogSubtitle =>
      'Three tiers - all meaningful. Thank you for helping us keep building.';

  @override
  String get supportTier5Amount => '€5';

  @override
  String get supportTier5Body => 'Helps cover monthly infrastructure costs.';

  @override
  String get supportTier15Amount => '€15';

  @override
  String get supportTier15Body => 'Supports steady weekly improvements.';

  @override
  String get supportTier50Amount => '€50';

  @override
  String get supportTier50Body =>
      'Funds one focused development session (new feature / fixes / content updates).';

  @override
  String get commonChange => 'Change';

  @override
  String get commonOpen => 'Open';

  @override
  String get commonLoading => 'Loading';

  @override
  String get artworkPrivatePreviewDenied =>
      'Sign in with an account that can view this draft.';

  @override
  String get artworkPrivatePreviewUnavailable =>
      'This preview is not available.';

  @override
  String get artworkPrivatePreviewRetry =>
      'This preview is temporarily unavailable. Try again later.';

  @override
  String get desktopShellNavHome => 'Home';

  @override
  String get desktopShellNavExplore => 'Explore';

  @override
  String get desktopShellNavConnect => 'Connect';

  @override
  String get desktopShellNavMessages => 'Messages';

  @override
  String get desktopShellNavCreate => 'Create';

  @override
  String get desktopShellNavOrganize => 'Organize';

  @override
  String get desktopShellNavGovern => 'Govern';

  @override
  String get desktopShellNavTrade => 'Digital editions';

  @override
  String get desktopShellNavNode => 'Node';

  @override
  String get desktopShellNavWeb3 => 'Infrastructure';

  @override
  String get navigationScreenCreateAr => 'Create AR';

  @override
  String get navigationScreenExploreMap => 'Explore Map';

  @override
  String get navigationScreenCommunity => 'Community';

  @override
  String get navigationScreenProfile => 'Profile';

  @override
  String get navigationScreenMarketplace => 'Digital Editions';

  @override
  String get navigationScreenWallet => 'Wallet';

  @override
  String get navigationScreenAnalytics => 'Analytics';

  @override
  String get navigationScreenSettings => 'Settings';

  @override
  String get navigationScreenMyStats => 'My Stats';

  @override
  String get navigationScreenAchievements => 'Badges';

  @override
  String get navigationScreenDaoHub => 'Community Governance';

  @override
  String get navigationScreenArtistStudio => 'Artist Studio';

  @override
  String get navigationScreenInstitutionHub => 'Institution Hub';

  @override
  String get mobileNavMap => 'Map';

  @override
  String get mobileNavAr => 'AR';

  @override
  String get mobileNavCommunity => 'Community';

  @override
  String get mobileNavHome => 'Home';

  @override
  String get mobileNavProfile => 'Profile';

  @override
  String get mobileNavAccount => 'Account';

  @override
  String get mobileNavSemanticLabel => 'Main navigation';

  @override
  String mobileNavCommunityUnreadSemantics(int count) {
    return '$count unread messages and notifications';
  }

  @override
  String desktopMessagesUnreadSemantics(int count) {
    return '$count unread messages';
  }

  @override
  String notificationDirectMessageTitle(String senderName) {
    return 'New message from $senderName';
  }

  @override
  String get notificationDirectMessageEmptyBody => 'You have a new message.';

  @override
  String get notificationMessagesChannelName => 'Messages';

  @override
  String get messagesNotificationConversationUnavailable =>
      'This conversation is no longer available.';

  @override
  String get desktopNavWalletEntry => 'Wallet';

  @override
  String get daoHubAppBarTitle => 'Community governance';

  @override
  String get labsDaoSemanticLabel => 'Community Governance';

  @override
  String get labsMarketplaceSemanticLabel => 'Digital Editions';

  @override
  String get daoHubHeaderSubtitle =>
      'Experimental decision-making for artists, institutions, and cultural participation';

  @override
  String get daoHubInfoDialogTitle => 'How community governance works';

  @override
  String get daoHubInfoDialogBody =>
      'This lab gives the community a transparent way to propose, review, and discuss platform decisions. KUB8 records participation and recognition; it is not financial value.';

  @override
  String get daoHubTabActiveProposals => 'Proposals';

  @override
  String get daoHubTabVotingHistory => 'Voting history';

  @override
  String get daoHubTabCreateProposal => 'Create';

  @override
  String get daoHubTabTreasury => 'Treasury';

  @override
  String get daoHubTabDelegation => 'Delegation';

  @override
  String get daoCreateProposalTitle => 'Create new proposal';

  @override
  String get daoCreateProposalSubtitle =>
      'Submit a proposal for governance review';

  @override
  String get daoCreateProposalFieldTitleLabel => 'Proposal title';

  @override
  String get daoCreateProposalFieldTitleHint =>
      'Enter a clear, descriptive title';

  @override
  String get daoCreateProposalFieldDescriptionHint =>
      'Provide detailed explanation of your proposal';

  @override
  String get daoCreateProposalFieldVotingPeriodLabel => 'Voting period (days)';

  @override
  String get daoCreateProposalFieldVotingPeriodHint =>
      'How many days should voting be open?';

  @override
  String get daoCreateProposalSubmitButtonLabel => 'Submit proposal';

  @override
  String get daoProposalCategoryPlatformUpdate => 'Platform update';

  @override
  String get daoProposalCategoryNewFeature => 'New feature';

  @override
  String get daoProposalCategoryPolicyChange => 'Policy change';

  @override
  String get daoProposalCategoryTreasuryAllocation => 'Treasury allocation';

  @override
  String get daoProposalCategoryCommunityInitiative => 'Community initiative';

  @override
  String get daoProposalCategoryTechnicalImprovement => 'Technical improvement';

  @override
  String get daoVoteResultPassed => 'Passed';

  @override
  String get daoVoteResultFailed => 'Not passed';

  @override
  String get daoVotingHistoryInfoDateLabel => 'Date';

  @override
  String get daoVotingHistoryInfoYourVoteLabel => 'Your vote';

  @override
  String get daoVotingHistoryInfoParticipationLabel => 'Participation';

  @override
  String get daoVotingHistoryInfoYourVotingPowerLabel => 'Your voting power';

  @override
  String get desktopGovernanceSidebarOverviewTitle => 'Research overview';

  @override
  String get desktopGovernanceSidebarQuickActionsTitle => 'Quick Actions';

  @override
  String get desktopGovernanceQuickActionCreateProposalTitle =>
      'Create proposal';

  @override
  String get desktopGovernanceQuickActionCreateProposalSubtitle =>
      'Submit new governance idea';

  @override
  String get desktopGovernanceQuickActionVoteTitle => 'Review proposals';

  @override
  String get desktopGovernanceQuickActionVoteSubtitle => 'Shape the platform';

  @override
  String get desktopGovernanceQuickActionAnalyticsTitle => 'Analytics';

  @override
  String get desktopGovernanceQuickActionAnalyticsSubtitle =>
      'View participation signals';

  @override
  String get desktopGovernanceAnalyticsScreenTitle => 'Governance Analytics';

  @override
  String get desktopGovernanceSidebarStatisticsTitle => 'Research Statistics';

  @override
  String get desktopGovernanceSidebarRecentActivityTitle => 'Recent Activity';

  @override
  String get desktopGovernanceAcquireKub8Hint =>
      'Build participation and recognition to take part in governance';

  @override
  String get profileEditTitle => 'Edit profile';

  @override
  String get profileEditSaveChanges => 'Save changes';

  @override
  String get profileEditCoverImageClickToUpload =>
      'Click to upload cover image';

  @override
  String get profileEditCoverImageTapToAdd => 'Tap to add cover image';

  @override
  String profileEditCoverImageRecommendedSize(String size) {
    return 'Recommended size: $size';
  }

  @override
  String get profileChangePictureLabel => 'Change picture';

  @override
  String get profileEditProfilePictureTitle => 'Profile picture';

  @override
  String get profileEditBasicInformationTitle => 'Basic information';

  @override
  String get profileEditPublicProfileDetailsSubtitle =>
      'Your public profile details';

  @override
  String get profileEditUsernameLabel => 'Username';

  @override
  String get profileEditUsernameHint => 'Enter username';

  @override
  String get profileEditUsernameRequiredError => 'Username is required';

  @override
  String get profileEditUsernameMinLengthError =>
      'Username must be at least 3 characters';

  @override
  String get profileEditUsernameMaxLengthError =>
      'Username must be 50 characters or fewer';

  @override
  String get profileEditUsernameReservedError =>
      'That username is reserved. Please pick a different one.';

  @override
  String get profileEditUsernameTakenError =>
      'That username is already taken. Please pick a different one.';

  @override
  String get profileEditUsernameInvalidError =>
      'Use 3 to 50 lowercase letters, digits, dots, dashes or underscores.';

  @override
  String get profileEditUsernameWalletLikeError =>
      'That looks like a wallet address. Please pick a readable username.';

  @override
  String get authUsernameAlreadyTaken => 'Username already taken';

  @override
  String get profileEditDisplayNameLabel => 'Display name';

  @override
  String get profileEditDisplayNameHint => 'Enter display name';

  @override
  String get profileEditDisplayNameRequiredError => 'Display name is required';

  @override
  String get profileEditBioLabel => 'Bio';

  @override
  String get profileEditBioHint => 'Tell us about yourself...';

  @override
  String get profileEditSocialLinksTitle => 'Social links';

  @override
  String get profileEditSocialLinksSubtitle => 'Connect your social profiles';

  @override
  String get profileEditSocialHandleHint => 'name';

  @override
  String get profileEditStillSaving => 'Still saving. Wait a moment.';

  @override
  String get profileEditSocialTwitterLabel => 'Twitter';

  @override
  String get profileEditSocialInstagramLabel => 'Instagram';

  @override
  String get profileEditSocialWebsiteLabel => 'Website';

  @override
  String get profileEditSocialWebsiteHint => 'example.com';

  @override
  String get profileEditSocialUrlInvalidError => 'Enter a valid website URL';

  @override
  String get profileEditArtistInformationTitle => 'Artist information';

  @override
  String get profileEditArtistSpecialtiesLabel => 'Specialties';

  @override
  String get profileEditArtistSpecialtiesHint => 'e.g. sculpture';

  @override
  String get profileEditArtistSpecialtiesHelper =>
      'Separate multiple specialties with commas';

  @override
  String get profileEditArtistYearsActiveLabel => 'Years active';

  @override
  String get profileEditArtistYearsActiveHint => 'e.g. 8';

  @override
  String get profileEditArtistYearsActiveInvalidError =>
      'Please enter a valid number';

  @override
  String get profileEditInstitutionInformationTitle =>
      'Institution information';

  @override
  String get profileEditInstitutionDetailsSubtitle =>
      'Information about your institution';

  @override
  String get profileEditArtistDetailsSubtitle =>
      'Additional details about your artistic practice';

  @override
  String get profileEditInstitutionFocusAreasLabel => 'Focus areas';

  @override
  String get profileEditInstitutionEstablishedYearLabel => 'Established year';

  @override
  String get profileEditPrivacyVisibilityTitle => 'Privacy & visibility';

  @override
  String get profileEditPrivacyVisibilitySubtitle =>
      'Choose who sees what you share';

  @override
  String get profileEditInstitutionAboutTitle => 'About your institution';

  @override
  String get profileEditInstitutionAboutBody =>
      'Use the bio and social links above to describe your institution. You can manage exhibitions and events from the Institution Hub.';

  @override
  String get profileEditVerifiedStatusTitle => 'Verified status';

  @override
  String get profileEditVerifiedArtistTitle => 'Verified artist';

  @override
  String get profileEditVerifiedInstitutionTitle => 'Verified institution';

  @override
  String get profileEditVerifiedArtistSubtitle =>
      'The DAO confirms your artist status';

  @override
  String get profileEditVerifiedInstitutionSubtitle =>
      'The DAO confirms your institution status';

  @override
  String get profileEditVerifiedArtistReview =>
      'Your artist status is confirmed after a review.';

  @override
  String get profileEditVerifiedInstitutionReview =>
      'Your institution status is confirmed after a review.';

  @override
  String get profileEditProfileUpdatedToast => 'Profile updated successfully!';

  @override
  String get profileEditPrivacySaveFailedToast =>
      'Your profile was saved, but the privacy setting was not. Try again in Settings.';

  @override
  String get profileEditErrorToast => 'Something went wrong. Please try again.';

  @override
  String get profileEditNoWalletUploadAvatarToast =>
      'Sign in first; wallet access is only needed for wallet-linked profile actions.';

  @override
  String get profileEditNoWalletUploadCoverToast =>
      'Sign in first; wallet access is only needed for wallet-linked profile actions.';

  @override
  String get profileEditAvatarCopiedToClipboardToast =>
      'Copied avatar URL to clipboard';

  @override
  String get profileEditAvatarUploadedSavedToast =>
      'Avatar uploaded and saved!';

  @override
  String get profileEditAvatarUploadedLocalToast =>
      'Avatar uploaded locally (save failed)';

  @override
  String get profileEditAvatarUploadFailedToast =>
      'Avatar upload failed. Please try again.';

  @override
  String get profileEditAvatarUploadTimeoutToast =>
      'Profile image upload timed out. Please try a smaller image or retry.';

  @override
  String get profileEditErrorSignInAgainToast =>
      'Your session has expired. Sign in again to save your profile.';

  @override
  String get profileEditErrorOwnershipMismatchToast =>
      'This profile belongs to a different account. Sign in with the owning account and try again.';

  @override
  String get profileEditAvatarErrorTooLargeToast =>
      'This image is too large. Choose a smaller image and try again.';

  @override
  String get profileEditAvatarErrorUnsupportedTypeToast =>
      'This image format is not supported. Choose a JPG, PNG, WebP or GIF image.';

  @override
  String get profileEditAvatarErrorRateLimitedToast =>
      'Too many uploads right now. Wait a moment and try again.';

  @override
  String get profileEditCoverUploadedSavedToast => 'Cover image uploaded!';

  @override
  String get profileEditCoverUploadedLocalToast =>
      'Cover image uploaded locally';

  @override
  String get profileEditCoverUploadFailedToast =>
      'Cover image upload failed. Please try again.';

  @override
  String get profileEditCoverUploadTimeoutToast =>
      'Cover image upload timed out. Please try a smaller image or retry.';

  @override
  String get profileEditSaveTimeoutToast =>
      'Profile save timed out. Your connection may be slow. Please retry.';

  @override
  String get profileEditPickImageFailedToast =>
      'Could not select the image. Please try again.';

  @override
  String get profileEditUploadDebugInfoTitle => 'Upload debug info';

  @override
  String get profileEditUploadDebugInfoCopiedToast =>
      'Debug info copied to clipboard';

  @override
  String get desktopCommunityTabDiscover => 'Discover';

  @override
  String get desktopCommunityTabFollowing => 'Following';

  @override
  String get desktopCommunityTabGroups => 'Groups';

  @override
  String get desktopCommunityTabArt => 'Art';

  @override
  String get desktopCommunityHeaderTitle => 'Community';

  @override
  String get desktopCommunityHeaderSubtitle =>
      'Connect with artists and collectors';

  @override
  String get desktopCommunitySearchHint => 'Search posts, users, tags...';

  @override
  String get desktopCommunitySearchMinCharsHint =>
      'Type at least 2 characters to search';

  @override
  String get desktopCommunitySearchNoResults => 'No results found';

  @override
  String get desktopCommunityFilterAllPosts => 'All posts';

  @override
  String get desktopCommunityFilterFollowing => 'Following';

  @override
  String get desktopCommunityFilterArOnly => 'AR only';

  @override
  String get desktopCommunitySortPopularity => 'Popularity';

  @override
  String get desktopCommunitySortRecent => 'Recent';

  @override
  String get desktopCommunitySortHybrid => 'Mixed';

  @override
  String get desktopCommunityShow => 'Show';

  @override
  String get desktopCommunityYourGroups => 'Your groups';

  @override
  String get desktopCommunityNewGroup => 'New group';

  @override
  String get desktopCommunityComingUp => 'Coming up';

  @override
  String get desktopCommunityNoAr => 'There are no AR posts here yet.';

  @override
  String get desktopCommunityNoTags => 'There are no trending tags yet.';

  @override
  String get desktopCommunityNoSuggestions =>
      'There are no suggestions right now.';

  @override
  String desktopCommunityTagCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count posts',
      one: '1 post',
    );
    return '$_temp0';
  }

  @override
  String get desktopCommunitySortTitle => 'Sort';

  @override
  String get desktopCommunitySortTop => 'Top';

  @override
  String get desktopCommunityFollowButton => 'Follow';

  @override
  String get desktopCommunityFollowingButton => 'Following';

  @override
  String get desktopCommunityBackToFeedTooltip => 'Back to feed';

  @override
  String get desktopCommunitySortedByPopularityTooltip =>
      'Sorted by popularity';

  @override
  String get desktopCommunitySortedByRecentTooltip => 'Sorted by recent';

  @override
  String desktopCommunityTaggedPostsLabel(String count) {
    return '$count tagged posts';
  }

  @override
  String get desktopCommunityTagUnavailableTitle => 'Tag unavailable';

  @override
  String get desktopCommunityTagUnavailableBody =>
      'We could not open that tag. It may have been removed or is not available right now.';

  @override
  String desktopCommunityPopularForTagTitle(String tag) {
    return 'Popular for #$tag';
  }

  @override
  String get desktopCommunityLoadingPostsLabel => 'Loading posts...';

  @override
  String get desktopCommunityEmptyDiscoverTitle => 'No posts yet';

  @override
  String get desktopCommunityEmptyDiscoverBody =>
      'Posts from creators around the world will appear here.';

  @override
  String get desktopCommunityEmptySearchBody => 'No posts match your search.';

  @override
  String get desktopCommunityEmptyFollowingTitle => 'No posts here yet.';

  @override
  String get desktopCommunityEmptyFollowingBody =>
      'Posts by people you follow appear here.';

  @override
  String get communityFeedMore => 'Show older posts';

  @override
  String get desktopCommunityLoadingNearbyArtLabel => 'Loading nearby art...';

  @override
  String get desktopCommunityEmptyNearbyArtTitle => 'No nearby art found';

  @override
  String get desktopCommunityEmptyNearbyArtBody =>
      'Explore your surroundings to discover location-based art.';

  @override
  String get desktopCommunityEmptySearchTitle => 'No posts match your search';

  @override
  String get desktopCommunityEmptySearchSubtitle =>
      'Try adjusting your keywords to find relevant art posts.';

  @override
  String get desktopCommunityLoadingGroupsLabel => 'Loading groups...';

  @override
  String get desktopCommunityEmptyGroupsTitle => 'No groups yet';

  @override
  String get desktopCommunityEmptyGroupsBody =>
      'Join or create groups to connect with like-minded art enthusiasts.';

  @override
  String get desktopCommunityCreateFabLabel => 'Create';

  @override
  String get desktopCommunityCreateFabCloseLabel => 'Close';

  @override
  String get desktopCommunityCreateOptionCreateGroup => 'Create group';

  @override
  String get desktopCommunityCreateOptionGroupPost => 'Group post';

  @override
  String get desktopCommunityCreateOptionArtDrop => 'Art drop';

  @override
  String get desktopCommunityCreateOptionPostReview => 'Post review';

  @override
  String get desktopCommunityCreateOptionPost => 'Post';

  @override
  String get desktopCommunityComposerTypePostLabel => 'Post';

  @override
  String get desktopCommunityComposerTypePostDescription =>
      'Share an update with the community';

  @override
  String get desktopCommunityComposerTypeArtDropLabel => 'Art drop';

  @override
  String get desktopCommunityComposerTypeArtDropDescription =>
      'Highlight a location-based activation';

  @override
  String get desktopCommunityComposerTypeArtReviewLabel => 'Art review';

  @override
  String get desktopCommunityComposerTypeArtReviewDescription =>
      'Share your thoughts on an artwork';

  @override
  String get desktopCommunityComposerTypeEventLabel => 'Event';

  @override
  String get desktopCommunityComposerTypeEventDescription =>
      'Announce meetups and gatherings';

  @override
  String get desktopCommunityComposerTypeQuestionLabel => 'Question';

  @override
  String get desktopCommunityComposerTypeQuestionDescription =>
      'Ask the community for feedback';

  @override
  String get desktopNavigationExpandTooltip => 'Expand navigation';

  @override
  String get desktopNavigationCollapseTooltip => 'Collapse navigation';

  @override
  String get desktopNavigationSubtitle => 'Art platform';

  @override
  String get profilePersonaArtEnthusiast => 'Art Enthusiast';

  @override
  String get userProfileAchievementCategoryEvents => 'Events';

  @override
  String get userProfileAchievementCategoryDiscovery => 'Discovery';

  @override
  String get userProfileAchievementCategoryAr => 'AR';

  @override
  String get userProfileAchievementCategoryNft => 'Digital editions';

  @override
  String get userProfileAchievementCategoryCommunity => 'Community';

  @override
  String get userProfileAchievementCategorySocial => 'Social';

  @override
  String get userProfileAchievementCategoryTrading => 'Trading';

  @override
  String get userProfileAchievementCategorySpecial => 'Special';

  @override
  String get userProfileAchievementCategoryStreetArt => 'Street Art';

  @override
  String get daoHubStatYourVotingPowerLabel => 'Your voting power';

  @override
  String get daoHubStatActiveProposalsLabel => 'Active proposals';

  @override
  String get daoHubStatTotalDelegatesLabel => 'Total delegates';

  @override
  String get daoDelegationCurrentStatusTitle => 'Your delegation status';

  @override
  String get daoDelegationDelegatorsLabel => 'Delegators';

  @override
  String get daoDelegationSelfLabel => 'Self';

  @override
  String get commonDialogSemanticLabel => 'Dialog';

  @override
  String get commonFailedToLoadLabel => 'Failed to load';

  @override
  String get commonSubmit => 'Submit';

  @override
  String get commonUser => 'User';

  @override
  String commonTimeAgoMonths(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '${count}mo ago',
      one: '1mo ago',
    );
    return '$_temp0';
  }

  @override
  String commonTimeAgoYears(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '${count}y ago',
      one: '1y ago',
    );
    return '$_temp0';
  }

  @override
  String get postDetailPostUnlikedToast => 'Post unliked';

  @override
  String get communityBookmarkSaveForLaterTooltip => 'Save for later';

  @override
  String get communityBookmarkRemoveTooltip => 'Remove bookmark';

  @override
  String get communityQuickRepostAction => 'Quick repost';

  @override
  String get communityRepostWithCommentAction => 'Repost with comment';

  @override
  String get communityRepostWithCommentHint => 'Add your thoughts (optional)';

  @override
  String get communityRepostButtonLabel => 'Repost';

  @override
  String get communityComposeAuthAction => 'write a post';

  @override
  String get communityCreateGroupAuthAction => 'create a group';

  @override
  String get communityPostActionLike => 'Like';

  @override
  String get communityPostActionComment => 'Comment';

  @override
  String get communityPostStateLiked => 'liked';

  @override
  String get communityPostStateNotLiked => 'not liked';

  @override
  String get communityPostStateSaved => 'saved';

  @override
  String get communityPostStateNotSaved => 'not saved';

  @override
  String get communityRepostedToast => 'Reposted';

  @override
  String get communityRepostedWithCommentToast => 'Reposted with comment';

  @override
  String get desktopCommunityActiveCommunitiesTitle => 'Active communities';

  @override
  String get desktopCommunityNoCommunitiesFoundLabel => 'No communities found';

  @override
  String desktopCommunityViewAllCommunitiesButtonLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count communities',
      one: '1 community',
    );
    return 'View all $_temp0';
  }

  @override
  String get desktopCommunityGroupJoinedLabel => 'Joined';

  @override
  String get desktopCommunityGroupsSearchHint => 'Search community groups';

  @override
  String desktopCommunityGroupMembersLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count members',
      one: '1 member',
    );
    return '$_temp0';
  }

  @override
  String desktopCommunityLatestLabel(Object timeAgo) {
    return 'Latest: $timeAgo';
  }

  @override
  String get desktopCommunitySearchMessagesHint => 'Search messages...';

  @override
  String get desktopCommunitySelectCommunityDialogTitle => 'Select a community';

  @override
  String get desktopCommunitySearchUsersHint => 'Search users...';

  @override
  String get desktopCommunityNewMessageTitle => 'New message';

  @override
  String get desktopCommunitySearchFailedTryAgain =>
      'Search failed. Try again.';

  @override
  String get desktopCommunityMessagesEmptyTitle => 'No messages yet';

  @override
  String get desktopCommunityMessagesNoMatchesTitle => 'No matches found';

  @override
  String desktopCommunityMessagesNoResultsBody(Object query) {
    return 'We couldn\'t find any conversations, members, or messages matching \"$query\".';
  }

  @override
  String desktopCommunityMessagesSearchResultsLabel(num count, Object query) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '1 result',
    );
    return 'Showing $_temp0 for \"$query\"';
  }

  @override
  String get desktopCommunityAddHandleButtonLabel => 'Add handle';

  @override
  String get desktopCommunityAddTagDialogTitle => 'Add tag';

  @override
  String get desktopCommunityAddTagDialogHint =>
      'Enter tag (e.g., art, photography)';

  @override
  String get desktopCommunityAddTagHint => 'Add tag';

  @override
  String get desktopCommunityMentionDialogTitle => 'Mention someone';

  @override
  String get desktopCommunitySearchPeopleHint =>
      'Search artists, collectors, or wallets';

  @override
  String get desktopCommunityMentionHint => 'Mention';

  @override
  String get desktopCommunityBrowseTagsTooltip => 'Browse tags';

  @override
  String get desktopCommunityFindProfilesTooltip => 'Find profiles';

  @override
  String get desktopCommunityAddToPostTooltip => 'Add to post';

  @override
  String get desktopCommunityTagLocationButtonLabel => 'Tag a location';

  @override
  String get desktopCommunityTagLocationDialogTitle => 'Tag a location';

  @override
  String get desktopCommunityLocationSearchHint => 'e.g. Ljubljana, Slovenia';

  @override
  String get desktopCommunityClearSelectionButtonLabel => 'Clear selection';

  @override
  String get desktopCommunityJoinGroupToPostToast => 'Join a group to post.';

  @override
  String get desktopCommunityTargetCommunityOptionalTitle =>
      'Target a community (optional)';

  @override
  String get desktopCommunityTargetCommunityNoGroupHint =>
      'Posts shared to groups notify members instantly.';

  @override
  String desktopCommunityTargetCommunityPostingToLabel(Object groupName) {
    return 'Posting to $groupName';
  }

  @override
  String get desktopCommunityRemoveGroupTooltip => 'Remove group';

  @override
  String get desktopCommunityArAttachmentsTitle => 'AR attachments';

  @override
  String get desktopCommunityArAttachmentsBody =>
      'Attach AR assets from a phone or tablet. You can still tag this post and continue editing here.';

  @override
  String get desktopCommunityDownloadAppTitle => 'Download app';

  @override
  String get desktopCommunityDownloadAppButtonLabel => 'Download app';

  @override
  String get desktopCommunitySharedPhotoFallbackContent => 'Shared a photo';

  @override
  String get desktopCommunityPostPublishedToast => 'Post published!';

  @override
  String get desktopCommunityPostPublishFailedToast => 'Failed to post.';

  @override
  String get desktopCommunityPostCreatedSuccessToast =>
      'Post created successfully!';

  @override
  String get desktopCommunityPostCreateFailedToast => 'Failed to create post.';

  @override
  String get desktopCommunityCreatePostTitle => 'Create post';

  @override
  String get desktopCommunityComposerPromptHint =>
      'Share what you\'re building, discovering, or thinking...';

  @override
  String get desktopCommunityComposerWhatsHappeningHint => 'What\'s happening?';

  @override
  String get desktopCommunityComposerPhotoLabel => 'Photo';

  @override
  String get desktopCommunityComposerLocationLabel => 'Location';

  @override
  String get desktopCommunityComposerTagLabel => 'Tag';

  @override
  String get desktopCommunityComposerMentionLabel => 'Mention';

  @override
  String get desktopCommunityComposerAddImageTooltip => 'Add image';

  @override
  String get desktopCommunityComposerAddArContentTooltip => 'Add AR content';

  @override
  String get desktopCommunityComposerAddLocationTooltip => 'Add location';

  @override
  String get desktopCommunityComposerMentionUserTooltip => 'Mention user';

  @override
  String get desktopCommunityComposerAddEmojiTooltip => 'Add emoji';

  @override
  String get desktopCommunityCreateGroupNameLabel => 'Group name';

  @override
  String get desktopCommunityCreateGroupDescriptionLabel =>
      'Description (optional)';

  @override
  String get desktopCommunityArtUseCurrentAreaButton => 'Use current area';

  @override
  String get desktopCommunityArtWiderRadiusButton => 'Wider radius';

  @override
  String get desktopCommunityArArtworkLabel => 'AR artwork';

  @override
  String get desktopCommunityArArtworkSubtitle => 'AR preview in development';

  @override
  String desktopCommunityTagFeedLoadingPostsLabel(Object tag) {
    return 'Loading #$tag posts...';
  }

  @override
  String desktopCommunityTagFeedEmptyTitle(Object tag) {
    return 'No posts for #$tag';
  }

  @override
  String desktopCommunityTagFeedEmptyBody(Object tag) {
    return 'Create or discover posts tagged #$tag to see them here.';
  }

  @override
  String desktopCommunityTagFeedNoPostsFoundError(Object tag) {
    return 'No posts found for #$tag';
  }

  @override
  String desktopCommunityTagFeedTopPostsTitle(Object tag) {
    return 'Top posts for #$tag';
  }

  @override
  String get desktopCommunityTagFeedSortedByPopularityDescription =>
      'Sorted by popularity (likes, shares, comments, and views).';

  @override
  String desktopCommunityTagFeedTaggedPostsAcrossCommunityLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tagged posts across the community',
      one: '1 tagged post across the community',
    );
    return '$_temp0';
  }

  @override
  String get desktopCommunityTrendingTitle => 'Trending';

  @override
  String get desktopCommunityTrendingLoadFailedTapToRetry =>
      'Could not load trending topics. Tap to retry.';

  @override
  String get desktopCommunityTrendingEmptyLabel =>
      'No trending tags yet. Engage with the community to surface trends.';

  @override
  String get desktopCommunityTrendingBasedOnRecentPostsLabel =>
      'Based on recent posts';

  @override
  String get desktopCommunityWhoToFollowTitle => 'Who to follow';

  @override
  String get desktopCommunitySuggestionsLoadFailedTapToRetry =>
      'Unable to load suggestions. Tap to retry.';

  @override
  String get desktopCommunitySuggestionsEmptyLabel =>
      'Follow artists to personalize your feed.';

  @override
  String get profileInvitesTooltip => 'Invites';

  @override
  String get profileConnectWalletToSeeProfileLabel =>
      'Connect wallet to see profile';

  @override
  String get profileMoreOptionsTitle => 'More options';

  @override
  String get profileNoBioYetTitle => 'No bio yet';

  @override
  String get profileNoBioYetDescription =>
      'Tap \"Edit Profile\" to add a short bio about yourself.';

  @override
  String get profileNoPostsYetDescription => 'No posts yet.';

  @override
  String get profileUpcomingEventsTitle => 'Upcoming events';

  @override
  String get profileUpcomingEventsEmptyLabel =>
      'Plan an event or workshop to engage your audience.';

  @override
  String get profileArtistHighlightsSubtitle =>
      'Keep your artworks and collections front and center.';

  @override
  String get profileArtistArtworksEmptyLabel =>
      'Upload your first artwork to showcase it here.';

  @override
  String get profileArtistCollectionsEmptyLabel =>
      'Create a collection to curate your story.';

  @override
  String get profileInstitutionHighlightsSubtitle =>
      'Show upcoming events and chosen collections.';

  @override
  String get profileInstitutionEventsEmptyLabel =>
      'Share your next exhibition or gathering here.';

  @override
  String get profileInstitutionCollectionsEmptyLabel =>
      'Curate institutional collections to highlight.';

  @override
  String profileShowcaseEmptyTitle(Object title) {
    return 'No $title';
  }

  @override
  String get profileArtworkMediumFallback => 'Digital art';

  @override
  String get profileCollectionFallbackTitle => 'New collection';

  @override
  String get profileCollectionCuratedByYouFooter => 'Curated by you';

  @override
  String get profileEventFallbackTitle => 'Event';

  @override
  String get profileEventLocationTba => 'TBA';

  @override
  String get profilePerformanceSectionTitle => 'Performance';

  @override
  String get profilePerformanceArtworksViewedTitle => 'Artworks viewed';

  @override
  String get profilePerformanceDiscoveriesTitle => 'Discoveries';

  @override
  String get profilePerformanceCreatedOwnedTitle => 'Created / owned';

  @override
  String get profilePerformanceFollowersFollowingTitle =>
      'Followers / following';

  @override
  String get profilePerformancePublicStreetArtAddedTitle =>
      'Public art documented';

  @override
  String get profileMenuSavedItemsTitle => 'Saved items';

  @override
  String get savedItemsSummarySubtitleEmpty => 'Nothing saved yet.';

  @override
  String get savedKiwiLine => 'Kiwi is keeping the place warm.';

  @override
  String get savedItemsEmptyLibraryTitle => 'Nothing saved yet';

  @override
  String get savedItemsLibraryNotion => 'Your library';

  @override
  String savedItemsSummarySubtitleLastSaved(Object timestamp) {
    return 'Last saved $timestamp';
  }

  @override
  String savedItemsSummaryCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count saved items',
      one: '1 saved item',
    );
    return '$_temp0';
  }

  @override
  String get savedItemsClearAllTooltip => 'Clear saved items';

  @override
  String get savedItemsClearAllDialogTitle => 'Clear all saved items?';

  @override
  String get savedItemsClearAllDialogMessage =>
      'You can save these items again later.';

  @override
  String get savedItemsClearAllDialogAction => 'Clear all';

  @override
  String get savedItemsClearedToast => 'All saved items cleared';

  @override
  String get savedItemsRemoveDialogTitle => 'Remove saved item?';

  @override
  String get savedItemsRemoveDialogMessage =>
      'Remove this saved item from your saved items?';

  @override
  String get savedItemsRemoveDialogAction => 'Remove';

  @override
  String get savedItemsRemovedToast => 'Removed from saved items';

  @override
  String get savedItemsGone => 'No longer available.';

  @override
  String get savedMarkersHeading => 'Markers';

  @override
  String savedItemsSavedAtLabel(Object timestamp) {
    return 'Saved $timestamp';
  }

  @override
  String savedItemsSectionTitle(Object itemType) {
    return 'Saved $itemType';
  }

  @override
  String savedItemsEmptySectionTitle(Object itemType) {
    return 'No saved $itemType yet';
  }

  @override
  String savedItemsEmptySectionDescription(Object itemType) {
    return 'Save $itemType to keep them here.';
  }

  @override
  String get savedItemsEmptyInstitutionsTitle => 'No saved institutions yet';

  @override
  String get savedItemsEmptyInstitutionsDescription =>
      'Save institutions to find them here later.';

  @override
  String get profileMenuViewHistoryTitle => 'View history';

  @override
  String get profileMenuHelpSupportTitle => 'Help & support';

  @override
  String get profileHelpSupportTitle => 'Help & support';

  @override
  String get profileHelpDocumentationOption => 'Documentation';

  @override
  String get profileHelpContactSupportOption => 'Contact support';

  @override
  String get profileHelpReportBugOption => 'Report a bug';

  @override
  String get profileHelpAboutOption => 'About art.kubus';

  @override
  String get profileHelpOpeningDocumentationToast => 'Opening documentation...';

  @override
  String get profileContactSupportTitle => 'Contact support';

  @override
  String get profileContactSupportSubtitle => 'Get help from our support team:';

  @override
  String get profileContactSupportEmailLabel => 'Email';

  @override
  String get profileContactSupportLiveChatLabel => 'Live chat';

  @override
  String get profileContactSupportLiveChatAvailability =>
      'Available Mon-Fri 9AM-5PM';

  @override
  String get profileContactSupportWebsiteLabel => 'Website';

  @override
  String get profileReportBugTitle => 'Report a bug';

  @override
  String get profileReportBugSubtitle => 'Describe the issue you encountered:';

  @override
  String get profileReportBugHint => 'Enter bug description...';

  @override
  String get profileReportBugEmailSubject => 'Bug report';

  @override
  String get profileAnalyticsProfileTitle => 'Profile analytics';

  @override
  String get profileAnalyticsCommunityTitle => 'Community analytics';

  @override
  String get profileAboutTitle => 'About art.kubus';

  @override
  String profileAboutVersionLabel(Object version) {
    return 'Version $version';
  }

  @override
  String get profileAboutDescription =>
      'Open art platform for discovering public art and connecting artists, institutions, and communities. AR layers are in development.';

  @override
  String get profileAboutCopyright => 'Copyright (c) 2024 kubus Project';

  @override
  String get groupFeedSignInToPostLabel => 'Sign in to post.';

  @override
  String get communityOfflinePosting =>
      'You are offline. Your post stays here.';

  @override
  String get groupFeedJoinToPostLabel => 'Join this group to post.';

  @override
  String get analyticsDisabledTitle => 'Analytics disabled';

  @override
  String get analyticsDisabledDescription =>
      'This feature is currently turned off.';

  @override
  String get analyticsNoProfileSelectedTitle => 'No profile selected';

  @override
  String get analyticsNoProfileSelectedDescription => 'Missing wallet address.';

  @override
  String get analyticsPausedTitle => 'Analytics paused';

  @override
  String get analyticsPausedDescription =>
      'Enable analytics in Settings to load charts.';

  @override
  String get analyticsUnableToLoadTitle => 'Unable to load';

  @override
  String get analyticsUnableToLoadDescription => 'Please try again later.';

  @override
  String get analyticsNoDataYetTitle => 'No data yet';

  @override
  String get analyticsNoDataYetDescription =>
      'This chart will populate as activity happens.';

  @override
  String get analyticsTimeframeLabel => 'Timeframe';

  @override
  String get analyticsMetricLabel => 'Metric';

  @override
  String get analyticsYourAnalyticsTitle => 'Your analytics';

  @override
  String get analyticsPublicAnalyticsTitle => 'Public analytics';

  @override
  String get analyticsPostsCreatedTitle => 'Posts created';

  @override
  String get analyticsMetricLikesReceivedLabel => 'Likes received';

  @override
  String get analyticsMetricViewsReceivedLabel => 'Views received';

  @override
  String get analyticsMetricEngagementLabel => 'Engagement';

  @override
  String get analyticsMetricViewsGivenLabel => 'Views given';

  @override
  String get analyticsTabOverview => 'Overview';

  @override
  String get analyticsTabTrends => 'Trends';

  @override
  String get analyticsTabInsights => 'Insights';

  @override
  String get analyticsTabCompare => 'Compare';

  @override
  String get analyticsHomeContextLabel => 'Home';

  @override
  String get analyticsHomeSubtitle =>
      'Unified personal analytics for reach, activity, and momentum across the app.';

  @override
  String get analyticsProfileSubtitle =>
      'A single profile-focused analytics surface with public and owner-aware metrics.';

  @override
  String get analyticsCommunitySubtitle =>
      'The same analytics system, configured around community posting and response signals.';

  @override
  String get analyticsShowFiltersAction => 'Show filters';

  @override
  String get analyticsHideFiltersAction => 'Hide filters';

  @override
  String get analyticsThisPeriodLabel => 'This period';

  @override
  String analyticsVsPreviousPeriod(Object period) {
    return 'vs previous $period';
  }

  @override
  String analyticsChartOverTimeTitle(Object metric) {
    return '$metric over time';
  }

  @override
  String get analyticsSectionKeyMetrics => 'Key metrics';

  @override
  String get analyticsSectionGoalProgress => 'Goal progress';

  @override
  String analyticsPercentComplete(Object percent) {
    return '$percent complete';
  }

  @override
  String analyticsTargetValue(Object value) {
    return 'Target: $value';
  }

  @override
  String get analyticsSectionTrendAnalysis => 'Trend analysis';

  @override
  String get analyticsTrendOverall => 'Overall trend';

  @override
  String get analyticsTrendGrowthRate => 'Growth rate';

  @override
  String get analyticsTrendVolatility => 'Volatility';

  @override
  String get analyticsTrendMomentum => 'Momentum';

  @override
  String get analyticsSectionSeasonalityPattern => 'Seasonality pattern';

  @override
  String get analyticsNotEnoughDataTitle => 'Not enough data';

  @override
  String get analyticsSeasonalityEmptyDescription =>
      'Seasonality becomes available after more activity is recorded.';

  @override
  String get analyticsSectionGrowthProjections => 'Growth projections';

  @override
  String get analyticsGrowthProjectionEmptyDescription =>
      'Projections require enough historical data in the selected range.';

  @override
  String get analyticsSectionInsights => 'Insights';

  @override
  String get analyticsInsightsEmptyTitle => 'No insights yet';

  @override
  String get analyticsInsightsEmptyDescription =>
      'Interact with the platform to start generating analytics.';

  @override
  String get analyticsSectionPerformanceBreakdown => 'Performance breakdown';

  @override
  String get analyticsSectionRecommendations => 'Recommendations';

  @override
  String get analyticsRecommendationsEmptyDescription =>
      'Recommendations appear once enough analytics data is available.';

  @override
  String get analyticsSectionPeriodComparison => 'Period comparison';

  @override
  String get analyticsComparisonsEmptyDescription =>
      'Comparisons require enough analytics data.';

  @override
  String get analyticsSectionPeerAnalysis => 'Peer analysis';

  @override
  String get analyticsPeerAnalysisEmptyDescription =>
      'Peer benchmarking requires aggregate platform data.';

  @override
  String get analyticsSectionMarketPosition => 'Market position';

  @override
  String get analyticsMarketPositionEmptyDescription =>
      'Market position insights require aggregate platform data.';

  @override
  String get analyticsTrendStable => 'Stable';

  @override
  String get analyticsTrendUpward => 'Upward';

  @override
  String get analyticsTrendDownward => 'Downward';

  @override
  String get analyticsVolatilityLow => 'Low';

  @override
  String get analyticsVolatilityMedium => 'Medium';

  @override
  String get analyticsVolatilityHigh => 'High';

  @override
  String get analyticsMomentumStrong => 'Strong';

  @override
  String get analyticsMomentumWeak => 'Weak';

  @override
  String get analyticsKeyMetricHourlyAverage => 'Hourly avg';

  @override
  String get analyticsKeyMetricDailyAverage => 'Daily avg';

  @override
  String get analyticsKeyMetricPeakHour => 'Peak hour';

  @override
  String get analyticsKeyMetricPeak => 'Peak';

  @override
  String get analyticsKeyMetricConsistency => 'Consistency';

  @override
  String get analyticsProjectionNext7Days => 'Next 7 days';

  @override
  String get analyticsProjectionNext30Days => 'Next 30 days';

  @override
  String analyticsPeakBucket(Object value) {
    return 'Peak bucket: $value';
  }

  @override
  String analyticsAveragePerBucket(Object metric, Object bucket, Object value) {
    return 'Average $metric per $bucket: $value';
  }

  @override
  String analyticsConsistencyValue(Object value) {
    return 'Consistency: $value';
  }

  @override
  String get analyticsPerformanceStability => 'Stability';

  @override
  String get analyticsPerformanceGrowth => 'Growth';

  @override
  String get analyticsPerformanceActivity => 'Activity';

  @override
  String get analyticsRecommendationImproveConsistency => 'Improve consistency';

  @override
  String analyticsRecommendationConsistencyDescription(
      Object activeBuckets, Object totalBuckets) {
    return 'Activity was recorded on $activeBuckets of $totalBuckets buckets.';
  }

  @override
  String get analyticsRecommendationReverseDecline => 'Reverse the decline';

  @override
  String get analyticsRecommendationReverseDeclineDescription =>
      'This period is down vs the previous period.';

  @override
  String get analyticsRecommendationMaintainMomentum => 'Maintain momentum';

  @override
  String get analyticsRecommendationMaintainMomentumDescription =>
      'This period is up vs the previous period.';

  @override
  String get analyticsComparisonTotal => 'Total';

  @override
  String get analyticsComparisonAveragePerHour => 'Avg / hour';

  @override
  String get analyticsComparisonAveragePerDay => 'Avg / day';

  @override
  String analyticsSharePeriodValue(Object period) {
    return 'Period: $period';
  }

  @override
  String analyticsShareChangeValue(Object change) {
    return 'Change: $change';
  }

  @override
  String analyticsShareTrendValue(Object trend) {
    return 'Trend: $trend';
  }

  @override
  String get analyticsShareUnavailable =>
      'Unable to share analytics on this device.';

  @override
  String get analyticsBucketHour => 'hour';

  @override
  String get analyticsBucketDay => 'day';

  @override
  String get userProfileCollectionsDesktopSubtitle => 'Curated sets of work';

  @override
  String get userProfileNoCollectionsTitle => 'No collections yet';

  @override
  String get userProfileNoCollectionsDescription =>
      'Your collections will appear here';

  @override
  String get desktopProfileHeaderSubtitle => 'Manage your identity and content';

  @override
  String get desktopProfileShareProfileLabel => 'Share profile';

  @override
  String get desktopProfilePortfolioTitle => 'Portfolio';

  @override
  String get desktopProfilePortfolioSubtitle =>
      'Your artworks and creative works';

  @override
  String get desktopProfileNoCollectionsDescription =>
      'Create collections to organize and curate your work.';

  @override
  String get desktopProfileEventsTitle => 'Events';

  @override
  String get desktopProfileEventsSubtitle => 'Your upcoming and past events';

  @override
  String get desktopProfileNoEventsTitle => 'No events yet';

  @override
  String get desktopProfileNoEventsDescription =>
      'Plan exhibitions, workshops, or meetups to engage with collectors.';

  @override
  String get desktopProfileInstitutionProgramsTitle => 'Exhibitions & Programs';

  @override
  String get desktopProfileInstitutionProgramsSubtitle =>
      'Your featured exhibitions and events';

  @override
  String get desktopProfileNoExhibitionsTitle => 'No exhibitions yet';

  @override
  String get desktopProfileNoExhibitionsDescription =>
      'Create exhibitions and programs to showcase your institutional activities.';

  @override
  String get desktopProfilePermanentCollectionTitle => 'Permanent Collection';

  @override
  String get desktopProfilePermanentCollectionSubtitle =>
      'Featured works in your collection';

  @override
  String get desktopProfilePermanentCollectionEmptyDescription =>
      'Curate collections to highlight your institutional holdings.';

  @override
  String get desktopProfileRecentlyViewedTitle => 'Recently viewed';

  @override
  String get desktopProfileRecentlyViewedSubtitle =>
      'Artworks you\'ve discovered';

  @override
  String get desktopProfileNoViewedArtworksTitle => 'No viewed artworks yet';

  @override
  String get desktopProfileNoViewedArtworksDescription =>
      'Artworks you open are listed here.';

  @override
  String get desktopProfilePerformanceSubtitle =>
      'Your activity and engagement metrics';

  @override
  String get desktopProfilePerformanceCreatedTitle => 'Created';

  @override
  String get desktopProfilePerformanceNftsOwnedTitle => 'Digital editions held';

  @override
  String get desktopProfileAchievementsSubtitle =>
      'Your progress and milestones';

  @override
  String get desktopProfileYourPostsTitle => 'Your posts';

  @override
  String get desktopProfileYourPostsSubtitle =>
      'Content you\'ve shared with the community';

  @override
  String get commonUnknownArtist => 'Unknown artist';

  @override
  String get daoAnalyticsTitle => 'DAO Analytics';

  @override
  String get daoAnalyticsProposalsByTypeTitle => 'Proposals by Type';

  @override
  String get daoAnalyticsProposalsByStatusTitle => 'Proposals by Status';

  @override
  String get daoAnalyticsNoProposalsYetLabel => 'No proposals yet.';

  @override
  String get daoTreasuryTotalLabel => 'Total';

  @override
  String get daoTreasuryTotalValueLabel => 'Total Treasury Value';

  @override
  String get daoDelegationSelectDelegateTitle => 'Select a Delegate';

  @override
  String get daoDelegationSelectDelegateSubtitle =>
      'Choose a trusted community member to vote on your behalf';

  @override
  String daoDelegationDelegatorsCountLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count delegators',
      one: '1 delegator',
    );
    return '$_temp0';
  }

  @override
  String daoDelegationParticipationRateLabel(Object percent) {
    return '$percent% participation';
  }

  @override
  String daoProposalVotesSupportSummaryLabel(
      Object totalVotes, Object supportPct) {
    return '$totalVotes votes · $supportPct% support';
  }

  @override
  String get commonSearchHint => 'Search…';

  @override
  String get onboardingWelcomeDiscoverTitle => 'Discover art with kubus';

  @override
  String get onboardingWelcomeDiscoverBody =>
      'Explore artworks, exhibitions, public works, institutions, and creative spaces on the open art map.';

  @override
  String get onboardingWelcomeCreateTitle => 'Contribute to the archive';

  @override
  String get onboardingWelcomeCreateBody =>
      'Share practice, publish artworks, add context, and take part in a community-driven cultural archive.';

  @override
  String get onboardingWelcomeJoinTitle => 'Ready to begin?';

  @override
  String get onboardingWelcomeJoinBody =>
      'Start exploring, then create a profile when you want to participate.';

  @override
  String get promotionBuilderTitle => 'Boost Visibility';

  @override
  String get promotionBuilderSelectTierTitle => 'Select placement tier';

  @override
  String get promotionBuilderTierPremium => 'Premium Spot';

  @override
  String get promotionBuilderTierPremiumDesc =>
      'Top 3 guaranteed positions on home screen';

  @override
  String get promotionBuilderTierFeatured => 'Featured';

  @override
  String get promotionBuilderTierFeaturedDesc =>
      'Priority placement after premium slots';

  @override
  String get promotionBuilderTierBoost => 'Boost';

  @override
  String get promotionBuilderTierBoostDesc =>
      'Increased rotation in discovery feeds';

  @override
  String promotionBuilderPerDay(Object price) {
    return '$price/day';
  }

  @override
  String promotionBuilderSlotsAvailable(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count slots',
      one: '1 slot',
    );
    return '$_temp0 available';
  }

  @override
  String get promotionBuilderDurationTitle => 'Duration';

  @override
  String promotionBuilderDurationDays(num days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get promotionBuilderQuickPick3Days => '3 days';

  @override
  String get promotionBuilderQuickPick1Week => '1 week';

  @override
  String get promotionBuilderQuickPick2Weeks => '2 weeks';

  @override
  String get promotionBuilderQuickPick1Month => '1 month';

  @override
  String promotionBuilderDiscountBadge(Object percent) {
    return '$percent% off';
  }

  @override
  String get promotionBuilderSelectSlotTitle => 'Select slot';

  @override
  String promotionBuilderSlotLabel(Object index) {
    return 'Slot $index';
  }

  @override
  String get promotionBuilderSlotAvailable => 'Available';

  @override
  String promotionBuilderSlotBookedUntil(Object date) {
    return 'Booked until $date';
  }

  @override
  String get promotionBuilderAlternativeDates => 'Try these available dates';

  @override
  String get promotionBuilderStartDateTitle => 'Start date';

  @override
  String get promotionBuilderStartImmediately => 'Start immediately';

  @override
  String get promotionBuilderStartScheduled => 'Schedule for later';

  @override
  String get promotionBuilderPriceSummaryTitle => 'Price Summary';

  @override
  String get promotionBuilderPriceBaseRate => 'Base rate';

  @override
  String get promotionBuilderPriceSubtotal => 'Subtotal';

  @override
  String get promotionBuilderPriceDiscount => 'Volume discount';

  @override
  String get promotionBuilderPriceTotal => 'Total';

  @override
  String get promotionBuilderPaymentFiat => 'Pay with card';

  @override
  String get promotionBuilderPaymentKub8 => 'Pay with KUB8';

  @override
  String promotionBuilderKub8Balance(Object amount) {
    return 'Balance: $amount KUB8';
  }

  @override
  String get promotionBuilderCancellationNote =>
      'Full refund if cancelled 24+ hours before start';

  @override
  String get promotionBuilderSubmitButton => 'Submit for Review';

  @override
  String get promotionBuilderSubmitting => 'Submitting...';

  @override
  String get promotionBuilderSubmitSuccess => 'Promotion request submitted!';

  @override
  String get promotionBuilderSubmitError =>
      'Failed to submit. Please try again.';

  @override
  String get promotionBuilderLoadingRates => 'Loading promotion options...';

  @override
  String get promotionBuilderNoRatesAvailable =>
      'No promotion options available for this item type.';

  @override
  String promotionBuilderPromoteEntityTitle(Object entityLabel) {
    return 'Promote $entityLabel';
  }

  @override
  String get promotionBuilderHeaderSubtitle =>
      'Choose your promotion tier, duration, and payment method';

  @override
  String get promotionBuilderSelectedSlotUnavailable =>
      'Selected slot is not available';

  @override
  String get promotionBuilderOpeningCheckout => 'Opening payment checkout...';

  @override
  String get promotionBuilderCheckoutOpenFailed =>
      'Request created but checkout could not be opened. Please try again.';

  @override
  String get promotionBuilderContinuePayment => 'Continue to payment';

  @override
  String get promotionBuilderScheduledTitle => 'Scheduled Promotions';

  @override
  String get promotionBuilderCancelDialogTitle => 'Cancel Promotion?';

  @override
  String get promotionBuilderCancelDialogBody =>
      'Are you sure you want to cancel this promotion? A full refund will be issued if cancelled 24+ hours before start.';

  @override
  String get promotionBuilderCancelKeepAction => 'Keep';

  @override
  String get promotionBuilderCancelConfirmAction => 'Cancel Promotion';

  @override
  String get promotionBuilderCancelRefundProcessed =>
      'Cancelled and refund processed';

  @override
  String get promotionBuilderCancelSuccess => 'Promotion cancelled';

  @override
  String get promotionBuilderCancelFailed => 'Failed to cancel promotion';

  @override
  String promotionBuilderStartsOn(Object date) {
    return 'Starts $date';
  }

  @override
  String get promotionBuilderCancelTooltip => 'Cancel promotion';

  @override
  String get promotionBuilderPremiumSlotsHint =>
      'Premium slots are guaranteed top positions';

  @override
  String get promotionBuilderNoAlternativeDates =>
      'No available dates within the booking window';

  @override
  String get promotionBuilderNoRefundNote =>
      'No refund available (starts soon)';

  @override
  String promotionBuilderInsufficientKub8Balance(Object amount) {
    return 'Insufficient KUB8 balance ($amount)';
  }

  @override
  String promotionBuilderGuaranteedSlots(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count guaranteed slots',
      one: '1 guaranteed slot',
    );
    return '$_temp0';
  }

  @override
  String get promotionBuilderQuoteExpired =>
      'This quote expired. We refreshed the price for you.';

  @override
  String get promotionBuilderPaymentConfirming =>
      'Payment sent. Waiting for the network to confirm it.';

  @override
  String get promotionBuilderVerifyPayment => 'Check payment';

  @override
  String get promotionBuilderWalletSessionMismatch =>
      'Your connected wallet changed. Reconnect it and try again.';

  @override
  String get promotionBuilderConnectWalletForKub8 =>
      'Connect a wallet that can sign to pay with KUB8.';

  @override
  String get promotionBuilderKub8Unavailable =>
      'KUB8 payments are unavailable right now.';

  @override
  String get promotionBuilderKub8Required => 'Required';

  @override
  String get promotionBuilderKub8Available => 'Available';

  @override
  String get promotionActionPromote => 'Promote';

  @override
  String get promotionActionBoost => 'Boost';

  @override
  String get promotionFeaturedLabel => 'Featured';

  @override
  String get promotionCampaignLabel => 'Campaign';

  @override
  String get promotionCheckoutLabel => 'Checkout';

  @override
  String get profileAchievementsProgressOnlyTitle => 'Milestone recorded';

  @override
  String get recognitionBadgePanelLoadFailed =>
      'Could not load recognition right now.';

  @override
  String get recognitionBadgePanelEmpty =>
      'No recognition yet. Visit events and take part in approvals to receive badges.';

  @override
  String get recognitionBadgePanelAttendance => 'Visits';

  @override
  String get recognitionBadgePanelParticipation => 'Participation';

  @override
  String get recognitionBadgePanelApproval => 'Approvals';

  @override
  String get recognitionBadgePanelCuratorial => 'Curatorial';

  @override
  String get recognitionBadgePanelInstitutional => 'Institutional';

  @override
  String get recognitionBadgePanelCollectibleProof => 'Edition proof';

  @override
  String get recognitionBadgePanelMinted => 'Issued';

  @override
  String get exhibitionDetailPromoteTooltip => 'Promote exhibition';

  @override
  String get eventDetailPromoteLabel => 'Promote';

  @override
  String get eventDetailPromoteTooltip => 'Promote event';

  @override
  String get eventDetailInvitesLabel => 'Invites';

  @override
  String get eventDetailInvitesTooltip => 'Share invite options';

  @override
  String get eventDetailLinkedExhibitionsLabel => 'Linked exhibitions';

  @override
  String eventScheduleStatus(String status) {
    String _temp0 = intl.Intl.selectLogic(
      status,
      {
        'scheduled': 'Scheduled',
        'postponed': 'Postponed',
        'cancelled': 'Cancelled',
        'other': '',
      },
    );
    return '$_temp0';
  }

  @override
  String get eventDataAdaptation => 'Adapted to event facts.';

  @override
  String eventDetailOfficialSource(String source) {
    return 'Official source · $source';
  }

  @override
  String eventDetailScheduleTimeZone(String zone) {
    return 'Schedule time zone · $zone';
  }

  @override
  String eventDetailVerifiedVenue(String venue) {
    return 'Verified venue · $venue';
  }

  @override
  String get eventDetailVenueDataLicence => 'Venue data licence';

  @override
  String get eventDetailLinkedExhibitionsEmpty =>
      'No exhibitions are linked to this event yet.';

  @override
  String eventDetailLinkedExhibitionsSummary(Object count) {
    return 'Linked exhibitions: $count';
  }

  @override
  String get eventDetailPoapAggregationHint =>
      'Open the exhibition to claim its badge.';

  @override
  String programmeFromDay(String day) {
    return 'From · $day';
  }

  @override
  String programmeUntilDay(String day) {
    return 'Until · $day';
  }

  @override
  String programmeUntilTime(String time) {
    return 'Until $time';
  }

  @override
  String get programmeBadgeLoadFailed => 'The badge could not be loaded.';

  @override
  String get programmeLinkedExhibitionsLoadFailed =>
      'Linked exhibitions could not be loaded.';

  @override
  String get programmeProgramLoadFailed => 'The program could not be loaded.';

  @override
  String get programmeWorksLoadFailed => 'Works could not be loaded.';

  @override
  String programmeEndsDay(String day) {
    return 'ends $day';
  }

  @override
  String get programmeEnded => 'Ended';

  @override
  String get programmeMapCoordinates => 'Open coordinates on map';

  @override
  String get programmeConfirmNote => 'Confirming records your visit.';

  @override
  String programmeCancelledSummary(String title) {
    return 'Cancelled · $title';
  }

  @override
  String exhibitionDetailHostedBy(Object name) {
    return 'Hosted by $name';
  }

  @override
  String get recordFactStarts => 'Starts';

  @override
  String get recordFactEnds => 'Ends';

  @override
  String get recordSoonTitle => 'Soon';

  @override
  String get recordFactWhere => 'Where';

  @override
  String get recordFactOpenToday => 'Open today';

  @override
  String get recordFactWorks => 'Works';

  @override
  String get recordFactHostedBy => 'Hosted by';

  @override
  String get recordOpeningInvite => 'Invite';

  @override
  String get exhibitionDetailManagementTitle => 'Management';

  @override
  String get exhibitionDetailPoapTitle => 'Attendance record';

  @override
  String get exhibitionDetailPoapDescription =>
      'Claim this proof of visit to add it to your recognition history.';

  @override
  String get exhibitionDetailPoapClaimedStatus => 'Claimed';

  @override
  String get exhibitionDetailPoapNotClaimedStatus => 'Ready to record';

  @override
  String get exhibitionDetailPoapSignedOutHint =>
      'Sign in to record this proof of visit badge.';

  @override
  String get exhibitionDetailPoapClaimAction => 'Claim badge';

  @override
  String get exhibitionDetailPoapClaimingAction => 'Claiming…';

  @override
  String get exhibitionDetailPoapClaimSuccessToast =>
      'Attendance record saved.';

  @override
  String get exhibitionDetailPoapClaimFailedToast =>
      'Unable to save attendance record right now.';

  @override
  String get scanProofDetectedToast => 'Scan detected.';

  @override
  String get scanProofVerifiedToast => 'Proof verified.';

  @override
  String get scanProofClaimingToast => 'Claiming visit proof.';

  @override
  String get scanProofAlreadyClaimedToast => 'Visit proof already recorded.';

  @override
  String get scanProofExpiredToast => 'Proof expired. Scan again.';

  @override
  String get exhibitionDetailPoapAttendanceHint =>
      'Confirm your visit at the venue.';

  @override
  String get exhibitionDetailPoapEligibilityClaimed => 'Already recorded';

  @override
  String get exhibitionDetailPoapEligibilityVerified => 'Attendance verified';

  @override
  String get exhibitionDetailPoapEligibilityVisitRequired => 'Visit required';

  @override
  String get exhibitionDetailPoapEligibilitySignedOut => 'Sign in required';

  @override
  String get exhibitionDetailPoapEligibilityClaimReadyHint =>
      'Your attendance is verified. You can save this badge now.';

  @override
  String get exhibitionDetailPoapEligibilityNotPublished => 'Not published';

  @override
  String get exhibitionDetailPoapEligibilityNotPublishedHint =>
      'Publish this exhibition before attendees can save the badge.';

  @override
  String get exhibitionDetailPoapEligibilityMarkerLinkRequired =>
      'Marker link required';

  @override
  String get exhibitionDetailPoapEligibilityMarkerLinkHint =>
      'Open the linked marker or QR path to unlock badge eligibility.';

  @override
  String get exhibitionDetailPoapEligibilityAttendanceRequired =>
      'Attendance required';

  @override
  String get exhibitionDetailPoapEligibilityAttendanceHint =>
      'Confirm your visit at the venue before claiming the badge.';

  @override
  String get exhibitionDetailPoapProofTypeMarkerAttendance =>
      'Marker attendance';

  @override
  String get exhibitionDetailPoapLinkedMarkersLabel => 'Linked markers';

  @override
  String get exhibitionDetailPoapLatestCheckInLabel => 'Latest check-in';

  @override
  String get exhibitionDetailAttendanceConfirmAction => 'Confirm attendance';

  @override
  String get exhibitionDetailAttendanceConfirmingAction => 'Confirming…';

  @override
  String get exhibitionDetailAttendanceAlreadyCheckedIn => 'Already checked in';

  @override
  String get exhibitionDetailAttendanceMoveCloserHint =>
      'Move closer to confirm attendance.';

  @override
  String get exhibitionDetailAttendanceConfirmedToast =>
      'Attendance confirmed.';

  @override
  String get exhibitionDetailAttendanceAlreadyCheckedInToast =>
      'Already checked in.';

  @override
  String get exhibitionDetailAttendanceUnableToConfirmToast =>
      'Unable to confirm attendance.';

  @override
  String exhibitionDetailAttendanceRewardPending(Object amount) {
    return '+$amount KUB8 recognition (pending)';
  }

  @override
  String get mapMarkerMoreInfo => 'More info';

  @override
  String get exhibitionDetailOpenPageCta => 'Open exhibition page';

  @override
  String get exhibitionNotFound => 'Exhibition not found';

  @override
  String get exhibitionDetailProgramTitle => 'Program';

  @override
  String get exhibitionDetailProgramEmpty =>
      'No events linked to this exhibition yet.';

  @override
  String get exhibitionDetailProgramOpenEvent => 'Open event';

  @override
  String get exhibitionDetailProgramLinkEvent => 'Link event';

  @override
  String get exhibitionDetailProgramCreateEvent => 'Create event';

  @override
  String get exhibitionDetailProgramManage => 'Manage program';

  @override
  String get exhibitionDetailProgramRemoveEvent => 'Remove from program';

  @override
  String get exhibitionDetailPoapNoneConfiguredOwnerHint =>
      'No attendance record is set up yet. Turn one on in the exhibition editor.';

  @override
  String get eventRelationTypeOpening => 'Opening';

  @override
  String get eventRelationTypeArtistTalk => 'Artist talk';

  @override
  String get eventRelationTypeGuidedTour => 'Guided tour';

  @override
  String get eventRelationTypeWorkshop => 'Workshop';

  @override
  String get eventRelationTypePerformance => 'Performance';

  @override
  String get eventRelationTypeLecture => 'Lecture';

  @override
  String get eventRelationTypeScreening => 'Screening';

  @override
  String get eventRelationTypeProgram => 'Program';

  @override
  String get eventRelationTypeOther => 'Other';

  @override
  String get eventDetailLinkedExhibitionsTitle => 'Linked exhibitions';

  @override
  String get eventDetailOpenExhibitionCta => 'Open exhibition';

  @override
  String get eventDetailLinkExhibition => 'Link exhibition';

  @override
  String get eventDetailCreateExhibition => 'Create exhibition';

  @override
  String get eventDetailManageLinks => 'Manage links';

  @override
  String get eventDetailUnlinkExhibition => 'Unlink exhibition';

  @override
  String get eventDetailPoapTitle => 'Attendance record';

  @override
  String get eventDetailPoapDescription =>
      'Proof-of-attendance badge for this event.';

  @override
  String get eventDetailPoapEligibilityNotPublished => 'Event not published';

  @override
  String get eventDetailPoapEligibilityNotPublishedHint =>
      'The attendance record can be saved once the event is published.';

  @override
  String get eventDetailPoapScanProofRequired => 'Scan proof required';

  @override
  String get eventDetailPoapScanProofRequiredHint =>
      'Scan the QR code at the event to claim this badge.';

  @override
  String get eventDetailPoapCheckInFirstHint =>
      'Check in at the event location to claim this badge.';

  @override
  String get eventDetailPoapClaimFailedToast =>
      'Could not save the attendance record. Please try again.';

  @override
  String get eventDetailPoapClaimSuccessToast => 'Attendance record saved.';

  @override
  String get creatorPoapSectionTitle => 'Attendance badge';

  @override
  String get creatorPoapSectionSubtitle =>
      'Reward attendees with an attendance badge.';

  @override
  String get creatorPoapEnableTitle => 'Enable attendance badge';

  @override
  String get creatorPoapEnableSubtitle =>
      'Visitors can claim an attendance badge.';

  @override
  String get creatorPoapTitleLabel => 'Badge title';

  @override
  String get creatorPoapDescriptionLabel => 'Badge description';

  @override
  String get creatorPoapIconLabel => 'Badge icon';

  @override
  String get creatorPoapRarityLabel => 'Rarity';

  @override
  String get creatorPoapRewardLabel => 'KUB8 reward';

  @override
  String get creatorPoapProofTypeLabel => 'Claim proof';

  @override
  String get creatorPoapProofMarkerAttendance => 'Marker attendance';

  @override
  String get creatorPoapProofScan => 'QR / scan proof';

  @override
  String get creatorPoapPreviewLabel => 'Preview';

  @override
  String get creatorPoapTitleRequired => 'Badge title is required';

  @override
  String get creatorPoapSyncFailedWarning =>
      'Saved, but the attendance badge could not be updated. Try again from the editor.';

  @override
  String get creatorRelationSyncFailedWarning =>
      'Saved, but linking could not be completed. Try again from the editor.';

  @override
  String get creatorDescriptionTooLongError =>
      'Description is too long (maximum 10,000 characters).';

  @override
  String get markerEditorSavedLinkSyncingToast =>
      'Marker saved, syncing exhibition link…';

  @override
  String get markerEditorLinkSyncFailedWarning =>
      'Marker saved, but the exhibition link could not be synced. Try again from the editor.';

  @override
  String exhibitionCreatorProgramLinkedCount(Object count) {
    return 'Linked events: $count';
  }

  @override
  String get poapRarityCommon => 'Common';

  @override
  String get poapRarityUncommon => 'Uncommon';

  @override
  String get poapRarityRare => 'Rare';

  @override
  String get poapRarityEpic => 'Epic';

  @override
  String get poapRarityLegendary => 'Legendary';

  @override
  String get eventCreatorLinkedExhibitionsTitle => 'Linked exhibitions';

  @override
  String get eventCreatorLinkedExhibitionsSubtitle =>
      'Attach this event to one or more exhibitions.';

  @override
  String get eventCreatorLinkedExhibitionsEmpty => 'No exhibitions selected.';

  @override
  String get eventCreatorAddExhibition => 'Link exhibition';

  @override
  String get eventCreatorCreateExhibitionForEvent =>
      'Create exhibition for this event';

  @override
  String get eventCreatorNoExhibitionsToLink =>
      'You don\'t manage any exhibitions yet.';

  @override
  String get exhibitionCreatorProgramTitle => 'Program';

  @override
  String get exhibitionCreatorProgramSubtitle =>
      'Add openings, talks, tours and other events to this exhibition.';

  @override
  String get exhibitionCreatorProgramEmpty => 'No events linked yet.';

  @override
  String get exhibitionCreatorAttachEvent => 'Link an event';

  @override
  String get exhibitionCreatorCreateEventForExhibition => 'Create an event';

  @override
  String get exhibitionCreatorNoEventsToLink =>
      'You don\'t manage any events yet.';

  @override
  String get exhibitionCreatorRelationTypeLabel => 'Relation type';

  @override
  String get selectEventsDialogTitle => 'Select events';

  @override
  String get selectExhibitionsDialogTitle => 'Select exhibitions';

  @override
  String get authVerifyEmailSuccessTitle => 'Email confirmed';

  @override
  String get authVerifyEmailSuccessBodyAutoContinue =>
      'Opening your art.kubus workspace…';

  @override
  String authVerifyEmailSuccessBodyAutoContinueWithEmail(String email) {
    return '$email is verified. Opening your art.kubus workspace…';
  }

  @override
  String get authVerifyEmailSuccessBodyManual =>
      'Your email address is verified. Continue to finish your art.kubus setup.';

  @override
  String authVerifyEmailSuccessBodyManualWithEmail(String email) {
    return '$email is verified. Continue to finish your art.kubus setup.';
  }

  @override
  String get authVerifyEmailContinueNow => 'Continue now';

  @override
  String get authVerifyEmailContinue => 'Continue';

  @override
  String get authVerifyEmailSessionFailed =>
      'Could not continue from verification. Try again.';

  @override
  String get walletSetupTitle => 'Secure your art.kubus identity';

  @override
  String get walletSetupSubtitle => 'Create your wallet. You stay in control.';

  @override
  String get walletSetupAccountNote =>
      'You keep signing in with your account — the wallet becomes your public identity.';

  @override
  String get walletSetupCreateTitle => 'Create new art.kubus wallet';

  @override
  String get walletSetupCreateBody =>
      'Generate a new wallet and link it to the account you just created.';

  @override
  String get walletSetupCreateAction => 'Create wallet';

  @override
  String get walletSetupAlreadyHaveWallet => 'I already have a wallet';

  @override
  String walletSetupSignedInAs(String name) {
    return 'Signed in as $name';
  }

  @override
  String get walletSetupImportTitle => 'Import existing wallet';

  @override
  String get walletSetupImportBody =>
      'Use a recovery phrase for a wallet you already control.';

  @override
  String get walletSetupImportAction => 'Import wallet';

  @override
  String get walletSetupImportLinkAction => 'Link imported wallet';

  @override
  String get walletSetupConnectTitle => 'Connect external wallet';

  @override
  String get walletSetupConnectBody =>
      'Connect a browser or mobile wallet you already use.';

  @override
  String get walletSetupConnectAction => 'Connect wallet';

  @override
  String get walletSetupRecoveryPhraseLabel => 'Recovery phrase';

  @override
  String get walletSetupEnterRecoveryPhraseInline =>
      'Enter your recovery phrase to import a wallet.';

  @override
  String get walletSetupDisabledError =>
      'Wallet connection is disabled right now.';

  @override
  String get walletSetupSessionMissingError =>
      'Your account session could not be confirmed. Go back to the account step and sign in again — do not create a new account.';

  @override
  String get walletSetupGenericLinkError =>
      'We could not confirm whether this wallet was linked. Check your account wallet status before trying again.';

  @override
  String get walletSetupStatusLoginAccount => 'Login account';

  @override
  String walletSetupStatusAccountId(String id) {
    return 'Account ID $id';
  }

  @override
  String get walletSetupStatusAuthenticatedAccount => 'Authenticated account';

  @override
  String get walletSetupStatusLocalWallet => 'Local wallet';

  @override
  String get walletSetupStatusAccountLink => 'Account link';

  @override
  String get walletSetupStatusVerification => 'Verification';

  @override
  String walletSetupStatusVerifiedLinked(String wallet) {
    return 'Verified linked wallet $wallet';
  }

  @override
  String get walletSetupPhaseReady => 'Choose a wallet action to continue.';

  @override
  String get walletSetupPhaseCreating => 'Creating local wallet…';

  @override
  String get walletSetupPhaseWalletReady =>
      'Local wallet ready — preparing account link.';

  @override
  String get walletSetupPhaseLinking =>
      'Linking wallet to your account and verifying…';

  @override
  String get walletSetupPhaseLinked => 'Wallet linked to this account.';

  @override
  String get walletSetupDifferentWallet =>
      'A different wallet is linked to this account.';

  @override
  String get walletSetupPhaseFailed => 'Wallet link status needs checking';

  @override
  String get onboardingStageWelcome => 'Welcome';

  @override
  String get onboardingStageAccount => 'Account';

  @override
  String get onboardingStageProfile => 'Profile';

  @override
  String get onboardingStageWallet => 'Wallet';

  @override
  String get onboardingStageSecure => 'Secure';

  @override
  String get onboardingStageEnter => 'Enter art.kubus';

  @override
  String onboardingStageProgress(int current, int total) {
    return 'Step $current of $total';
  }

  @override
  String get analyticsMetricFollowersLabel => 'Followers';

  @override
  String get analyticsMetricFollowersDescription =>
      'People following this profile.';

  @override
  String get analyticsMetricFollowingLabel => 'Following';

  @override
  String get analyticsMetricFollowingDescription =>
      'Profiles followed by this wallet.';

  @override
  String get analyticsMetricPostsLabel => 'Posts';

  @override
  String get analyticsMetricPostsDescription =>
      'Community posts published by this profile.';

  @override
  String get analyticsMetricCommentsLabel => 'Comments';

  @override
  String get analyticsMetricCommentsDescription =>
      'Comments written by this profile.';

  @override
  String get analyticsMetricArtworksLabel => 'Artworks';

  @override
  String get analyticsMetricArtworksDescription =>
      'Active artworks attributed to this profile.';

  @override
  String get analyticsMetricPublicStreetArtAddedLabel => 'Street art';

  @override
  String get analyticsMetricPublicStreetArtAddedDescription =>
      'Public street art markers added by this profile.';

  @override
  String get analyticsMetricArEnabledArtworksLabel => 'AR artworks';

  @override
  String get analyticsMetricArEnabledArtworksDescription =>
      'Published artworks with AR enabled.';

  @override
  String get analyticsMetricCollectionsLabel => 'Collections';

  @override
  String get analyticsMetricCollectionsDescription =>
      'Collections created by this profile.';

  @override
  String get analyticsMetricLikesGivenLabel => 'Likes given';

  @override
  String get analyticsMetricLikesGivenDescription =>
      'Likes this profile has sent.';

  @override
  String get analyticsMetricAchievementsUnlockedLabel => 'Badges';

  @override
  String get analyticsMetricAchievementsUnlockedDescription =>
      'Unlocked badges.';

  @override
  String get analyticsMetricLikesReceivedDescription =>
      'Likes received across public work and posts.';

  @override
  String get analyticsMetricViewsReceivedDescription =>
      'Views across public work, posts, events, and exhibitions.';

  @override
  String get analyticsMetricEventsHostedLabel => 'Events hosted';

  @override
  String get analyticsMetricEventsHostedDescription =>
      'Events owned or hosted by this profile.';

  @override
  String get analyticsMetricVisitorsReceivedLabel => 'Visitors';

  @override
  String get analyticsMetricVisitorsReceivedDescription =>
      'Views on hosted events and exhibitions.';

  @override
  String get analyticsMetricExhibitionsLabel => 'Exhibitions';

  @override
  String get analyticsMetricExhibitionsDescription =>
      'Exhibitions this profile participates in.';

  @override
  String get analyticsMetricExhibitionArtworksLabel => 'Exhibition artworks';

  @override
  String get analyticsMetricExhibitionArtworksDescription =>
      'Artworks included in owned exhibitions.';

  @override
  String get analyticsMetricArtworksDiscoveredLabel => 'Discoveries';

  @override
  String get analyticsMetricArtworksDiscoveredDescription =>
      'Artworks discovered by this profile.';

  @override
  String get analyticsMetricArSessionsLabel => 'AR sessions';

  @override
  String get analyticsMetricArSessionsDescription =>
      'AR sessions started by this profile.';

  @override
  String get analyticsMetricViewsGivenDescription =>
      'Content views by this profile.';

  @override
  String get analyticsMetricEngagementDescription =>
      'Weighted likes, comments, shares, and saves.';

  @override
  String get analyticsMetricViewsLabel => 'Views';

  @override
  String get analyticsMetricViewsDescription =>
      'View events for the selected entity.';

  @override
  String get analyticsMetricLikesLabel => 'Likes';

  @override
  String get analyticsMetricLikesDescription => 'Likes on the selected entity.';

  @override
  String get analyticsMetricSharesLabel => 'Shares';

  @override
  String get analyticsMetricSharesDescription =>
      'Share events for the selected entity.';

  @override
  String get analyticsMetricSavesLabel => 'Saves';

  @override
  String get analyticsMetricSavesDescription =>
      'Saved bookmarks for the selected entity.';

  @override
  String get analyticsMetricUsersLabel => 'Users';

  @override
  String get analyticsMetricUsersDescription => 'Registered user count.';

  @override
  String get analyticsMetricProfilesLabel => 'Profiles';

  @override
  String get analyticsMetricProfilesDescription => 'Public profile count.';

  @override
  String get analyticsMetricGroupsLabel => 'Groups';

  @override
  String get analyticsMetricGroupsDescription => 'Public community groups.';

  @override
  String get analyticsMetricFollowsLabel => 'Follows';

  @override
  String get analyticsMetricFollowsDescription =>
      'Follow relationships across the platform.';

  @override
  String get analyticsMetricDaoTotalProposalsLabel => 'Total proposals';

  @override
  String get analyticsMetricDaoTotalProposalsDescription =>
      'Governance proposals created in the DAO.';

  @override
  String get analyticsMetricDaoActiveProposalsLabel => 'Active proposals';

  @override
  String get analyticsMetricDaoActiveProposalsDescription =>
      'Proposals currently open for governance action.';

  @override
  String get analyticsMetricDaoVotesCastLabel => 'Votes cast';

  @override
  String get analyticsMetricDaoVotesCastDescription =>
      'Votes submitted across DAO proposals.';

  @override
  String get analyticsMetricDaoDelegatesLabel => 'Delegates';

  @override
  String get analyticsMetricDaoDelegatesDescription =>
      'Delegates available for voting power delegation.';

  @override
  String get analyticsMetricDaoAverageVotingPowerLabel => 'Avg voting power';

  @override
  String get analyticsMetricDaoAverageVotingPowerDescription =>
      'Average voting power across delegates.';

  @override
  String get analyticsMetricDaoTreasuryAmountLabel => 'Treasury';

  @override
  String get analyticsMetricDaoTreasuryAmountDescription =>
      'Current DAO treasury value.';

  @override
  String get analyticsMetricDaoTreasuryInflowLabel => 'Treasury inflow';

  @override
  String get analyticsMetricDaoTreasuryInflowDescription =>
      'Positive treasury transactions.';

  @override
  String get analyticsMetricDaoTreasuryOutflowLabel => 'Treasury outflow';

  @override
  String get analyticsMetricDaoTreasuryOutflowDescription =>
      'Outgoing treasury transactions.';

  @override
  String get analyticsMetricDaoRecentTransactionsLabel => 'Recent transactions';

  @override
  String get analyticsMetricDaoRecentTransactionsDescription =>
      'Recent DAO treasury and execution activity.';

  @override
  String get analyticsPresetProfileTitle => 'Profile analytics';

  @override
  String get analyticsPresetProfileScopeLabel => 'Profile';

  @override
  String get analyticsPresetProfileSubtitle =>
      'Audience, publishing, and profile engagement.';

  @override
  String get analyticsPresetCommunityTitle => 'Community analytics';

  @override
  String get analyticsPresetCommunityScopeLabel => 'Community';

  @override
  String get analyticsPresetCommunitySubtitle =>
      'Posting, conversation, and community response.';

  @override
  String get analyticsPresetArtistTitle => 'Artist analytics';

  @override
  String get analyticsPresetArtistScopeLabel => 'Artist studio';

  @override
  String get analyticsPresetInstitutionTitle => 'Institution analytics';

  @override
  String get analyticsPresetInstitutionScopeLabel => 'Institution hub';

  @override
  String get analyticsPresetPlatformTitle => 'Platform analytics';

  @override
  String get analyticsPresetPlatformScopeLabel => 'Platform';

  @override
  String get analyticsPresetPlatformSubtitle =>
      'Admin-only platform health and usage.';

  @override
  String get analyticsPresetDaoTitle => 'DAO analytics';

  @override
  String get analyticsPresetDaoScopeLabel => 'DAO';

  @override
  String get analyticsPresetDaoSubtitle =>
      'Governance proposals, voting, delegates, and treasury flow.';

  @override
  String get analyticsScopePublicLabel => 'Public';

  @override
  String get analyticsScopePrivateLabel => 'Private';

  @override
  String get analyticsBlockedWalletRequiredTitle => 'Connect your wallet';

  @override
  String get analyticsBlockedWalletRequiredDescription =>
      'Analytics are available after a wallet is connected.';

  @override
  String get analyticsBlockedDisabledTitle => 'Analytics disabled';

  @override
  String get analyticsBlockedDisabledDescription =>
      'Enable analytics in Settings to view charts and insights.';

  @override
  String get analyticsBlockedOpenSettings => 'Open Settings';

  @override
  String get analyticsProfileDisabledMessage =>
      'Your figures are switched off. Switch them on to see how often your work is opened.';

  @override
  String get analyticsBlockedUnavailableTitle => 'Analytics unavailable';

  @override
  String get analyticsBlockedUnavailableDescription =>
      'Analytics are not available in this app build.';

  @override
  String get analyticsBlockedAdminRequiredTitle => 'Admin analytics';

  @override
  String get analyticsBlockedAdminRequiredDescription =>
      'Platform analytics require an admin session.';

  @override
  String get analyticsBlockedOwnerRequiredTitle => 'Private analytics';

  @override
  String get analyticsBlockedOwnerRequiredDescription =>
      'Use the wallet that owns this workspace.';

  @override
  String get analyticsBlockedPrivateOnlyTitle => 'Private analytics';

  @override
  String get analyticsBlockedPrivateOnlyDescription =>
      'This analytics workspace is available to its owner only.';

  @override
  String get analyticsBlockedArtistPendingTitle => 'Artist review pending';

  @override
  String get analyticsBlockedArtistPendingDescription =>
      'Artist analytics unlock after DAO approval.';

  @override
  String get analyticsBlockedArtistRejectedTitle => 'Artist review rejected';

  @override
  String get analyticsBlockedArtistRejectedDescription =>
      'Submit an approved artist review before using artist analytics.';

  @override
  String get analyticsBlockedArtistApprovalRequiredTitle =>
      'Artist approval required';

  @override
  String get analyticsBlockedArtistApprovalRequiredDescription =>
      'Apply for DAO artist review to unlock artist analytics.';

  @override
  String get analyticsBlockedInstitutionPendingTitle =>
      'Institution review pending';

  @override
  String get analyticsBlockedInstitutionPendingDescription =>
      'Numbers open once your institution is approved.';

  @override
  String get analyticsBlockedInstitutionRejectedTitle =>
      'Institution review rejected';

  @override
  String get analyticsBlockedInstitutionRejectedDescription =>
      'Submit an approved institution review before using analytics.';

  @override
  String get analyticsBlockedInstitutionApprovalRequiredTitle =>
      'Institution approval required';

  @override
  String get analyticsBlockedInstitutionApprovalRequiredDescription =>
      'Apply for institution review to unlock these numbers.';

  @override
  String get analyticsNoMetricsTitle => 'No supported metrics';

  @override
  String get analyticsNoMetricsDescription =>
      'This analytics preset has no metrics for the current scope.';

  @override
  String get analyticsSeriesUnavailableTitle => 'Series unavailable';

  @override
  String get analyticsSeriesUnavailableDescription =>
      'This metric is available as a snapshot only.';

  @override
  String get analyticsLoadingLabel => 'Loading analytics';

  @override
  String get analyticsRefreshingLabel => 'Updating…';

  @override
  String get analyticsExportAction => 'Export';

  @override
  String analyticsTrendTitle(Object metric) {
    return '$metric trend';
  }

  @override
  String analyticsTrendComparedSubtitle(Object timeframe) {
    return '$timeframe compared with the previous period';
  }

  @override
  String get analyticsTrendErrorTitle => 'Unable to load trend';

  @override
  String get analyticsTrendErrorDescription =>
      'Try a different metric or timeframe.';

  @override
  String get analyticsSeriesCurrentLabel => 'Current';

  @override
  String get analyticsSeriesPreviousLabel => 'Previous';

  @override
  String get analyticsComparisonSectionTitle => 'Comparison';

  @override
  String get analyticsComparisonsEmptyTitle => 'No comparison yet';

  @override
  String get analyticsBreakdownSectionTitle => 'Breakdown';

  @override
  String analyticsPreviousValueLabel(Object value) {
    return 'Previous: $value';
  }

  @override
  String get analyticsComparisonAverageBucketLabel => 'Average bucket';

  @override
  String get analyticsComparisonActivityCoverage => 'Activity coverage';

  @override
  String analyticsInsightActivePatternTitle(Object timeframe) {
    return 'Active $timeframe pattern';
  }

  @override
  String analyticsInsightActivePatternDescription(
      Object activeBuckets, Object totalBuckets, Object metric) {
    return '$activeBuckets of $totalBuckets intervals recorded $metric.';
  }

  @override
  String get analyticsInsightPeakTitle => 'Peak interval';

  @override
  String analyticsInsightPeakDescription(Object value) {
    return 'The strongest interval reached $value.';
  }

  @override
  String get analyticsInsightMomentumUpTitle => 'Momentum improved';

  @override
  String get analyticsInsightMomentumDownTitle => 'Momentum softened';

  @override
  String analyticsInsightMomentumDescription(Object metric, Object change) {
    return '$metric is $change versus the previous period.';
  }

  @override
  String analyticsShareMetricValue(Object metric) {
    return 'Metric: $metric';
  }

  @override
  String analyticsShareTotalValue(Object total) {
    return 'Total: $total';
  }

  @override
  String analyticsExportSubjectLabel(Object preset, Object metric) {
    return '$preset $metric export';
  }

  @override
  String analyticsCardSemanticsLabel(Object metric) {
    return '$metric analytics';
  }

  @override
  String get analyticsFilterSheetTitle => 'Analytics filters';

  @override
  String get analyticsFilterTimeframeSectionTitle => 'Time period';

  @override
  String get analyticsFilterSummaryTooltip => 'Adjust analytics filters';

  @override
  String get analyticsTimeframeLabel24h => 'Last 24 hours';

  @override
  String get analyticsTimeframeLabel7d => 'Last 7 days';

  @override
  String get analyticsTimeframeLabel30d => 'Last 30 days';

  @override
  String get analyticsTimeframeLabel90d => 'Last 90 days';

  @override
  String get analyticsTimeframeLabel1y => 'Last year';

  @override
  String get desktopProfileAnalyticsDialogIntro =>
      'Open the unified analytics experience and start in the context you want to review.';

  @override
  String get desktopProfileAnalyticsProfileSubtitle =>
      'Profile reach, follower growth, views, and owned signals.';

  @override
  String get desktopProfileAnalyticsCommunitySubtitle =>
      'Community posting, likes, and engagement in the same analytics UI.';

  @override
  String get profileAccountHealthTitle => 'Account health';

  @override
  String get profileAccountHealthAdvisoryLabel => 'Account suggestions';

  @override
  String get commonNotNow => 'Not now';

  @override
  String get commonDismiss => 'Dismiss';

  @override
  String get authSecureAccountBannerCta => 'Secure';

  @override
  String get spatialProcessTitle => 'Process spatial capture';

  @override
  String get spatialProcessLocalTitle => 'This kubus Node';

  @override
  String get spatialProcessLocalPrivacy =>
      'Source capture stays on hardware you control.';

  @override
  String get spatialProcessNetworkTitle => 'kubus network';

  @override
  String spatialProcessNetworkAvailable(int count) {
    return '$count compatible nodes available';
  }

  @override
  String get spatialProcessNetworkPrivacy =>
      'The capture is encrypted in transit and processed temporarily by the selected provider node.';

  @override
  String get spatialProcessMaximumPrivacy =>
      'For maximum privacy, process locally.';

  @override
  String get spatialProcessNoLocalGpu => 'No compatible local GPU was found.';

  @override
  String get spatialProcessKeepLocal => 'Keep capture locally';

  @override
  String get spatialProcessStart => 'Start processing';

  @override
  String get spatialProcessAutoSelect => 'Auto-select best node';

  @override
  String get spatialProcessAdvanced => 'Choose a node';

  @override
  String get spatialProcessReady => 'Ready';

  @override
  String spatialProcessJobsAhead(int count) {
    return '$count jobs ahead';
  }

  @override
  String spatialProcessSuccessRate(Object rate) {
    return '$rate% successful jobs';
  }

  @override
  String get spatialRemotePrivacyTitle => 'Use a kubus network GPU?';

  @override
  String get spatialRemotePrivacyBody =>
      'The capture is encrypted in transit and sent to the selected compute node. That node temporarily decrypts the source data to process the job. The source capture is not published to the public archive.';

  @override
  String get spatialRemotePrivacyConfirm => 'Continue with network GPU';

  @override
  String get spatialResultReviewTitle => 'Spatial result is ready';

  @override
  String get spatialResultReviewBody =>
      'Review the unpublished result before publishing. Publishing adds the selected spatial variants to the public art.kubus archive so participating nodes can keep them available. Your source capture remains local on your kubus Node. Keeping the result unpublished acknowledges the completed compute job without adding it to the public archive; its Kubo CID is unlisted, not cryptographically private, if someone else learns it.';

  @override
  String get spatialResultKeepPrivate => 'Keep unpublished';

  @override
  String get spatialResultReject => 'Reject result';

  @override
  String get spatialResultPublish => 'Publish spatial archive';

  @override
  String get kubusNodeCompute => 'Compute';

  @override
  String get kubusNodeComputeTitle => 'Compute network';

  @override
  String get kubusNodeComputeBody =>
      'Offering your GPU is optional. Local jobs keep priority and archive contribution remains required.';

  @override
  String get kubusNodeOfferGpu => 'Offer GPU to kubus network';

  @override
  String get kubusNodeOfferGpuBody =>
      'Accept new compatible spatial jobs from other art.kubus users.';

  @override
  String get kubusNodePauseRemoteJobs => 'Pause accepting new remote jobs';

  @override
  String get kubusNodeMaxRemoteJobs => 'Maximum concurrent remote jobs';

  @override
  String get kubusNodeArchiveContribution => 'Archive contribution';

  @override
  String get kubusNodeComputeContribution => 'Compute contribution';

  @override
  String get kubusNodePendingTotal => 'Pending total';

  @override
  String get kubusNodeSettlementPending =>
      'Rewards are currently recorded by the network. Settlement is not yet active.';

  @override
  String get kubusNodeVerifiedArchiveCopy =>
      'KUB8 contribution records are calculated from verified public archive availability, healthy participation and successful retrieval.';

  @override
  String get kubusNodeVerifiedComputeCopy =>
      'When you choose to offer spare GPU capacity, successfully completed and verified network compute jobs can contribute to your KUB8 reward record.';

  @override
  String get kubusNodeParticipationContributing => 'Contributing';

  @override
  String get kubusNodeParticipationDegraded => 'Connection interrupted';

  @override
  String get kubusNodeParticipationLocked => 'Network participation required';

  @override
  String get kubusNodeRemoteJobsCompleted => 'Remote jobs completed';

  @override
  String get spatialArchiveTitle => 'Spatial archive';

  @override
  String get spatialViewIn3d => 'View in 3D';

  @override
  String spatialCaptureCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count spatial captures',
      one: '1 spatial capture',
    );
    return '$_temp0';
  }

  @override
  String spatialCapturedOn(String date) {
    return 'Captured $date';
  }

  @override
  String get spatialHistoryTitle => 'Spatial history';

  @override
  String get spatialLoadArchiveQuality => 'Load archival quality';

  @override
  String spatialLoadArchiveQualityWithSize(String size) {
    return 'Load archival quality ($size)';
  }

  @override
  String get spatialArchiveConsentBody =>
      'The archival version is the full-detail capture. It is large and can use a lot of data, so it only loads when you ask.';

  @override
  String get spatialArchiveConfirmTitle => 'Load a large archive?';

  @override
  String spatialArchiveConfirmBody(String size) {
    return 'This download is about $size. Continue only on a connection you are happy to use.';
  }

  @override
  String get spatialArchiveConfirmBodyUnknownSize =>
      'This download is large and its size is not known. Continue only on a connection you are happy to use.';

  @override
  String get spatialLoadFullQuality => 'Load full quality';

  @override
  String spatialLoadFullQualityWithSize(String size) {
    return 'Load full quality ($size)';
  }

  @override
  String get spatialLoadFullQualitySemantics =>
      'Load the full-quality model. It is a larger download.';

  @override
  String get spatialFullConfirmTitle => 'Load the full-quality model?';

  @override
  String get spatialFullConsentBody =>
      'The full-quality model is large and can use a lot of data, so it only loads when you ask.';

  @override
  String get spatialReviewLightweightNotice =>
      'Showing a lighter preview suited to this device.';

  @override
  String get spatialQualityMobile => 'Optimised';

  @override
  String get spatialQualityPreview => 'Preview';

  @override
  String get spatialQualityArchive => 'Archival';

  @override
  String get spatialViewerReset => 'Reset view';

  @override
  String get spatialViewerFullscreen => 'Fullscreen';

  @override
  String get spatialViewerRetry => 'Try again';

  @override
  String get spatialViewerUnavailable =>
      'This spatial archive is currently unavailable.';

  @override
  String get spatialViewerLoading => 'Loading the 3D view…';

  @override
  String get spatialViewerActivate => 'Tap to interact';

  @override
  String get spatialViewerDragHint => 'Drag to look around';

  @override
  String get spatialViewerFallback => 'Trying another archive route…';

  @override
  String get spatialViewerWebSafety =>
      'Open the public archive in a compatible viewer. A secure web page does not contact local LAN nodes.';

  @override
  String get spatialCaptureFinish => 'Finish capture';

  @override
  String get spatialCaptureGuideStart => 'Move slowly around the artwork.';

  @override
  String get spatialCaptureGuideOverlap =>
      'Keep the artwork in view and maintain overlap.';

  @override
  String get spatialCaptureGuideDetails =>
      'Capture the sides and details you have not covered.';

  @override
  String get spatialCaptureGuideReady =>
      'Coverage is ready. You can finish or add a few more angles.';

  @override
  String get spatialCaptureDepthAvailable => 'depth available';

  @override
  String get spatialCaptureRgbPose => 'RGB and pose';

  @override
  String spatialCaptureTrackedViews(int count, String detail) {
    return '$count tracked views · $detail';
  }

  @override
  String get mapSpatialAvailable => 'Spatial archive available';

  @override
  String get arErrorCameraUnavailable =>
      'The camera is currently unavailable. Try again.';

  @override
  String get arErrorArcoreInstallRequired =>
      'AR needs Google Play Services for AR. Install it to continue.';

  @override
  String get arErrorArcoreUpdateRequired =>
      'Google Play Services for AR needs an update to continue.';

  @override
  String get arErrorAppUpdateRequired => 'This app needs an update to use AR.';

  @override
  String get arErrorArcoreUnsupportedDevice =>
      'This device does not support AR.';

  @override
  String get arErrorArcoreInstallDeclined =>
      'AR needs Google Play Services for AR. You can install it and try again.';

  @override
  String get arErrorSessionUnavailable =>
      'AR is unavailable right now. Try again.';

  @override
  String get arErrorCameraPermissionRequired =>
      'AR needs camera access. Allow it to continue.';

  @override
  String get arTrackingInitializing =>
      'AR is still locating itself. Move your phone slowly.';

  @override
  String get arTrackingInsufficientLight =>
      'More light will help AR understand the space.';

  @override
  String get arTrackingExcessiveMotion => 'Move your phone more slowly.';

  @override
  String get arTrackingInsufficientFeatures =>
      'Point the camera toward an area with more visible detail.';

  @override
  String get arTrackingBadState => 'AR is recovering.';

  @override
  String get arPlacementSelectArtwork => 'Choose an artwork to place.';

  @override
  String get arPlacementFindingSurface =>
      'Move your phone slowly to find a surface.';

  @override
  String get arPlacementTapToPlace => 'Tap a surface to place the artwork.';

  @override
  String get arPlacementAdjustOrConfirm =>
      'Drag to move, rotate to adjust, then confirm.';

  @override
  String get arPlacementRotate => 'Rotate';

  @override
  String get spatialCaptureGuideIdle =>
      'Point your phone at the artwork to begin. A recording may show a person\'s face or home.';

  @override
  String get spatialCaptureGuidePaused =>
      'Capture is paused. Resume when you are ready.';

  @override
  String get spatialCaptureFinishFailed =>
      'Saving did not work. Your recording is still here. Check that the phone has free space, then finish again.';

  @override
  String get spatialCaptureGuideTrackingLost =>
      'AR lost track of the space. Move your phone slowly to continue.';

  @override
  String get spatialCaptureGuideFull =>
      'Capture is full. Finish to process what you have.';

  @override
  String get spatialCaptureResume => 'Resume capture';

  @override
  String get spatialCaptureStart => 'Start capture';

  @override
  String get spatialCaptureContributorOnly =>
      'Spatial capture is available to approved contributors, artists and institutions.';

  @override
  String get spatialCaptureChooseArtwork =>
      'Choose an artwork before starting a spatial capture.';

  @override
  String get spatialCaptureNotReadyToast =>
      'Capture a few more angles before finishing.';

  @override
  String get spatialCaptureNodeRequired =>
      'Your source capture stays on this device. Pair a spatial-capable kubus Node to transfer and process it locally.';

  @override
  String get spatialCaptureNodeOutdated =>
      'This kubus Node cannot receive a streamed capture. Update the node and try again.';

  @override
  String get spatialCaptureTransferFailed =>
      'The capture could not be transferred. It is still on this device, so you can try again.';

  @override
  String get spatialCaptureRetryTransfer => 'Retry transfer';

  @override
  String get spatialTransferPreparing => 'Preparing capture…';

  @override
  String get spatialTransferCommitting => 'Finalising on your node…';

  @override
  String spatialTransferUploading(int done, int total) {
    return 'Uploading $done of $total files';
  }

  @override
  String get spatialArchiveEmptyTitle => 'Spatial archive';

  @override
  String get spatialArchiveEmptyBody =>
      'Published and locally processed spatial records will appear here over time.';

  @override
  String get spatialArchiveRecord => 'Spatial record';

  @override
  String get spatialRecoveryTitle => 'Unfinished capture';

  @override
  String spatialRecoveryBody(int count) {
    return '$count tracked views from an interrupted capture are still on this device.';
  }

  @override
  String get spatialRecoveryResume => 'Resume capture';

  @override
  String get spatialRecoveryDiscard => 'Discard capture';

  @override
  String get spatialRecoveryKeep => 'Keep for later';

  @override
  String get arPlacementScaleUp => 'Larger';

  @override
  String get arPlacementScaleDown => 'Smaller';

  @override
  String get arPlacementReposition => 'Move';

  @override
  String get arPlacementConfirm => 'Confirm placement';

  @override
  String get arPlacementRepositionHint =>
      'Tap another surface to move the artwork.';

  @override
  String get arPlacementAdjustHint =>
      'Pinch to resize, drag to rotate, then confirm.';

  @override
  String get arPlacementTrackingLost =>
      'AR lost track of the space. Your placement is kept — move slowly to continue.';

  @override
  String get arPlacementPreviewFailed =>
      'The artwork preview could not be shown. Try choosing the surface again.';

  @override
  String get arCameraSwitching => 'Switching camera…';

  @override
  String get spatialCaptureDiscardAndRestart => 'Discard and start over';

  @override
  String get spatialCaptureGuideFullUnusable =>
      'Capture reached its limit before covering enough of the artwork. Start over and move around it more.';

  @override
  String get arCaptureFrameFailed => 'Could not capture a frame. Try again.';

  @override
  String get spatialCaptureSaved =>
      'Captured privately on this phone. Process it now or later from Spatial Library.';

  @override
  String get spatialLibraryTitle => 'Spatial Library';

  @override
  String get spatialLibraryOpen => 'Open library';

  @override
  String get spatialLibraryOnPhone =>
      '3D recordings are saved on the phone that made them.';

  @override
  String get spatialLibrarySignIn => 'Sign in to see your recordings.';

  @override
  String get spatialLibraryOtherAccount =>
      'This phone also holds recordings of another account. Sign in with it to see them.';

  @override
  String get spatialLibraryDeleteHeldWarning =>
      'A recording of this is still open. Deleting also throws that recording away.';

  @override
  String get spatialLibraryDeleteWhileSaving =>
      'Nothing was deleted. The recording is still being saved. Try again in a moment.';

  @override
  String get spatialCaptureRecordGoneTitle => 'No longer on this phone';

  @override
  String get spatialCaptureRecordGoneSave =>
      'The record you were adding to is no longer on this phone. You can save what you recorded as a new recording.';

  @override
  String get spatialCaptureRecordGoneRestart =>
      'The pictures of this recording are no longer on this phone. Start again.';

  @override
  String get spatialCaptureSaveAsNew => 'Save as new recording';

  @override
  String get spatialLibraryEmpty =>
      'Your private spatial captures will appear here.';

  @override
  String get spatialLibraryFilterAll => 'All';

  @override
  String get spatialLibraryFilterCaptured => 'Captured';

  @override
  String get spatialLibraryFilterProcessing => 'Processing';

  @override
  String get spatialLibraryFilterReady => 'Ready';

  @override
  String get spatialLibraryFilterPublished => 'Published';

  @override
  String get spatialLibraryStatusCaptured => 'Captured';

  @override
  String get spatialLibraryStatusWaiting => 'Waiting for Node';

  @override
  String get spatialLibraryStatusUploading => 'Uploading';

  @override
  String get spatialLibraryStatusQueued => 'Queued';

  @override
  String get spatialLibraryStatusProcessing => 'Processing';

  @override
  String get spatialLibraryStatusDownloading => 'Downloading';

  @override
  String get spatialLibraryStatusReady => 'Ready';

  @override
  String get spatialLibraryStatusPublished => 'Published';

  @override
  String get spatialLibraryStatusFailed => 'Failed';

  @override
  String get spatialLibraryPrivate => 'Private';

  @override
  String get spatialLibraryPublic => 'Public';

  @override
  String get spatialLibraryRawStorage => 'Raw source';

  @override
  String get spatialLibraryProcessedStorage => 'Processed';

  @override
  String get spatialLibraryTotalStorage => 'Total';

  @override
  String get spatialLibraryNodeConnected => 'Node connected';

  @override
  String get spatialLibraryNodeConnect => 'Connect Node';

  @override
  String get spatialLibraryProcess => 'Process';

  @override
  String get spatialLibraryRetryUpload => 'Retry upload';

  @override
  String get spatialLibraryRetryProcessing => 'Retry processing';

  @override
  String get spatialLibraryView => 'View';

  @override
  String get spatialLibraryPublish => 'Publish';

  @override
  String get spatialLibraryShare => 'Share';

  @override
  String get spatialLibraryDeleteRaw => 'Delete raw capture';

  @override
  String get spatialLibraryDeleteProcessed => 'Delete local processed result';

  @override
  String get spatialLibraryDeleteRecord => 'Delete local record';

  @override
  String get spatialLibraryDeleteRecordWarning =>
      'This removes the local record only. A published public archive will stay published.';

  @override
  String get spatialLibraryProcessorUnavailable =>
      'No processor is available. Your private capture remains safely stored.';

  @override
  String get spatialLibraryOperationFailed =>
      'That action could not be completed. Your private source remains intact.';

  @override
  String get arStatusTracking => 'Tracking';

  @override
  String get arStatusScanning => 'Looking for a code';

  @override
  String get arStatusFindingSurface => 'Finding surface';

  @override
  String get arStatusCapturing => 'Capturing';

  @override
  String get arStatusPaused => 'Paused';

  @override
  String get arStatusError => 'Error';

  @override
  String get arStatusSwitching => 'Switching';

  @override
  String get arBackToMap => 'Back to the map';

  @override
  String get arCameraViewLabel => 'Camera view';

  @override
  String get arChooseWorkAction => 'Choose a work';

  @override
  String get arMoreActions => 'More actions';

  @override
  String get arToggleFlash => 'Flash';

  @override
  String get arOpenArSettings => 'AR settings';

  @override
  String get arCreateMarkerHint => 'Uses the place where you stand now.';

  @override
  String get spatialTargetPickerTitle => 'Choose the artwork';

  @override
  String get spatialTargetPickerSubtitle =>
      'Every spatial capture is filed under one artwork.';

  @override
  String get spatialTargetSearchHint => 'Search artworks';

  @override
  String get spatialTargetNoArtworksTitle => 'No artworks yet';

  @override
  String get spatialTargetNoArtworksBody =>
      'Add an artwork before capturing spatial data for it.';

  @override
  String get spatialTargetNoResultsTitle => 'No matches';

  @override
  String get spatialTargetNoResultsBody => 'No artwork matches that search.';

  @override
  String get spatialTargetMarkerTitle => 'Choose a marker';

  @override
  String get spatialTargetMarkerSubtitle =>
      'Optional. Links this capture to a specific location or AR marker.';

  @override
  String get spatialTargetNoMarker => 'No specific marker';

  @override
  String get spatialTargetChangeArtwork => 'Change artwork';

  @override
  String get spatialMarkerKindLocation => 'Map location';

  @override
  String get spatialMarkerKindConfiguration => 'AR marker';

  @override
  String get spatialLibraryStatusReprocessNeeded => 'Reprocessing required';

  @override
  String get spatialLibraryStatusPublishing => 'Publishing';

  @override
  String get spatialNetworkStateRequested => 'Requested';

  @override
  String get spatialNetworkStateSearching => 'Finding a processor';

  @override
  String get spatialNetworkStateOffered => 'Provider offered';

  @override
  String get spatialNetworkStateAccepted => 'Provider accepted';

  @override
  String get spatialNetworkStateVerifying => 'Verifying';

  @override
  String get spatialNetworkStateExpired => 'Request expired';

  @override
  String get spatialNetworkStateCancelled => 'Request cancelled';

  @override
  String spatialLibraryVersionLabel(int version) {
    return 'v$version';
  }

  @override
  String get spatialLibraryArtworkUnavailable => 'Artwork unavailable';

  @override
  String get spatialLibraryMarkerUnavailable => 'Marker unavailable';

  @override
  String get spatialLibraryLinkedTo => 'Linked to';

  @override
  String get spatialLibraryArtworkLabel => 'Artwork';

  @override
  String get spatialLibraryMarkerLabel => 'Marker';

  @override
  String get spatialLibrarySectionCapture => 'Capture';

  @override
  String get spatialLibrarySectionProcessing => 'Processing';

  @override
  String get spatialLibrarySectionArchive => 'Archive';

  @override
  String get spatialLibraryCoverage => 'Coverage';

  @override
  String spatialLibraryCoveragePercent(int percent) {
    return '$percent% coverage';
  }

  @override
  String spatialLibraryTrackedViews(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracked views',
      one: '1 tracked view',
    );
    return '$_temp0';
  }

  @override
  String get spatialLibraryDepthAvailable => 'Depth available';

  @override
  String get spatialLibraryDepthUnavailable => 'No depth data';

  @override
  String get spatialLibraryRawSource => 'Raw source';

  @override
  String get spatialLibraryRawSourceDeleted => 'Raw source deleted';

  @override
  String get spatialLibraryContinueCapture => 'Continue capture';

  @override
  String get spatialLibraryEditAssociation => 'Edit association';

  @override
  String get spatialLibraryEditMetadata => 'Rename or add a note';

  @override
  String get spatialLibraryProcessScene => 'Process scene';

  @override
  String get spatialLibraryNotProcessed => 'Not processed';

  @override
  String get spatialLibraryViewResult => 'View result';

  @override
  String get spatialLibraryViewPublicArchive => 'View public archive';

  @override
  String get spatialLibraryNewRevision => 'Add spatial update';

  @override
  String get spatialLibraryMoreActions => 'More';

  @override
  String get spatialLibraryCancelRequest => 'Cancel request';

  @override
  String get spatialLibraryChangeProcessor => 'Change processor';

  @override
  String get spatialLibraryVersionsTitle => 'Versions';

  @override
  String get spatialLibraryCurrentPublicVersion => 'Current public version';

  @override
  String get spatialLibraryLocalDraft => 'Local draft';

  @override
  String spatialLibraryRevisionOf(int revision) {
    return 'Revision $revision';
  }

  @override
  String get spatialLibraryStaleResultWarning =>
      'More capture data was added after this result. Process it again to refresh the scene.';

  @override
  String get spatialLibraryStorageTitle => 'Storage';

  @override
  String get spatialLibraryCapturedOnLabel => 'Captured';

  @override
  String get spatialEditMetadataTitle => 'Capture details';

  @override
  String get spatialEditDisplayNameLabel => 'Name';

  @override
  String get spatialEditDisplayNameHint =>
      'For example: North facade, evening capture';

  @override
  String get spatialEditNoteLabel => 'Note';

  @override
  String get spatialEditAssociationTitle => 'Change association';

  @override
  String get spatialEditAssociationProcessedWarning =>
      'This capture already has a processed result. Changing the artwork changes the metadata it would be published with.';

  @override
  String get spatialEditAssociationPublishedWarning =>
      'This capture is published. Changing it starts a new draft revision; the published version stays exactly as it is.';

  @override
  String get spatialEditAssociationConfirm => 'Change association';

  @override
  String get spatialProcessOwnNodeSubtitle => 'Use your paired kubus Node.';

  @override
  String get spatialProcessOwnNodeRemote => 'Connected remotely';

  @override
  String get spatialProcessOwnNodeLocal => 'On your network';

  @override
  String get spatialProcessOwnNodeUnpaired => 'Not connected — tap to pair';

  @override
  String get spatialProcessConnectOwnNode => 'Connect my Node';

  @override
  String get spatialProcessNetworkSubtitle =>
      'Request processing from an available GPU provider.';

  @override
  String get spatialProcessRequestNetwork => 'Request network processing';

  @override
  String get spatialProcessNoProviderNow =>
      'No provider is available right now. The request stays open until one is.';

  @override
  String spatialProviderQueueAhead(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jobs ahead',
      one: '1 job ahead',
      zero: 'No jobs ahead',
    );
    return '$_temp0';
  }

  @override
  String spatialProviderEstimatedDuration(int minutes) {
    return 'About $minutes min';
  }

  @override
  String spatialProviderEstimatedCost(String amount) {
    return 'About $amount KUB8';
  }

  @override
  String get spatialProviderNoEstimate => 'Not offered';

  @override
  String get spatialProviderLabel => 'Provider';

  @override
  String get spatialFailureNodeUnavailable => 'Node unavailable';

  @override
  String get spatialFailureUploadInterrupted => 'Upload interrupted';

  @override
  String get spatialFailureProcessorDeclined =>
      'The processor declined the job';

  @override
  String get spatialFailureProcessingFailed => 'Processing failed';

  @override
  String get spatialFailureResultDownload => 'Result download failed';

  @override
  String get spatialFailureResultVerification => 'Result verification failed';

  @override
  String get spatialFailureRequestExpired =>
      'The request expired before a processor took it';

  @override
  String get spatialFailureGeneric => 'Something went wrong';

  @override
  String get spatialFailureRawIntact => 'Your raw capture is untouched.';

  @override
  String get spatialCaptureSavedTitle => 'Saved to Spatial Library';

  @override
  String get spatialCaptureContinueLater => 'Continue later';

  @override
  String get spatialCaptureTargetRequired =>
      'Choose an artwork before starting a capture.';

  @override
  String spatialCaptureTargetLabel(String title) {
    return 'Capturing for $title';
  }

  @override
  String get spatialCaptureSourceUnavailable =>
      'The raw capture for this record is no longer on this device.';

  @override
  String get spatialCaptureContinueFailed =>
      'That capture could not be reopened.';

  @override
  String get spatialArtworkDraftsTitle => 'Your spatial drafts';

  @override
  String get spatialArtworkDraftsSubtitle =>
      'Private to this device until you publish.';

  @override
  String get spatialArtworkAddUpdate => 'Add spatial update';

  @override
  String get spatialArtworkCaptureCta => 'Capture spatial data';

  @override
  String get spatialViewOnMap => 'View on map';

  @override
  String get spatialCaptureAnotherOpen =>
      'A capture for another artwork is still open. Finish or discard it before starting a new one.';

  @override
  String get collectionCreatorConnectWalletToLoad =>
      'Connect a wallet to load and curate your artwork library in this creator.';

  @override
  String get collectionCreatorLoadingLibrary => 'Loading library…';

  @override
  String get collectionCreatorLoadArtworkLibrary => 'Load artwork library';

  @override
  String get collectionCreatorLibraryStillLoading =>
      'Your artwork library is still loading. You can continue with the collection details and return here later.';

  @override
  String get collectionCreatorLoadBeforeSave =>
      'Load your artwork library to select pieces for this collection.';

  @override
  String get collectionCreatorArtworkSelected => 'Selected';

  @override
  String get collectionCreatorArtworkAdd => 'Add';

  @override
  String get walletHomeNoCollectiblesTitle => 'No digital editions yet';

  @override
  String get artworkCreatorOptionalExtensionsDescription =>
      'Publish the artwork first, then add AR or spatial layers, attendance badges, or digital editions when they support the work.';

  @override
  String get artworkCreatorCreateDigitalEdition => 'Create digital edition';

  @override
  String get artworkCreatorDigitalEditionUnavailable =>
      'Digital edition creation is currently unavailable.';

  @override
  String get artworkCreatorCreateEditionSeries => 'Create edition series';

  @override
  String get artworkEditionSeriesDialogTitle => 'Create edition series';

  @override
  String get artworkEditionSeriesDialogDescription =>
      'Create a digital edition series for this artwork.';

  @override
  String get artworkEditionSeriesNameLabel => 'Edition series name';

  @override
  String get artworkEditionSizeLabel => 'Edition size';

  @override
  String get artworkEditionPriceLabel => 'Edition price (SOL)';

  @override
  String get artworkEditionCreateAction => 'Create digital edition';

  @override
  String get artworkCreatorExtensionsTitle => 'Artwork extensions';

  @override
  String get artworkCreatorDigitalEditionWalletRequired =>
      'Create an optional digital edition after publishing. A wallet is required for this feature.';

  @override
  String get artworkEditionSeriesDescriptionLabel => 'Series description';

  @override
  String get artworkEditionDefaultsToArtworkTitle =>
      'Defaults to the artwork title';

  @override
  String get artworkEditionDefaultsToArtworkDescription =>
      'Defaults to the artwork description';

  @override
  String get artworkEditionPriceKub8Label => 'Edition price (KUB8)';

  @override
  String get artworkEditionCreatorRoyaltyLabel => 'Creator royalty (%)';

  @override
  String get artworkEditionCreatorRoyaltyHelp => 'Applied to secondary sales';

  @override
  String get artworkEditionTypeLabel => 'Digital edition type';

  @override
  String get artworkEditionTypeStandard => 'Standard digital edition';

  @override
  String get artworkEditionTypeAttendanceRecord => 'Attendance record';

  @override
  String get artworkEditionTypeAchievement => 'Badge record';

  @override
  String get artworkEditionTypeLimited => 'Limited digital edition';

  @override
  String get artworkCreatorAttendanceRecordsTitle => 'Attendance badge';

  @override
  String get artworkCreatorAttendanceNoneTitle => 'No attendance badge';

  @override
  String get artworkCreatorAttendanceNoneDescription =>
      'Publish without an attendance badge.';

  @override
  String get artworkCreatorAttendanceExistingTitle =>
      'Use an existing attendance badge';

  @override
  String get artworkCreatorAttendanceExistingDescription =>
      'Add an event ID or badge link from an existing attendance setup.';

  @override
  String get artworkCreatorAttendanceCreateTitle => 'Create with art.kubus';

  @override
  String get artworkCreatorAttendanceCreateDescription =>
      'art.kubus creates an attendance badge link after publication.';

  @override
  String get artworkCreatorAttendanceEventIdLabel => 'Attendance event ID';

  @override
  String get artworkCreatorAttendanceEventIdHint =>
      'Paste an existing event ID.';

  @override
  String get artworkCreatorAttendanceRecordLinkHint =>
      'A link visitors can open to save the attendance badge.';

  @override
  String get artworkCreatorAttendanceRecognitionAmountLabel =>
      'Recognition amount (KUB8)';

  @override
  String get artworkCreatorAttendanceClaimWindowLabel => 'Claim window (days)';

  @override
  String get artworkCreatorAttendanceBadgeTitleLabel =>
      'Attendance badge title';

  @override
  String get artworkCreatorAttendanceBadgeDescriptionLabel =>
      'Attendance badge description';

  @override
  String get artworkCreatorAttendanceBadgeImageLabel =>
      'Attendance badge image';

  @override
  String get artworkCreatorAttendanceUsesArtworkCover =>
      'Uses the artwork cover by default.';

  @override
  String get artworkCreatorCustomImageLabel => 'Custom image';

  @override
  String get artworkCreatorAttendanceUseCoverInstead =>
      'Use artwork cover instead';

  @override
  String get artworkCreatorAttendanceGeneratedAfterPublish =>
      'The attendance badge link is generated when you publish.';

  @override
  String get artworkCreatorEnableAr => 'Enable AR';

  @override
  String get artworkCreatorArAfterPublish =>
      'Generate or upload a marker after publishing.';

  @override
  String get artworkCreatorArUnavailable =>
      'AR is currently unavailable on this platform.';

  @override
  String get artworkCreatorManageAr => 'Create or manage AR';

  @override
  String get artworkCreatorWord => 'Artwork';

  @override
  String creatorStepCount(int step, int total, String name) {
    return '$step of $total · $name';
  }

  @override
  String get walletGalleryConnectTitle => 'Connect your wallet';

  @override
  String get walletGalleryConnectDescription =>
      'Connect a wallet to view your digital editions.';

  @override
  String get walletGalleryConnectAction => 'Connect wallet';

  @override
  String get walletGalleryDigitalEditionFallbackTitle => 'Digital edition';

  @override
  String walletGalleryTokenId(Object tokenId) {
    return 'Token #$tokenId';
  }

  @override
  String walletGalleryTransaction(Object hash) {
    return 'Transaction: $hash';
  }

  @override
  String get walletGalleryTransactionUnavailable => 'Transaction unavailable';

  @override
  String get walletGalleryStatusMinted => 'Issued';

  @override
  String get walletGalleryStatusListed => 'Listed';

  @override
  String get walletGalleryStatusSold => 'Sold';

  @override
  String get walletGalleryStatusTransferred => 'Transferred';

  @override
  String get kubusMyNodesTitle => 'My Nodes';

  @override
  String get kubusNodeOwnedNodesHeading => 'On this account';

  @override
  String get kubusNodeConnectAction => 'Connect a Node';

  @override
  String get kubusNodeRailSubtitle => 'Your hardware, on the network';

  @override
  String get kubusNodeConnectHandoffBody =>
      'Open your Node and it shows a one-time code. Scan it once and this account is paired. You will not need it again.';

  @override
  String get kubusConnectionNearby => 'Connected nearby';

  @override
  String get kubusConnectionRemote => 'Connected remotely';

  @override
  String get kubusComputeAuthorizationRequired =>
      'Compute authorization required. Update this Node’s permissions to use network compute. Your Node stays paired.';

  @override
  String get kubusConnectionIdentityMismatch =>
      'Node identity verification failed. The connection was refused and your saved identity was preserved.';

  @override
  String get kubusNetworkStagingExplanation =>
      'Network processing currently uses your kubus Node to securely stage the encrypted capture.';

  @override
  String get kubusMyNodesDiscoveryFailed =>
      'Could not load your Nodes. Check your connection and sign in, then retry.';

  @override
  String get kubusMyNodesEmpty =>
      'This account has no registered Nodes. Set up a kubus Node to continue.';

  @override
  String get kubusMyNodesAvailable => 'Available to connect remotely';

  @override
  String get kubusMyNodesUnavailable =>
      'Remote connection is unavailable. Start your Node and check that it has current software and signaling permissions.';

  @override
  String get kubusMyNodesAttaching => 'Connecting securely…';

  @override
  String get kubusMyNodesAttachFailed =>
      'Could not connect securely. Your saved pairing has been preserved.';

  @override
  String get kubusMyNodesLocalPairing => 'Pair locally with a QR code';

  @override
  String get walletGalleryStatusBurned => 'Retired';

  @override
  String get artworkCreatorFeeEstimateTitle => 'Estimated network fees';

  @override
  String get artworkCreatorFeeEstimateUnavailable => 'Unavailable';

  @override
  String get artworkCreatorAttendanceImageTooSmall =>
      'The attendance badge image must be at least 256 px on its shortest side.';

  @override
  String get kubusAddNodeTitle => 'Add a Node';

  @override
  String get kubusAddNodeIntro =>
      'Install kubus Node on your computer and enter the code it shows.';

  @override
  String get kubusAddNodeCodeLabel => 'Setup code';

  @override
  String get kubusAddNodeLookup => 'Find Node';

  @override
  String get kubusAddNodeNotFound =>
      'No Node is waiting for that code. Check the code on the setup page, or start setup again.';

  @override
  String get kubusAddNodeReview => 'Authorize this Node?';

  @override
  String get kubusAddNodeFingerprint => 'Node fingerprint';

  @override
  String get kubusAddNodeGrants =>
      'Authorizing issues this Node a credential for archive availability, connection signaling and network compute. Your captures are processed on your node. They leave it only if you choose network processing, as an encrypted copy.';

  @override
  String get kubusAddNodeAuthorize => 'Authorize';

  @override
  String get kubusAddNodeDecline => 'Decline';

  @override
  String get kubusAddNodeAuthorized =>
      'Authorized. Your Node is finishing setup and will appear in My Nodes shortly.';

  @override
  String get kubusAddNodeDeclined => 'Declined. No credential was issued.';

  @override
  String get kubusAddNodeFailed =>
      'Could not complete authorization. Nothing was issued; try again.';

  @override
  String get kubusNodeDidNotLoad => 'This did not load.';

  @override
  String get kubusAddNodeUnknown => 'It is not known whether it worked.';

  @override
  String get kubusAddNodeLookAgain => 'Look again';

  @override
  String get kubusPermissionUpdateTitle => 'Update permissions';

  @override
  String get kubusPermissionUpdateBody =>
      'This Node was set up before the current permissions. Authorize an updated credential to use network compute. Its identity, pairings, captures and archive stay exactly as they are.';

  @override
  String get kubusPermissionUpdateAction => 'Update permissions';

  @override
  String get kubusPermissionUpdateWorking =>
      'Updating this Node\'s permissions…';

  @override
  String get kubusPermissionUpdateDone =>
      'Permissions updated. Your Node is restarting to use them.';

  @override
  String get kubusPermissionUpdateDeclined =>
      'Update declined. This Node keeps its current permissions.';

  @override
  String get kubusPermissionUpdateFailed =>
      'Could not update permissions. This Node kept its existing credential.';

  @override
  String get spatialTransferValidating => 'Checking the upload on your node…';

  @override
  String get spatialTransferRepairing => 'Completing the upload…';

  @override
  String get spatialTransferWaiting => 'Waiting for your node…';

  @override
  String spatialTransferBytes(String done, String total) {
    return '$done / $total';
  }

  @override
  String spatialTransferThroughput(String rate) {
    return '$rate/s';
  }

  @override
  String spatialTransferEta(String duration) {
    return 'About $duration remaining';
  }

  @override
  String spatialTransferFiles(int done, int total) {
    return '$done / $total files';
  }

  @override
  String get spatialTransferRouteLocal => 'Local network';

  @override
  String get spatialTransferRouteRemote => 'Secure internet connection';

  @override
  String get spatialTransferRouteDirect => 'Direct connection';

  @override
  String get spatialTransferRouteRelay => 'Relayed connection';

  @override
  String spatialDurationSeconds(int seconds) {
    return '$seconds sec';
  }

  @override
  String spatialDurationMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String spatialDurationHours(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String get spatialFailureSourceIncomplete =>
      'This capture is missing files on this device';

  @override
  String get spatialFailureSourceUnrepairable =>
      'This capture cannot be processed';

  @override
  String get spatialFailureNodeCaptureIncomplete => 'The upload did not finish';

  @override
  String get spatialFailureNodeValidation =>
      'Your node could not accept this capture';

  @override
  String get spatialUploadIncompleteTitle => 'Capture upload incomplete';

  @override
  String spatialUploadIncompleteBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return 'Your node is missing $_temp0 from this capture.';
  }

  @override
  String spatialUploadAvailableFiles(int available, int expected) {
    return '$available / $expected files available';
  }

  @override
  String get spatialUploadResume => 'Resume upload';

  @override
  String get formShowPassword => 'Show password';

  @override
  String get formHidePassword => 'Hide password';

  @override
  String get formSelectDate => 'Select a date';

  @override
  String get formSelectTime => 'Select a time';

  @override
  String get formNoValueSelected => 'Not set';

  @override
  String get formAddImage => 'Add image';

  @override
  String get formFixHighlightedFields =>
      'Some fields need attention. Check the messages below them.';

  @override
  String get stateNetworkTitle => 'Couldn\'t reach art.kubus';

  @override
  String get stateNetworkDescription =>
      'The request didn\'t finish. Check your connection and try again.';

  @override
  String get stateOfflineTitle => 'You\'re offline';

  @override
  String get stateOfflineDescription =>
      'This needs an internet connection. Reconnect, then try again.';

  @override
  String get stateServerTitle => 'art.kubus is having trouble';

  @override
  String get stateServerDescription =>
      'The service didn\'t respond properly. Nothing is wrong on your side; try again in a moment.';

  @override
  String get stateAuthTitle => 'Sign in to continue';

  @override
  String get stateAuthDescription =>
      'Your session has ended or you haven\'t signed in yet.';

  @override
  String get statePermissionTitle => 'You don\'t have access';

  @override
  String get statePermissionDescription =>
      'This is limited to its owner or to approved roles. Ask the owner if you need access.';

  @override
  String get stateNotFoundTitle => 'Not found';

  @override
  String get stateNotFoundDescription =>
      'It may have been removed or made private.';

  @override
  String get stateValidationTitle => 'Some details need changes';

  @override
  String get stateValidationDescription =>
      'The request wasn\'t accepted as sent. Review the details and try again.';

  @override
  String get stateRateLimitTitle => 'Too many attempts';

  @override
  String get stateRateLimitDescription => 'Wait a minute before trying again.';

  @override
  String get stateWalletTitle => 'Wallet not ready';

  @override
  String get stateWalletDescription =>
      'Reconnect your wallet or unlock it, then try again.';

  @override
  String get stateUnsupportedTitle => 'Not available here';

  @override
  String get stateUnsupportedDescription =>
      'This feature isn\'t supported on this device or in this version.';

  @override
  String get stateUnknownTitle => 'Something went wrong';

  @override
  String get stateUnknownDescription =>
      'We couldn\'t complete this. Try again.';

  @override
  String get errorBuildPartFailed =>
      'This part didn\'t load. Go back and try again.';

  @override
  String get stateLoadingMore => 'Loading more';

  @override
  String get peopleRoleArtist => 'Artist';

  @override
  String get peopleRoleInstitution => 'Institution';

  @override
  String profilePeopleNotPublic(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count profiles are not public.',
      one: '$count profile is not public.',
    );
    return '$_temp0';
  }

  @override
  String get peopleVerifiedLabel => 'Verified';

  @override
  String peopleFollowToggleSemantic(String name) {
    return 'Follow $name';
  }

  @override
  String get collabInboxIntro =>
      'Accept an invitation to help manage an event, exhibition, artwork or collection.';

  @override
  String get collabInviteNotion => 'Invitation';

  @override
  String get collabEntityEvent => 'Event';

  @override
  String get collabEntityExhibition => 'Exhibition';

  @override
  String get collabEntityArtwork => 'Artwork';

  @override
  String get collabEntityCollection => 'Collection';

  @override
  String get collabEntityItem => 'Item';

  @override
  String collabInviteFrom(String name) {
    return 'From $name';
  }

  @override
  String collabInviteRole(String role) {
    return 'Your role: $role';
  }

  @override
  String collabInviteReceived(String date) {
    return 'Received $date';
  }

  @override
  String collabInviteExpires(String date) {
    return 'Expires $date';
  }

  @override
  String get collabUnknownSender => 'Someone';

  @override
  String get collabAccept => 'Accept';

  @override
  String get collabDecline => 'Decline';

  @override
  String get collabAcceptedToast =>
      'Invitation accepted. You can now help manage it.';

  @override
  String get collabDeclinedToast => 'Invitation declined.';

  @override
  String get collabAcceptFailedToast =>
      'Couldn\'t accept the invitation. Try again.';

  @override
  String get collabDeclineFailedToast =>
      'Couldn\'t decline the invitation. Try again.';

  @override
  String get collabCannotOpenItemToast =>
      'This invitation doesn\'t point to an item that can be opened here.';

  @override
  String get collabEmptyTitle =>
      'No invitations right now. When somebody wants to work with you, it will stand here.';

  @override
  String get collabEmptyAction => 'Open Community';

  @override
  String collabInviteSemantic(String entity, String role, String name) {
    return 'Invitation to $entity as $role, from $name';
  }

  @override
  String get studioNotionPractice => 'Practice';

  @override
  String get institutionNotionProgramme => 'Programme';

  @override
  String venueProgrammeExhibitionsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count exhibitions',
      one: '1 exhibition',
    );
    return '$_temp0';
  }

  @override
  String venueProgrammeEventsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count events',
      one: '1 event',
    );
    return '$_temp0';
  }

  @override
  String venueProgrammeOnNow(String summary) {
    return 'On now: $summary';
  }

  @override
  String get dashboardNotionNumbers => 'Numbers';

  @override
  String get dashboardNotionInfrastructure => 'Infrastructure';

  @override
  String get dashboardNumbersCaption =>
      'Counts from art.kubus activity on your public profile.';

  @override
  String get institutionStatProgrammeViews => 'Programme page views';

  @override
  String get walletNetworkLabel => 'Network';

  @override
  String get walletAddressHeading => 'Address';

  @override
  String walletAddressSemantic(String address) {
    return 'Wallet address $address';
  }

  @override
  String get walletCopyAddressTooltip => 'Copy address';

  @override
  String get walletReadOnlyStatus => 'Read-only session';

  @override
  String get walletKub8BalanceLabel => 'KUB8 balance';

  @override
  String get walletSolBalanceLabel => 'SOL balance';

  @override
  String walletBalanceAmountSemantic(String label, String amount, String unit) {
    return '$label: $amount $unit';
  }

  @override
  String get walletActionsTitle => 'Actions';

  @override
  String get walletTechnicalTitle => 'Technical';

  @override
  String marketplaceListingValueSemantic(
      String source, String amount, String currency, String state) {
    return '$source: $amount $currency. $state';
  }

  @override
  String promotionBuilderSwitchNetwork(String cluster) {
    return 'Switch your wallet to the $cluster network required by this quote, then try again.';
  }

  @override
  String get promotionStatusPendingReview => 'Pending review';

  @override
  String get promotionStatusApproved => 'Approved';

  @override
  String get promotionStatusActive => 'Active';

  @override
  String get daoProposalStatusDraft => 'Draft';

  @override
  String get daoProposalStatusActive => 'Active';

  @override
  String get daoProposalStatusVoting => 'Voting open';

  @override
  String get daoProposalStatusPassed => 'Passed';

  @override
  String get daoProposalStatusFailed => 'Not passed';

  @override
  String get daoProposalStatusExecuted => 'Executed';

  @override
  String daoVotingEndsLabel(String date) {
    return 'Voting ends $date';
  }

  @override
  String daoVotingEndedLabel(String date) {
    return 'Voting ended $date';
  }

  @override
  String daoQuorumRequirementLabel(String percent) {
    return 'Quorum required: $percent% of voting power';
  }

  @override
  String get daoResultsNotion => 'Results';

  @override
  String get daoNotEligibleTitle => 'No voting power in this wallet';

  @override
  String get daoNotEligibleBody =>
      'Votes are weighted by the KUB8 in your wallet at the moment you vote. A wallet with no KUB8 cannot vote.';

  @override
  String get daoTreasuryOnChainLabel => 'On-chain treasury balance';

  @override
  String get daoTreasuryLedgerLabel => 'Recorded treasury movements';

  @override
  String get artworkEditArtistLabel => 'Artist / author';

  @override
  String get artworkEditArtistHelper =>
      'Who made the artwork: a person, group or collective. This is not the uploader or the photographer. Leave blank if unknown.';

  @override
  String get artworkEditArtistLockedHelper =>
      'Locked while “I am the creator” is on. Turn it off to type a name.';

  @override
  String get artworkEditScaleInvalid =>
      'Enter the scale as a number, for example 1 or 0.5.';

  @override
  String get artworkEditNoChanges => 'Nothing changed.';

  @override
  String get artworkEditSaveFailed =>
      'Your changes were not saved. Your text and files are still here. Try again.';

  @override
  String get artworkDraftArtistHelper =>
      'Leave blank if the author is unknown.';

  @override
  String get communitySearchTypeCollections => 'Collections';

  @override
  String searchCollectionArtworkCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count artworks',
      one: '1 artwork',
    );
    return '$_temp0';
  }

  @override
  String communityComposerRateLimitedSeconds(int seconds) {
    return 'Posting is temporarily limited. Try again in $seconds seconds. Your draft is kept.';
  }

  @override
  String get communityComposerRateLimitedGeneric =>
      'Posting is temporarily limited. Wait before trying again. Your draft is kept.';

  @override
  String get communityComposerDiscardDraft => 'Discard this draft?';

  @override
  String get communityComposerAlreadyCommitted =>
      'Your post may already be published. Your draft is kept. Check your feed before clearing it or starting a new post.';

  @override
  String get communityComposerCheckFeed => 'Check feed';

  @override
  String get supportCenterSectionFaq => 'Questions';

  @override
  String get supportCenterSectionContact => 'Write to us';

  @override
  String get supportCenterSectionBug => 'Report a problem';

  @override
  String get supportCenterSectionRequests => 'Your requests';

  @override
  String get supportFaqQuestion1 => 'What is art.kubus?';

  @override
  String get supportFaqAnswer1 =>
      'An open art map for exploring artworks, exhibitions and cultural spaces.';

  @override
  String get supportFaqQuestion2 => 'Can I browse without signing in?';

  @override
  String get supportFaqAnswer2 =>
      'Yes. Public discovery works without an account. Content-changing actions require sign-in.';

  @override
  String get supportFaqQuestion3 => 'Do I need a wallet?';

  @override
  String get supportFaqAnswer3 =>
      'No wallet is needed to browse the public art map.';

  @override
  String get supportFaqQuestion4 => 'How do I report an issue?';

  @override
  String get supportFaqAnswer4 =>
      'Choose Report a problem and describe the steps to reproduce it. You can follow the report under Your requests.';

  @override
  String get supportFaqQuestion5 => 'Where are support replies?';

  @override
  String get supportFaqAnswer5 =>
      'Open Your requests and select a request to read replies and respond.';

  @override
  String get supportFaqQuestion6 =>
      'I hold rights in something shown here. How do I ask for its removal?';

  @override
  String get supportFaqAnswer6 =>
      'Write to support@kubus.site, or use the report control on a post or profile and choose Copyright or other rights. Say what the work is, what right you hold and where it appears. It costs nothing and needs no legal action. The Terms of service describe what happens next.';

  @override
  String get supportFormSubjectLabel => 'Subject';

  @override
  String get supportFormMessageLabel => 'Message';

  @override
  String get supportFormSubmitContact => 'Send request';

  @override
  String get supportFormSubmitBug => 'Send bug report';

  @override
  String get supportFormSending => 'Sending…';

  @override
  String get supportFormRequiredError => 'This field is required.';

  @override
  String get supportFormSubjectTooLong => 'Use 255 characters or fewer.';

  @override
  String get supportFormMessageTooLong => 'Use 5000 characters or fewer.';

  @override
  String get supportFormReportTooLong =>
      'The report is too long. Shorten it to 5000 characters.';

  @override
  String get supportBugWhatHappenedLabel => 'What happened?';

  @override
  String get supportBugStepsLabel => 'Steps to reproduce';

  @override
  String get supportBugExpectedLabel => 'Expected behaviour';

  @override
  String get supportBugActualLabel => 'Actual behaviour';

  @override
  String get supportBugPlatformLabel => 'Include device platform';

  @override
  String supportBugPlatformHint(String platform) {
    return 'Optional. Adds this line to your report: Platform (consented): $platform';
  }

  @override
  String get supportRequestSentToast => 'Request sent to support.';

  @override
  String get supportBugSentToast => 'Bug report sent. Thank you.';

  @override
  String get supportRequestsEmpty => 'No requests yet.';

  @override
  String get supportRequestsRefresh => 'Refresh';

  @override
  String supportRequestUpdatedOn(Object date) {
    return 'Updated $date';
  }

  @override
  String supportRequestOpenedOn(Object date) {
    return 'Opened $date';
  }

  @override
  String get supportRequestKindSupport => 'Support request';

  @override
  String get supportRequestKindBug => 'Bug report';

  @override
  String get supportStatusOpen => 'Open';

  @override
  String get supportStatusPending => 'Waiting for your reply';

  @override
  String get supportStatusResolved => 'Resolved';

  @override
  String get supportStatusClosed => 'Closed';

  @override
  String get supportSenderYou => 'You';

  @override
  String get supportSenderSupport => 'Support team';

  @override
  String get supportReplyLabel => 'Reply';

  @override
  String get supportReplySend => 'Send reply';

  @override
  String get supportClosedTitle => 'This request is closed';

  @override
  String get supportClosedHint =>
      'Closed requests are read-only. If you still need help, send a new request.';

  @override
  String get supportClosedNewRequest => 'Write a new one';

  @override
  String get supportErrorLoadRequests =>
      'Your requests could not be loaded. Check your connection and try again.';

  @override
  String get supportErrorLoadRequest =>
      'This request could not be opened. Check your connection and try again.';

  @override
  String get supportErrorNotFound =>
      'This request could not be found. It may have been removed.';

  @override
  String get supportErrorInvalid =>
      'Check the highlighted fields and try again.';

  @override
  String get supportErrorNotSent =>
      'This could not be sent as written. Change it and try again.';

  @override
  String get supportErrorRateLimited =>
      'Too many requests. Try again in about an hour.';

  @override
  String get supportErrorClosedReply =>
      'This request is closed, so it cannot take a reply.';

  @override
  String get supportReplySentNotRefreshed =>
      'Your reply was sent, but the conversation could not be refreshed.';

  @override
  String get supportErrorGeneric =>
      'Something went wrong. Check your connection and try again.';

  @override
  String get supportRetry => 'Try again';

  @override
  String get supportUnavailable =>
      'Support requests are not available right now. Questions are still open.';

  @override
  String get supportSignInTitle => 'Sign in to contact support';

  @override
  String get supportSignInBody =>
      'Support requests are linked to your account. You can read Questions without signing in.';

  @override
  String get supportSignInAction => 'Sign in';

  @override
  String get supportSignInActionLabel => 'send a support request';

  @override
  String get supportSignInRequired =>
      'Sign in to send requests and see your history.';

  @override
  String get supportErrorAccountIdentity =>
      'Your session cannot be used for support requests. Sign out, sign in again, then retry.';

  @override
  String get communityPostDeleteSessionExpired =>
      'Your session has expired. Sign in again to delete this post.';

  @override
  String get communityPostDeleteNotAllowed =>
      'You can only delete your own posts.';

  @override
  String get communityPostDeleteConflict =>
      'This post can\'t be deleted right now. Refresh the feed and try again.';

  @override
  String get communityPostDeleteNetwork =>
      'Couldn\'t reach art.kubus. Check your connection and try again.';

  @override
  String get communityArtDiscoveryTitle => 'Discover art';

  @override
  String get communityArtDiscoverySubtitleMap =>
      'Around the area you were viewing on the map';

  @override
  String get communityArtDiscoverySubtitleDevice => 'Around your location';

  @override
  String get communityArtDiscoverySubtitleSaved =>
      'Around the last area you used';

  @override
  String get communityArtDiscoverySubtitlePublic =>
      'Art and conversations from across the platform';

  @override
  String communityArtDiscoveryWithin(Object distance) {
    return 'Within $distance';
  }

  @override
  String get communityArtDiscoveryUseMyLocation => 'Use my location';

  @override
  String get communityArtDiscoveryReasonForYou => 'For you';

  @override
  String get communityArtDiscoveryReasonNearby => 'Nearby';

  @override
  String get communityArtDiscoveryReasonFollowed => 'From an artist you follow';

  @override
  String get communityArtDiscoveryReasonNewArtwork => 'New artwork';

  @override
  String get communityArtDiscoveryReasonDiscussion => 'Community discussion';

  @override
  String get communityArtDiscoveryReasonReview => 'Recent review';

  @override
  String get communityArtDiscoveryReasonExhibition => 'Exhibition';

  @override
  String get communityArtDiscoveryEmptyTitle => 'Nothing here yet';

  @override
  String get communityArtDiscoveryEmptyBody =>
      'No public art, reviews or exhibitions could be found right now. Try again in a moment, or explore the map.';

  @override
  String get communityArtDiscoveryErrorTitle => 'Couldn\'t load discovery';

  @override
  String get communityArtDiscoveryErrorBody =>
      'Check your connection and try again.';

  @override
  String get communityArtDiscoveryLoadMore => 'Show more';

  @override
  String get contributionHeadline =>
      'Art is everywhere. Help put it on the map.';

  @override
  String get contributionBody =>
      'Discover local art, document what you find, and connect with the people behind it.';

  @override
  String get contributionJoin => 'Join art.kubus';

  @override
  String get contributionDocument => 'Document public art';

  @override
  String get contributionArtwork => 'Add artwork';

  @override
  String get contributionExhibition => 'Add exhibition or event';

  @override
  String get contributionApplication => 'View application status';

  @override
  String get arMarkerManagerTitle => 'AR marker';

  @override
  String get arMarkerManagerSubtitle =>
      'Set up a printable marker so people can scan and unlock the AR experience.';

  @override
  String get arMarkerManagerOnlyPngToast => 'Only PNG markers are supported.';

  @override
  String get arMarkerManagerSquareRequiredToast =>
      'Marker must be square (width == height).';

  @override
  String arMarkerManagerTooSmallToast(int minPx) {
    return 'Marker is too small. Minimum is $minPx×${minPx}px.';
  }

  @override
  String arMarkerManagerTooLargeToast(int maxPx) {
    return 'Marker is too large. Maximum is $maxPx×${maxPx}px.';
  }

  @override
  String get arMarkerManagerModeTitle => 'Marker mode';

  @override
  String get arMarkerManagerAutoGenerateTitle => 'Auto-generate';

  @override
  String get arMarkerManagerAutoGenerateSubtitle =>
      'kubus generates a marker for this artwork.';

  @override
  String get arMarkerManagerUploadOwnTitle => 'Upload my own';

  @override
  String arMarkerManagerUploadOwnSubtitle(int minPx, int maxPx) {
    return 'Upload a square PNG marker ($minPx–${maxPx}px).';
  }

  @override
  String get arMarkerManagerSizeLabel => 'Marker size (px)';

  @override
  String get arMarkerManagerGenerateButton => 'Generate';

  @override
  String get arMarkerManagerRegenerateButton => 'Regenerate';

  @override
  String get arMarkerManagerRequirementsTitle => 'Upload requirements';

  @override
  String arMarkerManagerRequirementsBody(int minPx, int maxPx) {
    return 'PNG only • Square • $minPx–${maxPx}px • High contrast • Leave a safe border for printing.';
  }

  @override
  String get arMarkerManagerSelectPngButton => 'Select PNG';

  @override
  String get arMarkerManagerChangeFileButton => 'Change file';

  @override
  String get arMarkerManagerUploadButton => 'Upload marker';

  @override
  String get arMarkerManagerPreviewTitle => 'Preview';

  @override
  String get arMarkerManagerDownloadButton => 'Download marker';

  @override
  String get arMarkerManagerSavedToast => 'AR setup saved.';

  @override
  String get arMarkerManagerSaveFailedToast =>
      'The AR setup was not saved. Your selection is still here. Try again.';

  @override
  String get promotionCheckoutOpenAppButton => 'Open app';

  @override
  String get arCreateArtworkLocationMarkerTitle =>
      'Create artwork location marker';

  @override
  String get mnemonicRevealCopyUnavailableToast =>
      'Unable to copy the recovery phrase on this device.';

  @override
  String get promotionCheckoutReturnAppBarTitle => 'Promotion Checkout';

  @override
  String get promotionCheckoutReturnDefaultTitle => 'Promotion checkout';

  @override
  String get promotionCheckoutReturnSuccessTitle =>
      'Promotion payment received';

  @override
  String get promotionCheckoutReturnSuccessBody =>
      'Your payment was received. The promotion request is now waiting for admin review.';

  @override
  String get promotionCheckoutReturnCancelledTitle =>
      'Promotion checkout cancelled';

  @override
  String get promotionCheckoutReturnCancelledBody =>
      'No payment was captured. You can return to the app and submit the promotion again when ready.';

  @override
  String get promotionCheckoutReturnDefaultBody =>
      'Return to the app to review the current status of your promotion request.';

  @override
  String promotionCheckoutReturnSessionLabel(String sessionId) {
    return 'Stripe session: $sessionId';
  }

  @override
  String get artistPortfolioSectionPublicArt => 'Public art you added';

  @override
  String get artistPortfolioSectionCollections => 'Collections and exhibitions';

  @override
  String get artistPortfolioAuthoredUnsupported =>
      'Authored artworks cannot be listed separately on this server yet.';

  @override
  String get artistPortfolioPublicArtUnsupported =>
      'Added public art from artworks cannot be listed separately on this server yet. Your map contributions are still shown.';

  @override
  String get artistPortfolioLoadMore => 'Load more';

  @override
  String get artistPortfolioPublicArtEmptyDescription =>
      'Documented on the map. It stays credited to its artist.';

  @override
  String get artistPortfolioCollectionsEmptyDescription =>
      'Collections and exhibitions you create appear here.';

  @override
  String artistPortfolioCardActionsLabel(String title) {
    return 'Actions for $title';
  }

  @override
  String get institutionDetailKindMuseum => 'Museum';

  @override
  String get institutionDetailKindGallery => 'Gallery';

  @override
  String get institutionDetailKindArtsCentre => 'Arts centre';

  @override
  String get institutionDetailKindExhibitionSpace => 'Exhibition space';

  @override
  String get institutionDetailKindCulturalCentre => 'Cultural centre';

  @override
  String get institutionDetailKindOther => 'Other venue';

  @override
  String get institutionDetailVerifiedChip => 'Verified';

  @override
  String institutionDetailCoverSemanticLabel(Object name) {
    return 'Cover image of $name';
  }

  @override
  String institutionDetailLogoSemanticLabel(Object name) {
    return 'Logo of $name';
  }

  @override
  String get institutionDetailCreditsTitle => 'Image credits';

  @override
  String get institutionDetailPhotoCreditsAction => 'Photo credits';

  @override
  String get institutionDetailCoverPhotoLabel => 'Cover photo';

  @override
  String get institutionDetailLogoLabel => 'Logo';

  @override
  String institutionDetailCoverPhotoCredit(Object author) {
    return 'Cover photo: $author';
  }

  @override
  String institutionDetailLogoCredit(Object author) {
    return 'Logo: $author';
  }

  @override
  String institutionDetailDepictedArchitecture(Object author) {
    return 'Architecture: $author';
  }

  @override
  String institutionDetailDepictedArtwork(Object author) {
    return 'Artwork: $author';
  }

  @override
  String get institutionDetailLicenceFallback => 'Licence';

  @override
  String get institutionDetailPublicDomain => 'Public domain';

  @override
  String get institutionDetailSourceLink => 'Source';

  @override
  String institutionDetailLicenceLinkSemantics(Object licence) {
    return 'Photo licence $licence, opens in browser';
  }

  @override
  String get institutionDetailSourceLinkSemantics =>
      'Photo source, opens in browser';

  @override
  String get institutionDetailDataSourcesTitle => 'Data sources';

  @override
  String get institutionDetailDataSourceOsm =>
      'Data © OpenStreetMap contributors (ODbL)';

  @override
  String get institutionDetailDataSourceLicenceLink => 'ODbL 1.0 licence';

  @override
  String get institutionDetailDataSourceCopyrightLink =>
      'OpenStreetMap copyright';

  @override
  String get institutionDetailDataSourceObjectLink => 'OpenStreetMap object';

  @override
  String get institutionDetailDataSourceExportLink =>
      'Download OpenStreetMap-derived data (ODbL)';

  @override
  String institutionDetailDataSourceLinkSemantics(Object label) {
    return '$label, opens in browser';
  }

  @override
  String get institutionDetailVisitTitle => 'Visit';

  @override
  String get institutionDetailOpeningHours => 'Opening hours';

  @override
  String get institutionDetailAdmission => 'Admission';

  @override
  String get institutionDetailAdmissionFree => 'Free';

  @override
  String get institutionDetailAdmissionPaid => 'Paid';

  @override
  String get institutionDetailAdmissionMixed => 'Free and paid';

  @override
  String get institutionDetailAccessibility => 'Accessibility';

  @override
  String get institutionDetailBookingLink => 'Book a visit';

  @override
  String get institutionDetailVisitorSourceLink =>
      'Official visitor information';

  @override
  String get institutionDetailStatArtworkViews => 'Artwork views';

  @override
  String get institutionDetailStatVisitors => 'Visitors';

  @override
  String get institutionDetailFallbackTitle => 'Institution';

  @override
  String get institutionDetailNotFoundTitle => 'Institution not found';

  @override
  String get institutionDetailNotFoundDescription =>
      'We could not find this institution.';

  @override
  String get institutionDetailLoadErrorTitle => 'Unable to load institution';

  @override
  String get institutionDetailLoadErrorDescription =>
      'We could not load this institution right now.';

  @override
  String get institutionImportedNoticeTitle => 'Not an official profile';

  @override
  String get institutionImportedNoticeMessage =>
      'This profile was compiled from public sources on the internet (OpenStreetMap, Wikidata) and is not official. It has not been verified by the institution.';

  @override
  String get institutionClaimButton => 'Claim this profile';

  @override
  String get institutionClaimButtonSemantics =>
      'Claim this institution profile';

  @override
  String get institutionClaimAuthAction => 'claim this profile';

  @override
  String get institutionClaimPendingTitle => 'Claim request under review';

  @override
  String get institutionClaimPendingMessage =>
      'You asked to claim this profile. An administrator is reviewing your request.';

  @override
  String institutionClaimSheetTitle(String name) {
    return 'Claim $name';
  }

  @override
  String get institutionClaimSheetIntro =>
      'Tell us how you are connected to this institution. An administrator reviews every request before anything changes on the profile.';

  @override
  String get institutionClaimTitleLabel =>
      'Your role at the institution (optional)';

  @override
  String get institutionClaimMessageLabel => 'Message to the reviewer *';

  @override
  String institutionClaimMessageMinError(int min) {
    return 'Please write at least $min characters.';
  }

  @override
  String get institutionClaimEvidenceLabel =>
      'Link that shows your connection (optional)';

  @override
  String get institutionClaimEvidenceInvalid =>
      'Enter a full web address starting with https://';

  @override
  String get institutionClaimSubmit => 'Send request';

  @override
  String get institutionClaimSubmittedToast =>
      'Claim request sent. An administrator will review it.';

  @override
  String get institutionClaimAlreadyOpenToast =>
      'You already have an open claim request for this profile.';

  @override
  String get institutionClaimUnavailableToast =>
      'Claim requests are not open yet. Please try again later.';

  @override
  String get institutionClaimFailedToast =>
      'Could not send the request. Please try again.';

  @override
  String get institutionClaimClosedTitle => 'Claiming is not open yet';

  @override
  String get institutionClaimClosedMessage =>
      'Requests to claim imported profiles are not open yet. Check back soon.';

  @override
  String get institutionDetailAccountProfileAction => 'Open account profile';

  @override
  String get venueFollowAccount => 'Follow account';

  @override
  String get venueUnfollowAccount => 'Unfollow account';

  @override
  String get settingsExportDownloadButton => 'Download';

  @override
  String get settingsExportPreparing => 'Preparing your data…';

  @override
  String get settingsExportReady => 'Your data file is ready.';

  @override
  String get settingsExportSignInRequired => 'Sign in to download your data.';

  @override
  String get settingsExportTooManyRequests =>
      'Too many requests. Please try again later.';

  @override
  String get settingsExportFailed =>
      'Your data could not be prepared. Try again or contact support@kubus.site.';

  @override
  String get settingsExportTooLarge =>
      'Your data is too large to prepare here. Write to support@kubus.site and we will send it to you.';

  @override
  String get messagesAttachmentUnavailable => 'Attachment is unavailable.';

  @override
  String get accountClosureStatusTitle => 'Account closure status';

  @override
  String get accountClosureReceived => 'Request received';

  @override
  String get accountClosureProcessing => 'Processing';

  @override
  String get accountClosureReviewRequired => 'Review required';

  @override
  String get accountClosureCompletedManaged =>
      'Completed within managed systems';

  @override
  String get accountClosureLimitations =>
      'Closure covers systems we manage. Some records may need lawful retention or review. Independently held copies and previously distributed public content may remain.';

  @override
  String get accountClosureLawfulRetention =>
      'Some records are retained under a documented lawful basis and retention review.';

  @override
  String get accountClosureStatusUnavailable =>
      'Status could not be confirmed. Try again later or check the receipt. This does not confirm completion.';

  @override
  String get accountClosureCopyReceipt => 'Copy your receipt';

  @override
  String get accountClosureReceiptPrivacy =>
      'Keep this receipt privately. Anyone holding it can view the closure status. In a browser, save a copy before closing or reloading the page; the browser keeps it only in memory.';

  @override
  String get accountClosureRefresh => 'Check status';

  @override
  String get accountClosurePasteReceipt => 'Have a receipt? Paste it here';

  @override
  String get accountClosureContinue => 'Continue to welcome';

  @override
  String get accountClosureRemoveReceipt =>
      'Remove this receipt from this device';

  @override
  String get accountClosureRemoveReceiptHint =>
      'While this receipt is stored here, signing in to its account is blocked. Removing it lifts that block, and this device can no longer check the closure status.';

  @override
  String get reportContentTitle => 'Report content';

  @override
  String get reportContentCategoryLabel => 'What is the problem?';

  @override
  String get reportCategoryIllegalContent => 'Illegal content';

  @override
  String get reportCategoryCopyright => 'Copyright or other rights';

  @override
  String get reportCategoryPrivacy => 'Privacy';

  @override
  String get reportCategoryHarassment => 'Harassment';

  @override
  String get reportCategorySpam => 'Spam';

  @override
  String get reportCategoryImpersonation => 'Impersonation';

  @override
  String get reportCategorySafety => 'Safety concern';

  @override
  String get reportCategoryOther => 'Other';

  @override
  String get reportContentDetailsLabel => 'Details';

  @override
  String get reportContentDetailsRequired =>
      'Explain what is wrong and where. This is required for this kind of report.';

  @override
  String get reportContentGoodFaith =>
      'I state in good faith that the information in this report is accurate and complete.';

  @override
  String get reportContentContactLabel => 'Contact email (optional)';

  @override
  String get reportContentContactInvalid => 'Enter a valid email address.';

  @override
  String get reportContentRightsNote =>
      'A person on our team reads this report. If it looks well founded we may hide the content while we review it, and we tell you what we decided. It costs nothing and needs no legal action. You can also write to support@kubus.site.';

  @override
  String get reportContentAccountNote =>
      'Your report is linked to your account so that we can tell you what was decided.';

  @override
  String get reportContentSubmit => 'Send report';

  @override
  String get moderationScreenTitle => 'Reports and decisions';

  @override
  String get moderationEntrySubtitle =>
      'Reports you filed and decisions about your content';

  @override
  String get moderationReportsHeading => 'Reports you filed';

  @override
  String get moderationDecisionsHeading => 'Decisions about your content';

  @override
  String get moderationNoReports => 'You have not filed any reports.';

  @override
  String get moderationNoDecisions => 'No decision affects your content.';

  @override
  String get moderationStatusOpen => 'Received';

  @override
  String get moderationStatusTriaged => 'Being reviewed';

  @override
  String get moderationStatusResolved => 'Decided';

  @override
  String get moderationStatusClosed => 'Closed';

  @override
  String get moderationOutcomeNoAction => 'No action taken';

  @override
  String get moderationOutcomeContentRemoved => 'Content removed';

  @override
  String get moderationOutcomeContentRestricted => 'Content restricted';

  @override
  String get moderationOutcomeAccountAction => 'Action on an account';

  @override
  String get moderationOutcomeReferred => 'Referred';

  @override
  String get moderationOutcomeOther => 'Other decision';

  @override
  String get moderationReasonsLabel => 'Reasons';

  @override
  String get moderationRequestReconsideration => 'Ask for a second look';

  @override
  String get moderationReconsiderationRequested => 'Second look requested';

  @override
  String get moderationAppeal => 'Appeal this decision';

  @override
  String get moderationAppealSent => 'Appeal sent';

  @override
  String get moderationAppealUpheld => 'Appeal result: decision upheld';

  @override
  String get moderationAppealReversed => 'Appeal result: decision reversed';

  @override
  String get moderationNoteHint => 'Tell us why';

  @override
  String get moderationNoteRequired => 'Explain your appeal.';

  @override
  String get moderationActionSent => 'Sent.';

  @override
  String get moderationActionAlreadySent => 'This was already sent.';

  @override
  String get moderationActionUnavailable =>
      'This decision is no longer available.';

  @override
  String get moderationSignInRequired =>
      'Sign in to see your reports and decisions.';

  @override
  String get moderationLoadFailed => 'Could not load your reports. Try again.';

  @override
  String get moderationContentRestricted =>
      'This content is not shown publicly.';

  @override
  String get moderationContentRestored => 'This content was restored.';

  @override
  String get moderationRestorationUnderReview =>
      'The content has not been restored yet; restoring it is under review.';

  @override
  String get verificationArtistCardTitle => 'Artist verification';

  @override
  String get verificationArtistCardSubtitle =>
      'Editors review every artist before they can publish original work. You do not need a wallet to apply.';

  @override
  String get storeArtistReview =>
      'Editors review every artist before they can publish original work.';

  @override
  String get storeArtistApply =>
      'Send your portfolio, medium and a short statement.';

  @override
  String get storeStudioGallery =>
      'Upload, organise and describe your artworks.';

  @override
  String get verificationStatusNotApplied => 'NOT APPLIED';

  @override
  String get verificationStatusPending => 'PENDING REVIEW';

  @override
  String get verificationStatusApproved => 'VERIFIED';

  @override
  String get verificationStatusRejected => 'NOT APPROVED';

  @override
  String get verificationStatusRevoked => 'WITHDRAWN';

  @override
  String get verificationArtistDetailNotApplied =>
      'Send your portfolio, medium and a short statement. A wallet is not needed.';

  @override
  String get verificationArtistDetailPending =>
      'Your application is waiting for a review. We will let you know when it is decided.';

  @override
  String get verificationArtistDetailApproved =>
      'You are a verified artist. The studio is ready.';

  @override
  String get verificationArtistDetailRejected =>
      'This application was not approved. You can send a new one.';

  @override
  String get verificationArtistDetailRevoked =>
      'Artist verification was withdrawn. You can apply again.';

  @override
  String get verificationArtistCtaApply => 'Apply as an artist';

  @override
  String get verificationArtistCtaPending => 'Verification pending';

  @override
  String get verificationArtistCtaApproved => 'Verified artist';

  @override
  String get verificationArtistCtaReapply => 'Apply again';

  @override
  String get verificationCtaRetry => 'Try again';

  @override
  String get verificationUnavailable =>
      'Verification status is unavailable right now. Try again later.';

  @override
  String get verificationArtistFormTitle => 'Apply as an artist';

  @override
  String get verificationArtistFormSubtitle =>
      'Share a snapshot of your practice. Editors review every application.';

  @override
  String get verificationArtistSubmitted => 'Application submitted for review.';

  @override
  String get verificationSubmitFailed => 'Submission failed. Please try again.';

  @override
  String get verificationInstitutionCardTitle => 'Institution access';

  @override
  String get verificationInstitutionCardSubtitle =>
      'Editors review institutions before they can manage a presence on art.kubus. You do not need a wallet.';

  @override
  String get verificationInstitutionClaimTitle => 'Claim an existing profile';

  @override
  String get verificationInstitutionClaimBody =>
      'Find your institution, then send evidence. An editor reviews it before you get access.';

  @override
  String get verificationInstitutionRequestTitle =>
      'Request a new institutional presence';

  @override
  String get verificationInstitutionRequestBody =>
      'Cannot find your institution? Tell us about it. Nothing is published until an editor approves.';

  @override
  String get verificationInstitutionSearchHint => 'Search institutions by name';

  @override
  String get verificationInstitutionSearchEmpty =>
      'No listing found. You can request a new presence.';

  @override
  String get verificationInstitutionClaimAction => 'Claim this profile';

  @override
  String get verificationInstitutionActingFor => 'Acting for';

  @override
  String get verificationInstitutionRoleOwner => 'Owner';

  @override
  String get verificationInstitutionRoleAdmin => 'Admin';

  @override
  String get verificationInstitutionRoleEditor => 'Editor';

  @override
  String get verificationInstitutionRoleViewer => 'Viewer';

  @override
  String get verificationInstitutionLegacyNotice =>
      'Your account had an institution role before memberships existed. Claim or request your institution to manage it.';

  @override
  String get verificationInstitutionRequestsTitle => 'Your requests';

  @override
  String get verificationRequestStatusSubmitted => 'Pending review';

  @override
  String get verificationRequestStatusUnderReview => 'Under review';

  @override
  String get verificationRequestStatusApproved => 'Approved';

  @override
  String get verificationRequestStatusRejected => 'Not approved';

  @override
  String get verificationRequestStatusWithdrawn => 'Withdrawn';

  @override
  String get verificationRequestStatusRevoked => 'Access withdrawn';

  @override
  String get verificationRequestWithdraw => 'Withdraw request';

  @override
  String get verificationRequestKindClaim => 'Claim';

  @override
  String get verificationRequestKindPresence => 'New presence';

  @override
  String get verificationPresenceFieldName => 'Institution name';

  @override
  String get verificationPresenceFieldKind => 'Type';

  @override
  String get verificationPresenceFieldWebsite => 'Website';

  @override
  String get verificationPresenceFieldLocation => 'City or location';

  @override
  String get verificationPresenceFieldRole => 'Your role at the institution';

  @override
  String get verificationPresenceFieldMessage =>
      'What should the editors know?';

  @override
  String get verificationPresenceFieldEvidence => 'Link to evidence (optional)';

  @override
  String get verificationPresenceValidationName =>
      'Enter the institution name.';

  @override
  String get verificationPresenceValidationContact =>
      'Add a website or a link to evidence.';

  @override
  String get verificationPresenceValidationMessage =>
      'Write at least 20 characters.';

  @override
  String get verificationPresenceSubmit => 'Send request';

  @override
  String get verificationPresenceSubmitted =>
      'Request sent. An editor will review it.';

  @override
  String get verificationPresenceDuplicateTitle =>
      'These listings already exist';

  @override
  String get verificationPresenceDuplicateBody =>
      'If one of them is your institution, claim it instead.';

  @override
  String get verificationPresenceDuplicateContinue =>
      'None of these, send my request';

  @override
  String get verificationPresenceTooMany =>
      'You have too many open requests. Withdraw one first.';

  @override
  String get verificationClaimSent => 'Claim sent. An editor will review it.';

  @override
  String get verificationOnboardingTitle => 'Verification';

  @override
  String get verificationOnboardingArtistBody =>
      'Apply as an artist so editors can verify you. You can also do this later from the Studio.';

  @override
  String get verificationOnboardingInstitutionBody =>
      'Claim the profile of your institution or request a new presence. You can also do this later from the Hub.';

  @override
  String get verificationOnboardingPending =>
      'Your request is with the editors. You can continue.';

  @override
  String get verificationOnboardingApproved =>
      'You are verified. You can continue.';

  @override
  String get verificationInstitutionAlreadyManaged => 'Already managed';

  @override
  String artworkAuthorOpenProfile(String name) {
    return 'Open profile of $name';
  }

  @override
  String get artworkAuthoredBySelfLabel => 'I am the creator';

  @override
  String get artworkAuthoredBySelfHelper =>
      'The artist name is set to your profile name and the artwork is attributed to your profile.';

  @override
  String get artworkAuthoredBySelfUnavailable =>
      'Sign in and add a display name to your profile to attribute this artwork to yourself.';

  @override
  String get artworkAuthoredBySelfFieldHelper => 'Set from your profile name.';

  @override
  String get analyticsConsentPromptTitle => 'Allow optional analytics?';

  @override
  String get analyticsConsentPromptBody =>
      'May we record how this app is used, such as the screens you open and steps like signing up, to improve it? Nothing is collected unless you accept. You can change this at any time in Settings.';

  @override
  String get analyticsConsentPromptAccept => 'Accept';

  @override
  String get analyticsConsentPromptDecline => 'Decline';

  @override
  String get analyticsConsentPromptSemanticsLabel =>
      'Optional analytics choice';

  @override
  String get galleryTitle => 'Gallery';

  @override
  String get galleryCurate => 'Curate gallery';

  @override
  String get galleryModeWall => 'Gallery wall';

  @override
  String get galleryModeRooms => 'Folded rooms';

  @override
  String get galleryModeField => 'Reading field';

  @override
  String get galleryModeLabel => 'Layout';

  @override
  String get galleryPublished => 'Published';

  @override
  String get galleryUnpublished => 'Unpublished draft';

  @override
  String get galleryUnsaved => 'Unsaved changes';

  @override
  String get galleryArtworkOrder => 'Artwork order';

  @override
  String get gallerySectionOrder => 'Section order';

  @override
  String get galleryMoveEarlier => 'Move earlier';

  @override
  String get galleryMoveLater => 'Move later';

  @override
  String get galleryHideSection => 'Hide section';

  @override
  String get gallerySaveDraft => 'Save draft';

  @override
  String get galleryPublish => 'Publish gallery';

  @override
  String get galleryResetToAutomatic => 'Reset to automatic';

  @override
  String get galleryDiscard => 'Discard changes';

  @override
  String get galleryDiscardPrompt =>
      'Discard your unsaved changes to the gallery?';

  @override
  String get galleryConflict =>
      'This gallery changed elsewhere. Reload before saving again.';

  @override
  String get galleryUnavailable => 'Gallery unavailable.';

  @override
  String get galleryArtworkUnavailable => 'Artwork unavailable';

  @override
  String get galleryEmpty => 'No artworks to display.';

  @override
  String get galleryMore => 'Show more artworks';

  @override
  String get gallerySectionIdentity => 'Identity';

  @override
  String get gallerySectionStats => 'Statistics';

  @override
  String get gallerySectionWork => 'Works and projects';

  @override
  String get gallerySectionPublicArt => 'Public art';

  @override
  String get gallerySectionActivity => 'Activity';

  @override
  String get gallerySectionRecognition => 'Recognition';

  @override
  String get gallerySectionProgram => 'Programme';

  @override
  String get gallerySectionPoap => 'Attendance record';

  @override
  String get gallerySectionVisit => 'Visit';

  @override
  String get gallerySectionEvents => 'Events';

  @override
  String get gallerySectionCredits => 'Credits';

  @override
  String get galleryPersonalPreview => 'Draft preview';

  @override
  String get galleryReload => 'Reload gallery';

  @override
  String get galleryArtworkSizing => 'Artwork size and placement';

  @override
  String get gallerySizeSmall => 'Small';

  @override
  String get gallerySizeStandard => 'Standard';

  @override
  String get gallerySizeLead => 'Large';

  @override
  String get galleryMakeLead => 'Make lead artwork';

  @override
  String get galleryClearLead => 'Clear lead artwork';

  @override
  String get galleryPublishNotAllowed =>
      'You can edit this gallery but not publish it.';

  @override
  String get galleryRefreshFailed =>
      'Your change was saved, but the gallery could not be refreshed.';

  @override
  String galleryMovedTo(int position, int total) {
    return 'Moved to position $position of $total';
  }

  @override
  String get artworkPublishHeldWithdrawn =>
      'An editor withdrew this artwork. Only the editorial team can restore it.';

  @override
  String get artworkPublishHeldInReview =>
      'This artwork is awaiting review. You can publish it once it’s approved.';

  @override
  String get artworkPublishHeldGeneric =>
      'You can’t publish this work until the editorial team lifts the hold.';

  @override
  String get publicLinksCity => 'City';

  @override
  String get publicLinksNearbyArtworks => 'Nearby artworks';

  @override
  String get publicLinksMoreByArtist => 'More by this artist';

  @override
  String get publicLinksInstitutionsWithArtwork =>
      'Institutions with this artwork';

  @override
  String get publicLinksNearbyInstitutions => 'Nearby institutions';

  @override
  String get publicLinksOtherInstitutionsInCity =>
      'Other institutions in this city';

  @override
  String get publicLinksArtworksHere => 'Artworks here';

  @override
  String get publicLinksCityInstitutions => 'Institutions';

  @override
  String get publicLinksCityArtworks => 'Artworks';

  @override
  String get publicLinksCityEmpty => 'Nothing is listed in this city yet.';

  @override
  String get spatialDraftUploadTitle => 'Spatial';

  @override
  String get spatialUploadWord => 'Model';

  @override
  String get spatialReviewWord => 'Preview';

  @override
  String get spatialMaskWord => 'Covered';

  @override
  String get spatialMaskCovered => 'Covered';

  @override
  String get spatialPhotosWord => 'Photos';

  @override
  String get spatialDraftUploadEditorSummary =>
      'Upload a prepared 3D model as a private draft.';

  @override
  String get spatialDraftUploadPrivateTitle => 'Private spatial draft';

  @override
  String get spatialDraftUploadIntro =>
      'Choose a prepared Gaussian splat from your device. The upload stays private. You can pause and resume by choosing the same file.';

  @override
  String get spatialDraftUploadFormats =>
      'PLY, SPZ, SPLAT or KSPLAT, up to 512 MiB.';

  @override
  String get spatialDraftUploadLoading => 'Loading the spatial draft…';

  @override
  String get spatialDraftUploadChecking => 'Checking the file…';

  @override
  String get spatialDraftUploadSending => 'Uploading the spatial model…';

  @override
  String get spatialDraftUploadReady =>
      'Upload complete. This model is saved as a private draft.';

  @override
  String get spatialReviewNeedMarker => 'Choose the marker.';

  @override
  String get spatialReviewNoMarker =>
      'This work has no marker yet. Add one on the map first.';

  @override
  String get spatialReviewNeedDate => 'Set the capture date.';

  @override
  String get spatialReviewDateOutside =>
      'The capture date is outside the permission period.';

  @override
  String get spatialReviewNeedConfirm => 'Tick the confirmation.';

  @override
  String get spatialReviewNeedPreview => 'Open the preview first.';

  @override
  String get spatialReviewWithdrawn => 'Withdrawn';

  @override
  String get spatialReviewNewCandidate => 'Start a new candidate';

  @override
  String get spatialReviewPlacement => 'Placement matrix (optional)';

  @override
  String get spatialReviewPlacementHelp =>
      'Paste the 16 values in column-major order from the Node capture.';

  @override
  String get spatialReviewPlacementInvalid => 'Enter a valid placement matrix.';

  @override
  String get spatialSourceTitle => 'Create from photos or video';

  @override
  String get spatialSourceFormats =>
      'Upload JPEG or PNG photos, MP4 or MOV clips, or a mix. The total limit is 2 GiB.';

  @override
  String get spatialSourceProviderDisclosure =>
      'The requesting kubus Node can read your original files. The GPU provider can decrypt only the prepared, masked set and can access its results.';

  @override
  String get spatialSourceProcessingPaused =>
      'Remote reconstruction is paused. You can upload and verify your files now.';

  @override
  String get spatialSourceTooLarge => 'Select up to 256 files totalling 2 GiB.';

  @override
  String get spatialSourceChoose => 'Choose files or resume upload';

  @override
  String get spatialSourceVerified => 'Verified';

  @override
  String spatialSourcePermission(String operator) {
    return 'I agree that $operator processes these photos and clips on their computer.';
  }

  @override
  String get spatialSourcePermissionChanged =>
      'The pictures changed. Read the updated terms and tick again before starting.';

  @override
  String get spatialSourceDelete => 'Delete source files now';

  @override
  String get spatialSourceDeleteFile => 'Delete this source file';

  @override
  String get spatialSourceDeleteFileQuestion => 'Delete this file?';

  @override
  String get spatialSourceDeleteConfirmation =>
      'All photos and clips in this private workspace will be deleted.';

  @override
  String get spatialReconstructionFree => 'Free during the pilot';

  @override
  String get spatialReconstructionFreeDetail =>
      'Processing needs only your kubus account: no wallet, no payment.';

  @override
  String get spatialReconstructionStart => 'Create reconstruction';

  @override
  String get spatialReconstructionAddViews => 'Add more views and retry';

  @override
  String get spatialReconstructionCancel => 'Cancel reconstruction';

  @override
  String get spatialReconstructionCancelling =>
      'Cancelling. The kubus Node is stopping the job.';

  @override
  String get spatialReconstructionQueued => 'Queued for processing.';

  @override
  String get spatialReconstructionPreparing =>
      'Preparing your photos and clips: covering faces and solving camera positions.';

  @override
  String get spatialReconstructionWaiting =>
      'Waiting for a node. No eligible kubus Node has capacity right now. Your files stay verified.';

  @override
  String get spatialReconstructionProcessing => 'Processing on a kubus Node.';

  @override
  String get spatialReconstructionImporting =>
      'Importing the verified result as a private candidate.';

  @override
  String get spatialReconstructionReady =>
      'Reconstruction ready. It is a private candidate beside any uploaded splat; the published model does not change.';

  @override
  String get spatialReconstructionOpen => 'Preview and submit';

  @override
  String spatialReconstructionNeedsViews(int usable, int required) {
    return 'Too few views could be used: $usable of the $required needed. Add photos or clips that overlap, then retry.';
  }

  @override
  String get spatialReconstructionNeedsViewsGeneric =>
      'The files could not be turned into a 3D model. Add more photos or clips with good overlap, taken from different angles, then retry.';

  @override
  String get spatialReconstructionFailed =>
      'Processing failed. Your verified files are kept, so you can retry.';

  @override
  String get spatialReconstructionCancelled =>
      'Reconstruction cancelled. Your verified files are kept.';

  @override
  String get spatialMaskReviewAwaiting =>
      'Some covered areas need checking before processing continues.';

  @override
  String get spatialMaskReviewOpen => 'Check covered areas';

  @override
  String get spatialMaskReviewExpired =>
      'No one checked the covered areas in time, so this attempt was closed. Choose Retry to start a new attempt.';

  @override
  String get spatialMaskReviewUnsupported =>
      'This kubus Node cannot check covered areas yet. Update it, then try again.';

  @override
  String get spatialMaskReviewFailed =>
      'Preparing the covered areas for checking did not finish. Your verified files are kept, so you can retry.';

  @override
  String get spatialMaskReviewIncomplete =>
      'Some covered areas had no decision, so processing stopped. Your verified files are kept, so you can retry.';

  @override
  String get spatialMaskReviewInvalid =>
      'The decisions on the covered areas could not be applied, so processing stopped. Your verified files are kept, so you can retry.';

  @override
  String get spatialMaskReviewTooManyRegions =>
      'One photo has more covered areas than can be checked. Replace it with a clearer photo, then retry.';

  @override
  String get spatialMaskReviewTooLarge =>
      'There are too many photos with covered areas to check in one go. Use fewer photos, then try again.';

  @override
  String get spatialFaceMaskingFailed =>
      'Covering the faces did not finish on this capture, so processing stopped. Your verified files are kept, so you can retry.';

  @override
  String get spatialMaskReviewTitle => 'Check covered areas';

  @override
  String get spatialMaskLeaveTitle => 'Leave without sending?';

  @override
  String get spatialMaskLeaveBody => 'Your decisions will be lost.';

  @override
  String get spatialMaskReviewIntro =>
      'Open each photo with covered areas and choose to keep it or leave it out.';

  @override
  String get spatialMaskReviewNotice =>
      'Covered areas stay covered during processing.';

  @override
  String get spatialMaskReviewNoticeAccept =>
      'I have read the notice, and my decisions follow it.';

  @override
  String get spatialMaskReviewUnfinished =>
      'To send, decide every area that needs a decision and tick the notice.';

  @override
  String get spatialMaskReviewKeepOne =>
      'Keep at least one photo or video frame in, so the decisions can be sent.';

  @override
  String get spatialMaskReviewSubmit => 'Send decisions';

  @override
  String get spatialMaskReviewSummaryTitle => 'Send these decisions?';

  @override
  String get spatialMaskReviewSummaryBody =>
      'Once sent, the decisions cannot be changed. Processing then continues with them.';

  @override
  String spatialMaskReviewSummaryLeftOut(int count) {
    return 'Photos and frames left out: $count';
  }

  @override
  String spatialMaskReviewSummaryBlurred(int count) {
    return 'Areas that stay covered: $count';
  }

  @override
  String get spatialMaskReviewTileLeftOut => 'Left out';

  @override
  String get spatialMaskReviewTileNeedsDecision => 'Needs a decision';

  @override
  String spatialMaskReviewTileBlurred(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count covered areas',
      one: '$count covered area',
    );
    return '$_temp0';
  }

  @override
  String get spatialMaskReviewTileNone => 'No covered areas';

  @override
  String get spatialMaskReviewLeaveOut => 'Leave this photo out';

  @override
  String get spatialMaskReviewLeaveOutFrame => 'Leave this video frame out';

  @override
  String spatialMaskReviewFrameAt(int seconds) {
    return 'Video frame at $seconds s';
  }

  @override
  String get spatialMaskReviewNoRegions => 'No covered areas in this image.';

  @override
  String spatialMaskReviewAreaTitle(int number) {
    return 'Area $number';
  }

  @override
  String spatialMaskReviewAreaSemantics(int number, String status) {
    return 'Area $number: $status';
  }

  @override
  String get spatialMaskReviewChoiceBlur => 'Keep covered';

  @override
  String get spatialMaskReviewChoiceBlurFlagged => 'Cover this area';

  @override
  String get spatialMaskReviewChooseOne => 'Cover this area to continue.';

  @override
  String get spatialMaskReviewClosed =>
      'This review is no longer open for decisions.';

  @override
  String get spatialMaskReviewNoticeChanged =>
      'This review uses a notice this app cannot follow. Update the app to decide.';

  @override
  String get spatialMaskReviewSubmitFailed =>
      'The decisions could not be sent. Try sending them again.';

  @override
  String get spatialMaskReviewChoicesCleared =>
      'Photos were prepared again, so your decisions were cleared. Check the covered areas again.';

  @override
  String get spatialMaskReviewImageFailed => 'This image could not be loaded.';

  @override
  String get spatialMaskReviewFaceUnconfirmed =>
      'Some faces could not be confirmed as covered, so processing stopped. Your verified files are kept, so you can retry.';

  @override
  String spatialSourceUsableViews(int count) {
    return 'Usable views: $count';
  }

  @override
  String get spatialSourceNotUsable => 'Not usable';

  @override
  String get spatialReconstructionFaceReview =>
      'Some photos or clips may show a person\'s face. Remove or replace the marked files, then retry.';

  @override
  String get spatialSourceFaceReview => 'May show a face';

  @override
  String spatialSourceFaceReviewSemantics(String name) {
    return '$name: may show a person\'s face. Remove or replace this file.';
  }

  @override
  String get spatialSourceLocked =>
      'Files are locked while a reconstruction runs.';

  @override
  String get spatialSourceRetention =>
      'After a failed or expired attempt, unmasked source photos may remain on the requesting kubus Node for up to seven days. You can delete them sooner when it is idle.';

  @override
  String get spatialReviewOpen => 'Open the review';

  @override
  String get spatialReviewTitle => 'Preview and submit';

  @override
  String get spatialReviewPreview => 'Open private preview';

  @override
  String get spatialReviewClosePreview => 'Close preview';

  @override
  String get spatialReviewRefresh => 'Refresh status';

  @override
  String get spatialReviewPublishing => 'Publishing';

  @override
  String get spatialReviewDeliveryFailed =>
      'Delivery failed. The reviewer can retry delivery.';

  @override
  String get spatialReviewPublished => 'Published';

  @override
  String get spatialReviewPending => 'Awaiting independent review';

  @override
  String get spatialReviewChanges => 'Changes requested';

  @override
  String get spatialReviewHeld => 'Publication on hold';

  @override
  String get spatialReviewFailed =>
      'Could not complete the request. Refresh the review and try again.';

  @override
  String get spatialReviewGrantRequired =>
      'An active permission record is required before submission.';

  @override
  String get spatialReviewMarker => 'Artwork marker';

  @override
  String get spatialReviewDate => 'Capture date';

  @override
  String get spatialReviewAttribution => 'Public capture credit (optional)';

  @override
  String get spatialReviewEvidence => 'Private rights summary';

  @override
  String get spatialReviewDocument => 'Private permission record reference';

  @override
  String get spatialReviewRequiredField => 'Enter this information';

  @override
  String get spatialReviewConfirm =>
      'I confirm the artwork, marker, capture date and credit. I have permission to capture and reproduce the work, create the model, and make it available worldwide for display, download and IPFS distribution after approval.';

  @override
  String get spatialReviewProcessingConsentTitle =>
      'I separately approve managed processing for this reconstruction.';

  @override
  String get spatialReviewProcessingConsent =>
      'This covers the underlying work, source media and spatial representation. The requesting kubus Node can access original files. The GPU provider can decrypt only the prepared, masked set and can access its results.';

  @override
  String get spatialReviewPublicConsequences =>
      'After approval, the model can be displayed publicly, downloaded and distributed through IPFS worldwide. Copies outside kubus may remain available after withdrawal.';

  @override
  String get spatialReviewSubmit => 'Submit for review';

  @override
  String spatialReviewVariantFull(String size) {
    return 'Full quality ($size)';
  }

  @override
  String spatialReviewVariantLightweight(String size) {
    return 'Lightweight preview ($size)';
  }

  @override
  String get spatialReviewVariantExplainer =>
      'The lightweight preview keeps the base colour but drops colour that changes with the viewing angle. Phones and the homepage load it.';

  @override
  String get spatialReviewVariantsRequired =>
      'Open both previews, full quality and lightweight, before you submit.';

  @override
  String get spatialReviewVariantsNotReviewed =>
      'The review was not sent. Open both previews, full quality and lightweight, then submit again.';

  @override
  String get spatialReviewCandidateChanged =>
      'This reconstruction changed after you opened it. Open both versions again, then submit.';

  @override
  String spatialReviewVariantsConfirmed(
      String fullSize, String lightweightSize) {
    return 'The review covers both variants: full quality ($fullSize) and lightweight preview ($lightweightSize).';
  }

  @override
  String get spatialPilotNodeExplanation =>
      'Artists with a compatible kubus Node can reconstruct on their own hardware and upload the finished splat here.';

  @override
  String get kubusNodeDownloadAction => 'Download kubus Node';

  @override
  String get kubusNodeInstallAction => 'Installation guide';

  @override
  String get kubusNodePairGuideAction => 'Pair a Node';

  @override
  String get kubusNodeHardwareGuide =>
      'Archive hosting uses local storage and a reliable network connection. Spatial reconstruction requires a compatible NVIDIA GPU and the spatial worker. Artists can upload a prepared splat from a browser without installing a Node.';

  @override
  String get kubusNodeComputeRewardGuide =>
      'Reconstructing locally does not earn a compute reward. Operators can qualify through eligible archive contributions or verified work for other operators. Pending accounting and settled KUB8 are shown separately.';

  @override
  String get spatialDraftUploadIncomplete =>
      'Upload incomplete. Choose the same file to resume.';

  @override
  String get spatialDraftUploadUnavailable =>
      'Spatial uploads are unavailable on this server.';

  @override
  String get spatialAccountSignInRequired =>
      'Sign in to the account that opened this screen to continue.';

  @override
  String get spatialDraftUploadFailed =>
      'Could not complete the request. Any saved upload progress is kept.';

  @override
  String get spatialDraftUploadUnsupported =>
      'Choose a nonempty PLY, SPZ, SPLAT or KSPLAT file.';

  @override
  String get spatialDraftUploadTooLarge =>
      'This file exceeds the 512 MiB upload limit.';

  @override
  String get spatialDraftUploadDifferentFile =>
      'Choose the same file to resume this draft, or remove the draft to upload a different file.';

  @override
  String get spatialDraftUploadPause => 'Pause upload';

  @override
  String get spatialDraftUploadChoose => 'Choose and upload';

  @override
  String get spatialDraftUploadResume => 'Choose the same file';

  @override
  String get spatialDraftUploadRemoveTitle => 'Remove private draft';

  @override
  String get spatialDraftUploadRemoveBody =>
      'Remove this model and any uploaded parts from the private draft?';

  @override
  String get artistStudioNewWorkLabel => 'New work';

  @override
  String get artistStudioNewWorkTileDescription =>
      'Upload media, set details, publish';

  @override
  String get islandGroupPlaces => 'Places';

  @override
  String get islandGroupYours => 'Yours';

  @override
  String get islandGroupLabs => 'Labs, devnet';

  @override
  String get islandStudio => 'Artist studio';

  @override
  String get islandInstitution => 'Institution hub';

  @override
  String get islandGovernance => 'Governance';

  @override
  String get islandSaved => 'Saved';

  @override
  String get islandEverything => 'All places';

  @override
  String islandNotificationsUnread(int count) {
    return '$count unread';
  }

  @override
  String islandInvitesWaiting(int count) {
    return '$count waiting';
  }

  @override
  String get familyTitle => 'The kubus family';

  @override
  String get familyOverviewLine => 'the whole family';

  @override
  String get familyArtLine => 'art on the map';

  @override
  String get familyNodeLine => 'run your own node';

  @override
  String get familyAppLine => 'you are here';

  @override
  String get familySentinelLine => 'the family in numbers';

  @override
  String get pushArArtworkNearbyTitle => 'AR artwork nearby';

  @override
  String pushArArtworkNearbyBody(Object artworkTitle, Object distanceMeters) {
    return '“$artworkTitle” is $distanceMeters m away.';
  }

  @override
  String pushCommunityNewPostTitle(Object authorName) {
    return 'New post from $authorName';
  }

  @override
  String pushCommunityNewPostBody(Object postPreview) {
    return '$postPreview';
  }

  @override
  String get pushTradeOfferReceivedTitle => 'New offer';

  @override
  String pushTradeOfferReceivedBody(
      Object buyerName, Object amount, Object artworkTitle) {
    return '$buyerName offered $amount SOL for “$artworkTitle”.';
  }

  @override
  String get pushAchievementUnlockedTitle => 'Badge unlocked';

  @override
  String pushAchievementUnlockedBody(
      Object title, Object description, Object rewardTokens) {
    return '$title: $description (+$rewardTokens KUB8)';
  }

  @override
  String get pushCollectionAddedTitle => 'Added to a collection';

  @override
  String pushCollectionAddedBody(Object collectorName, Object artworkTitle) {
    return '$collectorName added “$artworkTitle” to their collection.';
  }

  @override
  String get pushCollectionMilestoneTitle => 'Collection milestone';

  @override
  String pushCollectionMilestoneBody(Object collectionCount) {
    return 'Artworks in your collection: $collectionCount.';
  }

  @override
  String get pushCollectionMilestoneWithoutCountBody =>
      'Your collection reached a new milestone.';

  @override
  String get pushAuctionUpdateTitle => 'Auction update';

  @override
  String pushAuctionStartedBody(Object artworkTitle) {
    return 'The auction for “$artworkTitle” has started.';
  }

  @override
  String pushAuctionBidPlacedBody(Object bidderName, Object currentBid) {
    return '$bidderName placed a bid of $currentBid.';
  }

  @override
  String pushAuctionBidPlacedWithoutAmountBody(Object bidderName) {
    return '$bidderName placed a new bid.';
  }

  @override
  String pushAuctionOutbidBody(Object artworkTitle) {
    return 'You were outbid for “$artworkTitle”.';
  }

  @override
  String pushAuctionEndedBody(Object artworkTitle) {
    return 'The auction for “$artworkTitle” has ended.';
  }

  @override
  String get pushCollaborationTitle => 'Collaboration';

  @override
  String pushCollaborationInvitedBody(
      Object collaboratorName, Object projectTitle) {
    return '$collaboratorName invited you to work on “$projectTitle”.';
  }

  @override
  String pushCollaborationContributionBody(
      Object collaboratorName, Object projectTitle) {
    return '$collaboratorName contributed to “$projectTitle”.';
  }

  @override
  String pushCollaborationCompletedBody(Object projectTitle) {
    return 'Your project “$projectTitle” is complete.';
  }

  @override
  String get pushCollabInviteTitle => 'New invitation';

  @override
  String pushCollabInviteNamedEventBody(
      Object inviterName, Object entityTitle) {
    return '$inviterName invited you to help manage “$entityTitle” (event).';
  }

  @override
  String pushCollabInviteNamedExhibitionBody(
      Object inviterName, Object entityTitle) {
    return '$inviterName invited you to help manage “$entityTitle” (exhibition).';
  }

  @override
  String pushCollabInviteNamedItemBody(Object inviterName, Object entityTitle) {
    return '$inviterName invited you to help manage “$entityTitle” (item).';
  }

  @override
  String pushCollabInviteEventBody(Object inviterName) {
    return '$inviterName invited you to help manage an event.';
  }

  @override
  String pushCollabInviteExhibitionBody(Object inviterName) {
    return '$inviterName invited you to help manage an exhibition.';
  }

  @override
  String pushCollabInviteItemBody(Object inviterName) {
    return '$inviterName invited you to help manage an item.';
  }

  @override
  String get pushArEventTitle => 'AR event';

  @override
  String pushArEventStartingSoonBody(Object eventTitle) {
    return 'Starting soon: $eventTitle';
  }

  @override
  String pushArEventLiveBody(Object eventTitle) {
    return 'Now underway: $eventTitle';
  }

  @override
  String pushArEventReminderBody(Object eventTitle) {
    return 'Reminder: $eventTitle';
  }

  @override
  String pushArEventEndedBody(Object eventTitle) {
    return 'Event ended: $eventTitle';
  }

  @override
  String get pushChallengeTitle => 'Challenge';

  @override
  String pushChallengeAvailableBody(Object challengeTitle) {
    return 'New challenge: $challengeTitle';
  }

  @override
  String pushChallengeProgressBody(Object progress, Object total) {
    return 'Progress: $progress of $total.';
  }

  @override
  String get pushChallengeProgressWithoutCountsBody =>
      'See your latest challenge progress.';

  @override
  String pushChallengeCompletedBody(Object challengeTitle) {
    return 'Challenge complete: $challengeTitle';
  }

  @override
  String get pushStakingUpdateTitle => 'Staking update';

  @override
  String pushStakingRewardBody(Object rewardAmount, Object poolName) {
    return 'You earned $rewardAmount from staking in “$poolName”.';
  }

  @override
  String pushStakingRewardWithoutPoolBody(Object rewardAmount) {
    return 'You earned $rewardAmount from staking.';
  }

  @override
  String pushStakingRewardWithoutAmountBody(Object poolName) {
    return 'You earned a staking reward in “$poolName”.';
  }

  @override
  String get pushStakingRewardWithoutDetailsBody =>
      'You earned a staking reward.';

  @override
  String pushStakingPoolUpdatedBody(Object poolName) {
    return 'Pool update: $poolName.';
  }

  @override
  String get pushStakingPoolUpdatedWithoutNameBody =>
      'A staking pool has an update.';

  @override
  String get pushCommunityNewPostWithoutPreviewBody =>
      'A new post is available.';

  @override
  String get pushTradeSaleCompletedWithoutAmountBody => 'The sale is complete.';

  @override
  String get recentActivitySavedWithoutTitleTitle => 'Saved item';

  @override
  String get recentActivitySavedWithoutTitleDescription => 'An item was saved.';

  @override
  String pushTradeOfferReceivedWithoutAmountBody(Object artworkTitle) {
    return 'A new offer was made for “$artworkTitle”.';
  }

  @override
  String pushAchievementUnlockedKnownBody(Object title, Object rewardTokens) {
    return 'Badge: $title (+$rewardTokens KUB8)';
  }

  @override
  String pushAchievementUnlockedUnknownBody(Object rewardTokens) {
    return 'New badge (+$rewardTokens KUB8)';
  }

  @override
  String pushAchievementUnlockedKnownWithoutRewardBody(Object title) {
    return 'Badge: $title';
  }

  @override
  String get pushAchievementUnlockedUnknownWithoutRewardBody =>
      'A new badge was unlocked.';

  @override
  String pushRecognitionRewardWithReasonBody(Object amount, Object reason) {
    return '+$amount KUB8: $reason';
  }

  @override
  String pushRecognitionRewardWithoutReasonBody(Object amount) {
    return '+$amount KUB8';
  }

  @override
  String get pushAchievementFirstDiscoveryTitle => 'First find';

  @override
  String get pushAchievementArtExplorerTitle => 'Art explorer';

  @override
  String get pushAchievementArtMasterTitle => 'Art master';

  @override
  String get pushAchievementArtLegendTitle => 'A room of finds';

  @override
  String get pushAchievementFirstArViewTitle => 'First look';

  @override
  String get pushAchievementArEnthusiastTitle => 'AR enthusiast';

  @override
  String get pushAchievementArProTitle => 'AR pro';

  @override
  String get pushAchievementFirstNftMintTitle => 'First digital edition';

  @override
  String get pushAchievementNftCollectorTitle => 'Archive collector';

  @override
  String get pushAchievementNftTraderTitle => 'Archive supporter';

  @override
  String get pushAchievementFirstPostTitle => 'First post';

  @override
  String get pushAchievementInfluencerTitle => 'A hundred likes';

  @override
  String get pushAchievementCommunityBuilderTitle => 'The long table';

  @override
  String get pushAchievementFirstLikeTitle => 'First like';

  @override
  String get pushAchievementPopularCreatorTitle => 'A post people love';

  @override
  String get pushAchievementFirstCommentTitle => 'First comment';

  @override
  String get pushAchievementCommentatorTitle => 'Commentator';

  @override
  String get pushAchievementFirstTradeTitle => 'First archive exchange';

  @override
  String get pushAchievementSmartTraderTitle => 'Smart trader';

  @override
  String get pushAchievementMarketMasterTitle => 'Market master';

  @override
  String get pushAchievementEarlyAdopterTitle => 'Early adopter';

  @override
  String get pushAchievementBetaTesterTitle => 'Beta tester';

  @override
  String get pushAchievementArtSupporterTitle => 'Art supporter';

  @override
  String get pushAchievementEventAttendeeTitle => 'Event';

  @override
  String get pushAchievementGalleryVisitorTitle => 'Gallery visit';

  @override
  String get pushAchievementWorkshopParticipantTitle => 'Workshop';

  @override
  String get pushAchievementStreetArtSpotterTitle => 'Spotter';

  @override
  String get pushAchievementStreetArtScoutTitle => 'Scout';

  @override
  String get pushAchievementStreetArtCuratorTitle => 'Curator';

  @override
  String get pushAchievementStreetArtPatronTitle => 'Patron';

  @override
  String get mapSearchFieldHint => 'Search art and artists';

  @override
  String get mapSearchFieldLabel => 'Search art, artists, places and events';

  @override
  String get mapComingBack => 'The map is coming back.';

  @override
  String get mapCredits => 'Map credits';

  @override
  String get mapViewPlace => 'View place';

  @override
  String mapCardNearbyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nearby',
      one: '$count nearby',
    );
    return '$_temp0';
  }

  @override
  String get mapSearchPeople => 'People';

  @override
  String get mapSearchArtworks => 'Artworks';

  @override
  String mapSearchResultSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '$count result',
    );
    return '$_temp0 · type at least 2 characters';
  }

  @override
  String get mapSearchLoadFailed => 'We couldn’t load search results.';

  @override
  String get mapFilterLoadFailed =>
      'We couldn’t load places for these filters.';

  @override
  String mapFilterOnMapCount(int count) {
    return '$count on the map';
  }

  @override
  String mapFilterShowPlaces(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show $count places',
      one: 'Show $count place',
    );
    return '$_temp0';
  }

  @override
  String get mapFilterWhere => 'Where';

  @override
  String get mapFilterAreaChoice => 'Map area';

  @override
  String get mapFilterFoundByYou => 'Found by you';

  @override
  String get mapFilterNotYet => 'Not yet';

  @override
  String get mapFilterFound => 'Found';

  @override
  String get mapFilterWhatToShow => 'What to show';

  @override
  String get mapFilterAlso => 'Also';

  @override
  String get mapFilterReadyForAr => 'Ready for AR';

  @override
  String get mapFilterSavedByMe => 'Saved by me';

  @override
  String mapFilterHiddenKinds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kinds hidden',
      one: '$count kind hidden',
    );
    return '$_temp0';
  }

  @override
  String get mapFilterInstitution => 'Institution';

  @override
  String get mapFilterDrop => 'Drop';

  @override
  String get mapFilterArExperience => 'AR experience';

  @override
  String get mapNearTitle => 'Near';

  @override
  String get mapNearArea => 'Map area';

  @override
  String mapNearAreaCount(int count) {
    return '$count on the map';
  }

  @override
  String mapNearRadiusCount(int count, String distance) {
    return '$count within $distance';
  }

  @override
  String mapNearProgress(String summary, int percent) {
    return '$summary · $percent% found';
  }

  @override
  String get mapViewModeFlat => '2D';

  @override
  String get mapViewModeTilted => '3D';

  @override
  String get mapRouteFrom => 'From where you are to';

  @override
  String get mapRouteWalk => 'Walk';

  @override
  String get mapRouteBike => 'Bike';

  @override
  String get mapRouteCar => 'Car';

  @override
  String get mapRouteStart => 'Start';

  @override
  String mapRouteArrival(String distance, String time) {
    return '$distance · arrive $time';
  }

  @override
  String get mapRouteOnTheWay => 'On the way';

  @override
  String get mapRouteExternalModes => 'Bike and car · Google Maps';

  @override
  String get mapRouteExternalNotice => 'This route opens in Google Maps.';

  @override
  String get mapRouteOpenGoogleMaps => 'Open in Google Maps';

  @override
  String get mapMarkerHere => 'What is here';

  @override
  String get mapMarkerPinned => 'Pinned where you stand · you can move it';

  @override
  String get mapMarkerPinPosition => 'Pinned here · you can move it';

  @override
  String get mapMarkerGroupOther => 'Group or other';

  @override
  String get mapMarkerLinkExisting =>
      'Link an existing work, place or AR scene';

  @override
  String get mapMarkerCoverNeeded => 'Cover photo, needed for street art';

  @override
  String get mapMarkerLayer => 'Layer';

  @override
  String mapMarkerDrag(String coordinates) {
    return '$coordinates · drag the map to move it';
  }

  @override
  String get mapMarkerRange => 'Shows up within';

  @override
  String get mapMarkerPublishedHint => 'Visible on the map now';

  @override
  String get mapMarkerPublicHint => 'Anyone can find it';

  @override
  String get mapMarkerCommunityAdd => 'Community can add to it';

  @override
  String get mapMarkerNeedsYou => 'Needs you nearby';

  @override
  String get mapMarkerRadiusHint => 'Opens only within the radius';

  @override
  String get mapMarkerAdd => 'Add marker';

  @override
  String get mapGlobeOpen => 'Zoom in to see what is near.';

  @override
  String get mapMarkerPlace => 'Place';

  @override
  String get workUnavailable => 'This artwork isn’t available.';

  @override
  String get workShareUnavailable =>
      'This work is not public, so it has no link to share.';

  @override
  String get workEditionUnavailable => 'This digital edition isn’t available.';

  @override
  String get workArtistUnknown => 'Artist unknown';

  @override
  String get workAdded => 'Added';

  @override
  String workAddedOn(String date) {
    return 'Added $date';
  }

  @override
  String get workRating => 'Rating';

  @override
  String workRatingSpoken(String average, int count) {
    return 'Average $average · Ratings $count';
  }

  @override
  String get workTags => 'Tags';

  @override
  String get workNoPhoto => 'No photo yet';

  @override
  String get workPhoto => 'Photo';

  @override
  String get workPhotoFailed => 'The photo didn’t load.';

  @override
  String workPhotoOf(String title) {
    return 'Photo of “$title”';
  }

  @override
  String workPhotoPosition(String photo, int index, int total) {
    return '$photo, $index of $total';
  }

  @override
  String get workPhotoOpen => 'Open photo';

  @override
  String workPhotoOpenAt(int index, int total) {
    return 'Open photo $index of $total';
  }

  @override
  String workPhotoViewing(String photo) {
    return '$photo in full screen';
  }

  @override
  String get workPhotoPrevious => 'Previous photo';

  @override
  String get workPhotoNext => 'Next photo';

  @override
  String get workPhotoZoomIn => 'Zoom in';

  @override
  String get workPhotoZoomOut => 'Zoom out';

  @override
  String get workPhotoFit => 'Fit whole photo';

  @override
  String workPhotoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '$count photo',
    );
    return '$_temp0';
  }

  @override
  String workPhotoBy(String name) {
    return 'Photo by $name';
  }

  @override
  String workPhotoVia(String name, String source) {
    return 'Photo $name · $source';
  }

  @override
  String get workPhotoLicence => 'Licence';

  @override
  String get workPhotoCredit => 'Credit';

  @override
  String get workPhotoSource => 'Source';

  @override
  String workOpenExternal(String label) {
    return 'Open $label in another app';
  }

  @override
  String get workOpenFailed => 'The link didn’t open.';

  @override
  String get workUnlike => 'Remove like';

  @override
  String get workUnsave => 'Remove from saved items';

  @override
  String get workTalk => 'Talk';

  @override
  String get workJoin => 'Sign in to comment';

  @override
  String get workPrompt => 'What caught your eye?';

  @override
  String workReplyTo(String author) {
    return 'Reply to $author';
  }

  @override
  String workReplying(String author) {
    return 'Replying to $author';
  }

  @override
  String get workCancelReply => 'Cancel reply';

  @override
  String get workAddComment => 'Add comment';

  @override
  String get workWriteComment => 'Write a comment';

  @override
  String workShowAllComments(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show all $count comments',
      one: 'Show 1 comment',
    );
    return '$_temp0';
  }

  @override
  String get workCoordinates => 'Coordinates';

  @override
  String get workPostComment => 'Post comment';

  @override
  String get workPosted => 'Comment posted.';

  @override
  String get workSignInForLike => 'Sign in to like this comment.';

  @override
  String get workARReady => 'AR is ready';

  @override
  String get workARDraft => 'AR draft';

  @override
  String get workARAttention => 'AR needs attention';

  @override
  String get workARNone => 'AR isn’t set up yet';

  @override
  String get workARHint => 'Scan the marker to see the work in AR.';

  @override
  String get workScan => 'Scan in AR';

  @override
  String get workScanner => 'Open scanner';

  @override
  String get workARSetup => 'Finish AR setup';

  @override
  String get workVisit => 'Confirm visit';

  @override
  String get workVisitBusy => 'Confirming your visit…';

  @override
  String get workVisitAlready => 'Visit already recorded';

  @override
  String get workVisitConfirmed => 'Visit recorded.';

  @override
  String get workVisitCloser => 'Move closer to confirm your visit.';

  @override
  String get workVisitFailed => 'We couldn’t confirm your visit. Try again.';

  @override
  String get workVisitSignIn => 'Sign in to confirm your visit.';

  @override
  String get workRecordHint => 'This attendance record is linked to the work.';

  @override
  String workRecordFrom(String date) {
    return 'Available from $date';
  }

  @override
  String workRecordTo(String date) {
    return 'Available until $date';
  }

  @override
  String workRecordRange(String start, String end) {
    return 'Available $start – $end';
  }

  @override
  String get workRecordEvent => 'Event ID';

  @override
  String get workRecordOpen => 'Open attendance record';

  @override
  String get workClaim => 'Street art claims';

  @override
  String get workCollaborators => 'Collaborators';

  @override
  String get workCollaborator => 'Collaborator';

  @override
  String get workRemoveUnnamed => 'This person will lose access.';

  @override
  String get workEditionTest => 'This edition uses the devnet test network.';

  @override
  String get workEditionNumber => 'Check the number in this field.';

  @override
  String get workEditionFailed => 'The digital edition couldn’t be created.';

  @override
  String get workVisitHint =>
      'When you confirm, we keep a record of your visit.';

  @override
  String get workPhotoScope => 'These credits apply to the photograph.';

  @override
  String workDirectionsTitle(String title) {
    return 'Directions to $title';
  }

  @override
  String get settingsPageSearch => 'Search settings';

  @override
  String get settingsPageMe => 'My account';

  @override
  String get settingsPageSecurity => 'Sign-in and security';

  @override
  String get settingsPagePasskeys => 'Passkeys';

  @override
  String get settingsPagePrivacy => 'Privacy and location';

  @override
  String get settingsPagePrivate => 'Private';

  @override
  String settingsPageProgress(int count, int total) {
    return '$count of $total';
  }

  @override
  String get settingsPageLooks => 'Language and appearance';

  @override
  String get settingsPageData => 'Data and storage';

  @override
  String get settingsPageAbout => 'About and support';

  @override
  String get settingsPageExit => 'Sign out, reset or delete';

  @override
  String get settingsPageWorks => 'Artworks';

  @override
  String get settingsPageVerified => 'Email confirmed';

  @override
  String get settingsPageGuest => 'Guest';

  @override
  String get settingsPageDevice => 'On this device';

  @override
  String get settingsPageIntro =>
      'Choose how the app looks and what you share on this device.';

  @override
  String get settingsPageEn => 'English';

  @override
  String get settingsPageSl => 'Slovenščina';

  @override
  String get settingsPageTheme => 'Theme';

  @override
  String get settingsPageAccent => 'Accent colour';

  @override
  String get settingsPageBlue => 'Blue';

  @override
  String get settingsPageChoose => 'Choose the app language on this device.';

  @override
  String get settingsPageInvite =>
      'Sign in to edit your profile and choose which notifications you get.';

  @override
  String get settingsPageSignin => 'Sign in';

  @override
  String get settingsPagePrivacyTitle => 'Privacy';

  @override
  String get settingsPageSave => 'Changes are saved automatically.';

  @override
  String get settingsPageOnProfile => 'On your profile';

  @override
  String get settingsPagePrivateHelp =>
      'Turn this off to make your profile public.';

  @override
  String get settingsPageLastHelp =>
      'Turning off your online status turns this off too.';

  @override
  String get settingsPageAllowHelp =>
      'Your notification settings stay the same.';

  @override
  String get settingsPageConfirmIntro => 'You’ll confirm each action first.';

  @override
  String get settingsPageReview => 'Request permanent closure of your account.';

  @override
  String get settingsPageCacheQ => 'Clear the cache?';

  @override
  String get settingsPageCacheA => 'Only temporary files will be removed.';

  @override
  String get settingsPageClear => 'Clear cache';

  @override
  String get settingsPagePublic => 'Public';

  @override
  String get settingsPageDeepBlue => 'Deep blue';

  @override
  String get settingsPageSteel => 'Steel blue';

  @override
  String get settingsPageForest => 'Forest green';

  @override
  String get settingsPageOxblood => 'Oxblood';

  @override
  String get settingsPageAmber => 'Amber gold';

  @override
  String get settingsPageTerra => 'Terracotta';

  @override
  String get settingsPageSlate => 'Slate';

  @override
  String get settingsPageIndigo => 'Indigo';

  @override
  String get twoStepChallengeBody =>
      'One more step: the 6-⁠digit code from your authenticator app.';

  @override
  String get twoStepChallengeRecoveryBody =>
      'One more step: one of your recovery codes.';

  @override
  String get twoStepChallengeUseRecoveryCode => 'Use a recovery code';

  @override
  String get twoStepChallengeUseApp => 'Use the code from the app';

  @override
  String get twoStepAuthenticatorUnavailable =>
      'Authenticator codes aren\'t working right now. Use a recovery code.';

  @override
  String twoStepCodeInvalid(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tries left',
      one: '1 try left',
    );
    return 'That code didn\'t match. $_temp0.';
  }

  @override
  String twoStepLockedMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minutes',
      one: '1 minute',
    );
    return 'Too many tries. Try again in $_temp0.';
  }

  @override
  String twoStepLockedHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return 'Too many tries. Try again in $_temp0.';
  }

  @override
  String get twoStepLockedUseRecoveryCode =>
      'On this device you can still use a recovery code.';

  @override
  String get twoStepPendingExpired =>
      'That took too long. Please sign in again.';

  @override
  String get twoStepUnavailable =>
      'Two-step sign-in isn\'t available right now. Please try again later.';

  @override
  String get twoStepChallengeHeading => 'Code';

  @override
  String get securityHubTwoStepTitle => 'Two-step sign-in';

  @override
  String get securityHubTwoStepDescriptionOff =>
      'After you sign in, we also ask for a 6-⁠digit code from an authenticator app.';

  @override
  String securityHubTwoStepDescriptionOn(int count, String date) {
    return 'On since $date. Recovery codes left: $count.';
  }

  @override
  String get securityHubTwoStepOn => 'On.';

  @override
  String securityHubTwoStepOnSince(String date) {
    return 'On since $date.';
  }

  @override
  String securityHubTwoStepCodesLeft(int count) {
    return 'Recovery codes left: $count.';
  }

  @override
  String get securityHubTwoStepNeedsEmail => 'Add and confirm an email first.';

  @override
  String get securityHubTwoStepNeedsPassword => 'Add a password first.';

  @override
  String securityHubTwoStepPasswordTooNew(String date) {
    return 'Your password is new. You can turn this on after $date.';
  }

  @override
  String securityHubTwoStepPasswordCooldown(String date) {
    return 'A recent password reset prevents this change until $date.';
  }

  @override
  String securityHubTwoStepRecoveryResetDelay(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return 'If you cannot use your authenticator or recovery codes, email recovery takes at least $_temp0.';
  }

  @override
  String get securityHubTwoStepSetUpAction => 'Set up';

  @override
  String get securityHubTwoStepRecoveryCodesAction => 'Recovery codes';

  @override
  String get securityHubTwoStepTurnOffAction => 'Turn off';

  @override
  String get twoStepProtectsNote =>
      'This protects you if someone learns your password. It does not help if someone gets into your email.';

  @override
  String get twoStepSetupOldAppsWarning =>
      'Older versions of the app can\'t sign in once this is on. Update the app on your other devices first.';

  @override
  String get twoStepSetupSessionsNote =>
      'Turning this on signs out your other devices. This one stays signed in.';

  @override
  String get twoStepSetupScanTitle => 'Add art.kubus to your authenticator app';

  @override
  String get twoStepSetupScanBody =>
      'Scan the QR code, or copy the key and add it by hand.';

  @override
  String get twoStepSetupKeyBody =>
      'Copy the key and add it to your authenticator app by hand.';

  @override
  String get twoStepSetupCopyKey => 'Copy key';

  @override
  String get twoStepSetupOpenApp => 'Open authenticator app';

  @override
  String get twoStepSetupNoAppFound =>
      'No authenticator app opened. Copy the key and add it by hand.';

  @override
  String get twoStepSetupShowQr => 'Show QR code';

  @override
  String get twoStepSetupConfirmTitle => 'Enter the 6-⁠digit code';

  @override
  String get twoStepSetupTurnOn => 'Turn on';

  @override
  String get twoStepRecoveryCodesTitle => 'Save your recovery codes';

  @override
  String get twoStepRecoveryCodesBody =>
      'Each code works once when you can\'t use your phone. Keep them somewhere safe. We can\'t show them again.';

  @override
  String get twoStepRecoveryCodesCopyAll => 'Copy all';

  @override
  String get twoStepRecoveryCodesShare => 'Save or share';

  @override
  String get twoStepRecoveryCodesSaved => 'The codes are saved';

  @override
  String get twoStepRecoveryCodesLeaveTitle => 'Leave without saving?';

  @override
  String get twoStepRecoveryCodesLeaveBody =>
      'These codes will not be shown again.';

  @override
  String get twoStepChallengeNoPhone => 'I can\'t use my phone';

  @override
  String get twoStepRecoveryTitle => 'No phone and no codes?';

  @override
  String get twoStepRecoveryBodyDays =>
      'We can turn two-step sign-in off for you. To keep you safe this takes a few days, and we email you now. If you find your phone, sign in with a code and the request is cancelled.';

  @override
  String get twoStepRecoveryLimit =>
      'Too many reset requests. Try again later, or use a recovery code.';

  @override
  String twoStepRecoveryLimitUntil(String date) {
    return 'Too many reset requests. You can try again after $date, or use a recovery code.';
  }

  @override
  String get twoStepRecoveryBusy =>
      'That didn\'t go through. Try again in a moment.';

  @override
  String twoStepRecoveryBody(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return 'We can turn two-step sign-in off for you. To keep you safe this takes $_temp0, and we email you now. If you find your phone, sign in with a code and the request is cancelled.';
  }

  @override
  String get twoStepRecoveryStartAction => 'Start the reset';

  @override
  String twoStepRecoveryPending(String from, String until) {
    return 'You can finish the reset from $from until $until.';
  }

  @override
  String get twoStepRecoveryCompleteAction => 'Finish and sign in';

  @override
  String twoStepRecoveryBanner(String date) {
    return 'Someone asked to turn off two-step sign-in. It can be finished from $date.';
  }

  @override
  String get twoStepRecoveryCancelAction => 'Cancel the request';

  @override
  String get twoStepTurnOffTitle => 'Turn off two-step sign-in?';

  @override
  String get twoStepTurnOffBody => 'Enter your password and a current code.';

  @override
  String get twoStepCodesHeading => 'Codes';

  @override
  String get twoStepRecoveryHowToCancel =>
      'To stop it, sign in with a code or change your password.';

  @override
  String get twoStepRecoveryCodesLeaveAction => 'Leave';

  @override
  String get twoStepWrongPassword => 'That password didn\'t match.';

  @override
  String get twoStepSetupExpired =>
      'That took too long. Enter your password again.';

  @override
  String get twoStepSetupKeyLabel => 'Key';

  @override
  String get twoStepKeyCopied => 'Copied';

  @override
  String get twoStepRecoveryCodeLabel => 'Recovery code';

  @override
  String get twoStepNewCodesBody =>
      'Enter a current code. The new codes replace the old ones.';

  @override
  String get twoStepAddPasswordAction => 'Add a password';

  @override
  String get reauthSheetBody =>
      'This needs a sign-in from the last 10 minutes.';

  @override
  String get reauthSheetPasswordAction => 'Confirm with password';

  @override
  String get reauthSheetWalletAction => 'Sign with your wallet';

  @override
  String get reauthSheetOtherAction => 'Sign in another way';

  @override
  String get reauthSheetWrongAccount =>
      'That is a different account. Sign in with the one you are using now.';

  @override
  String get reauthSheetNoPassword =>
      'This account has no password. Choose “Sign in another way”.';

  @override
  String get twoStepResetGone =>
      'This reset is no longer waiting. You can start a new one.';

  @override
  String get reauthSheetFailed => 'We couldn\'t confirm it\'s you. Try again.';

  @override
  String get authSignInFirstForEmail =>
      'This account already exists. Sign in first, then add your email and password in Settings.';

  @override
  String get twoStepNewCodeAfterSignIn =>
      'You\'re signed in again. Enter a new code from your app. If you just used one, wait for the next.';

  @override
  String twoStepRecoveryNotReady(String date) {
    return 'You can finish this from $date.';
  }

  @override
  String get twoStepClipboardNote =>
      'The clipboard is cleared after 60 seconds.';

  @override
  String get twoStepClipboardNoteWhileOpen =>
      'While you stay in the app, we clear the clipboard after 60 seconds.';

  @override
  String get twoStepClipboardNoteWeb =>
      'Clear your clipboard after you paste it.';

  @override
  String get twoStepClipboardUnavailable =>
      'Not copied. This iPhone cannot protect it on the clipboard. Write it down or type it in by hand.';

  @override
  String get twoStepTooMany => 'Too many tries. Wait a little, then try again.';

  @override
  String get viewHistoryHeading => 'History';

  @override
  String get searchRecentHeading => 'You looked at these';

  @override
  String get viewHistoryEmptyBody =>
      'Artworks you open on this device appear here.';

  @override
  String viewHistoryElapsed(String elapsed) {
    return 'Viewed $elapsed';
  }

  @override
  String get viewHistoryYesterday => 'Yesterday';

  @override
  String get mapTaskNameDiscoverLocalArt => 'Discover local art';

  @override
  String get mapTaskNameVisitMuseums => 'Visit museums';

  @override
  String get mapTaskNameArExperiences => 'AR experiences';

  @override
  String get mapTaskNameArtistInteractions => 'Artist interactions';

  @override
  String get mapTaskNameBuildCollection => 'Build collection';

  @override
  String get mapTaskNameBecomeArMaster => 'Become AR master';

  @override
  String get mapTaskNameBecomeArtMaster => 'Become an art master';

  @override
  String get mapTaskNameCommunityLeader => 'Community leader';

  @override
  String get mapTaskNameArchiveSupporter => 'Archive supporter';

  @override
  String get mapTaskNameWeb3Patron => 'Web3 art patron';

  @override
  String get mapCardKindMural => 'Mural';

  @override
  String get mapCardKindPublicArt => 'Public art';

  @override
  String get mapCardKindStreetArt => 'Street art';

  @override
  String get mapNearbyLooking => 'Looking around…';

  @override
  String get mapNearbyLoadFailed => 'The places did not load.';

  @override
  String get mapNearbyNothingTitle => 'Nothing on this part of the map.';

  @override
  String get mapNearbyNothingHint => 'Move the map or change the filters.';

  @override
  String get mapNearbyNothingNearMeTitle => 'Nothing within this radius.';

  @override
  String get mapNearbyNothingNearMeHint =>
      'Try a larger radius or switch to the map area.';

  @override
  String creatorStepNumber(int step, int total) {
    return '$step of $total';
  }

  @override
  String get creatorInstitutionsReadFailed => 'Your institutions did not load.';

  @override
  String get artworkCreatorAttendanceShortNone => 'None';

  @override
  String get artworkCreatorAttendanceShortExisting => 'Existing badge';

  @override
  String get artworkCreatorAttendanceShortNew => 'New, with art.kubus';

  @override
  String get artworkCreatorCoverStandIn =>
      'A drawing stands here until you add a photo.';

  @override
  String get artworkCreatorOpenArtwork => 'Open artwork';

  @override
  String get artworkCreatorOptionalExtensionsPlain =>
      'Publish the artwork first, then add AR or spatial layers and attendance badges when they support the work.';

  @override
  String get userProfileLoadFailedBody => 'Check the connection and try again.';

  @override
  String get creatorLeaveTitle => 'Leave without saving?';

  @override
  String get creatorLeaveBody => 'What you typed here will be lost.';

  @override
  String get communityComposerLeaveBody =>
      'What you attached and the place will be removed. Your words stay.';

  @override
  String get creatorKeepEditing => 'Keep editing';

  @override
  String get creatorLeave => 'Leave';

  @override
  String get creatorStillSaving => 'Still publishing. Wait a moment.';

  @override
  String get eventCreatorWord => 'Event';

  @override
  String get eventCreatorStepBasicsHint =>
      'Institution, title, about, type, category';

  @override
  String get eventCreatorStepScheduleHint => 'Starts, ends, where';

  @override
  String get eventCreatorStepDetailsHint =>
      'Capacity, price, registration link, exhibitions, attendance badge';

  @override
  String get eventCreatorStepReviewHint => 'Everything once more, then save';

  @override
  String get eventCreatorNextSchedule => 'Next: date and time';

  @override
  String get eventCreatorNextDetails => 'Next: details';

  @override
  String get eventCreatorNextReview => 'Next: review';

  @override
  String get eventCreatorStarts => 'Starts';

  @override
  String get eventCreatorEnds => 'Ends';

  @override
  String get eventCreatorWhere => 'Where';

  @override
  String get eventCreatorCapacityHelp => 'Optional. How many people can come.';

  @override
  String get eventCreatorCapacityInvalid => 'Enter a whole number above zero.';

  @override
  String get eventCreatorPriceHelp =>
      'Leave it empty if you do not know the price yet.';

  @override
  String get eventCreatorPriceInvalid =>
      'Enter an amount, for example 12 or 12.50.';

  @override
  String get eventCreatorCurrency => 'Currency';

  @override
  String get eventCreatorFreeEntry => 'Free entry';

  @override
  String get eventCreatorLinkLabel => 'Registration link';

  @override
  String get eventCreatorLinkHelp =>
      'Optional. Where people sign up. It starts with https://.';

  @override
  String get eventCreatorLinkInvalid =>
      'Use a public link that starts with https://.';

  @override
  String get eventCreatorSoFar => 'So far';

  @override
  String get artworkCreatorStepBasics => 'Basics';

  @override
  String get artworkCreatorStepBasicsHint =>
      'Cover, photos, title, about, kind';

  @override
  String get artworkCreatorStepPlace => 'Place';

  @override
  String get artworkCreatorStepPlaceHint => 'Where it is on the map';

  @override
  String get artworkCreatorStepPublishHint => 'Tags, additions, review';

  @override
  String get artworkCreatorNextPlace => 'Next: place';

  @override
  String get artworkCreatorNextPublish => 'Next: publish';

  @override
  String get artworkCreatorDiscard => 'Discard';

  @override
  String get artworkCreatorCover => 'Cover';

  @override
  String get artworkCreatorChangeCover => 'Change cover';

  @override
  String get artworkCreatorMorePhotos => 'More photos';

  @override
  String get artworkCreatorMoveUp => 'Move up';

  @override
  String get artworkCreatorMoveDown => 'Move down';

  @override
  String get artworkCreatorCoverTooSmall =>
      'Cover image is too small. Minimum is 512px on the shortest side.';

  @override
  String get artworkCreatorCoverRatio =>
      'Cover aspect ratio is unsupported. Use a landscape image (e.g., 16:9 or 4:3).';

  @override
  String get artworkCreatorTitleHint => 'e.g. Mural at the river walk';

  @override
  String get artworkCreatorTitleRequired => 'Add a title.';

  @override
  String get artworkCreatorAboutLabel => 'About';

  @override
  String get artworkCreatorAboutHint =>
      'What should people notice, feel, or learn?';

  @override
  String get artworkCreatorAboutRequired => 'Add a description.';

  @override
  String get artworkCreatorKindLabel => 'Kind';

  @override
  String get artworkCreatorKindDigital => 'Digital art';

  @override
  String get artworkCreatorKindStreet => 'Street art';

  @override
  String get artworkCreatorKindSculpture => 'Sculpture';

  @override
  String get artworkCreatorKindPhotography => 'Photography';

  @override
  String get artworkCreatorKindGeneral => 'General';

  @override
  String get artworkCreatorKeepDraft => 'Keep as draft';

  @override
  String get artworkCreatorKeepDraftHelp =>
      'Only you see it until you publish.';

  @override
  String get artworkCreatorDraftOnlyDao =>
      'Draft mode is enforced until DAO approval.';

  @override
  String get artworkCreatorInvite => 'Invite collaborators';

  @override
  String get artworkCreatorInviteHelp => 'They can edit with you.';

  @override
  String artworkCreatorInvitesPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pending',
      zero: 'None pending',
    );
    return '$_temp0';
  }

  @override
  String get artworkCreatorAfterPublishing =>
      'After publishing: AR marker and spatial archive.';

  @override
  String get artworkCreatorAfterPublishingWeb3 =>
      'After publishing: AR marker, spatial archive and digital edition (devnet).';

  @override
  String get artworkCreatorAfterTitle => 'After publishing';

  @override
  String get artworkCreatorAfterLead =>
      'Publish the artwork first, then add what supports it.';

  @override
  String get artworkCreatorAfterAr => 'AR marker';

  @override
  String get artworkCreatorAfterArHelp => 'Generate or upload one';

  @override
  String get artworkCreatorAfterSpatial => 'Spatial archive';

  @override
  String get artworkCreatorAfterSpatialHelp => 'Layers captured on site';

  @override
  String get artworkCreatorAfterEdition => 'Digital edition';

  @override
  String get artworkCreatorAfterEditionHelp => 'Devnet only · needs a wallet';

  @override
  String get artworkCreatorAddLocation => 'Add location now';

  @override
  String get artworkCreatorAddLocationHelp =>
      'You can turn this on later and pin it to the map.';

  @override
  String get artworkCreatorMapHint => 'Tap the map to set the pin.';

  @override
  String get artworkCreatorPlaceName => 'Place name';

  @override
  String get artworkCreatorPlaceNameHint => 'e.g. River Walk, Downtown';

  @override
  String get artworkCreatorLatitude => 'Latitude';

  @override
  String get artworkCreatorLongitude => 'Longitude';

  @override
  String get artworkCreatorReview => 'Review';

  @override
  String get artworkCreatorUntitled => 'Untitled';

  @override
  String get artworkCreatorNotSet => 'Not set';

  @override
  String get artworkCreatorPhotos => 'Photos';

  @override
  String artworkCreatorPhotoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
      zero: 'None',
    );
    return '$_temp0';
  }

  @override
  String get artworkCreatorOn => 'On';

  @override
  String get artworkCreatorOff => 'Off';

  @override
  String get artworkCreatorTags => 'Tags';

  @override
  String get artworkCreatorTagsHint =>
      'comma-separated (e.g. community, mural, river)';

  @override
  String artworkCreatorPublishing(int percent) {
    return 'Publishing… $percent%';
  }

  @override
  String get artworkCreatorSaveDraft => 'Save draft';

  @override
  String get artworkCreatorSignInToPublish =>
      'Sign in to publish. What you entered stays here.';

  @override
  String get artworkCreatorLive => 'Your artwork is live.';

  @override
  String get artworkCreatorSavedDraft => 'Saved as a draft. Only you see it.';

  @override
  String get artworkCreatorArtworkId => 'Artwork ID';

  @override
  String get artworkCreatorClaimLink => 'Claim link';

  @override
  String get walkAroundAction => 'Walk around it';

  @override
  String walkProgress(String loaded, String total) {
    return '$loaded of $total MB';
  }

  @override
  String walkProgressUnknown(String loaded) {
    return '$loaded MB';
  }

  @override
  String get walkStartAgain => 'Start again';

  @override
  String get walkDragHint => 'Drag to walk around';

  @override
  String walkFinestWithSize(String size) {
    return 'Load the finest version, $size';
  }

  @override
  String get walkFinest => 'Load the finest version';

  @override
  String get walkFinestQuestionTitle => 'Load the finest version?';

  @override
  String walkFinestQuestionBody(String size) {
    return 'It is about $size. Best on Wi-Fi.';
  }

  @override
  String get walkFinestQuestionLoad => 'Load';

  @override
  String walkScannedOn(String date) {
    return 'Scanned on $date';
  }

  @override
  String get walkFailed => 'The 3D view could not be opened.';

  @override
  String get walkFinestFailed => 'The finest version could not be loaded.';

  @override
  String walkStageLabel(String title) {
    return '3D view of $title';
  }

  @override
  String get walkPlaceLeft => 'Left of the work';

  @override
  String get walkPlaceFront => 'In front of the work';

  @override
  String get walkPlaceRight => 'Right of the work';

  @override
  String get scanAnswerLine => 'A 3D view of this work is waiting for your yes';

  @override
  String get scanAnswerWord => 'Your yes';

  @override
  String get scanAnswerIntroOwn =>
      'This is the 3D view we made from your photographs. Walk around it. If it is right, say yes.';

  @override
  String get scanAnswerIntroOther =>
      'This is the 3D view we made of this work. Walk around it. If it is right, say yes.';

  @override
  String get scanAnswerScannedOn => 'Scanned on';

  @override
  String get scanAnswerBy => 'By';

  @override
  String scanAnswerFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Files',
      one: 'File',
    );
    return '$_temp0';
  }

  @override
  String get scanAnswerMeansTitle => 'What your yes means';

  @override
  String get scanAnswerMeansSee =>
      'People can see it and walk around it on kubus and its websites.';

  @override
  String get scanAnswerMeansDownload => 'People can download the file.';

  @override
  String get scanAnswerMeansCopies =>
      'Copies are kept on a public file network and cannot be called back from there.';

  @override
  String get scanAnswerMeansCheck =>
      'A person at kubus checks it once more before anyone sees it.';

  @override
  String get scanAnswerTerms => 'Terms';

  @override
  String scanAnswerFinest(String size) {
    return 'Open the finest version too, $size';
  }

  @override
  String get scanAnswerComputer =>
      'Open this page on a computer to see the finest version.';

  @override
  String get scanAnswerTick => 'I took these photographs myself.';

  @override
  String get scanAnswerYes => 'Yes, show it';

  @override
  String get scanAnswerNotYet => 'Not yet';

  @override
  String get scanAnswerNoteLabel => 'What should change?';

  @override
  String get scanAnswerNeedView => 'Open the 3D view first.';

  @override
  String get scanAnswerNeedFinest => 'Open the finest version first.';

  @override
  String get scanAnswerNeedTick => 'Tick the line about the photographs first.';

  @override
  String get scanAnswerThanksYes =>
      'Thank you. We check it now, then it goes live.';

  @override
  String get scanAnswerThanksNo =>
      'Thank you. We will change it and ask again.';

  @override
  String get scanAnswerLive => 'It is live.';

  @override
  String get scanAnswerSeeWork => 'See the work';

  @override
  String get scanAnswerChanged =>
      'It has changed since you opened it. Look again.';

  @override
  String get scanAnswerUnavailable => 'This page is not available.';

  @override
  String get scanAnswerCannot => 'It cannot be published at the moment.';

  @override
  String get scanAnswerNotSent => 'We could not send it. Try again.';

  @override
  String get scanAnswerTooMany => 'Too many tries. Wait a moment.';

  @override
  String get scanAnswerLost => 'The connection was lost.';

  @override
  String get scanAnswerSignIn => 'Sign in to see the 3D view of your work.';

  @override
  String get pushOfferAcceptedTitle => 'Your offer was accepted';

  @override
  String pushOfferAcceptedBody(String title) {
    return 'Your offer for \"$title\" was accepted';
  }

  @override
  String get pushSaleTitle => 'Sold';

  @override
  String pushSaleBody(String title, String amount) {
    return 'You sold \"$title\" for $amount SOL';
  }

  @override
  String get downloadViewInArWord => 'View in AR';

  @override
  String get downloadViewInArHeading => 'See it where you stand.';

  @override
  String get downloadViewInArSentence =>
      'AR needs a phone camera. Get the app, or keep browsing here.';

  @override
  String get downloadTestBuildButton => 'Get the test build';

  @override
  String get downloadTestBuildNote =>
      'For Android. Opens the releases page on GitHub.';

  @override
  String get pushChannelArNearbyName => 'Art near you';

  @override
  String get pushChannelArNearbyDescription =>
      'Works you can see in AR around you.';

  @override
  String get pushChannelCommunityName => 'Community';

  @override
  String get pushChannelCommunityDescription => 'Posts, comments and likes.';

  @override
  String get pushChannelFindsName => 'Finds';

  @override
  String get pushChannelFindsDescription => 'Your finds.';

  @override
  String get pushChannelFollowersName => 'Followers';

  @override
  String get pushChannelFollowersDescription => 'New people following you.';

  @override
  String get pushChannelInvitesName => 'Invites';

  @override
  String get pushChannelInvitesDescription => 'Invitations to work together.';

  @override
  String get pushChannelTradingName => 'Offers and sales';

  @override
  String get pushChannelTradingDescription =>
      'Offers on your works and finished sales.';

  @override
  String get pushChannelAchievementsName => 'Your badges';

  @override
  String get pushChannelAchievementsDescription => 'Badges you unlock.';

  @override
  String get pushChannelReactionsName => 'Likes and comments';

  @override
  String get pushChannelReactionsDescription =>
      'Likes, comments and shares on your posts.';

  @override
  String get pushChannelCollectionsName => 'Your collections';

  @override
  String get pushChannelCollectionsDescription =>
      'News about collections and your works in them.';

  @override
  String get pushChannelSystemName => 'App notices';

  @override
  String get pushChannelSystemDescription =>
      'Important notices about your account and the app.';

  @override
  String get pushChannelAuctionsName => 'Auction news';

  @override
  String get pushChannelAuctionsDescription => 'Bids and results of auctions.';

  @override
  String get pushChannelSharedWorkName => 'Shared work';

  @override
  String get pushChannelSharedWorkDescription =>
      'Changes in projects you work on with others.';

  @override
  String get pushChannelArEventsName => 'AR events';

  @override
  String get pushChannelArEventsDescription => 'Events you can join in AR.';

  @override
  String get pushChannelChallengesName => 'New challenges';

  @override
  String get pushChannelChallengesDescription =>
      'Challenges and their results.';

  @override
  String get pushChannelStakingName => 'Staking news';

  @override
  String get pushChannelStakingDescription => 'Changes to your staked tokens.';

  @override
  String get helpTitle => 'Help';

  @override
  String get helpWriteTitle => 'Write';

  @override
  String get helpFixTitle => 'Fix';

  @override
  String get helpRepliesTitle => 'Replies';

  @override
  String get helpAddDetails => 'Add details';

  @override
  String get reportsTitle => 'Reports';

  @override
  String get reportsNothing =>
      'No decision is about you and you have not reported anything.';

  @override
  String get reportsSent => 'Sent';

  @override
  String get reportsDiscardTitle => 'Leave without sending?';

  @override
  String get reportsDiscardBody => 'What you typed will be lost.';

  @override
  String get reportsDiscardLeave => 'Leave';

  @override
  String reportsCharactersLeft(int count) {
    return '$count characters left';
  }

  @override
  String get accountClosureCheckReceipt => 'Check this receipt';

  @override
  String get closureTitle => 'Closure';

  @override
  String get badgesTitle => 'Badges';

  @override
  String badgesOfTotal(int total) {
    return 'of $total';
  }

  @override
  String badgesOnTheWay(String done, String needed) {
    return '$done of $needed';
  }

  @override
  String badgesEarnedOn(String date) {
    return 'Earned $date';
  }

  @override
  String get badgesLoadFailed => 'This did not load.';

  @override
  String get badgesSignedOutTitle => 'A badge for what you see and do.';

  @override
  String get badgesSignedOutBody => 'Sign in to see yours.';

  @override
  String promotionBuilderStepSpoken(int step, int total) {
    return 'Step $step of $total';
  }

  @override
  String get pushAchievementFirstArtworkTitle => 'First artwork';

  @override
  String get achievementDescriptionFirstDiscovery =>
      'Discover your first artwork';

  @override
  String achievementDescriptionArtExplorer(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Discover $count artworks',
      one: 'Discover $count artwork',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionArtMaster(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Discover $count artworks',
      one: 'Discover $count artwork',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionArtLegend(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Discover $count artworks',
      one: 'Discover $count artwork',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstArView =>
      'View your first artwork in AR';

  @override
  String achievementDescriptionArEnthusiast(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'View $count artworks in AR',
      one: 'View $count artwork in AR',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionArPro(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'View $count artworks in AR',
      one: 'View $count artwork in AR',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstNftMint =>
      'Create your first digital edition';

  @override
  String achievementDescriptionNftCollector(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hold $count digital editions',
      one: 'Hold $count digital edition',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionNftTrader(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Complete $count digital edition actions',
      one: 'Complete $count digital edition action',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstPost =>
      'Write your first community post';

  @override
  String achievementDescriptionInfluencer(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Get $count likes on your posts',
      one: 'Get $count like on your posts',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionCommunityBuilder(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Have $count followers',
      one: 'Have $count follower',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstLike => 'Like your first post';

  @override
  String achievementDescriptionPopularCreator(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Get $count likes on one post',
      one: 'Get $count like on one post',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstComment => 'Leave your first comment';

  @override
  String achievementDescriptionCommentator(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Leave $count comments',
      one: 'Leave $count comment',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstTrade =>
      'Complete your first digital edition exchange';

  @override
  String achievementDescriptionSmartTrader(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Make a profit on $count trades',
      one: 'Make a profit on $count trade',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionMarketMaster(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Complete $count trades',
      one: 'Complete $count trade',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionEarlyAdopter => 'Join during the beta';

  @override
  String get achievementDescriptionBetaTester => 'Help test the app';

  @override
  String achievementDescriptionArtSupporter(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Support $count artists',
      one: 'Support $count artist',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionEventAttendee => 'Attend a special event';

  @override
  String get achievementDescriptionGalleryVisitor => 'Visit a partner gallery';

  @override
  String get achievementDescriptionWorkshopParticipant =>
      'Take part in an AR workshop';

  @override
  String get achievementDescriptionStreetArtSpotter =>
      'Add your first street artwork to the map';

  @override
  String achievementDescriptionStreetArtScout(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count street artworks to the map',
      one: 'Add $count street artwork to the map',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionStreetArtCurator(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count street artworks to the map',
      one: 'Add $count street artwork to the map',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionStreetArtPatron(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count street artworks to the map',
      one: 'Add $count street artwork to the map',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstArtwork => 'Create your first artwork';

  @override
  String get pushAchievementGoodEyeTitle => 'Good eye';

  @override
  String get pushAchievementArtMuseumTitle => 'Your own museum';

  @override
  String get badgesEarned => 'Earned';

  @override
  String badgesNotEarned(String progress) {
    return 'Not earned yet, $progress';
  }

  @override
  String get badgesStartHere => 'Start here';

  @override
  String badgesNewest(String name) {
    return 'Newest: $name';
  }

  @override
  String badgesNextIn(String series) {
    return 'Next in $series';
  }

  @override
  String badgesStandsOnSteps(String steps) {
    String _temp0 = intl.Intl.selectLogic(
      steps,
      {
        'one': 'stands on one step of five',
        'two': 'stands on two steps of five',
        'three': 'stands on three steps of five',
        'four': 'stands on four steps of five',
        'other': 'stands on five steps of five',
      },
    );
    return '$_temp0';
  }

  @override
  String get badgeRarityCommon => 'Common';

  @override
  String get badgeRarityUncommon => 'Uncommon';

  @override
  String get badgeRarityRare => 'Rare';

  @override
  String get badgeRarityExceptional => 'Exceptional';

  @override
  String get badgeRarityLegendary => 'Legendary';

  @override
  String get badgeSeriesFound => 'Found';

  @override
  String get badgeSeriesMapped => 'Put on the map';

  @override
  String get badgeSeriesSeenInAr => 'Seen in AR';

  @override
  String get badgeSeriesTogether => 'Together';

  @override
  String get badgeSeriesAttended => 'Been there';

  @override
  String get badgeSeriesMade => 'Made by you';

  @override
  String badgeEarnedFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You have found $count works of art.',
      one: 'You have found $count work of art.',
    );
    return '$_temp0';
  }

  @override
  String badgeEarnedMapped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You have added $count works of street art.',
      one: 'You have added $count work of street art.',
    );
    return '$_temp0';
  }

  @override
  String badgeEarnedSeenInAr(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You have opened $count works in AR.',
      one: 'You have opened $count work in AR.',
    );
    return '$_temp0';
  }

  @override
  String get badgeEarnedFirstLike => 'You have given your first like.';

  @override
  String get badgeEarnedFirstComment => 'You have left your first comment.';

  @override
  String get badgeEarnedFirstPost => 'You have written your first post.';

  @override
  String badgeEarnedComments(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You have left $count comments.',
      one: 'You have left $count comment.',
    );
    return '$_temp0';
  }

  @override
  String badgeEarnedPostLikes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'One of your posts reached $count likes.',
      one: 'One of your posts reached $count like.',
    );
    return '$_temp0';
  }

  @override
  String badgeEarnedLikes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Your posts reached $count likes.',
      one: 'Your posts reached $count like.',
    );
    return '$_temp0';
  }

  @override
  String badgeEarnedFollowers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You reached $count followers.',
      one: 'You reached $count follower.',
    );
    return '$_temp0';
  }

  @override
  String get badgeEarnedEvent => 'You have been to an event.';

  @override
  String get badgeEarnedGallery => 'You have visited a gallery.';

  @override
  String get badgeEarnedWorkshop => 'You have taken part in a workshop.';

  @override
  String badgeUnlockedToast(String title, String extra) {
    return 'Badge unlocked\n$title$extra';
  }

  @override
  String get foundTitle => 'Found';

  @override
  String foundCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'works found',
      one: 'work found',
    );
    return '$_temp0';
  }

  @override
  String foundRecorded(String date) {
    return 'Visit recorded, $date';
  }

  @override
  String get foundNewBadge => 'New badge';

  @override
  String foundStep(String step) {
    String _temp0 = intl.Intl.selectLogic(
      step,
      {
        's1': 'Your first find',
        's5': 'Your fifth find',
        's10': 'Your tenth find',
        's50': 'Your fiftieth find',
        's100': 'Your hundredth find',
        's1000': 'Your thousandth find',
        'other': '',
      },
    );
    return '$_temp0';
  }

  @override
  String get foundBackToWork => 'Back to the work';

  @override
  String get foundBackToMap => 'Back to the map';

  @override
  String get hubTitle => 'Hub';

  @override
  String get hubApprovedInstitution => 'Approved institution';

  @override
  String get hubCubeEvents => 'Events';

  @override
  String get hubCubeReach => 'Reach';

  @override
  String get reachWhose => 'Events and exhibitions your account hosts';

  @override
  String get reachInAll => 'In all';

  @override
  String get reachViewsProgramme => 'views of events and exhibitions';

  @override
  String get reachViewsAll => 'views of your public work';

  @override
  String get reachOverTime => 'Over time';

  @override
  String get reachThisPeriod => 'This period';

  @override
  String get reachBefore => 'Before';

  @override
  String get reachChange => 'Change';

  @override
  String get reachAverage => 'Average';

  @override
  String get reachBusiest => 'Busiest';

  @override
  String get reachActive => 'Active periods';

  @override
  String get reachWhere => 'Where the views are';

  @override
  String get reachShareNumbers => 'Share the numbers';

  @override
  String get reachExportCsv => 'Export as CSV';

  @override
  String get reachNothing => 'Nothing counted yet.';

  @override
  String get reachNeedsAccount => 'Numbers are not ready for this account yet.';

  @override
  String get reachNoSeries => 'Time data is not available yet.';

  @override
  String reachActiveCount(int active, int total) {
    return '$active of $total';
  }

  @override
  String get reachExhibitionWorks => 'works in exhibitions';

  @override
  String get reachNotAvailable => 'Not available';

  @override
  String reachDateRange(Object start, Object end) {
    return 'From $start to $end';
  }

  @override
  String reachColumnSemantics(Object period, int count) {
    return '$period: $count';
  }

  @override
  String get reachPeriod24h => '24 hours';

  @override
  String get reachPeriod7d => '7 days';

  @override
  String get reachPeriod30d => '30 days';

  @override
  String get reachPeriod90d => '90 days';

  @override
  String get reachPeriod1y => '1 year';

  @override
  String get reachEventsLabel => 'Events';

  @override
  String get reachExhibitionsLabel => 'Exhibitions';

  @override
  String get reachWorksLabel => 'Works';

  @override
  String get reachPostsLabel => 'Posts';

  @override
  String get hubCubeNew => 'New';

  @override
  String get hubNewEvent => 'New event';

  @override
  String get hubNewExhibition => 'New exhibition';

  @override
  String get hubMarkers => 'Markers on the map';

  @override
  String hubPromote(String name) {
    return 'Promote $name';
  }

  @override
  String hubNewCount(int count) {
    return '$count new';
  }

  @override
  String hubExhibitionWorks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Exhibition · $count works',
      one: 'Exhibition · $count work',
    );
    return '$_temp0';
  }

  @override
  String hubUntil(String date) {
    return 'till $date';
  }

  @override
  String get hubLoadFailed => 'This did not load.';

  @override
  String get hubOpenTitle => 'Do you run an art place?';

  @override
  String get hubOpenText =>
      'Claim its page or ask for a new one. Then add exhibitions and events, and see how often they are viewed.';

  @override
  String get hubFindPlace => 'Find your place';

  @override
  String get hubAskPage => 'Ask for a new page';

  @override
  String get hubEditorChecks =>
      'An editor checks every request. You do not need a wallet.';

  @override
  String get hubWaiting => 'Waiting for review';

  @override
  String get hubWithdraw => 'Withdraw the request';

  @override
  String get hubRequestsWaiting => 'Your requests are waiting for review.';

  @override
  String get introHelloTitle => 'Hello';

  @override
  String get introNewAccountTitle => 'New account';

  @override
  String get introAlmostTitle => 'Almost';

  @override
  String get introHelloHeadline =>
      'Art is everywhere. Find it, keep it, add what you see.';

  @override
  String get introHelloBenefitMap =>
      'Public art, places and events around you, on one map.';

  @override
  String get introHelloBenefitWorks =>
      'Works that live in AR, where they were placed.';

  @override
  String get introHelloBenefitFeed =>
      'The artists and places you follow, in one feed.';

  @override
  String get introHelloMakeAccount => 'Make an account';

  @override
  String get introHelloExistingAccount => 'I already have an account';

  @override
  String get introHelloLookAround => 'Look around first';

  @override
  String get introHelloCloseAccount =>
      'Closing an account? See how far along it is';

  @override
  String introHelloActionSaved(Object work) {
    return '$work is saved.';
  }

  @override
  String introHelloActionLiked(Object work) {
    return 'You liked $work.';
  }

  @override
  String introHelloActionFollowed(Object work) {
    return 'You follow $work.';
  }

  @override
  String get introHelloActionCommented => 'You can send your comment now.';

  @override
  String get introHelloActionContributed =>
      'You can finish your contribution now.';

  @override
  String introHelloActionSupported(Object work) {
    return 'You support $work.';
  }

  @override
  String get introHelloActionContact => 'You can send your message now.';

  @override
  String get introHelloActionBug => 'You can send your report now.';

  @override
  String get introHelloActionReply => 'You can send your reply now.';

  @override
  String get introHelloActionClaimInstitution =>
      'The institution claim form is ready.';

  @override
  String get introHelloActionClaimMarker => 'The marker claim form is ready.';

  @override
  String get introHelloActionAddMarker => 'The new marker form is ready.';

  @override
  String get introHelloWaitHeadline => 'One thing left: confirm your e‑mail.';

  @override
  String get introActionWaitComment =>
      'After you confirm your e‑mail, you can send your comment.';

  @override
  String get introActionWaitContribute =>
      'After you confirm your e‑mail, you can finish your contribution.';

  @override
  String get introActionWaitSupportContact =>
      'After you confirm your e‑mail, you can send your message.';

  @override
  String get introActionWaitSupportBug =>
      'After you confirm your e‑mail, you can send your report.';

  @override
  String get introActionWaitSupportReply =>
      'After you confirm your e‑mail, you can send your reply.';

  @override
  String get introActionWaitClaimInstitution =>
      'After you confirm your e‑mail, the claim form opens.';

  @override
  String get introActionWaitClaimMarker =>
      'After you confirm your e‑mail, the claim form opens.';

  @override
  String get introActionWaitAddMarker =>
      'After you confirm your e‑mail, the new marker form opens.';

  @override
  String introHelloWaitSaved(Object work) {
    return 'Then we save $work.';
  }

  @override
  String get introHelloSavedDetail => 'It waits for you under Saved.';

  @override
  String get introContinue => 'Continue';

  @override
  String get introYouTitle => 'You';

  @override
  String get introYouGroup => 'Choose how you take part';

  @override
  String get introYouLook => 'I look';

  @override
  String get introYouLookSubtitle => 'Art lover';

  @override
  String get introYouLookDescription =>
      'Find art near you, keep it, and follow the people who make it.';

  @override
  String get introYouMake => 'I make';

  @override
  String get introYouMakeSubtitle => 'Artist or collective';

  @override
  String get introYouMakeDescription =>
      'Put your work on the map, with your name beside it.';

  @override
  String get introYouShow => 'I show';

  @override
  String get introYouShowSubtitle => 'Museum, gallery, space';

  @override
  String get introYouShowDescription =>
      'Your programme on the map, your team in one place.';

  @override
  String get introYouSettings => 'You can change this in Settings.';

  @override
  String get introYouRequired => 'Choose one option to continue.';

  @override
  String introStepAnnouncement(Object step, Object count) {
    return 'Step $step of $count';
  }

  @override
  String get introProfileTitle => 'Profile';

  @override
  String get introProfilePhoto => 'Profile photo';

  @override
  String get introProfileAddPhoto => 'Add a photo';

  @override
  String get introProfileName => 'Name';

  @override
  String get introProfileUsername => 'Username';

  @override
  String get introProfileAbout => 'About you';

  @override
  String get introProfileAboutHint => 'Two sentences are plenty.';

  @override
  String get introProfilePractice => 'What do you work with?';

  @override
  String get introProfileYears => 'Years active';

  @override
  String get introProfileWebsite => 'Website';

  @override
  String get introProfileSave => 'Save and continue';

  @override
  String get introProfileLater => 'Later';

  @override
  String get introApprovalTitle => 'Approval';

  @override
  String get introApprovalBody =>
      'Tell the editors about your work. A person reads it. Once it is approved, your profile says you are an artist here.';

  @override
  String get introApprovalPortfolio => 'Website or portfolio';

  @override
  String get introApprovalFocus => 'What do you work with?';

  @override
  String get introApprovalFocusHint => 'Murals, sound, stone …';

  @override
  String get introApprovalStatement => 'About your work';

  @override
  String get introApprovalPending => 'Your request is with the editors.';

  @override
  String get introApprovalApproved => 'Your artist profile is approved.';

  @override
  String get introApprovalSend => 'Send';

  @override
  String get introApprovalLater => 'Later, from the Studio';

  @override
  String get introAllowTitle => 'Allow';

  @override
  String get introAllowLocation => 'Location';

  @override
  String get introAllowLocationDescription =>
      'To show the art that is near you.';

  @override
  String get introAllowNotifications => 'Notifications';

  @override
  String get introAllowNotificationsDescription =>
      'When someone you follow opens something.';

  @override
  String get introAllowNotNeeded =>
      'Neither is needed. You can change both in Settings.';

  @override
  String get introAllowStateNotAsked => 'Not asked';

  @override
  String get introAllowStateAllowed => 'Allowed';

  @override
  String get introAllowStateRefused => 'Not allowed';

  @override
  String get introAllowStateUnavailable => 'Not available';

  @override
  String get introAllowAsk => 'Allow';

  @override
  String get introAllowOpenMap => 'Open the map';

  @override
  String get introAllowContinue => 'Continue';

  @override
  String introAllowBackToWork(Object work) {
    return 'Back to $work';
  }

  @override
  String get introNotLoaded => 'This did not load.';

  @override
  String introActionWaitLine(Object action, Object work) {
    return 'After you confirm your e‑mail, we’ll finish $action $work.';
  }

  @override
  String get introActionSaving => 'saving';

  @override
  String get introActionLiking => 'liking';

  @override
  String get introActionFollowing => 'following';

  @override
  String accountTermsSentence(String terms, String privacy) {
    return 'By making an account you accept the $terms and the $privacy.';
  }

  @override
  String get accountTermsTerms => 'Terms';

  @override
  String get accountTermsPrivacy => 'Privacy policy';

  @override
  String get introActionTargetFallback => 'this item';

  @override
  String get introActionPostFallback => 'this post';

  @override
  String introHelloBackToWork(Object work) {
    return 'Back to $work';
  }

  @override
  String get introWalletTitle => 'Wallet';

  @override
  String get introWalletCreate => 'Create a wallet';

  @override
  String get introWalletConnect => 'Connect a wallet';

  @override
  String get introWalletLater => 'Continue without a wallet';

  @override
  String get introWalletBackupTitle => 'Back up your wallet';

  @override
  String get introWalletPhrase => 'Recovery phrase';

  @override
  String get introWalletStorePhrase =>
      'Keep your recovery phrase somewhere safe and offline.';

  @override
  String get introWalletBackupDone => 'Backup complete';

  @override
  String get introWalletBackupLater => 'I’ll do this later';

  @override
  String get introActionFailed => 'This did not work.';

  @override
  String get introYouSaveFailed => 'We could not save this choice.';

  @override
  String get introProfileSaveFailed => 'The profile could not be saved.';

  @override
  String get introApprovalSendFailed => 'The application could not be sent.';

  @override
  String get introAllowLocationFailed => 'Location could not be allowed.';

  @override
  String get introAllowNotificationsFailed =>
      'Notifications could not be allowed.';

  @override
  String get introAllowMapFailed => 'The map did not open.';

  @override
  String get introWalletFailed => 'Wallet setup failed.';

  @override
  String get introWalletBackupFailed => 'Backup failed.';

  @override
  String get introApprovalInstitutionLater => 'Later, from the Hub';

  @override
  String get introWalletBackupShow => 'Show';

  @override
  String get introWalletBackupNotDone => 'Not done';

  @override
  String eventDetailEntryPrice(String price) {
    return 'Entry $price';
  }

  @override
  String eventDetailCapacity(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# people',
      one: '# person',
    );
    return 'Up to $_temp0';
  }

  @override
  String get eventDetailRegister => 'Sign up';

  @override
  String eventDetailRegisterOpens(String host) {
    return 'Opens $host';
  }

  @override
  String get introActionBeforeMethod =>
      'What you started is kept. It goes on once you have an account.';

  @override
  String get profileCoverPlacementTitle => 'Cover picture';

  @override
  String get profileCoverPlacementInstruction =>
      'Zoom in, then drag either picture.';

  @override
  String get profileCoverPlacementDesktop => 'Desktop';

  @override
  String get profileCoverPlacementPhone => 'Phone';

  @override
  String get profileCoverPlacementZoom => 'Zoom';

  @override
  String get profileCoverPlacementShowSafeArea => 'Show safe area';

  @override
  String get profileCoverPlacementSharedHelp =>
      'Both views share one cover. Try 1920 × 1080.';

  @override
  String get profileCoverPlacementReset => 'Reset';

  @override
  String get profileCoverPlacementUseCover => 'Use cover';

  @override
  String get profileCoverPlacementMoving =>
      'Moving pictures keep their own crop.';

  @override
  String get profileCoverPlacementSmall =>
      'This picture is small and may look soft.';

  @override
  String get gangTipBillyClosedMonday =>
      'Closed on Mondays. Finally, an institution with values.';

  @override
  String get gangTipBillyHasLift =>
      'There\'s a lift. I have three legs. I notice these things.';

  @override
  String get gangTipBillyOpen =>
      'It\'s open. I\'ll be right here. I\'m always right here.';

  @override
  String get gangTipBillyNoHours =>
      'No opening hours yet. I\'m closed most days myself.';

  @override
  String get gangTipRolliOpenMonday => 'Open on a Monday. Don\'t tell Billy.';

  @override
  String get gangTipRolliClosed =>
      'Closed today. We\'ll wait. We\'re good at it.';

  @override
  String get gangTipRolliFreeEntry => 'Free entry. Even Billy can afford it.';

  @override
  String get gangTipRolliNoHours =>
      'No opening hours yet. I\'d ask, but I\'ve just sat down.';

  @override
  String get gangTipBothLastEntrySoon =>
      'Last entry in twenty minutes. For Billy that\'s a sprint.';

  @override
  String get gangTipBothJustOpened => 'The door is open. Billy, act employed.';

  @override
  String savedItemsFactUntil(String date) {
    return 'Until $date';
  }
}
