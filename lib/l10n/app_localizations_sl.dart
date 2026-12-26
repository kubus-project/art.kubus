// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Slovenian (`sl`).
class AppLocalizationsSl extends AppLocalizations {
  AppLocalizationsSl([String locale = 'sl']) : super(locale);

  @override
  String get arNearbyArtworksTitle => 'Umetnine v bližini';

  @override
  String get homeBoardPeople => 'Ljudje';

  @override
  String get homeBoardStudio => 'Atelje';

  @override
  String homeBoardDistance(int meters) {
    return '$meters m';
  }

  @override
  String get homeBoardLately => 'Zadnje dejavnosti';

  @override
  String get homeBoardNumbers => 'Tvoje številke';

  @override
  String get homeBoardNear => 'Blizu';

  @override
  String get homeNearLocating => 'Določam tvojo lokacijo …';

  @override
  String get homeNearLoading => 'Iščem umetnine v krogu 5 km …';

  @override
  String get homeNearChooseArea =>
      'Za prikaz umetnin v bližini uporabi svojo lokacijo ali približaj zemljevid.';

  @override
  String get homeNearEmpty =>
      'V krogu 5 km ni javno dostopnih umetnin. Na zemljevidu so tudi prizorišča in dogodki.';

  @override
  String get homeFollowGuest =>
      'Sledi ljudem in prizoriščem, pa se njihove objave in dogodki zberejo tukaj.';

  @override
  String homeFollowRepostOf(String name) {
    return 'Ponovna objava: $name';
  }

  @override
  String get homeFollowRepost => 'Ponovna objava';

  @override
  String get homeExploreCommunity => 'Razišči skupnost';

  @override
  String get homeBoardFollow => 'Sledim';

  @override
  String get homeBoardOnMap => 'Na zemljevidu';

  @override
  String get homeBoardFind => 'Poišči več';

  @override
  String get institutionFollowVenue => 'Sledi prizorišču';

  @override
  String get institutionUnfollowVenue => 'Nehaj slediti prizorišču';

  @override
  String get homeFollowedVenueEventsError =>
      'Dogodkov na prizoriščih, ki jim slediš, ni bilo mogoče naložiti.';

  @override
  String get homeFollowsPartialNotice =>
      'Osebe, ki jim slediš, se tu morda ne prikažejo, dokler česa ne objavijo.';

  @override
  String get homeBoardArrange => 'Uredi domačo stran';

  @override
  String get homeBoardWeek => 'Ta teden';

  @override
  String get homeDesktopWeek => 'Teden';

  @override
  String get homeBoardTakeALook => 'Oglej si delo';

  @override
  String get homeBoardToday => 'Danes';

  @override
  String get homeBoardPast => 'Pretekli';

  @override
  String get homeBoardClosing => 'Kmalu konec';

  @override
  String get homeBoardNow => 'V teku';

  @override
  String get homeBoardLastDay => 'Zadnji dan';

  @override
  String homeBoardAllWeek(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vseh $count dogodkov ta teden',
      few: 'Vsi $count dogodki ta teden',
      two: 'Oba dogodka ta teden',
      one: '$count dogodek ta teden',
    );
    return '$_temp0';
  }

  @override
  String get homeBoardNoEvents => 'Za ta izbor ni dogodkov.';

  @override
  String get homeBoardLabs => 'Laboratorij na omrežju devnet';

  @override
  String get homeBoardLabsShort => 'Laboratorij, devnet';

  @override
  String get homeBoardCollect => 'Arhiviraj in zbiraj';

  @override
  String get homeBoardProposals => 'Predlogi';

  @override
  String get homeBoardTrending => 'Priljubljena dela';

  @override
  String get homeBoardTop => 'Najbolj priljubljeni umetniki';

  @override
  String get homeBoardPlatform => 'Na platformi kubus';

  @override
  String get homeBoardHardware => 'Tvoja oprema v omrežju';

  @override
  String get homeBoardSearch => 'Išči dela, umetnike in kraje';

  @override
  String get homeBoardUpdates => 'Novosti';

  @override
  String get homeBoardNotify => 'Obvestila o dejavnostih';

  @override
  String get homeBoardEarlier => 'Prej';

  @override
  String homeBoardUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count neprebranih novosti',
      few: '$count neprebrane novosti',
      two: '$count neprebrani novosti',
      one: '$count neprebrana novost',
    );
    return '$_temp0';
  }

  @override
  String homeBoardWorks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count del',
      few: '$count dela',
      two: '$count deli',
      one: '$count delo',
    );
    return '$_temp0';
  }

  @override
  String get homeBoardViews => 'ogledi';

  @override
  String get homeBoardLikes => 'všečki';

  @override
  String get homeBoardFound => 'odkritja';

  @override
  String get homeBoardInAr => 'v AR';

  @override
  String get homeBoardArtworks => 'dela';

  @override
  String get homeBoardReady => 'na voljo v AR';

  @override
  String get homeBoardPosts => 'objave';

  @override
  String get homeBoardGroups => 'aktivne skupine';

  @override
  String get homeBoardYesterday => 'včeraj';

  @override
  String homeBoardHours(int count) {
    return '$count h';
  }

  @override
  String get homeBoardSaved => 'shranjeni dogodki';

  @override
  String get homeBoardDiscovered => 'odkrita dela';

  @override
  String get homeBoardArFound => 'odkritja v AR';

  @override
  String get homeBoardWorkViews => 'ogledi tvojih del';

  @override
  String homeBoardGreeting(String greeting, String name) {
    return '$greeting, $name';
  }

  @override
  String homeBoardWallet(String address, String network) {
    return '$address · $network';
  }

  @override
  String get homeBoardAllRead => 'Vse novosti so prebrane.';

  @override
  String get homeBoardActionFailed => 'Ta novost ni na voljo.';

  @override
  String get appTagline => 'kubus - tvoj sopotnik v umetnosti.';

  @override
  String get appTaglineSupport =>
      'Odkrivaj javno umetnost, ustvarjalce, institucije in zgodbe skupnosti prek odprtega kulturnega zemljevida.';

  @override
  String get exploreOnlyAppTitle => 'art.kubus - Raziskuj';

  @override
  String get exploreOnlyConnectWalletAction => 'Poveži denarnico';

  @override
  String get exploreOnlyModeBanner =>
      'Uporabljaš javni način odkrivanja. Profili, skupnost in odprti zemljevid umetnosti delujejo brez denarnice; orodja denarnice lahko omogočiš kasneje.';

  @override
  String get exploreOnlyDiscoverTitle => 'Odkrij umetnost';

  @override
  String get exploreOnlyCollectionsTitle => 'Brskaj po zbirkah';

  @override
  String get exploreOnlyCollectionsDescription =>
      'Raziskuj umetnine, zgodbe javnega prostora in zapise kulturnega arhiva.';

  @override
  String get exploreOnlyArTitle => 'AR plasti';

  @override
  String get exploreOnlyArDescription =>
      'Oglej si AR plasti, ko jih omogočijo ustvarjalci ali institucije.';

  @override
  String get exploreOnlyCommunityTitle => 'Skupnost';

  @override
  String get exploreOnlyCommunityDescription =>
      'Sledi ustvarjalcem, institucijam in razpravam o javni umetnosti.';

  @override
  String get exploreOnlyArtifactsTitle => 'Digitalne izdaje';

  @override
  String get exploreOnlyArtifactsDescription =>
      'Odkrij digitalne izdaje, povezane z umetninami.';

  @override
  String get walletPromptTitle => 'Poveži denarnico';

  @override
  String get walletPromptBody =>
      'Denarnica podpira atribucijo, digitalne izdaje in upravljanje. Odkrivanje in skupnost ostajata odprta tudi brez nje.';

  @override
  String get walletPromptIntro => 'Denarnico uporabi za:';

  @override
  String get walletPromptFeatureArchiveObjects => 'Digitalne izdaje';

  @override
  String get walletPromptFeatureCreateArtworks =>
      'Ustvarjati in dokumentirati umetnine';

  @override
  String get walletPromptFeatureCommunity => 'Zapise sodelovanja';

  @override
  String get walletPromptMaybeLater => 'Morda kasneje';

  @override
  String get walletPromptSetUpAction => 'Nastavi denarnico';

  @override
  String get walletHomeArchiveObjectFallbackTitle => 'Digitalna izdaja';

  @override
  String get walletHomeCollectibleFallbackTitle => 'Digitalna izdaja';

  @override
  String get walletHomeConnectWalletToFetchCollectibles =>
      'Poveži denarnico za nalaganje digitalnih izdaj.';

  @override
  String get artworkDraftCoverRequired => 'Naslovna slika je obvezna.';

  @override
  String get artworkDraftCoverUploadFailed =>
      'Naslovne slike ni bilo mogoče naložiti.';

  @override
  String get artworkDraftGalleryUploadFailed =>
      'Slike galerije ni bilo mogoče naložiti. Poskusi znova.';

  @override
  String get artworkDraftTitleDescriptionRequired =>
      'Naslov in opis sta obvezna.';

  @override
  String get artworkDraftAttendanceUnavailable =>
      'Značke prisotnosti trenutno niso na voljo.';

  @override
  String get artworkDraftAttendanceIdOrUrlRequired =>
      'Vnesi ID dogodka za značko prisotnosti ali povezavo do značke.';

  @override
  String get artworkDraftCoordinatesRequired =>
      'Vnesi zemljepisno širino in dolžino ali obe polji pusti prazni.';

  @override
  String get artworkDraftCoordinatesInvalid =>
      'Koordinate lokacije niso veljavne.';

  @override
  String get artworkDraftAttendanceImageUploadFailed =>
      'Slike značke prisotnosti ni bilo mogoče naložiti. Poskusi znova.';

  @override
  String get artworkDraftPublishFailed =>
      'Umetnine ni bilo mogoče objaviti. Poskusi znova.';

  @override
  String get archiveObjectCreatedToast => 'Digitalna izdaja je ustvarjena.';

  @override
  String get archiveObjectCreateFailed =>
      'Digitalne izdaje ni bilo mogoče ustvariti.';

  @override
  String get archiveObjectCreationPleaseWait =>
      'To lahko traja nekaj trenutkov.';

  @override
  String archiveObjectSeriesDefaultDescription(
      Object artworkTitle, Object artistName) {
    return 'Digitalne izdaje umetnine $artworkTitle, avtor: $artistName';
  }

  @override
  String get archiveObjectSeriesCreateFailed =>
      'Serije digitalnih izdaj ni bilo mogoče ustvariti';

  @override
  String get archiveObjectSeriesNotFound =>
      'Serija digitalnih izdaj ni najdena';

  @override
  String get archiveObjectSeriesSoldOut => 'Serija je razprodana';

  @override
  String archiveObjectCreatedReason(Object artworkTitle, Object tokenId) {
    return 'Ustvarjena digitalna izdaja umetnine \"$artworkTitle\" (izdaja #$tokenId)';
  }

  @override
  String get artworkCreatorAttendanceRecordUrlOptionalLabel =>
      'URL značke prisotnosti';

  @override
  String archiveObjectCreateFailedWithError(Object error) {
    return 'Digitalne izdaje ni bilo mogoče ustvariti: $error';
  }

  @override
  String archiveObjectCreateError(Object error) {
    return 'Napaka pri ustvarjanju digitalne izdaje: $error';
  }

  @override
  String communityAchievementUnlockedToast(
      Object title, Object extra, Object amount, Object currency) {
    return 'Nova značka\n$title$extra\n+$amount $currency priznanja';
  }

  @override
  String get communityViewAchievementsAction => 'Prikaži značke';

  @override
  String get markerBadgePromoted => 'Izpostavljeno';

  @override
  String get markerBadgeAttendanceRecord => 'Zapis prisotnosti';

  @override
  String get markerWorkPainting => 'Slika';

  @override
  String get markerWorkMosaic => 'Mozaik';

  @override
  String get artworkCloseByTitle => 'V bližini';

  @override
  String get markerWorkMural => 'Stenska poslikava';

  @override
  String get markerDescriptionSemanticLabel => 'opis označevalca';

  @override
  String get markerInfoDetailKicker => 'Informacije o označevalcu';

  @override
  String get markerInfoDetailNoDescription => 'Ta označevalec še nima opisa.';

  @override
  String get markerInfoDetailUnlinkedNotice =>
      'Povezan zapis za ta označevalec ni dosegljiv, zato so spodnji podatki vzeti iz označevalca samega.';

  @override
  String markerInfoDetailUnlinkedTypedNotice(String subjectType) {
    return 'Povezan zapis ($subjectType) za ta označevalec ni dosegljiv, zato so spodnji podatki vzeti iz označevalca samega.';
  }

  @override
  String get recentActivityRecognitionRecordedTitle => 'Priznanje zabeleženo';

  @override
  String get recentActivityArchiveObjectUpdateTitle =>
      'Posodobitev digitalne izdaje';

  @override
  String recentActivityRecognitionAmountDescription(Object amount) {
    return '+$amount priznanja';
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
  String get recentActivityNewRecognitionDescription => 'Imaš novo priznanje';

  @override
  String recentActivityArchiveObjectStatusDescription(
      Object status, Object title) {
    return 'Digitalna izdaja $status za $title';
  }

  @override
  String get recentActivityFallbackArtworkTitle => 'umetnino';

  @override
  String get recentActivityArEventTitle => 'V AR';

  @override
  String recentActivitySavedTitle(Object title) {
    return 'Shranjeno: $title';
  }

  @override
  String get recentActivityFallbackItemTitle => 'vsebina';

  @override
  String get recentActivityAchievementUnlockedTitle => 'Nova značka';

  @override
  String get recentActivitySystemTitle => 'Obvestilo';

  @override
  String recentActivityLikeCommentDescription(Object name) {
    return '$name: všeček za tvoj komentar';
  }

  @override
  String recentActivityLikeArtworkDescription(Object name) {
    return '$name: všeček za tvojo umetnino';
  }

  @override
  String recentActivityLikeOtherDescription(Object name) {
    return '$name: všeček za tvojo vsebino';
  }

  @override
  String get recentActivityArtworkDiscoveredFallbackDescription =>
      'Odkrita je nova umetnina.';

  @override
  String recentActivityArchiveObjectFallbackDescription(Object title) {
    return 'Posodobitev digitalne izdaje za $title';
  }

  @override
  String get recentActivityArFallbackDescription => 'Novost o doživetju v AR.';

  @override
  String recentActivitySavedDescription(Object name, Object title) {
    return '$name: shranjeno za pozneje ($title)';
  }

  @override
  String get recentActivityAchievementUnlockedDescription =>
      'Imaš novo značko.';

  @override
  String get recentActivitySystemFallbackDescription => 'Tu ni podrobnosti.';

  @override
  String recentActivityArchiveObjectStartedDescription(Object title) {
    return 'Digitalna izdaja za $title se pripravlja.';
  }

  @override
  String recentActivityArchiveObjectSucceededDescription(Object title) {
    return 'Digitalna izdaja za $title je pripravljena.';
  }

  @override
  String recentActivityArchiveObjectFailedDescription(Object title) {
    return 'Digitalne izdaje za $title ni bilo mogoče pripraviti.';
  }

  @override
  String recentActivityArEventDescription(Object title) {
    return 'Novost v AR: $title';
  }

  @override
  String recentActivityAchievementUnlockedWithTitleDescription(Object title) {
    return 'Nova značka: $title';
  }

  @override
  String get recentActivityAuctionUpdateTitle => 'Novost o dražbi';

  @override
  String recentActivityAuctionStartedDescription(Object title) {
    return 'Dražba za »$title« se je začela.';
  }

  @override
  String recentActivityAuctionBidPlacedDescription(
      Object name, Object amount, Object title) {
    return '$name: nova ponudba za »$title« ($amount)';
  }

  @override
  String recentActivityAuctionOutbidDescription(Object title) {
    return 'Tvoja ponudba za »$title« ni več najvišja.';
  }

  @override
  String recentActivityAuctionWonDescription(Object title) {
    return 'Na dražbi za »$title« je zmagala tvoja ponudba.';
  }

  @override
  String recentActivityAuctionEndedDescription(Object title) {
    return 'Dražba za »$title« se je končala.';
  }

  @override
  String get recentActivityCollaborationUpdateTitle => 'Novost o sodelovanju';

  @override
  String recentActivityCollaborationInvitedDescription(
      Object name, Object title) {
    return '$name te vabi k sodelovanju pri »$title«.';
  }

  @override
  String recentActivityCollaborationContributionDescription(
      Object name, Object title) {
    return '$name: nov prispevek k projektu »$title«.';
  }

  @override
  String recentActivityCollaborationCompletedDescription(Object title) {
    return 'Projekt »$title« je končan.';
  }

  @override
  String get recentActivityCollaborationInviteTitle => 'Novo povabilo';

  @override
  String recentActivityCollaborationInviteDescription(
      Object name, Object title) {
    return '$name te vabi, da pomagaš pri upravljanju »$title«.';
  }

  @override
  String get recentActivityChallengeTitle => 'Izziv';

  @override
  String recentActivityChallengeAvailableDescription(Object title) {
    return 'Na voljo je nov izziv: $title';
  }

  @override
  String recentActivityChallengeProgressDescription(
      Object title, Object progress, Object total) {
    return 'Napredek pri izzivu »$title«: $progress/$total';
  }

  @override
  String recentActivityChallengeCompletedDescription(Object title) {
    return 'Izziv »$title« je opravljen.';
  }

  @override
  String get recentActivityStakingUpdateTitle =>
      'Novost o zastavljanju žetonov';

  @override
  String recentActivityStakingRewardDescription(Object amount, Object pool) {
    return 'Tvoja nagrada za zastavljanje v skladu »$pool« znaša $amount.';
  }

  @override
  String recentActivityStakingUnstakeReadyDescription(Object pool) {
    return 'Zastavljene žetone lahko zdaj dvigneš iz sklada »$pool«.';
  }

  @override
  String recentActivityStakingPoolUpdateDescription(Object pool) {
    return 'Novost o skladu za zastavljanje: $pool';
  }

  @override
  String get recentActivityAuctionStartedWithoutTitleDescription =>
      'Začela se je dražba.';

  @override
  String recentActivityAuctionBidPlacedWithoutTitleDescription(
      Object name, Object amount) {
    return '$name: nova ponudba ($amount).';
  }

  @override
  String recentActivityAuctionBidPlacedWithoutAmountDescription(
      Object name, Object title) {
    return '$name: nova ponudba za »$title«.';
  }

  @override
  String recentActivityAuctionBidPlacedWithoutDetailsDescription(Object name) {
    return '$name: nova ponudba.';
  }

  @override
  String get recentActivityAuctionOutbidWithoutTitleDescription =>
      'Tvoja ponudba ni več najvišja.';

  @override
  String get recentActivityAuctionWonWithoutTitleDescription =>
      'Na dražbi je zmagala tvoja ponudba.';

  @override
  String get recentActivityAuctionEndedWithoutTitleDescription =>
      'Dražba se je končala.';

  @override
  String recentActivityCollaborationInvitedWithoutTitleDescription(
      Object name) {
    return '$name te vabi k sodelovanju.';
  }

  @override
  String recentActivityCollaborationContributionWithoutTitleDescription(
      Object name) {
    return '$name: nov prispevek k projektu.';
  }

  @override
  String get recentActivityCollaborationCompletedWithoutTitleDescription =>
      'Projekt je končan.';

  @override
  String get recentActivityChallengeAvailableWithoutTitleDescription =>
      'Na voljo je nov izziv.';

  @override
  String recentActivityChallengeProgressWithoutTitleDescription(
      Object progress, Object total) {
    return 'Napredek pri izzivu: $progress/$total.';
  }

  @override
  String get recentActivityChallengeProgressWithoutCountsDescription =>
      'Novost o tvojem napredku pri izzivu.';

  @override
  String get recentActivityChallengeCompletedWithoutTitleDescription =>
      'Izziv je opravljen.';

  @override
  String recentActivityStakingRewardWithoutPoolDescription(Object amount) {
    return 'Tvoja nagrada za zastavljanje znaša $amount.';
  }

  @override
  String recentActivityStakingRewardWithoutAmountDescription(Object pool) {
    return 'Imaš nagrado za zastavljanje v skladu »$pool«.';
  }

  @override
  String get recentActivityStakingRewardWithoutDetailsDescription =>
      'Imaš nagrado za zastavljanje.';

  @override
  String get recentActivityStakingUnstakeReadyWithoutPoolDescription =>
      'Zastavljene žetone lahko zdaj dvigneš.';

  @override
  String get recentActivityStakingPoolUpdateWithoutNameDescription =>
      'Novost o skladu za zastavljanje.';

  @override
  String get notificationSomeoneFallback => 'Nekdo';

  @override
  String get notificationAchievementFallback => 'Značka';

  @override
  String get notificationCommunityLikeTitle => 'Nov všeček';

  @override
  String notificationCommunityLikeBody(Object name) {
    return '$name: všeček za tvojo objavo';
  }

  @override
  String get notificationCommunityCommentTitle => 'Nov komentar';

  @override
  String notificationCommunityCommentBody(Object name) {
    return '$name: nov komentar na tvojo objavo';
  }

  @override
  String notificationCommunityCommentWithTextBody(Object name, Object comment) {
    return '$name: $comment';
  }

  @override
  String notificationCommunityLikeWithPostTextBody(
      Object name, Object excerpt) {
    return '$name: všeček za tvojo objavo · $excerpt';
  }

  @override
  String notificationCommunityShareWithPostTextBody(
      Object name, Object excerpt) {
    return '$name: delitev tvoje objave · $excerpt';
  }

  @override
  String notificationCommunityRepostWithPostTextBody(
      Object name, Object excerpt) {
    return '$name: tvoja objava je znova objavljena · $excerpt';
  }

  @override
  String notificationCommunityMentionWithPostTextBody(
      Object name, Object excerpt) {
    return '$name te omenja v objavi: $excerpt';
  }

  @override
  String get notificationCommunityShareTitle => 'Objava deljena';

  @override
  String notificationCommunityShareBody(Object name) {
    return '$name: delitev tvoje objave';
  }

  @override
  String get notificationCommunityRepostTitle => 'Nova ponovna objava';

  @override
  String notificationCommunityRepostBody(Object name) {
    return '$name: tvoja objava je znova objavljena';
  }

  @override
  String get notificationCommunityMentionTitle => 'Nova omemba';

  @override
  String notificationCommunityMentionBody(Object name) {
    return '$name: omemba v objavi';
  }

  @override
  String get notificationCommunityActivityTitle => 'Nova aktivnost';

  @override
  String notificationCommunityActivityBody(Object name) {
    return '$name: nov odziv na tvojo objavo';
  }

  @override
  String get notificationFollowerTitle => 'Nov sledilec';

  @override
  String notificationFollowerBody(Object name) {
    return '$name: zdaj ti sledi';
  }

  @override
  String get notificationRecognitionRecordedTitle => 'Priznanje zabeleženo';

  @override
  String get notificationArtworkDiscoveredTitle => 'Odkrito umetniško delo';

  @override
  String notificationArtworkDiscoveredBody(Object title, Object artist) {
    return 'Odkrito: »$title« · $artist';
  }

  @override
  String notificationArtworkDiscoveredTitleOnlyBody(Object title) {
    return 'Odkrito: »$title«';
  }

  @override
  String get pushArchiveObjectCreatingTitle => 'Ustvarjam digitalno izdajo …';

  @override
  String pushArchiveObjectCreatingBody(Object artworkTitle) {
    return 'Ustvarjanje digitalne izdaje umetnine \"$artworkTitle\"';
  }

  @override
  String get pushArchiveObjectCreatedTitle => 'Digitalna izdaja je ustvarjena';

  @override
  String pushArchiveObjectCreatedBody(Object artworkTitle) {
    return 'Digitalna izdaja umetnine \"$artworkTitle\" je pripravljena';
  }

  @override
  String get pushArchiveObjectCreationFailedTitle => 'Ustvarjanje ni uspelo';

  @override
  String pushArchiveObjectCreationFailedBody(Object artworkTitle) {
    return 'Digitalne izdaje umetnine \"$artworkTitle\" ni bilo mogoče ustvariti. Poskusi znova.';
  }

  @override
  String get pushArchiveObjectCreationChannelName =>
      'Ustvarjanje digitalnih izdaj';

  @override
  String get pushArchiveObjectCreationChannelDescription =>
      'Obvestila o ustvarjanju digitalnih izdaj';

  @override
  String get pushRecognitionChannelName => 'Priznanja';

  @override
  String get pushRecognitionChannelDescription =>
      'Obvestila o priznanjih za prispevke';

  @override
  String get analyticsMetricArchiveObjectsCreatedLabel =>
      'Ustvarjene digitalne izdaje';

  @override
  String get analyticsMetricArchiveObjectsCreatedDescription =>
      'Digitalne izdaje, povezane z umetninami.';

  @override
  String get analyticsMetricKub8RecognitionLabel => 'KUB8 iz značk';

  @override
  String get analyticsMetricKub8RecognitionDescription =>
      'Vsota nagrad KUB8, določenih pri značkah, ki jih je ta profil odklenil. Ni prihodek ali prodaja.';

  @override
  String get analyticsPresetArtistSubtitle =>
      'Doseg umetnin, odziv skupnosti, AR aktivnost in priznanja.';

  @override
  String get analyticsPresetInstitutionSubtitle =>
      'Doseg obiskovalcev, programi, razstave in priznanja.';

  @override
  String get analyticsExportNoDataToast =>
      'Za izvoz ni na voljo analitičnih podatkov.';

  @override
  String get analyticsExportFailedToast => 'Analitike ni bilo mogoče izvoziti.';

  @override
  String collectiblesLoadFailed(Object error) {
    return 'Digitalnih izdaj ni bilo mogoče naložiti: $error';
  }

  @override
  String get collectiblesItemNotFound => 'Digitalna izdaja ni najdena';

  @override
  String get collectiblesInvalidListingPrice => 'Cena objave ni veljavna';

  @override
  String get collectiblesArtworkProviderUnavailable =>
      'Ponudnik umetnin ni na voljo';

  @override
  String get collectiblesListingUpdateFailed =>
      'Objave na kanoničnem zapisu umetnine ni bilo mogoče posodobiti';

  @override
  String collectiblesListFailed(Object error) {
    return 'Digitalne izdaje ni bilo mogoče objaviti: $error';
  }

  @override
  String collectiblesRemoveListingFailed(Object error) {
    return 'Digitalne izdaje ni bilo mogoče odstraniti iz prodaje: $error';
  }

  @override
  String get collectiblesMockDataDisabled =>
      'Lažni podatki digitalnih izdaj so v kanoničnem načinu onemogočeni. Uporabi indeksirane zapise izdaj umetnin.';

  @override
  String get appTitle => 'art.kubus';

  @override
  String get appExitConfirmBackHint =>
      'Za izhod iz aplikacije še enkrat povleci ali pritisni nazaj.';

  @override
  String get commonCancel => 'Prekliči';

  @override
  String get commonSignIn => 'Prijava';

  @override
  String get commonReconnect => 'Ponovno poveži';

  @override
  String get commonClear => 'Počisti';

  @override
  String get commonClose => 'Zapri';

  @override
  String get introOfferTitle => 'Dokončaš svoj profil?';

  @override
  String get introOfferBody =>
      'Ostalo je še nekaj kratkih korakov. Narediš jih lahko tudi pozneje, na svojem profilu.';

  @override
  String get commonContinue => 'Nadaljuj';

  @override
  String get noticeToneSuccess => 'Opravljeno';

  @override
  String get noticeToneWarning => 'Opozorilo';

  @override
  String get noticeToneError => 'Napaka';

  @override
  String get goneTitle => 'Ups';

  @override
  String get commonOpenMap => 'Odpri zemljevid';

  @override
  String get modeUnavailableBody => 'To trenutno ni na voljo.';

  @override
  String get modeUnavailableSnapshotBody =>
      'To ni na voljo, dokler gledaš shranjeno javno kopijo.';

  @override
  String get stateReadFailedTitle => 'To se ni naložilo.';

  @override
  String get activationGateSaveArtworkTitle =>
      'Shrani to umetnino v svojo zbirko';

  @override
  String get activationGateSaveEventTitle => 'Shrani ta dogodek v svojo zbirko';

  @override
  String get activationGateSaveInstitutionTitle =>
      'Shrani to institucijo v svojo zbirko';

  @override
  String get activationGateSaveExhibitionTitle =>
      'Dodaj ta kraj v svojo zbirko';

  @override
  String get activationGateSaveCollectionTitle => 'Shrani to zbirko za pozneje';

  @override
  String get activationGateSavePostTitle => 'Shrani to objavo v svojo zbirko';

  @override
  String get activationGateLikeArtworkTitle => 'Všečkaj to umetnino';

  @override
  String get activationGateLikePostTitle => 'Všečkaj to objavo';

  @override
  String get activationGateFollowTitle => 'Spremljaj tega umetnika';

  @override
  String get activationGateFollowVenueTitle =>
      'Spremljaj dogodke tega prizorišča';

  @override
  String get activationGateCommentTitle => 'Pridruži se pogovoru';

  @override
  String get activationGateContributeTitle =>
      'Prispevaj k javnemu zemljevidu umetnosti';

  @override
  String get activationGateAddMarkerTitle => 'Dodaj kraj na zemljevid';

  @override
  String get activationGateClaimMarkerTitle => 'Vloži zahtevek za ta kraj';

  @override
  String get activationGateClaimInstitutionTitle =>
      'Prevzemi profil te institucije';

  @override
  String activationGateGenericTitle(String action) {
    return 'Ustvari brezplačen račun za dejanje »$action«';
  }

  @override
  String get activationGateBody =>
      'Ustvari brezplačen račun, da shraniš umetnine, spremljaš umetnike in se vrneš na kraje, ki jih želiš obiskati.';

  @override
  String get activationGateKeepBrowsingHint =>
      'Javni zemljevid ostane odprt. Račun doda samo tvojo zbirko.';

  @override
  String get activationGateContinueWithGoogle => 'Nadaljuj z Google';

  @override
  String get activationGateContinueWithEmail => 'Nadaljuj z e-pošto';

  @override
  String get activationGateNotNow => 'Ne zdaj';

  @override
  String get activationGateHaveAccount => 'Že imaš račun? Prijavi se';

  @override
  String get activationConfirmHeading => 'Vse je pripravljeno';

  @override
  String get activationConfirmSaveArtwork => 'Želiš shraniti to umetnino?';

  @override
  String get activationConfirmSaveEvent => 'Želiš shraniti ta dogodek?';

  @override
  String get activationConfirmSaveInstitution =>
      'Želiš shraniti to institucijo?';

  @override
  String get activationConfirmSaveExhibition => 'Želiš shraniti ta kraj?';

  @override
  String get activationConfirmSaveCollection => 'Želiš shraniti to zbirko?';

  @override
  String get activationConfirmSavePost => 'Želiš shraniti to objavo?';

  @override
  String get activationConfirmLikeArtwork => 'Želiš všečkati to umetnino?';

  @override
  String get activationConfirmLikePost => 'Želiš všečkati to objavo?';

  @override
  String get activationConfirmFollow => 'Želiš spremljati tega umetnika?';

  @override
  String get activationConfirmComment => 'Želiš napisati komentar?';

  @override
  String get activationConfirmClaimInstitution =>
      'Želiš odpreti obrazec za prevzem profila institucije?';

  @override
  String get activationConfirmClaimMarker =>
      'Želiš odpreti obrazec za zahtevek glede označevalca?';

  @override
  String get activationConfirmAddMarker =>
      'Želiš odpreti obrazec za nov označevalec na tem mestu?';

  @override
  String get activationConfirmSupportRequest =>
      'Želiš nadaljevati z zahtevkom za podporo?';

  @override
  String get activationConfirmSupportBug =>
      'Želiš nadaljevati s prijavo napake?';

  @override
  String get activationConfirmSupportReply => 'Želiš nadaljevati z odgovorom?';

  @override
  String get activationConfirmContribute => 'Želiš nadaljevati svoj prispevek?';

  @override
  String get activationConfirmLikeCta => 'Všečkaj';

  @override
  String get activationConfirmContinueCta => 'Nadaljuj';

  @override
  String get activationActionSavedToast => 'Shranjeno v tvojo zbirko';

  @override
  String get activationActionLikedToast => 'Všečkano';

  @override
  String get activationActionFollowedToast => 'Spremljaš';

  @override
  String get activationActionTargetUnavailableToast =>
      'To ni več na voljo. Morda je bilo odstranjeno ali skrito.';

  @override
  String get entityUnavailableBody =>
      'Tega zdaj ni bilo mogoče naložiti. Preveri povezavo in poskusi znova.';

  @override
  String get activationActionUnauthorizedToast => 'Za to nimaš dovoljenja.';

  @override
  String get activationActionFailedToast => 'To ni uspelo. Poskusi znova.';

  @override
  String get activationPromptTitle => 'Zgradi svoj zemljevid umetnosti';

  @override
  String get activationPromptBody =>
      'Shrani umetnine, spremljaj lokalne umetnike in se vrni na kraje, ki jih želiš obiskati.';

  @override
  String get activationPromptCta => 'Ustvari brezplačen račun';

  @override
  String get activationPromptDismiss => 'Opusti';

  @override
  String get commonOr => 'ali';

  @override
  String get commonSkip => 'Preskoči';

  @override
  String get commonSkipForNow => 'Preskoči za zdaj';

  @override
  String get commonBack => 'Nazaj';

  @override
  String get commonNext => 'Naprej';

  @override
  String get commonSave => 'Shrani';

  @override
  String get eventAddToCalendar => 'Dodaj v koledar';

  @override
  String get commonSavedToast => 'Shranjeno';

  @override
  String get institutionSaveActionTooltip => 'Shrani institucijo';

  @override
  String get institutionRemoveSavedActionTooltip =>
      'Odstrani institucijo iz shranjenih vsebin';

  @override
  String get supportTicketSubmittedToast => 'Zahteva za podporo je poslana.';

  @override
  String get supportTicketReceiptEmailToast =>
      'Zahteva za podporo je poslana. Potrdilo bomo poslali na vneseni e-poštni naslov.';

  @override
  String get commonActionFailedToast => 'Nekaj je šlo narobe. Poskusi znova.';

  @override
  String get commonNetworkErrorToast => 'Napaka omrežja. Poskusi znova.';

  @override
  String get commonTitle => 'Naslov';

  @override
  String get commonDescription => 'Opis';

  @override
  String get commonPrice => 'Cena';

  @override
  String get commonForSale => 'Naprodaj';

  @override
  String get commonCopy => 'Kopiraj';

  @override
  String get commonDelete => 'Izbriši';

  @override
  String get commonDone => 'Končano';

  @override
  String get commonEdit => 'Uredi';

  @override
  String get commonMore => 'Več';

  @override
  String get commonEditedTag => '(urejeno)';

  @override
  String get commonLink => 'Poveži';

  @override
  String get commonPublish => 'Objavi';

  @override
  String get commonUnpublish => 'Prekliči objavo';

  @override
  String get commonDraft => 'Osnutek';

  @override
  String get commonPublished => 'Objavljeno';

  @override
  String get commonStatus => 'Stanje';

  @override
  String get commonRename => 'Preimenuj';

  @override
  String get commonCreate => 'Ustvari';

  @override
  String get commonGotIt => 'Razumem';

  @override
  String get commonInstall => 'Namesti';

  @override
  String get commonNavigate => 'Navigiraj';

  @override
  String get commonFree => 'Brezplačno';

  @override
  String get commonOpenOnMap => 'Odpri na zemljevidu';

  @override
  String get commonReplace => 'Zamenjaj';

  @override
  String get commonSearch => 'Išči';

  @override
  String get commonNotifications => 'Obvestila';

  @override
  String get desktopNavCollabInvitesTooltip => 'Povabila k sodelovanju';

  @override
  String get commonLabLabel => 'Lab';

  @override
  String get commonShare => 'Deli';

  @override
  String get shareOptionCreatePost => 'Ustvari objavo v skupnosti';

  @override
  String get shareOptionSendMessage => 'Pošlji v sporočilu';

  @override
  String get shareOptionShareExternal => 'Deli izven aplikacije';

  @override
  String get shareLinkCopiedToast => 'Povezava kopirana v odložišče';

  @override
  String get shareMessageTitle => 'Pošlji v sporočilu';

  @override
  String get shareMessageSearchHint => 'Išči profile';

  @override
  String get shareMessageNoteHint => 'Dodaj sporočilo (neobvezno)';

  @override
  String get shareDmDefaultMessage => 'Poglej si to na art.kubus';

  @override
  String shareMessageSentToast(String recipient) {
    return 'Poslano: $recipient';
  }

  @override
  String get shareMessageFailedToast => 'Pošiljanje sporočila ni uspelo.';

  @override
  String get commonFeed => 'Objave';

  @override
  String get communityFeedComposerEntry => 'Deli svoje odkritje';

  @override
  String get communityForYouTab => 'Zate';

  @override
  String get communityPostPinnedNote => 'Pripeto';

  @override
  String communityPostPinnedOnSurface(Object surface) {
    return 'Pripeto: $surface';
  }

  @override
  String get communityPostPromotedNote => 'Izpostavljeno';

  @override
  String get communityOpenEventAction => 'Odpri dogodek';

  @override
  String communityPostContextPlace(Object place) {
    return '$place';
  }

  @override
  String communityPostContextPlaceLabel(Object place) {
    return 'Kraj: $place';
  }

  @override
  String get communityPostCategoryArtDrop => 'Umetnost';

  @override
  String get communityPostCategoryArDrop => 'AR umetnina';

  @override
  String get communityPostCategoryAnnouncement => 'Obvestilo';

  @override
  String get communityPostCategorySuggestion => 'Predlog';

  @override
  String get communityPostCategoryPoll => 'Anketa';

  @override
  String get commonGroup => 'Skupina';

  @override
  String get commonImage => 'Slika';

  @override
  String get commonCoverImage => 'Naslovna slika';

  @override
  String get commonChangeCover => 'Spremeni naslovnico';

  @override
  String get commonVideo => 'Video';

  @override
  String get commonMembers => 'Člani';

  @override
  String get commonAdd => 'Dodaj';

  @override
  String get commonUpload => 'Naloži';

  @override
  String get uploadCompressionProcessing => 'Priprava medija…';

  @override
  String get uploadCompressionImageProcessing => 'Optimizacija slike…';

  @override
  String get uploadCompressionVideoProcessing => 'Optimizacija videa…';

  @override
  String get uploadCompressionModelProcessing => 'Optimizacija 3D sredstva…';

  @override
  String get uploadCompressionDone => 'Medij pripravljen';

  @override
  String get uploadCompressionSkipped => 'Uporaba izvirne datoteke';

  @override
  String get commonViewInAr => 'Ogled v AR';

  @override
  String get commonViewAll => 'Prikaži vse';

  @override
  String get commonProceed => 'Nadaljuj';

  @override
  String get commonGetStarted => 'Začnimo';

  @override
  String get commonCreateAccount => 'Ustvari račun';

  @override
  String get commonDiscoverArt => 'Odkrij umetnost';

  @override
  String get commonWorking => 'V teku…';

  @override
  String get commentHistoryTitle => 'Zgodovina urejanja';

  @override
  String get commentHistoryCurrentLabel => 'Trenutno';

  @override
  String get commentHistoryOriginalLabel => 'Izvirno';

  @override
  String get commentEditTitle => 'Uredi komentar';

  @override
  String get commentUpdatedToast => 'Komentar posodobljen';

  @override
  String get commentEditFailedToast =>
      'Komentarja ni bilo mogoče posodobiti. Poskusi znova.';

  @override
  String get commentDeleteConfirmTitle => 'Izbrišem komentar?';

  @override
  String get commentDeleteConfirmMessage =>
      'To bo izbrisalo komentar in vse odgovore.';

  @override
  String get commentDeletedToast => 'Komentar izbrisan';

  @override
  String get commentDeleteFailedToast =>
      'Komentarja ni bilo mogoče izbrisati. Poskusi znova.';

  @override
  String get commonEmail => 'E-pošta';

  @override
  String get commonPassword => 'Geslo';

  @override
  String get commonConfirmPassword => 'Potrdi geslo';

  @override
  String get commonUsernameOptional => 'Uporabniško ime (neobvezno)';

  @override
  String get commonUnlock => 'Odkleni';

  @override
  String get commonPinLabel => 'PIN';

  @override
  String get personaOnboardingTitle => 'Kako naj te kubus vodi?';

  @override
  String get personaOnboardingSubtitle =>
      'Izberi, zakaj si tukaj. To spremeni samo poudarke, ne pa dostopa.';

  @override
  String get personaOptionLoverTitle => 'Ljubitelj umetnosti';

  @override
  String get personaOptionLoverSubtitle =>
      'Odkrij bližnja dela, razstave, javna dela in novice skupnosti.';

  @override
  String get personaOptionCreatorTitle => 'Umetnik / kolektiv';

  @override
  String get personaOptionCreatorSubtitle =>
      'Predstavi prakso, dodaj kontekst, objavi dela in gradi skupnost.';

  @override
  String get personaOptionInstitutionTitle => 'Institucija / galerija';

  @override
  String get personaOptionInstitutionSubtitle =>
      'Poveži programe, razstave, umetnike in javni arhivski kontekst.';

  @override
  String get exhibitionCreatorAppBarTitle => 'Ustvari razstavo';

  @override
  String get exhibitionCreatorDisabledAppBarTitle => 'Razstava';

  @override
  String get exhibitionCreatorDisabledMessage =>
      'Razstave so trenutno onemogočene.';

  @override
  String get exhibitionCreatorBasicsTitle => 'Osnove';

  @override
  String get exhibitionCreatorTitleLabel => 'Naslov';

  @override
  String get exhibitionCreatorTitleValidation => 'Vnesi naslov.';

  @override
  String get exhibitionCreatorDescriptionLabel => 'O razstavi (neobvezno)';

  @override
  String get exhibitionCreatorLocationLabel => 'Prizorišče (neobvezno)';

  @override
  String get exhibitionCreatorWorksStep => 'Dela';

  @override
  String get exhibitionCreatorAttendanceBadge => 'Značka obiska';

  @override
  String get exhibitionCreatorAttendanceHint =>
      'Neobvezno. Obiskovalci obisk potrdijo na prizorišču.';

  @override
  String get exhibitionCreatorBasicsHint => 'Naslov, opis in prizorišče';

  @override
  String get exhibitionCreatorWhenHint => 'Odprtje, zaključek in program';

  @override
  String get exhibitionCreatorWorksHint => 'Poveži umetniška dela';

  @override
  String get exhibitionCreatorPublishHint => 'Vidnost, naslovnica in značka';

  @override
  String get exhibitionCreatorProgramKinds => 'Odprtja, pogovori, vodstva';

  @override
  String exhibitionCreatorStepCount(int current, int total, String step) {
    return '$current od $total · $step';
  }

  @override
  String exhibitionCreatorNextStep(String step) {
    return 'Naprej: $step';
  }

  @override
  String get exhibitionCreatorScheduleTitle => 'Termin';

  @override
  String get exhibitionCreatorStartsLabel => 'Odprtje';

  @override
  String get exhibitionCreatorEndsLabel => 'Zaključek';

  @override
  String get exhibitionCreatorNotSetLabel => 'Ni nastavljeno';

  @override
  String get exhibitionCreatorPublishTitle => 'Objavi';

  @override
  String get exhibitionCreatorPublishVisible => 'Vidno vsem';

  @override
  String get exhibitionCreatorPublishDraft => 'Shrani kot osnutek';

  @override
  String get exhibitionCreatorCollabHint =>
      'Po ustvarjanju lahko povabiš sodelavce na zaslonu podrobnosti razstave.';

  @override
  String get exhibitionDetailInvitesTooltip => 'Vabila';

  @override
  String get exhibitionDetailRefreshTooltip => 'Osveži';

  @override
  String get exhibitionDetailOverviewTitle => 'Pregled';

  @override
  String get exhibitionDetailArtworksTitle => 'Umetnine';

  @override
  String get exhibitionDetailArtworksManageHint =>
      'Poveži umetnine, da jih obiskovalci lahko odkrijejo iz te razstave.';

  @override
  String get exhibitionDetailArtworksViewHint =>
      'Povezane umetnine se bodo prikazale tukaj.';

  @override
  String get exhibitionDetailNoArtworksLinkedYet => 'Ni še povezanih umetnin.';

  @override
  String get exhibitionDetailNoArtworksAvailableToLinkToast =>
      'Ni umetnin za povezavo.';

  @override
  String get exhibitionDetailAddArtworksDialogTitle => 'Dodaj umetnine';

  @override
  String get exhibitionDetailArtworksLinkedToast =>
      'Umetnine so povezane z razstavo.';

  @override
  String get exhibitionDetailLinkArtworksFailedToast =>
      'Povezovanje umetnin ni uspelo. Poskusi znova.';

  @override
  String get exhibitionDetailDeleteDialogTitle => 'Izbrišem razstavo?';

  @override
  String exhibitionDetailDeleteDialogContent(Object title) {
    return 'Razstava »$title« bo izbrisana. Tega dejanja ni mogoče razveljaviti.';
  }

  @override
  String get exhibitionDetailDeletedToast => 'Razstava je izbrisana.';

  @override
  String exhibitionDetailStatusRowLabel(Object status) {
    return 'Stanje: $status';
  }

  @override
  String get exhibitionDetailBadgeTitle => 'Značka';

  @override
  String get exhibitionDetailBadgeClaimed => 'Prevzeto';

  @override
  String get exhibitionDetailBadgeNotClaimed => 'Ni prevzeto';

  @override
  String get exhibitionCreatorEndDateAfterStartError =>
      'Datum konca mora biti po začetku.';

  @override
  String get exhibitionCreatorCreateFailed => 'Ustvarjanje razstave ni uspelo.';

  @override
  String get exhibitionCreatorCreateFailedWithError =>
      'Ustvarjanje razstave ni uspelo. Poskusi znova.';

  @override
  String get exhibitionCreatorSavedInfoBox =>
      'Razstava je shranjena. Sodelovanje je na voljo v stranski vrstici, podrobnosti pa lahko še naprej urejaš spodaj.';

  @override
  String get exhibitionCreatorShellDraftSubtitle =>
      'Uredi razstavo, nato jo shrani za odklep sodelovanja.';

  @override
  String get exhibitionCreatorShellSavedSubtitle =>
      'Razstava je shranjena. Nadaljuj z urejanjem ali odpri podrobnosti iz stranske vrstice.';

  @override
  String get exhibitionCreatorReadyBasicsLabel => 'Osnove izpolnjene';

  @override
  String get exhibitionCreatorReadyBasicsDescription =>
      'Naslov, opis in lokacija so izpolnjeni.';

  @override
  String get exhibitionCreatorReadyDatesLabel => 'Datumski razpon nastavljen';

  @override
  String get exhibitionCreatorReadyDatesComplete =>
      'Razstava ima datum začetka in konca.';

  @override
  String get exhibitionCreatorReadyDatesPending =>
      'Pred shranjevanjem nastavi oba datuma.';

  @override
  String get exhibitionCreatorReadyCoverLabel => 'Naslovna slika dodana';

  @override
  String get exhibitionCreatorReadyCoverComplete =>
      'Naslovna slika je pripravljena.';

  @override
  String get exhibitionCreatorReadyCoverPending =>
      'Neobvezno, vendar izboljša predstavitev.';

  @override
  String get exhibitionCreatorReadyVisibilityLabel => 'Vidnost izbrana';

  @override
  String get exhibitionCreatorReadyVisibilityPublic =>
      'Javna razstava bo vidna vsem.';

  @override
  String get exhibitionCreatorReadyVisibilityPrivate =>
      'Zasebna razstava ostane omejena.';

  @override
  String get exhibitionCreatorStatusDraftSubtitle => 'Osnutek v pripravi';

  @override
  String get exhibitionCreatorStatusSavedSubtitle => 'Shranjena razstava';

  @override
  String get exhibitionCreatorSummaryIdLabel => 'ID razstave';

  @override
  String get exhibitionCreatorSummaryNotCreatedYet => 'Še ni ustvarjena';

  @override
  String get exhibitionCreatorSummaryScheduleLabel => 'Termin';

  @override
  String get exhibitionCreatorSummaryScheduleReady => 'Pripravljeno';

  @override
  String get exhibitionCreatorSummaryScheduleIncomplete => 'Nepopolno';

  @override
  String get exhibitionCreatorSummaryVisibilityLabel => 'Vidnost';

  @override
  String get exhibitionCreatorReadinessTitle => 'Pripravljenost';

  @override
  String get exhibitionCreatorReadinessSubtitle =>
      'Hiter pregled pred shranjevanjem.';

  @override
  String get exhibitionCreatorQuickActionsTitle => 'Hitra dejanja';

  @override
  String get exhibitionCreatorQuickActionsSubtitle =>
      'Med delom ostani znotraj ustvarjalnika.';

  @override
  String get exhibitionCreatorQuickActionSave => 'Shrani razstavo';

  @override
  String get exhibitionCreatorQuickActionUpdate => 'Posodobi razstavo';

  @override
  String get exhibitionCreatorQuickActionOpen => 'Odpri razstavo';

  @override
  String get exhibitionCreatorCollaborationTitle => 'Sodelovanje';

  @override
  String get exhibitionCreatorCollaborationReadySubtitle =>
      'Povabi sokuratorje, ne da zapustiš delovni prostor.';

  @override
  String get exhibitionCreatorCollaborationLockedSubtitle =>
      'Za odklep sodelovanja najprej shrani.';

  @override
  String get exhibitionCreatorCollaborationLockedMessage =>
      'Po shranjevanju lahko tukaj povabiš sodelavce, da kuriranje ostane v kontekstu.';

  @override
  String get lockAppLockedTitle => 'Aplikacija je zaklenjena';

  @override
  String get lockAppLockedDescription => 'Za nadaljevanje potrdi, da si to ti.';

  @override
  String get lockBiometricUnlockReason =>
      'Za odklepanje aplikacije uporabi biometrično preverjanje.';

  @override
  String get lockEnterPinTitle => 'Vnesi PIN za odklep';

  @override
  String get lockAppUnlockedToast => 'Aplikacija odklenjena';

  @override
  String get lockAuthenticationFailedToast => 'Overitev ni uspela';

  @override
  String get authSignInTitle => 'Prijava v art.kubus';

  @override
  String get authSignInToContinue => 'Za nadaljevanje se prijavi.';

  @override
  String get artworkCreatorDraftOnlyUntilApproval =>
      'Osnutek ostane vklopljen do odobritve računa.';

  @override
  String get authSignInSubtitle =>
      'Začni z odkrivanjem umetnosti, ustvarjalci, institucijami in skupnostjo. Denarnico dodaš pozneje za digitalne izdaje ali upravljanje.';

  @override
  String get authStoreSubtitle =>
      'Za nadaljevanje uporabi e-pošto ali Google. Po prijavi raziskuj umetnost, kraje in skupnost.';

  @override
  String get authStoreMethodsHighlight => 'E-pošta ali Google';

  @override
  String get authStoreRegisterSubtitle =>
      'Profil ustvari z e-pošto ali Googlom. V njem se povežejo tvoja dejavnost in shranjena mesta.';

  @override
  String get authRegisterTitle => 'Ustvari račun';

  @override
  String get authRegisterSubtitle =>
      'Najprej ustvari profil. Odkrivanje, skupnost in dostop do lokalne umetnosti delujejo brez denarnice.';

  @override
  String get authHighlightSignInMethods =>
      'Prijava z e-pošto, Googlom ali denarnico';

  @override
  String get authHighlightNoFees => 'Za prijavo ni provizije';

  @override
  String get authHighlightControl =>
      'Raziskuj umetnost in skupnost brez denarnice';

  @override
  String get authStoreMethods => 'Prijavi se z e-pošto ali Googlom';

  @override
  String get authStoreRegistration => 'Ustvari račun z e-pošto ali Googlom';

  @override
  String get authRegistrationFree => 'Ustvarjanje računa je brezplačno';

  @override
  String get authStoreDiscovery =>
      'Odkrivaj umetnost, ustvarjalce in ustanove v svoji bližini.';

  @override
  String get authStoreCommunity => 'Sodeluj v skupnosti';

  @override
  String get settingsStoreSecurityNote =>
      'Nujna varnostna obvestila o računu vedno prejemaš po e-pošti.';

  @override
  String get settingsStoreEssentialNote =>
      'Ta sporočila varujejo tvoj račun in potrjujejo tvoja dejanja. Ne moreš jih izklopiti.';

  @override
  String get authHighlightOnboardingOptions =>
      'Izberi e-pošto, Google ali denarnico';

  @override
  String get authHighlightKeysLocal => 'Zasebni ključi ostanejo pri tebi';

  @override
  String get authHighlightOptionalWeb3 =>
      'Denarnica, izdaje in upravljanje, ko jih potrebuješ';

  @override
  String get authSignedInProfileRefreshSoon =>
      'Prijava je uspela. Profil se bo kmalu osvežil.';

  @override
  String get postAuthPreparingSession => 'Pripravljanje seje';

  @override
  String get postAuthSecuringWallet => 'Varovanje denarnice';

  @override
  String get postAuthSecuringAccount => 'Varovanje računa';

  @override
  String get postAuthLoadingProfile => 'Nalaganje profila';

  @override
  String get postAuthSyncingSavedItems => 'Sinhronizacija shranjenih vsebin';

  @override
  String get postAuthCheckingOnboarding => 'Preverjanje uvoda';

  @override
  String get postAuthOpeningWorkspace => 'Odpiranje delovnega prostora';

  @override
  String get postAuthPreparingSessionBody =>
      'Zaključujemo prijavo in pripravljamo delovni prostor.';

  @override
  String get postAuthSecuringWalletBody =>
      'Preverjamo dostop do denarnice in varnost naprave.';

  @override
  String get postAuthSecuringAccountBody =>
      'Preverjamo tvojo sejo in dostop do računa.';

  @override
  String get postAuthLoadingProfileBody =>
      'Nalagamo tvoj profil in nastavitve računa.';

  @override
  String get postAuthSyncingSavedItemsBody =>
      'Osvežujemo zaznamke in shranjeno stanje iz zaledja.';

  @override
  String get postAuthCheckingOnboardingBody =>
      'Preverjamo, ali je treba še kaj dokončati.';

  @override
  String get postAuthOpeningWorkspaceBody => 'Delovni prostor se povezuje.';

  @override
  String get postAuthFailedTitle => 'Prijave nismo mogli dokončati.';

  @override
  String get postAuthFailedBody =>
      'Nekaj je prekinilo prijavni tok. Poskusi znova ali se vrni na prijavo.';

  @override
  String get postAuthRetry => 'Poskusi znova';

  @override
  String get postAuthBackToSignIn => 'Nazaj na prijavo';

  @override
  String get authReauthDialogTitle => 'Ponovna prijava';

  @override
  String get authReauthDialogMessage =>
      'Tvoja seja je potekla. Za nadaljevanje se znova prijavi.';

  @override
  String get authAccountSuspendedTitle => 'Račun je suspendiran';

  @override
  String get authAccountSuspendedMessage =>
      'Dostop do tega računa je suspendiran, zato je bila seja končana. Denarnica na tej napravi ni prizadeta. Če meniš, da gre za napako, se obrni na podporo.';

  @override
  String get authAccountCreatedProfileLoading =>
      'Račun je ustvarjen. Profil se nalaga v ozadju.';

  @override
  String get authEmailSignInDisabled => 'Prijava z e-pošto je onemogočena.';

  @override
  String get authEmailRegistrationDisabled =>
      'Registracija z e-pošto je onemogočena.';

  @override
  String get authGoogleSignInDisabled => 'Prijava z Googlom je onemogočena.';

  @override
  String get authGoogleUnavailableError =>
      'Prijava z Googlom je bila preklicana ali trenutno ni na voljo.';

  @override
  String get authGoogleConnectingLabel => 'Povezovanje…';

  @override
  String get authContinueWithGoogleLabel => 'Nadaljuj z Googlom';

  @override
  String get authWalletConnectionDisabled =>
      'Povezava denarnice je trenutno onemogočena.';

  @override
  String get authEnterValidEmailPassword =>
      'Vnesi veljavno e-pošto in geslo (vsaj 8 znakov).';

  @override
  String get authEnterValidEmailInline => 'Vnesi veljaven e-poštni naslov.';

  @override
  String get authPasswordPolicyError =>
      'Geslo mora biti dolgo vsaj 8 znakov in vsebuje črko ter številko.';

  @override
  String get authPasswordMismatchInline => 'Gesli se ne ujemata.';

  @override
  String get authAccountAlreadyExistsToast =>
      'Račun s tem e-poštnim naslovom že obstaja. Prijavi se.';

  @override
  String get authSignInLead =>
      'Shranjuj kraje, spremljaj umetnike in nadaljuj na katerikoli napravi.';

  @override
  String get authEmailSignInMismatch =>
      'E-pošta in geslo se ne ujemata. Poskusi znova ali ponastavi geslo.';

  @override
  String get authEmailSignInMismatchWithGoogle =>
      'E-pošta in geslo se ne ujemata. Poskusi znova ali ponastavi geslo. Če imaš račun prek Googla, uporabi tisti gumb.';

  @override
  String get authEmailSignInMismatchWithWalletOnly =>
      'E-pošta in geslo se ne ujemata. Poskusi znova ali ponastavi geslo. Če se prijavljaš z denarnico, uporabi tisti gumb.';

  @override
  String get authEmailSignInMismatchWithWallet =>
      'E-pošta in geslo se ne ujemata. Poskusi znova ali ponastavi geslo. Če imaš račun prek Googla ali denarnice, uporabi tisti gumb.';

  @override
  String get postAuthNotYet => 'Še ne';

  @override
  String get authVerifyLinkDeadLead =>
      'Ta povezava ne deluje več. Je e-pošta že potrjena? Prijavi se. Sicer ti pošljemo novo.';

  @override
  String get postAuthTitle => 'Trenutek';

  @override
  String get postAuthStepSignIn => 'Prijavljamo te.';

  @override
  String get postAuthStepProfile => 'Pridobivamo tvoj profil.';

  @override
  String get postAuthStepSaved => 'Prinašamo shranjene kraje.';

  @override
  String get postAuthStepNearly => 'Skoraj gotovo.';

  @override
  String get authTitleRegister => 'Nov račun';

  @override
  String get authTitleVerify => 'Še malo';

  @override
  String get authTitleNewPassword => 'Novo geslo';

  @override
  String get authTitleDone => 'Urejeno';

  @override
  String get authRegisterLead =>
      'Ustvari profil, da shraniš kraje in spremljaš umetnike.';

  @override
  String authVerifyEmailSentTo(Object email) {
    return 'Povezavo smo poslali na $email. Odpri jo in končaj.';
  }

  @override
  String get authVerifyEmailOtherAccountBody =>
      'Tvoj e-naslov je potrjen. Prijavi se, če želiš uporabljati ta račun.';

  @override
  String get authVerifyLinkOpened => 'Preveri potrditev';

  @override
  String get authSecureAccountChecking => 'Preverjamo tvoj račun.';

  @override
  String get authSendAgain => 'Pošlji znova';

  @override
  String get authSentAgain => 'Zahtevano znova.';

  @override
  String authSendAgainInMinutes(int minutes) {
    return 'Preveč zahtev. Poskusi znova čez približno $minutes min.';
  }

  @override
  String get authEmailSignInFailed =>
      'Prijava z e-pošto ni uspela. Poskusi znova.';

  @override
  String get authTwoStepNeedsUpdate =>
      'Ta račun uporablja prijavo v dveh korakih. Za prijavo posodobi aplikacijo.';

  @override
  String get authWalletSignInFailed =>
      'Prijava z denarnico ni uspela. Poskusi znova.';

  @override
  String get authRegistrationFailed => 'Registracija ni uspela. Poskusi znova.';

  @override
  String get authSecureAccountAddRefusedInline =>
      'Tega e-naslova in gesla nismo mogli dodati. Preveri e-naslov ali poskusi z drugim.';

  @override
  String get authVerifyEmailRegistrationToast =>
      'Registracija uspešna. Preveri e-pošto za potrditev računa.';

  @override
  String get authEmailNotVerifiedToast =>
      'E-pošta ni potrjena. Preveri prejeto pošto.';

  @override
  String get authEmailNotVerifiedBadge => 'E-pošta ni potrjena';

  @override
  String get authForgotPasswordLink => 'Se ne spomniš gesla?';

  @override
  String get authVerifyEmailTitle => 'Potrdi e-pošto';

  @override
  String get authVerifyEmailSubtitle =>
      'Poslali smo povezavo za potrditev. Odpri jo, da dokončaš nastavitev računa.';

  @override
  String get authVerifyEmailHighlightInbox =>
      'Odpri e-poštno aplikacijo in poišči naše sporočilo';

  @override
  String get authVerifyEmailHighlightSpam =>
      'Če sporočila ne vidiš, preveri vsiljeno pošto.';

  @override
  String get authVerifyEmailHighlightSecure =>
      'Povezave iz varnostnih razlogov potečejo.';

  @override
  String get authVerifyEmailStatusVerifying => 'Potrjevanje…';

  @override
  String get authVerifyEmailStatusVerified => 'E-pošta potrjena';

  @override
  String get authVerifyEmailStatusPending => 'Čakanje na potrditev';

  @override
  String get authVerifyEmailNotConfirmedYet =>
      'Še ni potrjeno. Odpri povezavo v sporočilu in poskusi znova.';

  @override
  String get authVerifyEmailNotSent =>
      'Sporočilo ni bilo poslano. Poskusi znova.';

  @override
  String get authVerifyEmailResendButton =>
      'Ponovno pošlji potrditveno e-pošto';

  @override
  String get authVerifyEmailEnterEmailInline =>
      'Vnesi e-pošto za ponovno pošiljanje potrditve.';

  @override
  String get authVerifyEmailResendToast =>
      'Če račun za ta e-poštni naslov obstaja, bomo kmalu poslali potrditveno e-pošto.';

  @override
  String get authVerifyEmailResendFailedInline =>
      'Ponovno pošiljanje ni uspelo. Poskusi znova.';

  @override
  String get authVerifyEmailFailedInline =>
      'Preverjanje ni uspelo. Poskusi znova.';

  @override
  String get authVerifyEmailSuccessToast =>
      'E-pošta potrjena. Zdaj se lahko prijaviš.';

  @override
  String get authVerifyEmailSignInHint => 'Po potrditvi se vrni in se prijavi.';

  @override
  String get authForgotPasswordTitle => 'Ponastavi geslo';

  @override
  String get authForgotPasswordSubtitle =>
      'Vnesi e-pošto in poslali bomo povezavo za ponastavitev.';

  @override
  String get authForgotPasswordHighlightOne =>
      'Zaradi varnosti ne povemo, ali račun obstaja.';

  @override
  String get authForgotPasswordHighlightTwo => 'Povezave hitro potečejo.';

  @override
  String get authForgotPasswordEnterEmailInline => 'Vnesi e-pošto.';

  @override
  String get authForgotPasswordSendButton => 'Pošlji povezavo';

  @override
  String get authForgotPasswordSentToast =>
      'Če račun za ta e-poštni naslov obstaja, bomo kmalu poslali povezavo za ponastavitev.';

  @override
  String get authForgotPasswordFailedInline =>
      'Zahteva ni uspela. Poskusi znova.';

  @override
  String get authResetPasswordTitle => 'Izberi novo geslo';

  @override
  String get authResetPasswordSubtitle => 'Ustvari novo geslo za svoj račun.';

  @override
  String get authResetPasswordHighlightOne => 'Uporabi močno geslo.';

  @override
  String get authResetPasswordHighlightTwo =>
      'Povezava za ponastavitev deluje enkrat.';

  @override
  String get authResetPasswordMissingTokenInline =>
      'Povezavi za ponastavitev manjka žeton.';

  @override
  String get authResetPasswordSubmitButton => 'Ponastavi geslo';

  @override
  String get authResetPasswordSuccessToast =>
      'Geslo posodobljeno. Zdaj se lahko prijaviš.';

  @override
  String get authResetPasswordFailedInline =>
      'Ponastavitev ni uspela. Povezava je morda neveljavna ali potekla.';

  @override
  String get authResetPasswordTryAgainInline =>
      'Gesla trenutno nismo mogli ponastaviti. Poskusi znova.';

  @override
  String get authGoogleSignInFailed =>
      'Prijava z Googlom ni uspela. Poskusi znova.';

  @override
  String get authSignerProvisioningFailed =>
      'Priprava dostopa do denarnice na tej napravi ni uspela.';

  @override
  String authGoogleRateLimitedRetryIn(Object duration) {
    return 'Prijava z Googlom je začasno omejena. Poskusi znova čez ~$duration.';
  }

  @override
  String get authConnectWalletButton => 'Poveži denarnico';

  @override
  String get authUseWalletInstead => 'Uporabi denarnico';

  @override
  String get authSelfCustodyWalletHint =>
      'Če že uporabljaš samoupravljano denarnico, jo poveži za nadaljevanje z obstoječo identiteto art.kubus.';

  @override
  String get authConnectWalletModalTitle => 'Poveži denarnico';

  @override
  String get authConnectWalletModalDescriptionSignIn =>
      'Podpis odobri, če želiš uporabljati denarnico na tej napravi. Prijava je brez provizije.';

  @override
  String get authConnectWalletModalDescriptionRegister =>
      'Podpis odobri, če želiš denarnico uporabljati po ustvarjanju profila. Provizije ni.';

  @override
  String get authWalletOptionWalletConnect => 'WalletConnect';

  @override
  String get authWalletOptionOtherWallets => 'Druge denarnice';

  @override
  String get authOrLogInWithEmailOrUsername =>
      'Ali pa se prijavi z e-pošto ali uporabniškim imenom';

  @override
  String get authOrUseEmail => 'Ali uporabi e-pošto';

  @override
  String get authNeedAccountRegister => 'Nimaš računa? Registracija';

  @override
  String get authHaveAccountSignIn => 'Že imaš račun? Prijava';

  @override
  String get authSignInWithEmail => 'Prijava z e-pošto';

  @override
  String get authContinueWithEmail => 'Nadaljuj z e-pošto';

  @override
  String get authContinueWithPasskey => 'Nadaljuj s ključem za dostop';

  @override
  String get authPasskeySignInFailed => 'Prijava s ključem za dostop ni uspela';

  @override
  String get accountPasskeySectionTitle => 'Ključi za dostop do računa';

  @override
  String get accountPasskeySectionBody =>
      'Prijavi se brez gesla s ključem za dostop v tej napravi ali brskalniku.';

  @override
  String get accountPasskeyCreateAction => 'Ustvari ključ za dostop';

  @override
  String get accountPasskeyAddedToast => 'Ključ za dostop dodan';

  @override
  String get accountPasskeyRemovedToast => 'Ključ za dostop odstranjen';

  @override
  String get accountPasskeyAddFailedToast =>
      'Ključa za dostop ni bilo mogoče dodati';

  @override
  String get accountPasskeyRemoveFailedToast =>
      'Ključa za dostop ni bilo mogoče odstraniti';

  @override
  String get accountPasskeyRemoveAction => 'Odstrani ključ za dostop';

  @override
  String get accountPasskeySignInReadyStatus =>
      'Prijava s ključem za dostop je pripravljena';

  @override
  String get accountPasskeyNotConfiguredStatus =>
      'Prijava s ključem za dostop še ni nastavljena';

  @override
  String get passkeyProtectionEnableAction =>
      'Omogoči zaščito s ključem za dostop';

  @override
  String get passkeyProtectionWalletRecoveryReady =>
      'Obnovitev denarnice s ključem za dostop je pripravljena';

  @override
  String get passkeyProtectionSignInOnlyMessage =>
      'Prijava s ključem za dostop je pripravljena. Za obnovitev denarnice na tej napravi še vedno potrebujete obnovitveno geslo ali obnovitveno frazo.';

  @override
  String get passkeyProtectionPrfUnsupportedMessage =>
      'Ta naprava podpira prijavo s ključem za dostop, ne pa tudi obnovitve denarnice s ključem za dostop.';

  @override
  String get passkeyProtectionWalletRecoveryUnavailable =>
      'Obnovitev denarnice s ključem za dostop ni na voljo';

  @override
  String get authShowOtherOptions => 'Prikaži druge možnosti';

  @override
  String get authHideOtherOptions => 'Skrij druge možnosti';

  @override
  String get authOtherOptionsLabel => 'Drugi načini za nadaljevanje';

  @override
  String get authRestoreWalletTitle =>
      'Obnovi denarnico iz šifrirane varnostne kopije';

  @override
  String get authRestoreWalletBeforeSignInDescription =>
      'Vnesi obnovitveno geslo, da pred zaključkom prijave obnoviš dostop do denarnice na tej napravi.';

  @override
  String get authRestoreWalletForAccountDescription =>
      'Vnesi obnovitveno geslo, da za ta račun na tej napravi obnoviš dostop do denarnice.';

  @override
  String get authRestoreWalletAction => 'Obnovi denarnico';

  @override
  String get authSecureAccountTitle => 'Zavaruj svoj račun';

  @override
  String get authSecureAccountButton => 'Zavaruj račun';

  @override
  String get authSecureAccountAddPasswordTitle => 'Dodaj geslo';

  @override
  String get authSecureAccountAddPasswordButton => 'Dodaj geslo';

  @override
  String get authSecureAccountPasswordAddedToast =>
      'Geslo je dodano tvojemu računu.';

  @override
  String get authSecureAccountVerificationSentTitle =>
      'Potrditvena e-pošta je poslana';

  @override
  String get authSecureAccountVerificationSentSubtitle =>
      'Tvoja prijava je še aktivna. Potrdi e-pošto, ko lahko.';

  @override
  String get authSecureAccountSecuredTitle => 'Račun je zavarovan';

  @override
  String get authSecureAccountSecuredVerifiedSubtitle =>
      'Tvoja e-pošta in geslo sta pripravljena za obnovitveno prijavo.';

  @override
  String get authSecureAccountSecuredUnverifiedSubtitle =>
      'Geslo je nastavljeno, zdaj potrdi še e-pošto.';

  @override
  String get authSecureAccountFormAddPasswordSubtitle =>
      'Tvoj e-naslov je že povezan. Dodaj geslo, da prideš v račun tudi brez Googla.';

  @override
  String get authSecureAccountFormDefaultSubtitle =>
      'Dodaj e-pošto in geslo, da lahko račun obnoviš, če izgubiš napravo. E-pošto lahko potrdiš kasneje.';

  @override
  String get authSecureAccountPromptAddPasswordBody =>
      'Tvoj Google račun je pripravljen. Dodaj geslo zdaj, da lahko račun obnoviš tudi brez Googla.';

  @override
  String get authSecureAccountBannerAddPasswordSubtitle =>
      'Tvoja e-pošta je že povezana. Dodaj geslo za obnovitev.';

  @override
  String get authSecureAccountSettingsAddPasswordSubtitle =>
      'Dodaj geslo za obnovitev';

  @override
  String get authSecureAccountSettingsAddEmailPasswordSubtitle =>
      'Dodaj e-pošto in geslo za obnovitev';

  @override
  String get commonEnable => 'Omogoči';

  @override
  String get commonFollow => 'Sledi';

  @override
  String get commonFollowing => 'Slediš';

  @override
  String get onboardingFlowVerifyLastBody =>
      'V nabiralniku poišči sporočilo in potrdi e-pošto, da dokončaš ustvarjanje računa.';

  @override
  String get onboardingStepWalletSetupTitle => 'Nastavi denarnico';

  @override
  String get onboardingStepWalletSecurityTitle => 'Zavaruj denarnico';

  @override
  String get onboardingFlowWalletBackupIntroRecoveryPhraseLabel =>
      'Obnovitvena fraza';

  @override
  String get onboardingFlowWalletBackupIntroRecoveryPhraseBody =>
      'Obnovitveno frazo kopiraj in jo varno shrani brez povezave. To je edini način, da denarnico obnoviš, če izgubiš napravo.';

  @override
  String get onboardingFlowWalletBackupIntroEncryptedBackupLabel =>
      'Šifrirana strežniška varnostna kopija';

  @override
  String get onboardingFlowWalletBackupIntroEncryptedBackupBody =>
      'Ustvari šifrirano strežniško varnostno kopijo kot drugo pot za obnovitev, obnovitveno geslo pa shrani posebej in enako skrbno.';

  @override
  String get onboardingFlowWalletBackupIntroPasskeyLabel =>
      'Zaščita s passkeyem';

  @override
  String get onboardingFlowWalletBackupIntroPasskeyBody =>
      'V podprtih brskalnikih po ustvarjeni šifrirani kopiji dodaj passkey za še močnejšo zaščito.';

  @override
  String get onboardingFlowWalletBackupNoWallet =>
      'Denarnica za varnostno kopijo še ni na voljo.';

  @override
  String get onboardingFlowRoleSaving => 'Vloga se shranjuje ...';

  @override
  String get onboardingFlowRoleSaveFailed =>
      'Vloge ni bilo mogoče shraniti. Poskusi znova.';

  @override
  String get onboardingFlowPermissionLocation => 'Lokacija';

  @override
  String get onboardingFlowPermissionNotifications => 'Obvestila';

  @override
  String get pendingActionSaveFailed =>
      'Shranjevanje ni uspelo. Poskusi znova.';

  @override
  String get pendingActionLikeFailed =>
      'Všečka ni bilo mogoče posodobiti. Poskusi znova.';

  @override
  String get pendingActionFollowFailed =>
      'Sledenja ni bilo mogoče posodobiti. Poskusi znova.';

  @override
  String get pendingActionCommentFailed =>
      'Komentarja ni bilo mogoče poslati. Poskusi znova.';

  @override
  String get pendingActionClaimInstitutionFailed =>
      'Obrazca za prevzem profila institucije ni bilo mogoče znova odpreti. Poskusi znova.';

  @override
  String get pendingActionClaimMarkerFailed =>
      'Obrazca za zahtevek glede označevalca ni bilo mogoče znova odpreti. Poskusi znova.';

  @override
  String get pendingActionAddMarkerFailed =>
      'Obrazca za označevalec ni bilo mogoče znova odpreti. Poskusi znova.';

  @override
  String get pendingActionContributeFailed =>
      'Prispevka ni bilo mogoče oddati. Poskusi znova.';

  @override
  String get pendingActionSupportContactFailed =>
      'Sporočila podpori ni bilo mogoče poslati. Poskusi znova.';

  @override
  String get pendingActionSupportBugFailed =>
      'Prijave ni bilo mogoče poslati. Poskusi znova.';

  @override
  String get pendingActionSupportReplyFailed =>
      'Odgovora ni bilo mogoče poslati. Poskusi znova.';

  @override
  String get onboardingFlowVerifyContinue => 'Preveri potrditev';

  @override
  String get onboardingFlowVerifySignInPrompt =>
      'Potrjeno – za dokončanje prijave vnesi geslo';

  @override
  String get onboardingFlowVerifySigningIn => 'Potrjeno – prijavljamo te ...';

  @override
  String get onboardingFlowVerifySignedInSuccess =>
      'Potrjen račun je uspešno prijavljen.';

  @override
  String get onboardingFlowVerifySessionMismatch =>
      'Seja prijave se ne ujema. Prijavi se s potrjenim e-poštnim naslovom.';

  @override
  String onboardingFlowVerificationDifferentAccountWarning(Object email) {
    return 'Prijava je uporabila drug račun. Za dokončanje potrditve uporabi $email.';
  }

  @override
  String get onboardingFlowProfileRefreshPending =>
      'Prijava je uspela, osvežitev profila pa se še usklajuje. Nadaljuj.';

  @override
  String get onboardingFlowSignedInFinishing =>
      'Prijava je uspela. Dokončujemo uvodno nastavitev ...';

  @override
  String get onboardingFlowVerifyEmailConfirmedHint =>
      'E-pošta je potrjena. Nadaljuj za dokončanje uvodne nastavitve.';

  @override
  String get onboardingFlowVerifySignInTitle => 'Za dokončanje se prijavi';

  @override
  String get onboardingFlowVerifySignInDescription =>
      'Za dokončanje uvodne nastavitve uporabi potrjeno e-pošto in geslo.';

  @override
  String get onboardingFlowProfileAvatarPickFailed =>
      'Izbira avatarja trenutno ni na voljo.';

  @override
  String get onboardingFlowWalletBackupCreateEncryptedTitle =>
      'Ustvari šifrirano strežniško varnostno kopijo';

  @override
  String get onboardingFlowWalletBackupCreateEncryptedDescription =>
      'Izberi obnovitveno geslo in ga shrani ločeno od obnovitvene fraze.';

  @override
  String get onboardingFlowWalletBackupCreateEncryptedAction =>
      'Ustvari kopijo';

  @override
  String get onboardingFlowWalletBackupEncryptedSaved =>
      'Šifrirana strežniška varnostna kopija je shranjena.';

  @override
  String get onboardingFlowWalletBackupPasskeyDialogTitle => 'Dodaj passkey';

  @override
  String get onboardingFlowWalletBackupPasskeyDialogLabel => 'Ime passkeya';

  @override
  String get onboardingFlowWalletBackupPasskeyDialogDescription =>
      'Dodaj passkey za zaščito šifrirane strežniške varnostne kopije v tem brskalniku ali napravi.';

  @override
  String get onboardingFlowWalletBackupPasskeyDialogDefaultName => 'Ta naprava';

  @override
  String get onboardingFlowWalletBackupPasskeyDialogAction => 'Dodaj passkey';

  @override
  String onboardingFlowWalletBackupPasskeyAdded(Object passkeyName) {
    return 'Passkey \"$passkeyName\" je dodan.';
  }

  @override
  String get onboardingFlowDaoReviewCompleteFormError =>
      'Pred nadaljevanjem izpolni obrazec pregleda.';

  @override
  String get onboardingWelcomeTitle =>
      'art.kubus je odprta umetniška platforma.';

  @override
  String get onboardingWelcomeSubtitle => 'Skupnostno odkrivanje kulture';

  @override
  String get onboardingWelcomeDescription =>
      'Odkrivaj lokalno umetnost, ustvarjalce, institucije, razstave in dela v javnem prostoru. art.kubus povezuje skupnostni umetniški zemljevid z infrastrukturo javnega kulturnega arhiva.';

  @override
  String get onboardingExploreTitle => 'Raziskuj odprti zemljevid umetnosti';

  @override
  String get onboardingExploreSubtitle => 'Odkrij lokalno in javno umetnost';

  @override
  String get onboardingExploreDescription =>
      'S skupnostno ustvarjenim kulturnim zemljevidom najdi umetnine, razstave, institucije, ustvarjalce in zgodbe javnega prostora v bližini.';

  @override
  String get onboardingCreateTitle => 'Deli umetnost in kontekst';

  @override
  String get onboardingCreateSubtitle => 'Prispevaj v kulturni arhiv';

  @override
  String get onboardingCreateDescription =>
      'Objavi umetnine, dokumentiraj prakso, dodaj kontekst in pripravi AR plasti, kadar podpirajo delo.';

  @override
  String get onboardingCommunityTitle => 'Pridruži se umetniški skupnosti';

  @override
  String get onboardingCommunitySubtitle => 'Skupnost na prvem mestu';

  @override
  String get onboardingCommunityDescription =>
      'Sledi ustvarjalcem in institucijam, razpravljaj o delih, sodeluj in povečaj vidnost lokalnega kulturnega dogajanja.';

  @override
  String get onboardingCollectiblesTitle =>
      'Digitalne izdaje in zapisi prisotnosti';

  @override
  String get onboardingCollectiblesSubtitle =>
      'Kulturni spomin, obiski in lastništvo';

  @override
  String get onboardingCollectiblesDescription =>
      'Zapis prisotnosti lahko dokumentira obisk. Umetniki lahko ustvarijo digitalne izdaje, povezane z umetnino. Odkrivanje umetnosti in skupnost delujeta brez denarnice.';

  @override
  String get onboardingGrantPermissions => 'Dovoli dostop';

  @override
  String get onboardingSkipPermissions => 'Preskoči dovoljenja';

  @override
  String get permissionsChecking => 'Preverjam dovoljenja…';

  @override
  String get permissionsSkipAll => 'Preskoči vse';

  @override
  String get permissionsBenefitsTitle => 'Kaj lahko počneš:';

  @override
  String get permissionsPrivacyNote =>
      'Tvoja zasebnost je pomembna. Dovoljenja uporabljamo samo za funkcije, ki jih omogočiš, in jih lahko kadarkoli spremeniš.';

  @override
  String get permissionsGrantedLabel => 'Dovoljenje odobreno';

  @override
  String get permissionsGetStarted => 'Začnimo';

  @override
  String get permissionsNextPermission => 'Naslednje dovoljenje';

  @override
  String get permissionsGrantPermission => 'Dovoli';

  @override
  String get permissionsSkipThisPermission => 'Preskoči to dovoljenje';

  @override
  String permissionsPermissionGrantedToast(Object permission) {
    return 'Dovoljenje odobreno: $permission';
  }

  @override
  String get permissionsPermissionRequiredTitle => 'Potrebno dovoljenje';

  @override
  String permissionsOpenSettingsDialogContent(Object permission) {
    return 'Za omogočitev $permission odpri Nastavitve in odobri dovoljenje.';
  }

  @override
  String get permissionsOpenSettings => 'Odpri nastavitve';

  @override
  String get permissionsLocationTitle => 'Najdi umetnost v bližini';

  @override
  String get permissionsLocationSubtitle => 'Umetnine in kraji v bližini';

  @override
  String get permissionsLocationDescription =>
      'Lokacijo uporabljamo za prikaz bližnjih umetnin, označevalcev in razstav. Brez nje lahko še vedno brskaš.';

  @override
  String get permissionsLocationBenefit1 => 'Poišči umetnine v bližini';

  @override
  String get permissionsLocationBenefit2 =>
      'Odkrij lokalne galerije in razstave';

  @override
  String get permissionsLocationBenefit3 =>
      'Prejemaj obvestila o dogodkih v bližini';

  @override
  String get permissionsLocationBenefit4 => 'Spremljaj svoje raziskovanje';

  @override
  String get permissionsCameraTitle => 'Kamera za AR plasti';

  @override
  String get permissionsCameraSubtitle => 'AR piloti v razvoju';

  @override
  String get permissionsCameraDescription =>
      'Dostop do kamere podpira AR plasti v razvoju, vključno s predogledi, postavitvijo in zajemom, ko bodo piloti na voljo.';

  @override
  String get permissionsCameraBenefit1 =>
      'Predoglej si AR plasti, ko bodo piloti na voljo';

  @override
  String get permissionsCameraBenefit2 => 'Pripravi virtualne postavitve';

  @override
  String get permissionsCameraBenefit3 => 'Ustvari fotografije za deljenje';

  @override
  String get permissionsCameraBenefit4 => 'Skeniraj QR kode za odklep vsebine';

  @override
  String get permissionsNotificationsTitle => 'Obvestila';

  @override
  String get permissionsNotificationsSubtitle => 'Ostani na tekočem';

  @override
  String get permissionsNotificationsDescription =>
      'Prejemaj obvestila o novih umetninah, razstavah, dogodkih in dejavnosti skupnosti. Zapise sodelovanja lahko omogočiš kasneje.';

  @override
  String get permissionsNotificationsBenefit1 => 'Obvestila o novih umetninah';

  @override
  String get permissionsNotificationsBenefit2 => 'Napredek in priznanja';

  @override
  String get permissionsNotificationsBenefit3 =>
      'Zapisi sodelovanja in razstavne novosti';

  @override
  String get permissionsNotificationsBenefit4 =>
      'Opomniki o dogodkih v skupnosti';

  @override
  String get permissionsPhotosTitle => 'Dostop do shrambe';

  @override
  String get permissionsPhotosSubtitle => 'Shranjuj svoje stvaritve';

  @override
  String get permissionsPhotosDescription =>
      'Shranjuj posnetke AR pilotov in prenose v fototeko, ko bodo te funkcije na voljo.';

  @override
  String get permissionsPhotosBenefit1 =>
      'Shranjuj posnetke AR pilotov med fotografije';

  @override
  String get permissionsPhotosBenefit2 => 'Prenesi slike umetnin';

  @override
  String get permissionsPhotosBenefit3 => 'Izvozi stvaritve za deljenje';

  @override
  String get permissionsPhotosBenefit4 => 'Ohrani zbirko dostopno';

  @override
  String get settingsTitle => 'Nastavitve';

  @override
  String get settingsLanguageTitle => 'Jezik';

  @override
  String get languageSlovenian => 'Slovenščina';

  @override
  String get languageEnglish => 'Angleščina';

  @override
  String get commonOn => 'Vklopljeno';

  @override
  String get commonOff => 'Izklopljeno';

  @override
  String get commonEnabled => 'Omogočeno';

  @override
  String get commonDisabled => 'Onemogočeno';

  @override
  String get commonAvailable => 'Na voljo';

  @override
  String get commonNotAvailable => 'Ni na voljo';

  @override
  String get desktopSettingsProfileSectionSubtitle =>
      'Posodobi podatke profila, ki so vidni drugim uporabnikom';

  @override
  String get desktopSettingsDisplayNameLabel => 'Prikazno ime';

  @override
  String get desktopSettingsDisplayNameHint => 'Vnesi svoje ime';

  @override
  String get desktopSettingsUsernameLabel => 'Uporabniško ime';

  @override
  String get desktopSettingsUsernameHint => '@username';

  @override
  String get desktopSettingsBioLabel => 'Opis';

  @override
  String get desktopSettingsBioHint => 'Povej nam nekaj o sebi';

  @override
  String get desktopSettingsWebsiteLabel => 'Spletna stran';

  @override
  String get desktopSettingsWebsiteHint => 'https://';

  @override
  String get desktopSettingsLocationLabel => 'Lokacija';

  @override
  String get desktopSettingsLocationHint => 'Mesto, država';

  @override
  String get desktopSettingsViewWalletButton => 'Ogled denarnice';

  @override
  String get desktopSettingsDisconnectWalletDialogTitle => 'Odklopi denarnico';

  @override
  String get desktopSettingsDisconnectWalletDialogBody =>
      'Odklopim denarnico s te naprave? Kadarkoli jo lahko znova povežeš.';

  @override
  String get desktopSettingsWalletDisconnectedToast =>
      'Denarnica je odklopljena';

  @override
  String get desktopSettingsDisconnectButton => 'Odklopi';

  @override
  String get desktopSettingsExportingDataToast => 'Izvažam podatke…';

  @override
  String get desktopSettingsPlatformSubtitle =>
      'Preveri, katere zmožnosti so na voljo na tej napravi';

  @override
  String get desktopSettingsShowAchievementsTitle => 'Pokaži značke';

  @override
  String get desktopSettingsAllowMessagesTitle => 'Dovoli sporočila';

  @override
  String get desktopSettingsAllowMessagesSubtitle =>
      'Dovoli drugim, da ti pošljejo sporočilo';

  @override
  String get desktopSettingsAchievementsTitle => 'Značke in priznanja';

  @override
  String get desktopSettingsAchievementsSubtitle =>
      'Spremljaj mejnike in znake sodelovanja brez obljub o finančnih nagradah';

  @override
  String get desktopSettingsAchievementsStatArtworksDiscovered =>
      'Odkrite umetnine';

  @override
  String get desktopSettingsAchievementsStatArViews => 'Ogledi AR';

  @override
  String get desktopSettingsAchievementsStatEventsAttended =>
      'Obiskani dogodki';

  @override
  String get achievementsStatKub8Earned => 'KUB8 iz značk';

  @override
  String get achievementUnlockedLabel => 'Odklenjeno';

  @override
  String get desktopSettingsAchievementFirstDiscoveryTitle => 'Prvo odkritje';

  @override
  String get desktopSettingsAchievementFirstDiscoveryDescription =>
      'Odkrij prvo javno umetnino';

  @override
  String get desktopSettingsAchievementArtCollectorTitle =>
      'Raziskovalec umetnosti';

  @override
  String get desktopSettingsAchievementArtCollectorDescription =>
      'Oglej si 10 umetnin z AR plastmi';

  @override
  String get desktopSettingsAchievementCommunityMemberTitle => 'Član skupnosti';

  @override
  String get desktopSettingsAchievementCommunityMemberDescription =>
      'Pridruži se 3 skupinam';

  @override
  String get desktopSettingsAchievementEventExplorerTitle =>
      'Raziskovalec dogodkov';

  @override
  String get desktopSettingsAchievementEventExplorerDescription =>
      'Obišči 5 umetniških dogodkov';

  @override
  String get desktopSettingsAchievementNftCreatorTitle =>
      'Prva digitalna izdaja';

  @override
  String get desktopSettingsAchievementNftCreatorDescription =>
      'Ustvari prvo digitalno izdajo';

  @override
  String get desktopSettingsFaqTileTitle => 'Pogosta vprašanja';

  @override
  String get desktopSettingsFaqTileSubtitle => 'Najpogostejša vprašanja';

  @override
  String get desktopSettingsContactSupportTileSubtitle => 'Pomoč naše ekipe';

  @override
  String get desktopSettingsReportBugTileTitle => 'Prijavi napako';

  @override
  String get desktopSettingsReportBugTileSubtitle =>
      'Pomagaj izboljšati aplikacijo';

  @override
  String get desktopSettingsOpeningBugReportToast =>
      'Odpiram obrazec za prijavo napake…';

  @override
  String get desktopSettingsAboutSubtitle =>
      'Odprta umetniška platforma, ki povezuje umetnike, institucije in javni prostor';

  @override
  String get desktopSettingsFeaturesSectionTitle => 'Funkcije';

  @override
  String get desktopSettingsFeatureArDiscoveryTitle => 'AR plasti v razvoju';

  @override
  String get desktopSettingsFeatureArDiscoveryDescription =>
      'Priprava na AR predoglede, ko bodo piloti na voljo.';

  @override
  String get desktopSettingsFeatureWeb3IntegrationTitle =>
      'Denarnica in dostop do Spleta 3';

  @override
  String get desktopSettingsFeatureWeb3IntegrationDescription =>
      'Denarnico poveži le, če želiš atribucijo, digitalne izdaje ali prihodnja orodja za sodelovanje. Osnovno odkrivanje in skupnost delujeta brez nje.';

  @override
  String get desktopSettingsFeatureNftMintingTitle => 'Digitalne izdaje';

  @override
  String get desktopSettingsFeatureNftMintingDescription =>
      'Ustvarjaj in upravljaj digitalne izdaje, povezane z umetninami.';

  @override
  String get desktopSettingsFeatureCommunityTitle => 'Skupnost';

  @override
  String get desktopSettingsFeatureCommunityDescription =>
      'Poveži se z ustvarjalci, institucijami in skupnostjo';

  @override
  String get desktopSettingsFeatureInstitutionsTitle => 'Institucije';

  @override
  String get desktopSettingsFeatureInstitutionsDescription =>
      'Sodeluj z galerijami in muzeji';

  @override
  String get settingsNoWalletConnected => 'Denarnica ni povezana';

  @override
  String get settingsReduceEffectsTitle => 'Manj učinkov';

  @override
  String get settingsReduceEffectsSubtitle =>
      'Izklopi zameglitev, animacije in druge učinke';

  @override
  String get settingsReduceEffectsAutoSubtitle =>
      'Samodejno vklopljeno za to napravo';

  @override
  String get settingsShowGang => 'Pokaži druščino';

  @override
  String get settingsThemeModeTitle => 'Način teme';

  @override
  String get settingsThemeModeLight => 'Svetla';

  @override
  String get settingsThemeModeDark => 'Temna';

  @override
  String get settingsThemeModeSystem => 'Sistemska';

  @override
  String get settingsPlatformFeaturesSectionTitle => 'Funkcije platforme';

  @override
  String settingsRunningOnPlatform(Object platform) {
    return 'Zagnano na $platform';
  }

  @override
  String get settingsAvailableFeaturesLabel => 'Razpoložljive funkcije:';

  @override
  String get settingsDeveloperToolsSectionTitle => 'Razvijalska orodja';

  @override
  String get settingsDeveloperClearQuickActionsTitle => 'Počisti hitre akcije';

  @override
  String get settingsDeveloperClearQuickActionsSubtitle =>
      'Ponastavi nedavno obiskane zaslone';

  @override
  String get settingsDeveloperQuickActionsClearedToast =>
      'Hitre akcije so počiščene';

  @override
  String get settingsCapabilityCamera => 'Dostop do kamere (QR skener, AR)';

  @override
  String get settingsCapabilityAr => 'Funkcije obogatene resničnosti';

  @override
  String get settingsCapabilityNfc => 'NFC komunikacija';

  @override
  String get settingsCapabilityGps => 'Lokacijske storitve';

  @override
  String get settingsCapabilityBiometrics => 'Biometrično preverjanje';

  @override
  String get settingsCapabilityNotifications => 'Potisna obvestila';

  @override
  String get settingsCapabilityFileSystem => 'Dostop do datotečnega sistema';

  @override
  String get settingsCapabilityBluetooth => 'Povezljivost Bluetooth';

  @override
  String get settingsCapabilityVibration => 'Haptični odziv';

  @override
  String get settingsCapabilityOrientation => 'Orientacija naprave';

  @override
  String get settingsCapabilityBackground => 'Obdelava v ozadju';

  @override
  String get settingsProfileSectionTitle => 'Nastavitve profila';

  @override
  String get settingsSecuritySettingsTileTitle => 'Varnostne nastavitve';

  @override
  String get settingsEditProfileTileTitle => 'Uredi profil';

  @override
  String get settingsEditProfileTileSubtitle =>
      'Posodobi uporabniško ime, opis in avatar';

  @override
  String get settingsAccountManagementTileTitle => 'Upravljanje računa';

  @override
  String settingsAccountSummary(Object notificationsState) {
    return 'Obvestila: $notificationsState';
  }

  @override
  String get settingsRoleArtistTitle => 'Profil umetnika';

  @override
  String get settingsRoleArtistSubtitle =>
      'Pokaži razdelke umetnika (umetnine, zbirke)';

  @override
  String get settingsRoleInstitutionTitle => 'Profil institucije';

  @override
  String get settingsRoleInstitutionSubtitle =>
      'Pokaži razdelke institucije (dogodki, zbirke)';

  @override
  String get settingsWalletSectionTitle => 'Denarnica';

  @override
  String get settingsWalletConnectionTileTitle => 'Povezava denarnice';

  @override
  String get settingsWalletConnectionConnected => 'Povezano';

  @override
  String get settingsWalletConnectionNotConnected => 'Ni povezano';

  @override
  String get walletSessionAccountSignedIn => 'Prijava je aktivna';

  @override
  String get walletSessionAccountSignedOut => 'Brez prijave';

  @override
  String get walletSessionSignerReady => 'Podpisovanje je na voljo';

  @override
  String get walletSessionSignerMissing =>
      'Podpisovanje v tej napravi ni na voljo';

  @override
  String walletSessionStatusSummary(
      Object accountStatus, Object walletStatus, Object signerStatus) {
    return 'Račun: $accountStatus · Denarnica: $walletStatus · Dostop: $signerStatus';
  }

  @override
  String get walletActionSignInRequiredToast => 'Za nadaljevanje se prijavi.';

  @override
  String get walletActionConnectWalletRequiredToast =>
      'Za to dejanje, vezano na denarnico, poveži denarnico.';

  @override
  String get walletActionAccountShellNeedsWalletToast =>
      'Račun je prijavljen brez denarnice. Za nadaljevanje s tem dejanjem jo poveži.';

  @override
  String get walletActionEncryptedBackupRestoreToast =>
      'Na voljo je šifrirana varnostna kopija. Pred nadaljevanjem na tej napravi obnovi dostop do denarnice.';

  @override
  String get walletActionRecoveryNeededToast =>
      'Pred nadaljevanjem na tej napravi poveži denarnico ali uvozi obnovitveno frazo.';

  @override
  String get walletActionReadOnlyReconnectToast =>
      'Pred nadaljevanjem se znova poveži s ponudnikom denarnice ali na tej napravi uvozi obnovitveno frazo.';

  @override
  String get walletBackupStatusUnavailableHint =>
      'Stanje varnostne kopije trenutno ni na voljo. Poskusi znova čez trenutek.';

  @override
  String get settingsNetworkDevnetTitle => 'Omrežje';

  @override
  String get settingsNetworkDevnetSubtitle =>
      'Devnet. kubus web3 teče samo na testnem omrežju.';

  @override
  String get settingsTransactionHistoryTileTitle => 'Zgodovina transakcij';

  @override
  String get settingsTransactionHistoryTileSubtitle => 'Ogled vseh transakcij';

  @override
  String get settingsBackupSettingsTileTitle => 'Zaščita varnostnih kopij';

  @override
  String settingsAutoBackupSummary(Object status) {
    return 'Samodejna varnostna kopija: $status';
  }

  @override
  String get settingsBackupStatusNoWallet => 'Denarnica še ni povezana';

  @override
  String get settingsBackupStatusChecking => 'Preverjamo stanje denarnice…';

  @override
  String get settingsBackupStatusWalletless =>
      'Z računom ni povezana nobena denarnica';

  @override
  String get settingsBackupStatusNoBackup =>
      'Zaščita varnostne kopije še ni nastavljena';

  @override
  String get settingsBackupStatusRecoveryPhraseRequired =>
      'Obnovitveno frazo je še treba varnostno shraniti';

  @override
  String get settingsBackupStatusEncryptedServerBackup =>
      'Šifrirana strežniška varnostna kopija je nastavljena';

  @override
  String get settingsBackupStatusPasskeyProtection =>
      'Šifrirana strežniška varnostna kopija je zaščitena s passkeyem';

  @override
  String get settingsBackupStatusReadOnly =>
      'Na tej napravi je seja denarnice samo za branje';

  @override
  String get settingsBackupStatusEncryptedBackupRestoreAvailable =>
      'Šifrirana kopija je na voljo za obnovitev podpisovanja na tej napravi';

  @override
  String get settingsExportRecoveryPhraseTileTitle =>
      'Izvozi obnovitveno frazo';

  @override
  String get settingsImportWalletTileTitle =>
      'Uvozi obstoječo denarnico (napredno)';

  @override
  String get settingsImportWalletTileSubtitle =>
      'Uporabi obnovitveno frazo, ki jo že imaš';

  @override
  String get settingsSecurityPrivacySectionTitle => 'Varnost in zasebnost';

  @override
  String get settingsBiometricTileTitle => 'Biometrično preverjanje';

  @override
  String get settingsBiometricTileSubtitle =>
      'Uporabi prstni odtis ali prepoznavo obraza';

  @override
  String get settingsUseBiometricsOnUnlockTitle =>
      'Uporabi biometrijo za odklep';

  @override
  String get settingsUseBiometricsOnUnlockSubtitle =>
      'Pri odklepanju aplikacije daj prednost biometriji';

  @override
  String get settingsRequirePinTileTitle => 'Zahtevaj PIN';

  @override
  String get settingsRequirePinTileSubtitle =>
      'Za odklep aplikacije zahtevaj PIN';

  @override
  String get settingsSetPinTileTitle => 'Nastavi PIN aplikacije';

  @override
  String get settingsAutoLockTileTitle => 'Samodejno zaklepanje';

  @override
  String get settingsAutoLockTileSubtitle =>
      'Zakleni aplikacijo po neaktivnosti';

  @override
  String get settingsAutoLockNotSignOutHint =>
      'To zaklene aplikacijo. Ne odjavi te.';

  @override
  String get settingsDataAnalyticsSectionTitle => 'Podatki in analitika';

  @override
  String get settingsAnalyticsTileTitle => 'Analitika';

  @override
  String get settingsAnalyticsTileSubtitle => 'Pomagaj izboljšati aplikacijo';

  @override
  String get settingsSkipOnboardingTileTitle => 'Preskoči uvod';

  @override
  String get settingsSkipOnboardingTileSubtitle =>
      'Preskoči pozdravne zaslone za vračajoče uporabnike';

  @override
  String get settingsDataExportTileTitle => 'Zahtevaj kopijo svojih podatkov';

  @override
  String get settingsDataExportTileSubtitle =>
      'Ena datoteka s podatki tvojega računa';

  @override
  String get settingsAboutSectionTitle => 'O aplikaciji';

  @override
  String get settingsGroupAccount => 'Račun';

  @override
  String get settingsGroupExperience => 'Izkušnja';

  @override
  String get settingsGroupInfrastructure => 'Infrastruktura';

  @override
  String get settingsAboutVersionTileTitle => 'Različica';

  @override
  String get settingsAboutTermsTileTitle => 'Pogoji uporabe';

  @override
  String get settingsAboutTermsTileSubtitle => 'Preberi pogoje';

  @override
  String get settingsAboutPrivacyTileTitle => 'Pravilnik o zasebnosti';

  @override
  String get settingsAboutPrivacyTileSubtitle => 'Preberi naš pravilnik';

  @override
  String get settingsAboutSupportTileTitle => 'Podpora';

  @override
  String get settingsAboutSupportTileSubtitle => 'Pomoč ali prijava težav';

  @override
  String get settingsAboutLicensesTileTitle => 'Licence odprtokodnih komponent';

  @override
  String get settingsAboutLicensesTileSubtitle => 'Ogled licenc tretjih oseb';

  @override
  String get settingsDangerZoneSectionTitle => 'Nevarno območje';

  @override
  String get settingsLogoutTileTitle => 'Odjavi se';

  @override
  String get settingsLogoutTileSubtitle =>
      'Odjavi se in počisti sejo na tej napravi';

  @override
  String get settingsResetAppTileTitle => 'Ponastavi aplikacijo';

  @override
  String get settingsDeleteAccountTileTitle => 'Izbriši račun';

  @override
  String get settingsConnectWalletFirstToast => 'Najprej poveži denarnico';

  @override
  String get settingsBackupWalletDialogTitle =>
      'Varnostno shrani obnovitveno frazo';

  @override
  String get settingsBackupWalletDialogIntro =>
      'Prikazana bo tvoja obnovitvena fraza. Kdor jo vidi, lahko prevzame nadzor nad to denarnico.';

  @override
  String get settingsSecurityWarningBullets =>
      '• Poskrbi, da si na zasebnem mestu\n• Nikoli ne deli obnovitvene fraze ali obnovitvenega gesla\n• Oboje shrani ločeno in varno brez povezave';

  @override
  String get settingsConnectOrCreateWalletFirstToast =>
      'Najprej poveži ali ustvari denarnico.';

  @override
  String get settingsAutoLockImmediately => 'Takoj';

  @override
  String get settingsAutoLock10Seconds => '10 sekund';

  @override
  String get settingsAutoLock30Seconds => '30 sekund';

  @override
  String get settingsAutoLock1Minute => '1 minuta';

  @override
  String get settingsAutoLock5Minutes => '5 minut';

  @override
  String get settingsAutoLock15Minutes => '15 minut';

  @override
  String get settingsAutoLock30Minutes => '30 minut';

  @override
  String get settingsAutoLock1Hour => '1 ura';

  @override
  String get settingsAutoLock3Hours => '3 ure';

  @override
  String get settingsAutoLock6Hours => '6 ur';

  @override
  String get settingsAutoLock12Hours => '12 ur';

  @override
  String get settingsAutoLock1Day => '1 dan';

  @override
  String get settingsAutoLockNever => 'Nikoli';

  @override
  String get settingsAutoLockTimerDialogTitle => 'Časovnik samodejnega zaklepa';

  @override
  String settingsAutoLockSetToToast(Object value) {
    return 'Samodejni zaklep nastavljen na $value';
  }

  @override
  String get settingsBiometricUnavailableToast =>
      'Biometrično odklepanje na tej napravi ni na voljo.';

  @override
  String get settingsBiometricFailedToast =>
      'Biometrično preverjanje ni uspelo.';

  @override
  String get biometricIdentityPromptReason =>
      'Za nadaljevanje potrdi svojo identiteto';

  @override
  String get settingsExportRecoveryPhraseDialogTitle =>
      'Izvozi obnovitveno frazo';

  @override
  String get settingsExportRecoveryPhraseDialogBody =>
      'Frazo si oglej samo na zasebnem mestu. Nikoli je ne shranjujemo. Kdor jo ima, lahko premakne tvoja sredstva.';

  @override
  String get settingsExportRecoveryPhraseDialogConfirm =>
      'Potrdi, da si pripravljen/a, preden pokažemo besede.';

  @override
  String get settingsShowPhraseButton => 'Prikaži frazo';

  @override
  String get settingsImportWalletDialogTitle => 'Uvozi obstoječo denarnico';

  @override
  String get settingsImportWalletDialogBody =>
      'Obnovitveno frazo vnesi le iz zaupanja vrednega vira. Med uvozom se izogibaj javnemu omrežju Wi-Fi, deljenju zaslona in pogledom drugih.';

  @override
  String get settingsImportWalletDialogConfirm =>
      'Obnovitvene fraze nikoli ne shranjujemo. Denarnica in obnova ostaneta v tvojih rokah.';

  @override
  String get settingsSetPinDialogTitle => 'Nastavi PIN aplikacije';

  @override
  String get settingsConfirmPinLabel => 'Potrdi PIN';

  @override
  String get settingsPinClearedToast => 'PIN je počiščen';

  @override
  String get settingsClearPinButton => 'Počisti PIN';

  @override
  String get settingsPinMinLengthError => 'PIN mora imeti vsaj 4 številke';

  @override
  String get settingsPinMismatchError => 'PIN-a se ne ujemata';

  @override
  String get settingsPinSetSuccessToast => 'PIN je uspešno nastavljen';

  @override
  String get settingsPinSetFailedToast => 'PIN ni bilo mogoče nastaviti';

  @override
  String get settingsPinInvalidFormatError =>
      'PIN mora imeti od 4 do 12 številk';

  @override
  String get settingsPinClearFailedToast => 'PIN-a ni bilo mogoče odstraniti';

  @override
  String get settingsExportDataDialogTitle => 'Prenesi kopijo svojih podatkov';

  @override
  String get settingsExportDataDialogBody =>
      'Ustvari eno datoteko s podatki, ki jih hrani ta račun: profil, objave, komentarji, zbirke, umetniška dela, shranjeni elementi, obvestila, sporočila, ki si jih poslal/a, zahtevki za podporo in zapisi o nalaganjih. Gesla, prijavni žetoni in interne opombe osebja niso vključeni. Za vse ostalo piši na support@kubus.site.';

  @override
  String settingsDataExportedToast(Object count) {
    return 'Podatki izvoženi: $count kategorij';
  }

  @override
  String get settingsExportButton => 'Odpri obrazec za zahtevo';

  @override
  String get settingsResetAppDialogTitle => 'Želiš ponastaviti aplikacijo?';

  @override
  String get settingsResetAppDialogBody =>
      'S tem se odjaviš v tej napravi. Aplikacija bo izbrisala lokalne nastavitve in te znova vodila skozi prve korake.';

  @override
  String get settingsAppResetSuccessToast =>
      'Podatki aplikacije so ponastavljeni v tej napravi.';

  @override
  String get settingsDeleteAccountDialogTitle => 'Želiš izbrisati račun?';

  @override
  String get settingsDeleteAccountDialogBody =>
      'Ko sprejmemo zahtevo, izgubiš dostop do računa. Nekatere podatke bomo morda pregledali ali obdržali.';

  @override
  String get settingsFinalConfirmationTitle =>
      'Želiš poslati zahtevo za izbris?';

  @override
  String get settingsDeleteAccountFinalConfirmationBody =>
      'Ko račun zapremo, ga ne moreš več odpreti.';

  @override
  String get settingsDeleteAccountBackendFailedToast =>
      'Zaprtja ni bilo mogoče potrditi. Pred ponovnim poskusom preveri stanje.';

  @override
  String get settingsDeleteAccountBusy =>
      'Brišemo tvoj račun. To lahko traja trenutek.';

  @override
  String get settingsDeleteAccountPendingToast =>
      'Zaprtje računa je v obdelavi. Odjavljeni ste. Stanje je prikazano tukaj.';

  @override
  String get settingsDeleteAccountNotStartedToast =>
      'Zaprtje računa se ni začelo. Nič ni bilo izbrisano. Lahko poskusiš znova.';

  @override
  String get settingsDeleteAccountRefusedToast =>
      'Strežnik zaprtja računa ni sprejel. Nič ni bilo izbrisano in tvoja prijava še velja. Lahko poskusiš znova.';

  @override
  String get settingsAccountDeletedToast =>
      'Zaprtje računa je bilo zahtevano. Nekateri podatki lahko zahtevajo dodaten pregled ali se še hranijo.';

  @override
  String get settingsEnableNotificationsInSystemToast =>
      'Za prejemanje obvestil jih omogoči v sistemskih nastavitvah.';

  @override
  String get settingsLogoutDialogTitle => 'Se želiš odjaviti v tej napravi?';

  @override
  String get settingsLogoutDialogBody =>
      'Odklopim denarnico in počistim sejo na tej napravi?';

  @override
  String get settingsLogoutDialogBodyAccountOnly =>
      'Počistim sejo na tej napravi?';

  @override
  String get settingsLogoutButton => 'Odjava';

  @override
  String get settingsBrowserLogoutPending =>
      'Na tej napravi je tvoja seja končana. Brskalnik ni mogel potrditi odjave na strežniku. Pred obnovitvijo seje bo odjavo poskusil znova.';

  @override
  String get browserSessionRestoreUnavailable =>
      'Seje brskalnika nismo mogli obnoviti. Za nadaljevanje se znova prijavi.';

  @override
  String get browserSessionLogoutUnresolved =>
      'Ne moremo potrditi, da se je tvoja prejšnja seja v brskalniku končala. Ko bo povezava spet na voljo, se znova odjavi.';

  @override
  String get settingsTransactionHistoryDialogTitle => 'Zgodovina transakcij';

  @override
  String get settingsRecentTransactionsTitle => 'Nedavne transakcije';

  @override
  String get settingsNoTransactionsTitle => 'Ni transakcij';

  @override
  String get settingsNoTransactionsDescription =>
      'Zgodovina transakcij se bo prikazala tukaj, ko začneš opravljati transakcije.';

  @override
  String get settingsTxReceivedLabel => 'Prejeto';

  @override
  String get settingsTxSentLabel => 'Poslano';

  @override
  String get settingsTxFromLabel => 'Od';

  @override
  String get settingsTxToLabel => 'Za';

  @override
  String settingsTxFromToLabel(Object directionLabel, Object addressPrefix) {
    return '$directionLabel: $addressPrefix...';
  }

  @override
  String get settingsAppVersionDialogTitle => 'Različica aplikacije';

  @override
  String settingsVersionValue(Object version) {
    return 'Različica: $version';
  }

  @override
  String settingsBuildValue(Object build) {
    return 'Build: $build';
  }

  @override
  String get settingsAllRightsReserved => 'Vse pravice pridržane.';

  @override
  String get settingsTermsDialogTitle => 'Pogoji uporabe';

  @override
  String get settingsTermsDialogBody =>
      'Z uporabo art.kubus se strinjaš s temi pogoji:\n\n1. art.kubus je odprta umetniška platforma in raziskovalno-razvojni prototip.\n2. Sam/-a si odgovoren/-na za zaščito denarnice, obnovitvene fraze in obnovitvenih gesel, če jih uporabiš.\n3. Dejanja z denarnico so lahko dokončna in nepovratna.\n4. Odkrivanje, sodelovanje v skupnosti in javni kulturni dostop uporabljaj odgovorno.\n5. Če imaš pravice do nečesa, kar je tu prikazano, ali si v tem prikazan/-a, lahko zahtevaš odstranitev: piši na support@kubus.site (za katero koli vsebino, račun ni potreben) ali uporabi gumb za prijavo pri objavi ali profilu. Brezplačno je in ne zahteva sodnega postopka. Vsako obvestilo prebere oseba, vsebino lahko med pregledom skrijemo, o odločitvi pa te obvestimo.\n6. Pogoje lahko sčasoma posodobimo.\n\nZa celotne pogoje obišči našo spletno stran.';

  @override
  String get settingsTermsDialogBodyStore =>
      'Z uporabo art.kubus se strinjaš s temi pogoji:\n\n1. art.kubus je odprta umetniška platforma.\n2. Odkrivanje, sodelovanje v skupnosti in javni kulturni dostop uporabljaj odgovorno.\n3. Če imaš pravice do nečesa, kar je tu prikazano, ali si v tem prikazan/-a, lahko zahtevaš odstranitev: piši na support@kubus.site (za katero koli vsebino, račun ni potreben) ali uporabi gumb za prijavo pri objavi ali profilu. Brezplačno je in ne zahteva sodnega postopka. Vsako obvestilo prebere oseba, vsebino lahko med pregledom skrijemo, o odločitvi pa te obvestimo.\n4. Pogoje lahko sčasoma posodobimo.\n\nZa celotne pogoje obišči našo spletno stran.';

  @override
  String get settingsPrivacyPolicyDialogTitle => 'Pravilnik o zasebnosti';

  @override
  String get settingsPrivacyPolicyDialogBody =>
      'Tvoja zasebnost nam je pomembna:\n\n• Osebne podatke zbiramo le, ko so potrebni, s tvojim soglasjem ali na drugi pravni podlagi iz celotnega pravilnika\n• Zasebni ključi in obnovitvena fraza ostanejo pod tvojim nadzorom\n• Za izboljšave aplikacije lahko zbiramo anonimne statistične podatke o uporabi\n• Tvojih podatkov ne prodajamo. Delimo jih le s ponudniki storitev, ki jih obdelujejo za nas, in z organi, kadar to zahteva zakon\n• Analitiko lahko izključiš v nastavitvah, pod Podatki in shramba\n• Obvestilo o odstranitvi vsebine vsebuje tvoje ime, kontakt in pojasnilo. Obvestilo preberejo moderatorji in podporno osebje. V našem imenu ga obdelujejo ponudniki e-pošte in gostovanja. Prizadeta oseba vidi našo odločitev in razloge, ne pa tvoje identitete ali vsebine tvojega obvestila, razen če je razkritje nujno za obravnavo nasprotnega obvestila ali če to zahteva zakon. Hranimo ga, dokler je potrebno za obravnavo, morebitno pritožbo in morebitni poznejši zahtevek glede iste vsebine; določenega roka hrambe še nismo določili\n\nZa celoten pravilnik obišči našo spletno stran.';

  @override
  String get settingsPrivacyPolicyDialogBodyStore =>
      'Tvoja zasebnost nam je pomembna:\n\n• Osebne podatke zbiramo le, ko so potrebni, s tvojim soglasjem ali na drugi pravni podlagi iz celotnega pravilnika\n• S tvojim soglasjem zbiramo statistične podatke o uporabi, da izboljšamo aplikacijo. Ko je prijava aktivna, so povezani s tvojim računom\n• Ko gre kaj narobe, nam aplikacija pošlje tehnično poročilo o napaki, da jo lahko odpravimo\n• Tvojih podatkov ne prodajamo. Delimo jih le s ponudniki storitev, ki jih obdelujejo za nas, in z organi, kadar to zahteva zakon\n• Analitiko lahko izključiš v nastavitvah, pod Podatki in shramba\n• Obvestilo o odstranitvi vsebine vsebuje tvoje ime, kontakt in pojasnilo. Obvestilo preberejo moderatorji in podporno osebje. V našem imenu ga obdelujejo ponudniki e-pošte in gostovanja. Prizadeta oseba vidi našo odločitev in razloge, ne pa tvoje identitete ali vsebine tvojega obvestila, razen če je razkritje nujno za obravnavo nasprotnega obvestila ali če to zahteva zakon. Hranimo ga, dokler je potrebno za obravnavo, morebitno pritožbo in morebitni poznejši zahtevek glede iste vsebine; določenega roka hrambe še nismo določili\n\nZa celoten pravilnik obišči našo spletno stran.';

  @override
  String get settingsLegalOpenFullTerms => 'Preberi celotne pogoje';

  @override
  String get settingsLegalOpenFullPrivacy =>
      'Preberi celoten pravilnik o zasebnosti';

  @override
  String get settingsLegalOpenTakedown =>
      'Kako deluje obvestilo in odstranitev';

  @override
  String settingsLegalOpenFailed(String url) {
    return 'Povezave ni bilo mogoče odpreti: $url';
  }

  @override
  String get settingsSupportDialogBody => 'Potrebuješ pomoč? Izberi možnost:';

  @override
  String get settingsOpeningFaqToast => 'Odpiram pomoč…';

  @override
  String get settingsViewFaqButton => 'Odpri pomoč';

  @override
  String get settingsOpeningEmailClientToast => 'Odpiram e-poštni odjemalec…';

  @override
  String get settingsContactSupportButton => 'Kontaktiraj podporo';

  @override
  String get settingsLicensesDialogTitle => 'Licence odprtokodnih komponent';

  @override
  String get settingsLicensesDialogBody =>
      'Ta aplikacija uporablja naslednje odprtokodne knjižnice:\n\n• Flutter SDK (BSD licenca)\n• Material Design Icons (Apache 2.0)\n• SharedPreferences (BSD licenca)\n• HTTP (BSD licenca)\n• Path Provider (BSD licenca)\n\nCelotna besedila licenc so na voljo v repozitoriju aplikacije.';

  @override
  String get settingsPrivacySettingsDialogTitle => 'Nastavitve zasebnosti';

  @override
  String get settingsAutoLockTimeTitle => 'Čas samodejnega zaklepa';

  @override
  String get settingsAutoLockTimeSubtitle =>
      'Zakleni aplikacijo po neaktivnosti';

  @override
  String get settingsAccountManagementDialogTitle => 'Upravljanje računa';

  @override
  String get settingsPasswordResetTileTitle => 'Ponastavi geslo po e-pošti';

  @override
  String get settingsPasswordResetTileSubtitle =>
      'Odpre obrazec, kamor vpišeš svoj e-poštni naslov, da prejmeš povezavo za ponastavitev gesla.';

  @override
  String get settingsPrivacySettingsTileSubtitle =>
      'Izberi, kaj je vidno na profilu in kdo ti lahko piše.';

  @override
  String get settingsLegacyPrivateProfileRowSubtitle =>
      'Preveri prejšnjo izbiro zasebnega profila v tej napravi.';

  @override
  String get settingsLegacyPrivateProfileNotice =>
      'V tej napravi je bila že izbrana možnost zasebnega profila, vendar ni prišla do tvojega računa. Tvoj profil je javen.';

  @override
  String get settingsLegacyPrivateProfileMakePrivateButton =>
      'Naredi ga zasebnega';

  @override
  String get settingsLegacyPrivateProfileKeepPublicButton => 'Naj ostane javen';

  @override
  String get settingsPreferenceSaving => 'Shranjujem tvojo spremembo …';

  @override
  String get settingsPreferenceUpdatedToast => 'Nastavitev je posodobljena.';

  @override
  String get settingsPreferenceUpdateFailedToast =>
      'Nastavitve ni bilo mogoče shraniti. Poskusi znova.';

  @override
  String get settingsAppResetSessionPendingToast =>
      'Podatki aplikacije so ponastavljeni v tej napravi. Odjava iz brskalnika še ni končana.';

  @override
  String get settingsRequestDeletionButton => 'Zahtevaj izbris';

  @override
  String get settingsOpenWalletBackupProtectionButton =>
      'Odpri zaščito varnostne kopije denarnice';

  @override
  String get settingsPushNotificationsTitle => 'Obvestila na tej napravi';

  @override
  String get settingsPushNotificationsSubtitle =>
      'Prikazuj obvestila v tej napravi. Ko to izklopiš, se nova obvestila tukaj ne prikazujejo več, načrtovana pa se izbrišejo. V aplikaciji obvestila ostanejo.';

  @override
  String get settingsEmailPreferencesSectionTitle => 'Nastavitve e-pošte';

  @override
  String get settingsEmailPreferencesLoadFailed =>
      'Nastavitev e-pošte ni bilo mogoče naložiti.';

  @override
  String get settingsEmailPreferencesTransactionalNote =>
      'Kritična varnostna e-pošta za račun in denarnico je vedno omogočena.';

  @override
  String get settingsEmailPreferencesProductUpdatesTitle =>
      'Posodobitve izdelka';

  @override
  String get settingsEmailPreferencesProductUpdatesSubtitle =>
      'Občasna obvestila o novih funkcijah';

  @override
  String get settingsEmailPreferencesNewsletterTitle => 'Novice';

  @override
  String get settingsEmailPreferencesNewsletterSubtitle =>
      'Novice in poudarki iz art.kubus';

  @override
  String get settingsEmailPreferencesCommunityDigestTitle =>
      'Povzetek skupnosti';

  @override
  String get settingsEmailPreferencesCommunityDigestSubtitle =>
      'Periodični povzetek aktivnosti skupnosti';

  @override
  String get settingsEmailPreferencesActivityArtTitle => 'Aktivnost umetnin';

  @override
  String get settingsEmailPreferencesActivityArtSubtitle =>
      'Posodobitve o tvojih umetninah, zbirkah in povezanih dejavnostih';

  @override
  String get settingsEmailPreferencesActivityCommunityTitle =>
      'Aktivnost skupnosti';

  @override
  String get settingsEmailPreferencesActivityCommunitySubtitle =>
      'Odgovori, omembe in posodobitve iz skupnosti';

  @override
  String get settingsEmailPreferencesActivityDaoTitle =>
      'Aktivnost upravljanja';

  @override
  String get settingsEmailPreferencesActivityDaoSubtitle =>
      'Novosti o pregledu upravljanja, predlogih in sodelovanju skupnosti';

  @override
  String get settingsEmailPreferencesActivityArtistHubTitle =>
      'Aktivnost Artist Huba';

  @override
  String get settingsEmailPreferencesActivityArtistHubSubtitle =>
      'Posodobitve funkcij in delovnih tokov Artist Huba';

  @override
  String get settingsEmailPreferencesActivityInstitutionHubTitle =>
      'Aktivnost Institution Huba';

  @override
  String get settingsEmailPreferencesActivityInstitutionHubSubtitle =>
      'Posodobitve funkcij in sodelovanj Institution Huba';

  @override
  String get settingsEmailPreferencesActivityPromotionTitle =>
      'Aktivnost promocij';

  @override
  String get settingsEmailPreferencesActivityPromotionSubtitle =>
      'Spremembe stanja in življenjskega cikla tvojih promocij';

  @override
  String get settingsEmailPreferencesSecurityAlertsTitle =>
      'Varnostna opozorila';

  @override
  String get settingsEmailPreferencesSecurityAlertsSubtitle =>
      'Pomembna obvestila o varnosti računa';

  @override
  String get settingsEmailPreferencesCriticalAccountSecurityTitle =>
      'Kritična varnost računa';

  @override
  String get settingsEmailPreferencesCriticalAccountSecuritySubtitle =>
      'Varnostna opozorila računa in obvestila o sumljivi dejavnosti (vedno vključeno)';

  @override
  String get settingsEmailPreferencesCriticalWalletSecurityTitle =>
      'Kritična varnost denarnice';

  @override
  String get settingsEmailPreferencesCriticalWalletSecuritySubtitle =>
      'Varnostna opozorila za denarnico in skrbništvo (vedno vključeno)';

  @override
  String get settingsEmailPreferencesTransactionalTitle => 'E-pošta za račun';

  @override
  String get settingsEmailPreferencesTransactionalSubtitle =>
      'Transakcijska e-pošta (potrditev, ponastavitev in obnova) je vedno omogočena';

  @override
  String get settingsEmailGroupMarketing => 'Trženje';

  @override
  String get settingsEmailGroupActivity => 'Dejavnost';

  @override
  String get settingsEmailGroupEssential => 'Bistveno';

  @override
  String get settingsEmailGroupEssentialNote =>
      'Vedno vklopljeno. Ta e-poštna sporočila varujejo vaš račun in denarnico ter potrjujejo vaša dejanja, zato jih ni mogoče izklopiti.';

  @override
  String get settingsAppNotificationsSectionTitle => 'Obvestila v aplikaciji';

  @override
  String get settingsAppNotificationsSectionSubtitle =>
      'Potisna obvestila in obvestila v aplikaciji na tej napravi';

  @override
  String get settingsInAppNotificationsMasterTitle =>
      'Vsa obvestila aplikacije';

  @override
  String get settingsInAppNotificationsMasterSubtitle =>
      'Glavno stikalo za kategorije obvestil v aplikaciji in potisnih obvestil.';

  @override
  String get settingsInAppNotificationsArtTitle => 'Obvestila o umetninah';

  @override
  String get settingsInAppNotificationsArtSubtitle =>
      'Obvestila v aplikaciji za aktivnosti umetnin in značke.';

  @override
  String get settingsInAppNotificationsCommunityTitle => 'Obvestila skupnosti';

  @override
  String get settingsInAppNotificationsCommunitySubtitle =>
      'Obvestila v aplikaciji za komentarje, všečke, sledenja in delitve.';

  @override
  String get settingsInAppNotificationsDaoTitle => 'Obvestila upravljanja';

  @override
  String get settingsInAppNotificationsDaoSubtitle =>
      'Obvestila v aplikaciji za pregled upravljanja in odločitve platforme.';

  @override
  String get settingsInAppNotificationsArtistHubTitle =>
      'Obvestila Artist Huba';

  @override
  String get settingsInAppNotificationsArtistHubSubtitle =>
      'Obvestila v aplikaciji za delovne tokove umetnikov in posodobitve studia.';

  @override
  String get settingsInAppNotificationsInstitutionHubTitle =>
      'Obvestila Institution Huba';

  @override
  String get settingsInAppNotificationsInstitutionHubSubtitle =>
      'Obvestila v aplikaciji za institucionalne delovne tokove in preglede.';

  @override
  String get settingsInAppNotificationsAccountTitle => 'Obvestila računa';

  @override
  String get settingsInAppNotificationsAccountSubtitle =>
      'Obvestila v aplikaciji za varnost, dostop in posodobitve računa.';

  @override
  String get settingsInAppNotificationsPromotionTitle => 'Obvestila promocij';

  @override
  String get settingsInAppNotificationsPromotionSubtitle =>
      'Obvestila v aplikaciji za izide promocij in prihajajoče mejnike kampanj.';

  @override
  String get settingsProfilePrivacySectionTitle => 'Zasebnost profila';

  @override
  String get settingsPrivateProfileTitle => 'Zasebni profil';

  @override
  String get settingsPrivateProfileSubtitle =>
      'Samo odobreni sledilci lahko vidijo tvoje objave';

  @override
  String get settingsShowActivityStatusTitle => 'Pokaži, kdaj si na spletu';

  @override
  String get settingsShowActivityStatusSubtitle =>
      'Dovoli drugim, da vidijo, kdaj si na spletu';

  @override
  String get settingsShareLastVisitedLocationTitle =>
      'Pokaži zadnji obiskani kraj';

  @override
  String get settingsShareLastVisitedLocationSubtitle =>
      'Dovoli drugim, da vidijo, kateri kraj je bil tvoj zadnji obisk';

  @override
  String get settingsShowCollectionTitle => 'Pokaži digitalne izdaje';

  @override
  String get settingsShowCollectionSubtitle =>
      'Tvoje digitalne izdaje so vidne na profilu';

  @override
  String get settingsAllowMessagesTitle => 'Dovoli zasebna sporočila';

  @override
  String get settingsAllowMessagesSubtitle =>
      'Prejemaj neposredna sporočila od drugih';

  @override
  String commonStepOfTotal(Object current, Object total) {
    return '$current od $total';
  }

  @override
  String get web3OnboardingKeyFeaturesTitle => 'Orodja platforme:';

  @override
  String get web3FeatureWeb3Title => 'Orodja denarnice in arhiva';

  @override
  String get web3FeatureMarketplaceTitle => 'Digitalne izdaje';

  @override
  String get web3FeatureArtistStudioTitle => 'Umetniški studio';

  @override
  String get web3FeatureInstitutionHubTitle => 'Središče za institucije';

  @override
  String get web3FeatureGovernanceTitle => 'Skupnostno upravljanje';

  @override
  String get web3DaoP1Title => 'Skupnostno upravljanje';

  @override
  String get web3DaoP1Description =>
      'Sodeluj v eksperimentalnem skupnostnem odločanju, ki pomaga oblikovati art.kubus. Gre za infrastrukturo sodelovanja, ne finančni produkt.';

  @override
  String get web3DaoP1Feature1 => 'Pregleduj skupnostne predloge';

  @override
  String get web3DaoP1Feature2 => 'Oddaj ideje s kontekstom';

  @override
  String get web3DaoP1Feature3 => 'Prejmi priznanje za sodelovanje';

  @override
  String get web3DaoP1Feature4 => 'Razpravljaj in sodeluj z drugimi';

  @override
  String get web3DaoP2Title => 'Signali sodelovanja';

  @override
  String get web3DaoP2Description =>
      'Signali sodelovanja lahko odražajo priznanja Sezone 0. Priznavajo prispevek in vidnost, ne finančne vrednosti.';

  @override
  String get web3DaoP2Feature1 => 'Signali lahko sledijo priznanjem KUB8';

  @override
  String get web3DaoP2Feature2 => 'Glasuj o aktivnih predlogih';

  @override
  String get web3DaoP2Feature3 => 'Spremljaj rezultate v živo';

  @override
  String get web3DaoP2Feature4 => 'Spremljaj zgodovino sodelovanja';

  @override
  String get web3DaoP3Title => 'Ustvari predloge';

  @override
  String get web3DaoP3Description =>
      'Imaš idejo za platformo ali skupnost? Oddaj predlog z jasnim kontekstom, cilji in učinkom.';

  @override
  String get web3DaoP3Feature1 => 'Napiši jasne predloge s kontekstom';

  @override
  String get web3DaoP3Feature2 => 'Izberi trajanje glasovanja in pogoje';

  @override
  String get web3DaoP3Feature3 => 'Zberi podporo skupnosti';

  @override
  String get web3DaoP3Feature4 => 'Spremljaj stanje in razpravo';

  @override
  String get web3DaoP4Title => 'Želiš sodelovati?';

  @override
  String get web3DaoP4Description =>
      'Preglej aktivne predloge, spremljaj razpravo in glasuj, ko boš pripravljen.';

  @override
  String get web3DaoP4Feature1 => 'Brskaj in glasuj o predlogih';

  @override
  String get web3DaoP4Feature2 => 'Preglej zgodovino glasovanj';

  @override
  String get web3DaoP4Feature3 => 'Oglej si aktivnost odločanja';

  @override
  String get web3DaoP4Feature4 => 'Sodeluj s skupnostjo';

  @override
  String get web3ArtistStudioP1Title => 'Pozdravljamo te v umetniškem studiu';

  @override
  String get web3ArtistStudioP1Description =>
      'Tvoj delovni prostor za upravljanje umetnin, ustvarjanje AR označevalcev in spremljanje napredka.';

  @override
  String get web3ArtistStudioP1Feature1 => 'Upravljaj svojo zbirko umetnin';

  @override
  String get web3ArtistStudioP1Feature2 =>
      'Ustvarjaj interaktivne AR označevalce';

  @override
  String get web3ArtistStudioP1Feature3 => 'Spremljaj vpoglede v uspešnost';

  @override
  String get web3ArtistStudioP1Feature4 => 'Predstavi in deli s skupnostjo';

  @override
  String get web3ArtistStudioP2Title => 'Galerija umetnin';

  @override
  String get web3ArtistStudioP2Description =>
      'Predstavi umetnine in digitalne izdaje. Naloži, organiziraj in opiši svojo prakso.';

  @override
  String get web3ArtistStudioP2Feature1 => 'Naloži in organiziraj umetnine';

  @override
  String get web3ArtistStudioP2Feature2 => 'Dodaj naslove in opise';

  @override
  String get web3ArtistStudioP2Feature3 => 'Izberi vidnost in razpoložljivost';

  @override
  String get web3ArtistStudioP2Feature4 => 'Spremljaj oglede in odziv';

  @override
  String get web3ArtistStudioP3Title => 'Ustvarjalnik AR označevalcev';

  @override
  String get web3ArtistStudioP3Description =>
      'Spremeni umetnine v AR izkušnje. Postavi označevalce v resničnih lokacijah, da jih drugi odkrijejo.';

  @override
  String get web3ArtistStudioP3Feature1 => 'Ustvari geo-locirane označevalce';

  @override
  String get web3ArtistStudioP3Feature2 => 'Poveži umetnine z lokacijami';

  @override
  String get web3ArtistStudioP3Feature3 => 'Dodaj priznanje za odkritja';

  @override
  String get web3ArtistStudioP3Feature4 =>
      'Spremljaj interakcije z označevalci';

  @override
  String get web3ArtistStudioP4Title => 'Nadzorna plošča vpogledov';

  @override
  String get web3ArtistStudioP4Description =>
      'Spremljaj uspešnost z vpogledi v oglede, odkritja in odziv skupnosti.';

  @override
  String get web3ArtistStudioP4Feature1 => 'Spremljaj uspešnost umetnin';

  @override
  String get web3ArtistStudioP4Feature2 => 'Spremljaj napredek priznanj';

  @override
  String get web3ArtistStudioP4Feature3 => 'Oglej si vzorce odkritij';

  @override
  String get web3ArtistStudioP4Feature4 => 'Izvozi poročila';

  @override
  String get web3ArtistStudioP5Title => 'Začni ustvarjati';

  @override
  String get web3ArtistStudioP5Description =>
      'Tvoj studio je pripravljen. Naloži prvo umetnino ali ustvari AR označevalec in deli s skupnostjo.';

  @override
  String get web3ArtistStudioP5Feature1 => 'Naloži prvo umetnino';

  @override
  String get web3ArtistStudioP5Feature2 => 'Ustvari prvi AR označevalec';

  @override
  String get web3ArtistStudioP5Feature3 => 'Razišči stvaritve skupnosti';

  @override
  String get web3ArtistStudioP5Feature4 => 'Gradi priznanje za sodelovanje';

  @override
  String get web3InstitutionHubP1Title =>
      'Pozdravljamo te v središču za institucije';

  @override
  String get web3InstitutionHubP1Description =>
      'Upravljaj dogodke, razstave in izobraževalne programe. Poveži institucijo z umetniško skupnostjo.';

  @override
  String get web3InstitutionHubP1Feature1 => 'Ustvarjaj in upravljaj dogodke';

  @override
  String get web3InstitutionHubP1Feature2 => 'Gosti razstave';

  @override
  String get web3InstitutionHubP1Feature3 => 'Poveži se s skupnostjo';

  @override
  String get web3InstitutionHubP1Feature4 => 'Spremljaj doseg in odziv';

  @override
  String get web3InstitutionHubP2Title => 'Upravljanje dogodkov';

  @override
  String get web3InstitutionHubP2Description =>
      'Organiziraj razstave, delavnice in dogodke. Upravljaj urnik, prijave in obvestila.';

  @override
  String get web3InstitutionHubP2Feature1 => 'Načrtuj razstave in delavnice';

  @override
  String get web3InstitutionHubP2Feature2 => 'Upravljaj prijave';

  @override
  String get web3InstitutionHubP2Feature3 => 'Pošiljaj obvestila udeležencem';

  @override
  String get web3InstitutionHubP2Feature4 => 'Spremljaj obisk in odziv';

  @override
  String get web3InstitutionHubP3Title => 'Orodja za ustvarjanje dogodkov';

  @override
  String get web3InstitutionHubP3Description =>
      'Ustvari strani dogodkov z opisi in mediji, da se ljudje lažje pridružijo.';

  @override
  String get web3InstitutionHubP3Feature1 => 'Oblikuj strani dogodkov z mediji';

  @override
  String get web3InstitutionHubP3Feature2 => 'Nastavi kapaciteto in prijavo';

  @override
  String get web3InstitutionHubP3Feature3 => 'Ustvari promocijske materiale';

  @override
  String get web3InstitutionHubP3Feature4 => 'Poveži s koledarji';

  @override
  String get web3InstitutionHubP4Title => 'Analitika in vpogledi';

  @override
  String get web3InstitutionHubP4Description =>
      'Meri uspešnost z vpogledi v obisk, odziv in vpliv na skupnost.';

  @override
  String get web3InstitutionHubP4Feature1 => 'Spremljaj obisk in odziv';

  @override
  String get web3InstitutionHubP4Feature2 => 'Spremljaj zanimanje skupnosti';

  @override
  String get web3InstitutionHubP4Feature3 => 'Analiziraj povratne informacije';

  @override
  String get web3InstitutionHubP4Feature4 => 'Izvozi poročila';

  @override
  String get web3InstitutionHubP5Title => 'Objavi svoje dogodke';

  @override
  String get web3InstitutionHubP5Description =>
      'Se želiš povezati z umetniško skupnostjo? Ustvari svoj prvi dogodek ali razišči aktualne razstave.';

  @override
  String get web3InstitutionHubP5Feature1 => 'Ustvari prvi dogodek';

  @override
  String get web3InstitutionHubP5Feature2 => 'Razišči dogodke skupnosti';

  @override
  String get web3InstitutionHubP5Feature3 =>
      'Poveži se z drugimi institucijami';

  @override
  String get web3InstitutionHubP5Feature4 => 'Zgradi kulturno mrežo';

  @override
  String get institutionHubHelpTooltip => 'Pomoč';

  @override
  String get institutionHubInvitesTooltip => 'Vabila';

  @override
  String get institutionHubTabExhibitions => 'Razstave';

  @override
  String get institutionHubTabCreate => 'Ustvari';

  @override
  String get institutionHubTabAnalytics => 'Analitika';

  @override
  String get institutionHubSeparateWalletsTip =>
      'Namig: Uporabi ločeni denarnici za vlogi ustvarjalca in institucije, da konteksti pregleda upravljanja ostanejo jasni.';

  @override
  String get institutionHubApprovedToolsMessage =>
      'Cestitke! Institucijska orodja so odobrena.';

  @override
  String get institutionHubRejectedResubmitMessage =>
      'Zadnja prijava je bila zavrnjena. Ponovno jo lahko oddaš s popravki.';

  @override
  String get web3MarketplaceP1Title => 'Digitalne izdaje';

  @override
  String get web3MarketplaceP1Description =>
      'Digitalne izdaje povezujejo umetnine s provenienco.';

  @override
  String get web3MarketplaceP1Feature1 => 'Brskaj po digitalnih izdajah';

  @override
  String get web3MarketplaceP1Feature2 => 'Kupuj in prodajaj varno';

  @override
  String get web3MarketplaceP1Feature3 => 'Odkrij izpostavljene umetnine';

  @override
  String get web3MarketplaceP1Feature4 => 'Orodja lastništva naj bodo jasna';

  @override
  String get web3MarketplaceP2Title => 'Odkrij odlično umetnost';

  @override
  String get web3MarketplaceP2Description =>
      'Razišči kurirane zbirke ter filtriraj po kategoriji, redkosti in izvoru.';

  @override
  String get web3MarketplaceP2Feature1 => 'Filtriraj po kategoriji in redkosti';

  @override
  String get web3MarketplaceP2Feature2 => 'Oglej si podrobnosti umetnin';

  @override
  String get web3MarketplaceP2Feature3 => 'Preveri izvor in avtentičnost';

  @override
  String get web3MarketplaceP2Feature4 =>
      'Shranjuj priljubljene na seznam želja';

  @override
  String get web3MarketplaceP3Title => 'Objavi svoje stvaritve';

  @override
  String get web3MarketplaceP3Description =>
      'Umetniki lahko objavijo digitalne zbirke, kadar delo ali serija zares sodi v ta format. Dodaj kontekst, ceno in razpoložljivost.';

  @override
  String get web3MarketplaceP3Feature1 => 'Naloži digitalno umetnino';

  @override
  String get web3MarketplaceP3Feature2 => 'Dodaj opise in oznake';

  @override
  String get web3MarketplaceP3Feature3 => 'Nastavi ceno in razpoložljivost';

  @override
  String get web3MarketplaceP3Feature4 => 'Spremljaj zanimanje in aktivnost';

  @override
  String get web3MarketplaceP4Title => 'Digitalne izdaje';

  @override
  String get web3MarketplaceP4Description =>
      'Razišči zbirke, opravi nakup, ko si pripravljen, ali objavi delo, ki ga lahko drugi zbirajo.';

  @override
  String get web3MarketplaceP4Feature1 => 'Razišči izpostavljene zbirke';

  @override
  String get web3MarketplaceP4Feature2 => 'Opravi prvi nakup';

  @override
  String get web3MarketplaceP4Feature3 => 'Objavi predmet za prodajo';

  @override
  String get web3MarketplaceP4Feature4 => 'Pridruži se ustvarjalni skupnosti';

  @override
  String get web3FeaturesP1Title => 'Denarnica računa';

  @override
  String get web3FeaturesP1Description =>
      'Denarnica lahko podpira dolgoročni dostop, pripis, digitalno lastništvo in prihodnje sodelovanje. Osnovno odkrivanje in skupnost se ne začneta z denarnico.';

  @override
  String get web3FeaturesP1Feature1 => 'Dolgoročna kontinuiteta računa';

  @override
  String get web3FeaturesP1Feature2 =>
      'Zbirke, dokazi obiska in prihodnje pravice';

  @override
  String get web3FeaturesP1Feature3 => 'Ključi ostanejo pri tebi';

  @override
  String get web3FeaturesP1Feature4 =>
      'Dostop, ki ga lahko obnoviš in preneseš';

  @override
  String get web3FeaturesP2Title => 'Katalog digitalnih izdaj';

  @override
  String get web3FeaturesP2Description =>
      'Brskaj po digitalnih izdajah, povezanih z ustvarjalci, umetninami, institucijami in provenienco.';

  @override
  String get web3FeaturesP2Feature1 => 'Brskaj po izpostavljenih izdajah';

  @override
  String get web3FeaturesP2Feature2 => 'Išči po kategoriji in redkosti';

  @override
  String get web3FeaturesP2Feature3 => 'Oglej si podrobnosti in izvor';

  @override
  String get web3FeaturesP2Feature4 => 'Kupuj in prodajaj varno';

  @override
  String get web3FeaturesP2Feature5 => 'Shranjuj priljubljene za pozneje';

  @override
  String get web3FeaturesP3Title => 'Umetniški studio';

  @override
  String get web3FeaturesP3Description =>
      'Ustvarjaj in upravljaj digitalna dela, gradi portfelj ter objavi zbirke, kadar to projekt zares potrebuje.';

  @override
  String get web3FeaturesP3Feature1 => 'Naloži in organiziraj umetnine';

  @override
  String get web3FeaturesP3Feature2 => 'Ustvarjaj AR označevalce';

  @override
  String get web3FeaturesP3Feature3 => 'Objavi digitalne izdaje';

  @override
  String get web3FeaturesP3Feature4 => 'Spremljaj vpoglede in odziv';

  @override
  String get web3FeaturesP3Feature5 => 'Sodeluj z drugimi ustvarjalci';

  @override
  String get web3FeaturesP4Title => 'Prihodnje skupnostno vodenje';

  @override
  String get web3FeaturesP4Description =>
      'Vodenje se razvija kot pregleden način, da skupnost pomaga usmerjati prioritete platforme. Za odkrivanje ni potrebno.';

  @override
  String get web3FeaturesP4Feature1 => 'Glasuj o predlogih';

  @override
  String get web3FeaturesP4Feature2 => 'Oddaj predloge izboljšav';

  @override
  String get web3FeaturesP4Feature3 => 'Prejmi priznanje za sodelovanje';

  @override
  String get web3FeaturesP4Feature4 => 'Spremljaj razprave in rezultate';

  @override
  String get web3FeaturesP4Feature5 => 'Sooblikuj smernice skupnosti';

  @override
  String get web3FeaturesP5Title => 'Središče za institucije';

  @override
  String get web3FeaturesP5Description =>
      'Sodeluj z galerijami in kulturnimi institucijami pri dogodkih, razstavah in dolgoročnih programih.';

  @override
  String get web3FeaturesP5Feature1 => 'Poveži se s preverjenimi institucijami';

  @override
  String get web3FeaturesP5Feature2 => 'Gosti dogodke in razstave';

  @override
  String get web3FeaturesP5Feature3 => 'Skupaj kuriraj zbirke';

  @override
  String get web3FeaturesP5Feature4 => 'Orodja za profesionalno mreženje';

  @override
  String get web3FeaturesP5Feature5 => 'Orodja prilagojena institucijam';

  @override
  String get web3FeaturesP6Title => 'Priznanja za prispevke';

  @override
  String get web3FeaturesP6Description =>
      'KUB8 beleži sodelovanje in priznanja v Sezoni 0. Ni denar, ni prenosljivo sredstvo in ni izplačilo.';

  @override
  String get web3FeaturesP6Feature1 => 'Beleži sodelovanje in odkritja';

  @override
  String get web3FeaturesP6Feature2 =>
      'Spremljaj napredek prispevkov skozi sezono';

  @override
  String get web3FeaturesP6Feature3 => 'Odkleni značke in priznanje skupnosti';

  @override
  String get web3FeaturesP6Feature4 => 'Priznanje pomeni dostop in vidnost';

  @override
  String get web3FeaturesP6Feature5 => 'Neprenosljivi zapisi sodelovanja';

  @override
  String get commonApply => 'Uveljavi';

  @override
  String get commonView => 'Poglej';

  @override
  String get commonViewDetails => 'Poglej podrobnosti';

  @override
  String get commonContinueExploring => 'Nadaljuj z raziskovanjem';

  @override
  String commonByArtist(Object artist) {
    return 'od $artist';
  }

  @override
  String commonKub8PointsReward(Object points) {
    return '+$points priznanja KUB8';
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
    return '$percent% dokončano';
  }

  @override
  String get commonCollapse => 'Skrči';

  @override
  String get commonExpand => 'Razširi';

  @override
  String get detailShowMore => 'Pokaži več';

  @override
  String get detailShowLess => 'Pokaži manj';

  @override
  String get mapNearbyRadiusTitle => 'Radij bližine';

  @override
  String mapNearbyRadiusTooltip(Object radiusKm) {
    return 'Radij bližine ($radiusKm km)';
  }

  @override
  String get mapArArtworkNearbyTitle => 'Delo v bližini';

  @override
  String mapArArtworkNearbySubtitle(Object name, Object distanceMeters) {
    return '$name · $distanceMeters m stran';
  }

  @override
  String get mapFailedToLaunchAr => 'AR ni bilo mogoče zagnati.';

  @override
  String get mapMarkerCreatedToast => 'Označevalec je ustvarjen.';

  @override
  String get mapMarkerCreateFailedToast =>
      'Označevalca ni bilo mogoče ustvariti. Poskusi znova.';

  @override
  String get mapLocationUnavailableToast =>
      'Lokacije ni mogoče določiti. Vklopi lokacijo ali poišči kraj.';

  @override
  String get mapTargetMarkerUnavailableToast =>
      'Za ta predmet ni označevalca na zemljevidu. Prikazana je njegova shranjena lokacija.';

  @override
  String get mapTargetNotFoundToast => 'Ta predmet ni na voljo na zemljevidu.';

  @override
  String get mapMarkerCreateWalletRequired =>
      'Za dodajanje kraja si najprej uredi denarnico.';

  @override
  String get mapAddPlaceGateWalletNote =>
      'Za dodajanje kraja potrebuješ še denarnico. Po prijavi jo ustvariš v enem koraku.';

  @override
  String get mapMarkerWalletNotHere =>
      'Na tej napravi denarnica še ni nastavljena. Obnovi jo, nato dodaj kraj.';

  @override
  String get mapMarkerEditWalletRequired =>
      'Za spremembo kraja si najprej uredi denarnico.';

  @override
  String get mapMarkerEditWalletNotHere =>
      'Na tej napravi denarnica še ni nastavljena. Obnovi jo, nato poskusi znova.';

  @override
  String get mapMarkerSignNotConfirmed =>
      'Denarnice nam ni uspelo potrditi. Poskusi znova.';

  @override
  String get mapMarkerCreateNoArArtworks =>
      'S tem računom še ni povezanih umetnin, pripravljenih za zemljevid. Najprej ustvari umetnino, nato jo postavi na odprti zemljevid umetnosti.';

  @override
  String get mapMarkerDialogTitle => 'Dodaj na odprti zemljevid umetnosti';

  @override
  String get mapMarkerDialogRefreshSubjectsTooltip => 'Osveži predmete';

  @override
  String get mapMarkerDialogAttachHint =>
      'Na to lokacijo pripni obstoječi predmet in AR sredstvo.';

  @override
  String get mapMarkerDialogSubjectTypeLabel => 'Vrsta predmeta';

  @override
  String mapMarkerDialogSubjectRequiredLabel(Object subject) {
    return '$subject *';
  }

  @override
  String mapMarkerDialogMarkerForTitle(Object title) {
    return 'Označevalec za $title';
  }

  @override
  String mapMarkerDialogNoSubjectsAvailable(Object subjectType) {
    return 'Zaenkrat ni česa povezati.';
  }

  @override
  String get mapMarkerDialogMiscHint =>
      'Označevalci »Razno« ne potrebujejo povezanega predmeta. Spodaj vnesi naslov in opis.';

  @override
  String get mapMarkerDialogLinkedArAssetTitle => 'Povezano AR sredstvo';

  @override
  String get mapMarkerDialogNoArEnabledArtworksHint =>
      'Ni AR-omogočenih umetnin. Najprej ustvari eno.';

  @override
  String get mapMarkerDialogMarkerTitleLabel => 'Naslov označevalca *';

  @override
  String get mapMarkerDialogDescriptionLabel => 'Opis *';

  @override
  String get mapMarkerDialogCategoryLabel => 'Kategorija';

  @override
  String get mapMarkerDialogMarkerLayerLabel => 'Sloj označevalca';

  @override
  String get mapMarkerDialogPublicMarkerTitle => 'Javni kulturni označevalec';

  @override
  String get mapMarkerDialogPublicMarkerSubtitle =>
      'Viden vsem raziskovalcem na zemljevidu';

  @override
  String get mapMarkerDialogLatitudeLabel => 'Zemljepisna širina *';

  @override
  String get mapMarkerDialogLongitudeLabel => 'Zemljepisna dolžina *';

  @override
  String get mapMarkerDialogUseMapCenterButton => 'Uporabi središče zemljevida';

  @override
  String get mapMarkerDialogCreateButton => 'Ustvari označevalec';

  @override
  String get mapMarkerDialogSelectSubjectToast =>
      'Za nadaljevanje izberi predmet';

  @override
  String get mapMarkerDialogSelectArArtworkToast =>
      'Izberi AR-omogočeno umetnino za povezavo';

  @override
  String get mapMarkerDialogEnterTitleError => 'Vnesi naslov';

  @override
  String mapMarkerDialogTitleMinLengthError(Object min) {
    return 'Naslov mora imeti vsaj $min znake';
  }

  @override
  String get mapMarkerDialogEnterDescriptionError => 'Vnesi opis';

  @override
  String mapMarkerDialogDescriptionMinLengthError(Object min) {
    return 'Opis mora imeti vsaj $min znakov';
  }

  @override
  String get mapMarkerDialogValidLatitudeError =>
      'Vnesi veljavno zemljepisno širino';

  @override
  String get mapMarkerDialogValidLongitudeError =>
      'Vnesi veljavno zemljepisno dolžino';

  @override
  String get mapMarkerDialogStreetArtHint =>
      'Označevalci ulične umetnosti ne potrebujejo povezanega predmeta. Ko najdeš javno umetnino, dodaj njen naslov in opis.';

  @override
  String get mapMarkerDialogCoverImageTitle => 'Naslovna slika *';

  @override
  String get mapMarkerDialogUploadCover => 'Naloži naslovnico';

  @override
  String get mapMarkerDialogChangeCover => 'Zamenjaj naslovnico';

  @override
  String get mapMarkerDialogRemoveCoverTooltip => 'Odstrani naslovnico';

  @override
  String get mapMarkerDialogStreetArtCoverRequiredHint =>
      'Označevalci ulične umetnosti zahtevajo naslovno sliko.';

  @override
  String get mapMarkerDialogStreetArtCoverRequiredError =>
      'Dodaj naslovno sliko za ta označevalec ulične umetnosti.';

  @override
  String get mapMarkerDialogAttributionSectionTitle => 'Avtorstvo';

  @override
  String get mapMarkerDialogArtistNameLabel => 'Ime umetnika';

  @override
  String get mapMarkerDialogArtistNameHint => 'Kdo je ustvaril to delo?';

  @override
  String get mapMarkerDialogImageAuthorLabel => 'Avtor fotografije';

  @override
  String get mapMarkerDialogImageAuthorHint => 'Kdo je posnel fotografijo?';

  @override
  String get mapMarkerDialogImageAuthorRequiredError =>
      'Avtor fotografije je obvezen za ulično umetnost.';

  @override
  String get mapMarkerDialogImageLicenseLabel => 'Licenca fotografije';

  @override
  String get mapMarkerDialogImageLicenseHint => 'npr. CC BY-SA 4.0';

  @override
  String get mapMarkerDialogImageLicenseRequiredError =>
      'Licenca fotografije je obvezna za ulično umetnost.';

  @override
  String get markerAttributionArtistLabel => 'Umetnik';

  @override
  String get markerAttributionPhotoLabel => 'Fotografija';

  @override
  String get markerAttributionSourceLabel => 'Vir';

  @override
  String get mapMarkerCommunityLabel => 'Skupnost';

  @override
  String get mapMarkerClaimButton => 'Uveljavi';

  @override
  String get mapMarkerClaimsDialogTitle => 'Zahtevki za ulično umetnost';

  @override
  String get mapMarkerClaimSubmitTitle => 'Oddaj zahtevek';

  @override
  String get mapMarkerClaimReasonLabel => 'Razlog *';

  @override
  String get mapMarkerClaimEvidenceUrlLabel => 'URL dokazila (neobvezno)';

  @override
  String get mapMarkerClaimProfileNameLabel => 'Ime profila (neobvezno)';

  @override
  String get mapMarkerClaimSubmitButton => 'Oddaj zahtevek';

  @override
  String get mapMarkerClaimLoading => 'Nalaganje zahtevkov...';

  @override
  String get mapMarkerClaimNoClaims => 'Zaenkrat še ni zahtevkov.';

  @override
  String get mapMarkerClaimOwnerReviewActionsTitle => 'Pregled lastnika';

  @override
  String get mapMarkerClaimDaoReviewActionsTitle => 'Pregled upravljanja';

  @override
  String get mapMarkerClaimActionApprove => 'Odobri';

  @override
  String get mapMarkerClaimActionReject => 'Zavrni';

  @override
  String get mapMarkerClaimActionEscalate => 'Posreduj v pregled upravljanja';

  @override
  String get mapMarkerClaimActionApproveDao => 'Odobri (skupnost)';

  @override
  String get mapMarkerClaimActionRejectDao => 'Zavrni (skupnost)';

  @override
  String get mapMarkerClaimNoteLabel => 'Opomba (neobvezno)';

  @override
  String get mapMarkerClaimSubmittedToast =>
      'Zahtevek za ulično umetnost je oddan.';

  @override
  String get mapMarkerClaimActionSuccessToast => 'Zahtevek je posodobljen.';

  @override
  String get mapMarkerClaimNotEligibleToast =>
      'Zahtevek lahko oddajo samo preverjeni umetniki.';

  @override
  String get mapMarkerClaimAlreadyActiveToast =>
      'Za ta označevalec že imaš aktiven zahtevek.';

  @override
  String mapMarkerClaimReasonMinError(Object min) {
    return 'Razlog mora imeti vsaj $min znakov';
  }

  @override
  String get mapMarkerClaimStatusPendingOwnerReview =>
      'Čaka na pregled lastnika';

  @override
  String get mapMarkerClaimStatusPendingDaoReview =>
      'Čaka na pregled upravljanja';

  @override
  String get mapMarkerClaimStatusApproved => 'Odobreno';

  @override
  String get mapMarkerClaimStatusRejectedOwner => 'Lastnik je zavrnil';

  @override
  String get mapMarkerClaimStatusRejectedDao =>
      'Zavrnjeno v pregledu upravljanja';

  @override
  String get mapMarkerClaimStageOwnerReview => 'Pregled lastnika';

  @override
  String get mapMarkerClaimStageDaoReview => 'Pregled upravljanja';

  @override
  String get mapMarkerClaimStageResolved => 'Zaključeno';

  @override
  String get mapMarkerSubjectTypeArtwork => 'Umetnina';

  @override
  String get mapMarkerSubjectTypeStreetArt => 'Ulična umetnost';

  @override
  String get mapMarkerSubjectTypeExhibition => 'Razstava';

  @override
  String get mapMarkerSubjectTypeInstitution => 'Institucija';

  @override
  String get mapMarkerSubjectTypeEvent => 'Dogodek';

  @override
  String get mapMarkerSubjectTypeGroup => 'Skupina';

  @override
  String get mapMarkerSubjectTypeMisc => 'Razno';

  @override
  String get mapMarkerLayerArtwork => 'Umetnina';

  @override
  String get mapMarkerLayerStreetArt => 'Ulična umetnost';

  @override
  String get mapMarkerLayerInstitution => 'Institucija';

  @override
  String get mapMarkerLayerEvent => 'Dogodek';

  @override
  String get mapMarkerLayerResidency => 'Rezidenca';

  @override
  String get mapMarkerLayerDropReward => 'Drop/Nagrada';

  @override
  String get mapMarkerLayerArExperience => 'AR izkušnja';

  @override
  String get mapMarkerLayerOther => 'Drugo';

  @override
  String get mapArtDiscoveredTitle => 'Umetnina odkrita!';

  @override
  String get desktopMapTitleDiscover => 'Odkrij';

  @override
  String get mapSearchHint => 'Išči umetnine, umetnike, institucije…';

  @override
  String get mapClearSearchTooltip => 'Počisti iskanje';

  @override
  String get mapHideFiltersTooltip => 'Skrij filtre';

  @override
  String get mapShowFiltersTooltip => 'Pokaži filtre';

  @override
  String get mapSearchMinCharsHint => 'Za iskanje vnesi vsaj 2 znaka';

  @override
  String get mapNoSuggestions => 'Ni predlogov';

  @override
  String get commonNoResultsFound => 'Ni rezultatov';

  @override
  String get mapFiltersTitle => 'Filtri';

  @override
  String get mapFilterAll => 'Vse';

  @override
  String get mapFilterNearby => 'V bližini';

  @override
  String get mapFilterAllNearby => 'Vse v bližini';

  @override
  String mapFilterWithinRadiusKm(Object radiusKm) {
    return 'Znotraj $radiusKm km';
  }

  @override
  String get mapFilterDiscovered => 'Odkrito';

  @override
  String get mapFilterUndiscovered => 'Neodkrito';

  @override
  String get mapFilterArEnabled => 'AR pripravljeno';

  @override
  String get mapFilterFavorites => 'Priljubljene';

  @override
  String get mapFilterScopeTitle => 'Območje';

  @override
  String get mapFilterScopeCurrentViewport => 'Območje zemljevida';

  @override
  String get mapFilterScopeNearMe => 'V bližini';

  @override
  String get mapFilterDiscoveryStatusTitle => 'Stanje odkritja';

  @override
  String get mapFilterAttributesTitle => 'Lastnosti';

  @override
  String get mapFilterContentLayersTitle => 'Vsebinske plasti';

  @override
  String mapFilterNearMeRadiusLabel(Object radiusKm) {
    return 'Radij: $radiusKm km';
  }

  @override
  String mapFilterActiveCountLabel(int count) {
    return 'Aktivni filtri: $count';
  }

  @override
  String mapFilterVisibleLayerCountLabel(int visible, int total) {
    return 'Vidnih $visible od $total';
  }

  @override
  String get mapConstraintsLabel => 'Aktivne omejitve zemljevida';

  @override
  String mapConstraintRadius(Object radiusKm) {
    return 'Do $radiusKm km od tebe';
  }

  @override
  String mapConstraintRadiusNoLocation(Object radiusKm) {
    return 'Do $radiusKm km od tebe, potrebna je lokacija';
  }

  @override
  String mapConstraintQuery(Object query) {
    return 'Iskanje: $query';
  }

  @override
  String mapConstraintHiddenLayers(int count) {
    return 'Skriti tipi: $count';
  }

  @override
  String mapConstraintClear(Object label) {
    return 'Počisti: $label';
  }

  @override
  String get mapConstraintResetAll => 'Ponastavi vse';

  @override
  String get mapLayersTitle => 'Sloji zemljevida';

  @override
  String get mapDiscoveryPathTitle => 'Pot odkrivanja';

  @override
  String get mapDiscoveryPathIdleSubtitle => 'Razišči bližnjo umetnost';

  @override
  String get mapDiscoveryPathIdleHint => 'Začni pot na zemljevidu';

  @override
  String get mapShowListViewTooltip => 'Prikaži seznam';

  @override
  String get mapShowGridViewTooltip => 'Prikaži mrežo';

  @override
  String get mapSortResultsTooltip => 'Razvrsti rezultate';

  @override
  String get mapCenterOnMeTooltip => 'Središči na meni';

  @override
  String get mapCenterOnMeLocating => 'Iščemo tvojo lokacijo…';

  @override
  String get mapCenterOnMePermissionDenied =>
      'Dovoli dostop do lokacije, da bo tvoja lokacija na sredini zemljevida.';

  @override
  String get mapCenterOnMePermissionBlocked =>
      'Dostop do lokacije je za art.kubus blokiran. Omogoči ga v nastavitvah aplikacije, da bo tvoja lokacija na sredini zemljevida.';

  @override
  String get mapCenterOnMePermissionBlockedBrowser =>
      'Lokacija je v brskalniku blokirana; dovoliš jo v nastavitvah strani.';

  @override
  String get mapCenterOnMeServicesDisabled =>
      'Vklopi lokacijske storitve, da bo tvoja lokacija na sredini zemljevida.';

  @override
  String get mapCenterOnMeTimedOut =>
      'Pridobivanje lokacije je trajalo predolgo. Poskusi znova.';

  @override
  String get mapAddMapMarkerTooltip => 'Dodaj označevalec';

  @override
  String get mapToolsTitle => 'Orodja zemljevida';

  @override
  String get mapAttributionsTitle => 'Avtorstvo zemljevida';

  @override
  String get mapZoomInTooltip => 'Približaj';

  @override
  String get mapIsometricViewEnableTooltip => 'Vklopi izometrični pogled';

  @override
  String get mapIsometricViewDisableTooltip => 'Izklopi izometrični pogled';

  @override
  String get mapResetBearingTooltip => 'Usmeri na sever';

  @override
  String get mapExhibitionsUnavailableToast =>
      'Razstave trenutno niso na voljo.';

  @override
  String get mapTutorialStepMapTitle => 'Odprti zemljevid umetnosti';

  @override
  String get mapTutorialStepMapBody =>
      'Odkrij umetnost v javnem prostoru, razstave, institucije in zgodbe ustvarjalcev na skupnostno ustvarjenem kulturnem zemljevidu.';

  @override
  String get mapTutorialStepMarkersTitle => 'Označevalci in vrste';

  @override
  String get mapTutorialStepMarkersBody =>
      'Označevalci lahko predstavljajo umetnine, razstave, dogodke, institucije in drugo. Barve/ikone pomagajo razlikovati vrste.';

  @override
  String get mapTutorialStepCreateMarkerTitle => 'Ustvari označevalec';

  @override
  String get mapTutorialStepCreateMarkerBody =>
      'Tapni za dodajanje označevalca na trenutno lokacijo (ali zadnjo točko z dolgim pritiskom).';

  @override
  String get mapTutorialStepNearbyTitle => 'Umetnost v bližini';

  @override
  String get mapTutorialStepNearbyBody =>
      'Prebrskaj umetnine v bližini. Seznam se posodablja, ko se premikaš in spreminjaš filtre.';

  @override
  String get mapTutorialStepNearbyDesktopBody =>
      'Odpri panel »V bližini« za hiter pregled rezultatov in podrobnosti.';

  @override
  String get mapTutorialStepTypesTitle => 'Vrste označevalcev';

  @override
  String get mapTutorialStepTypesDesktopBody =>
      'S temi čipi hitro izbereš kategorijo (umetnine, dogodki, institucije …).';

  @override
  String get mapTutorialStepFiltersTitle => 'Filtri';

  @override
  String get mapTutorialStepFiltersBody =>
      'S filtri zoži, kaj vidiš na zemljevidu in v seznamu.';

  @override
  String get mapTutorialStepFiltersDesktopBody =>
      'Odpri panel s filtri za natančnejšo izbiro (vrsta, razdalja, odkrito/neodkrito …).';

  @override
  String get mapTutorialStepRecenterTitle => 'Nazaj na mojo lokacijo';

  @override
  String get mapTutorialStepRecenterBody =>
      'Tapni za vrnitev na tvojo lokacijo in nadaljevanje sledenja.';

  @override
  String get mapTutorialStepSearchTitle => 'Iskanje';

  @override
  String get mapTutorialStepSearchBody =>
      'Poišči umetnine, umetnike, institucije ali kraje in hitro skoči na rezultat.';

  @override
  String get mapNearbyArtTitle => 'Umetnost in kraji v bližini';

  @override
  String mapResultsDiscoveredLabel(Object count, Object percent) {
    return '$count rezultatov · $percent% odkrito';
  }

  @override
  String get mapEmptyZoomOutAction => 'Oddalji';

  @override
  String get mapEmptyAdjustFiltersAction => 'Prilagodi filtre';

  @override
  String get mapNoLinkedArtworkForMarker =>
      'Za ta označevalec še ni povezane umetnine.';

  @override
  String get mapCreateMarkerHereTooltip => 'Ustvari označevalec tukaj';

  @override
  String get mapMarkerDuplicateToast =>
      'Na tej lokaciji že obstaja označevalec.';

  @override
  String get mapDistanceHere => 'Tukaj';

  @override
  String get mapDistanceAwaySuffix => ' stran';

  @override
  String get commonGetDirections => 'Navodila za pot';

  @override
  String get desktopMapNoArAssetToast =>
      'Za to umetnino ni na voljo AR sredstva.';

  @override
  String get desktopMapArtworkTypeTitle => 'Vrsta umetnine';

  @override
  String get desktopMapArtworkTypeArArt => 'AR umetnost';

  @override
  String get desktopMapArtworkTypeNfts => 'Digitalne izdaje';

  @override
  String get desktopMapArtworkTypeModels3d => '3D modeli';

  @override
  String get desktopMapArtworkTypeSculptures => 'Skulpture';

  @override
  String get desktopMapSortByTitle => 'Razvrsti po';

  @override
  String get desktopMapSortDistance => 'Razdalja';

  @override
  String get desktopMapSortPopularity => 'Priljubljenost';

  @override
  String get desktopMapSortNewest => 'Najnovejše';

  @override
  String get desktopMapSortRating => 'Ocena';

  @override
  String desktopMapDiscoveriesCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count odkritij',
      few: '$count odkritja',
      two: '$count odkritji',
      one: '$count odkritje',
    );
    return '$_temp0';
  }

  @override
  String get mapMarkerTypeArtworks => 'Umetnine';

  @override
  String get mapMarkerTypeInstitutions => 'Institucije';

  @override
  String get mapMarkerTypeEvents => 'Dogodki';

  @override
  String get mapMarkerTypeResidencies => 'Rezidence';

  @override
  String get mapMarkerTypeDrops => 'Izidi';

  @override
  String get mapMarkerTypeExperiences => 'Izkušnje';

  @override
  String get mapMarkerTypeMisc => 'Razno';

  @override
  String get mapMarkerTypeStreetArt => 'Ulična umetnost';

  @override
  String get mapSortNearest => 'Najbližje';

  @override
  String get mapSortNewest => 'Najnovejše';

  @override
  String get mapSortHighestRewards => 'Največ priznanj';

  @override
  String get mapSortRarity => 'Redkost';

  @override
  String get mapSortMostViewed => 'Največ ogledov';

  @override
  String get mapArReadyChipLabel => 'AR pripravljeno';

  @override
  String get mapAlreadyDiscoveredTooltip => 'Že odkrito';

  @override
  String get mapMarkAsDiscoveredTooltip => 'Označi kot odkrito';

  @override
  String get arModeScanName => 'Odkrij';

  @override
  String get arModePlaceName => 'Postavi';

  @override
  String get arModeViewName => 'Arhiv';

  @override
  String get arModeCreateName => 'Zajem';

  @override
  String get arModeScanDescription =>
      'Prepoznaj in odkrij fizične umetnine v bližini.';

  @override
  String get arModePlaceDescription =>
      'Postavi digitalne umetnine v svoj prostor.';

  @override
  String get arModeViewDescription =>
      'Razišči obstoječi prostorski ali 3D-arhiv.';

  @override
  String get arModeCreateDescription =>
      'Prostorsko dokumentiraj fizično umetnino na svoji napravi.';

  @override
  String arMarkerNearbyToast(Object name) {
    return 'Označevalec v bližini: $name';
  }

  @override
  String get arInitializingTitle => 'Inicializiram AR…';

  @override
  String get arReadyStatus => 'AR je pripravljen';

  @override
  String get arSettingUpStatus => 'Pripravljam…';

  @override
  String get arNoArtworksYetTitle => 'Še ni umetnin';

  @override
  String get arNoArtworksYetDescription =>
      'Skeniraj označevalec ali postavi umetnino, da začneš z AR ogledom.';

  @override
  String get arModelLoadedToast => 'AR model naložen';

  @override
  String get arModelLoadFailedToast =>
      'AR modela ni bilo mogoče naložiti. Poskusi znova.';

  @override
  String arPlacingTitle(Object title) {
    return 'Postavljanje: $title';
  }

  @override
  String get arPlacingInstruction =>
      'Premakni napravo, da najdeš ravno površino.';

  @override
  String arModePreviewTitle(Object mode) {
    return 'Način: $mode';
  }

  @override
  String get arPlaceArtworkFailedToast =>
      'Umetnine ni bilo mogoče postaviti. Poskusi znova.';

  @override
  String get arActionPlace => 'Postavi umetnino sem';

  @override
  String get arArtworkPlacedToast => 'Umetnina je postavljena!';

  @override
  String get arWorksTitle => 'Dela v AR';

  @override
  String get arNoWorksInAr => 'V AR še ni nobenega dela.';

  @override
  String arPlacedLink(Object count) {
    return 'Postavljeno ($count)';
  }

  @override
  String arSelectedArtworkToast(Object title) {
    return 'Izbrano: $title';
  }

  @override
  String get arNoPlacedArtworksToast =>
      'Še ni postavljenih umetnin. Najprej postavi kakšno.';

  @override
  String arPlacedArtworksTitle(Object count) {
    return 'Postavljene umetnine ($count)';
  }

  @override
  String get arArtworkRemovedToast => 'Umetnina odstranjena';

  @override
  String get arLocationUnavailableToast =>
      'Trenutna lokacija ni na voljo. Premakni napravo za umerjanje AR sledenja.';

  @override
  String get arUnableToReadFileError =>
      'Podatkov datoteke ni mogoče prebrati. Poskusi drugo datoteko.';

  @override
  String get arFileSelectionFailedError =>
      'Izbira datoteke ni uspela. Poskusi znova.';

  @override
  String get arSelectSubjectBeforeMarkerToast =>
      'Pred ustvarjanjem označevalca izberi vsebino.';

  @override
  String get arAttach3dModelError => 'Pred nadaljevanjem priloži 3D model.';

  @override
  String get arSelectedArtworkUnavailableToast =>
      'Izbrana umetnina ni več na voljo. Osveži podatke in poskusi znova.';

  @override
  String get arUploadFailedToast => 'Nalaganje ni uspelo. Poskusi znova.';

  @override
  String get arMarkerCreatedSwitchToPlaceToast =>
      'AR vsebina je naložena in označevalec ustvarjen. Preklapljam na način Postavi.';

  @override
  String get arCreateMarkerFailedToast =>
      'AR označevalec ni ustvarjen. Preveri povezavo in ali lahko temu delu dodaš označevalec, nato poskusi znova.';

  @override
  String arShareText(Object title, Object artist) {
    return 'Oglej si to umetnino na art.kubus!\n\n\"$title\"\nAvtor: $artist\n\nAR plasti so v razvoju.';
  }

  @override
  String get arShareSuccessToast => 'Umetnina je deljena!';

  @override
  String get arShareFailedToast => 'Deljenje ni uspelo. Poskusi znova.';

  @override
  String get commonActions => 'Dejanja';

  @override
  String get subjectActionsSocialHeading => 'Skupnost';

  @override
  String get subjectActionsSpatialHeading => 'Kraj in pot';

  @override
  String get subjectActionsMoreHeading => 'Dodatna dejanja';

  @override
  String get subjectActionsProvenanceHeading => 'Provenienca';

  @override
  String get subjectSpatialArchiveEmpty => 'Prostorski zapis še ne obstaja.';

  @override
  String get artworkProvenanceImageCreator => 'Avtor fotografije';

  @override
  String get artworkProvenanceLicense => 'Licenca slike';

  @override
  String get artworkProvenanceCredit => 'Zasluge za sliko';

  @override
  String get artworkProvenanceSource => 'Vir slike';

  @override
  String get commonCurrentlyOn => 'Trenutno VKLOPLJENO';

  @override
  String get commonCurrentlyOff => 'Trenutno IZKLOPLJENO';

  @override
  String get commonOk => 'V redu';

  @override
  String get commonDidNotLoad => 'To se ni naložilo.';

  @override
  String get commonOffline => 'Nisi na spletu.';

  @override
  String get homeNothingCounted => 'Zaenkrat še ni kaj prešteti.';

  @override
  String get homeGuestNotCounted => 'Brez računa tu še ni česa šteti.';

  @override
  String get homeNumbersNotCounted => 'Za ta račun številk še ne štejemo.';

  @override
  String get commonRetry => 'Poskusi znova';

  @override
  String get commonJustNow => 'Pravkar';

  @override
  String commonMinutesAgo(num minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'pred $minutes minutami',
      few: 'pred $minutes minutami',
      two: 'pred $minutes minutama',
      one: 'pred $minutes minuto',
    );
    return '$_temp0';
  }

  @override
  String commonHoursAgo(num hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'pred $hours urami',
      few: 'pred $hours urami',
      two: 'pred $hours urama',
      one: 'pred $hours uro',
    );
    return '$_temp0';
  }

  @override
  String commonDaysAgo(num days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'pred $days dnevi',
      few: 'pred $days dnevi',
      two: 'pred $days dnevoma',
      one: 'pred $days dnem',
    );
    return '$_temp0';
  }

  @override
  String commonWeeksAgo(num weeks) {
    String _temp0 = intl.Intl.pluralLogic(
      weeks,
      locale: localeName,
      other: 'pred $weeks tedni',
      few: 'pred $weeks tedni',
      two: 'pred $weeks tednoma',
      one: 'pred $weeks tednom',
    );
    return '$_temp0';
  }

  @override
  String get commonTba => 'Kmalu';

  @override
  String get commonUntitled => 'Brez naslova';

  @override
  String get commonDigital => 'Digitalno';

  @override
  String get commonArtwork => 'Umetnina';

  @override
  String get commonEvent => 'Dogodek';

  @override
  String get commonUndo => 'Razveljavi';

  @override
  String get savedItemsArtworkLabel => 'umetnine';

  @override
  String get savedItemsEventLabel => 'dogodki';

  @override
  String get savedItemsCollectionLabel => 'zbirke';

  @override
  String get savedItemsExhibitionLabel => 'razstave';

  @override
  String get savedItemsPostLabel => 'objave';

  @override
  String get savedItemsArtistLabel => 'umetniki';

  @override
  String get savedItemsInstitutionLabel => 'institucije';

  @override
  String get savedItemsFilterPlaces => 'Kraji';

  @override
  String get savedItemsGroupLabel => 'skupine';

  @override
  String get savedItemsMarkerLabel => 'označevalci';

  @override
  String get savedItemsLoadMoreButton => 'Naloži več';

  @override
  String get messagesTitle => 'Sporočila';

  @override
  String get messagesAttachTooltip => 'Priloži datoteko';

  @override
  String get messagesGroupNoOwner => 'Skupina zdaj nima lastnika.';

  @override
  String get messagesNewTitle => 'Novo sporočilo';

  @override
  String get messagesNewTitleShort => 'Novo';

  @override
  String get messagesToLabel => 'Za';

  @override
  String get messagesToHint => 'Ime ali uporabniško ime';

  @override
  String get messagesStartConversation => 'Začni pogovor';

  @override
  String get messagesCreateGroup => 'Ustvari skupino';

  @override
  String get messagesNeedsMember => 'Najprej dodaj ime ali uporabniško ime.';

  @override
  String get messagesNotSentRetry => 'Ni poslano. Poskusi znova';

  @override
  String get messagesWriteFirst => 'Napiši prvo sporočilo.';

  @override
  String get messagesDayYesterday => 'Včeraj';

  @override
  String messagesUnreadCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count neprebranih',
      few: '$count neprebrana',
      two: '$count neprebrani',
      one: '$count neprebrano',
    );
    return '$_temp0';
  }

  @override
  String get messagesGuestTitle => 'Prijavi se in piši drugim';

  @override
  String get messagesGuestDescription =>
      'Ko se prijaviš, lahko pišeš umetnikom, institucijam in drugim članom.';

  @override
  String get messagesLoadFailed => 'Sporočila se niso naložila.';

  @override
  String get messagesEmptyNoConversationsDescription =>
      'Tu se prikažejo tvoji zasebni pogovori z umetniki, institucijami in drugimi člani.';

  @override
  String get messagesEmptyStartChatAction => 'Začni klepet';

  @override
  String get messagesFallbackGroupTitle => 'Skupina';

  @override
  String get messagesFallbackConversationTitle => 'Pogovor';

  @override
  String get messagesCreateConversationTitleOptionalLabel =>
      'Naslov (neobvezno)';

  @override
  String get messagesCreateConversationGroupAvatarOptionalLabel =>
      'Slika skupine (po želji)';

  @override
  String get messagesCreateConversationIsGroupLabel => 'Skupina';

  @override
  String messagesReplyingToLabel(Object name) {
    return 'Odgovor: $name';
  }

  @override
  String get messagesCreatedNewGroupChatToast =>
      'Ustvarjen je nov skupinski klepet.';

  @override
  String get messagesUploadingAvatarToast => 'Nalaganje avatarja…';

  @override
  String get messagesAvatarUpdatedToast => 'Avatar je posodobljen.';

  @override
  String get messagesUpdateAvatarFailedToast =>
      'Avatarja trenutno ni mogoče posodobiti.';

  @override
  String get messagesMenuAddMember => 'Dodaj člana';

  @override
  String get messagesMenuRenameConversation => 'Preimenuj pogovor';

  @override
  String get messagesMenuChangeGroupAvatar => 'Spremeni avatar skupine';

  @override
  String get messagesMenuDeleteConversation => 'Izbriši pogovor';

  @override
  String get messagesMessageCopiedToClipboardToast =>
      'Sporočilo je kopirano v odložišče';

  @override
  String get messagesDeleteConversationTitle => 'Izbriši pogovor';

  @override
  String get messagesDeleteConversationBody =>
      'Izbriše se samo pri tebi. Drugi osebi ostane, in kar bo pisala vanj, do tebe ne bo prišlo.';

  @override
  String get messagesDeleteConversationSuccessToast => 'Pogovor je izbrisan.';

  @override
  String get messagesDeleteConversationFailedToast =>
      'Pogovora trenutno ni mogoče izbrisati.';

  @override
  String get messagesAttachmentDefaultFilename => 'priloga';

  @override
  String get messagesAttachmentFailedToLoadImage => 'Slike ni mogoče naložiti';

  @override
  String get messagesAttachmentVideoLabel => 'Video';

  @override
  String get messagesAttachmentPlayVideoButton => 'Predvajaj video';

  @override
  String get messagesAttachmentDownloadButton => 'Prenesi';

  @override
  String get messagesTypeMessageHint => 'Vpiši sporočilo…';

  @override
  String get messagesConversationRemoved => 'Ta pogovor ni več na voljo.';

  @override
  String get messagesLeaveGroup => 'Zapusti skupino';

  @override
  String get messagesLeaveGroupConfirm =>
      'Sporočil skupine ne dobiš več, skupina pa izgine s tvojega seznama. Če je skupina tvoja, jo najprej predaš drugemu članu.';

  @override
  String get messagesOnlyOwner => 'To lahko stori samo lastnik skupine.';

  @override
  String get messagesNotGroup => 'To ni skupina.';

  @override
  String get messagesMemberGone => 'Te osebe ni več v skupini.';

  @override
  String get messagesHandOverFirst =>
      'Preden zapustiš skupino, jo predaj nekomu drugemu.';

  @override
  String get messagesMemberActionUnavailable =>
      'To trenutno ni mogoče. Nič se ni spremenilo.';

  @override
  String get messagesOlderLoading => 'Nalagam starejša sporočila…';

  @override
  String get messagesOlderRetry =>
      'Starejša sporočila se niso naložila. Poskusi znova';

  @override
  String get messagesTypeMessageShort => 'Sporočilo';

  @override
  String get messagesAddMemberDialogTitle => 'Dodaj člana';

  @override
  String get messagesAddMemberDialogLoadFailedTitle =>
      'Uporabnika ni mogoče naložiti';

  @override
  String get messagesAddMemberDialogLoadFailedBody =>
      'Uporabnika trenutno ni mogoče naložiti. Poskusi znova.';

  @override
  String get messagesConversationMembersTitle => 'Člani pogovora';

  @override
  String get messagesMemberLabel => 'Član';

  @override
  String get messagesMemberOptionsTitle => 'Možnosti člana';

  @override
  String messagesMemberOptionsBody(Object displayName) {
    return 'Kaj želiš narediti z $displayName?';
  }

  @override
  String get messagesTransferOwnershipAction => 'Prenesi lastništvo';

  @override
  String get messagesRemoveMemberAction => 'Odstrani člana';

  @override
  String get messagesTransferOwnershipTitle => 'Prenos lastništva';

  @override
  String messagesTransferOwnershipBody(Object displayName) {
    return 'Prenesem lastništvo na $displayName?';
  }

  @override
  String get messagesOwnershipTransferredToast => 'Lastništvo je preneseno.';

  @override
  String get messagesTransferFailedToast => 'Prenos ni uspel.';

  @override
  String get messagesManageMemberAction => 'Upravljaj';

  @override
  String get messagesRenameConversationTitle => 'Preimenuj pogovor';

  @override
  String get messagesRenameConversationHint => 'Vnesi novo ime';

  @override
  String get messagesRenameConversationFieldLabel => 'Ime pogovora';

  @override
  String get userProfileTitle => 'Profil';

  @override
  String get userProfileNotFound => 'Uporabnik ni najden';

  @override
  String get userProfileNotFoundDescription =>
      'Ta profil je bil morda izbrisan ali ne obstaja.';

  @override
  String get userProfileShareTooltip => 'Deli';

  @override
  String get userProfileMoreTooltip => 'Več';

  @override
  String get userProfileSharedToast => 'Profil deljen!';

  @override
  String userProfileJoinedLabel(Object date) {
    return 'Na platformi od $date';
  }

  @override
  String get userProfileJoinedRecentlyLabel => 'Na platformi od nedavnega';

  @override
  String get userProfileMessageButtonLabel => 'Sporočilo';

  @override
  String get userProfileArtistPortfolioTitle => 'Portfelj umetnika';

  @override
  String get userProfileInstitutionHighlightsDesktopSubtitle =>
      'Izbrane razstave in programi';

  @override
  String get userProfileArtistPortfolioDesktopSubtitle =>
      'Najnovejše umetnine in zbirke';

  @override
  String get userProfileNoCreatorContentTitle => 'Ni vsebine';

  @override
  String get userProfileNoInstitutionContentDescription =>
      'Za zdaj ni razstav ali programov za prikaz';

  @override
  String get userProfileNoArtistContentDescription =>
      'Za zdaj ni umetnin ali zbirk za prikaz';

  @override
  String get userProfileFollowButton => 'Sledi';

  @override
  String get userProfileFollowingButton => 'Slediš';

  @override
  String get userProfileSignInToFollowToast =>
      'Za sledenje ustvarjalcem se prijavi.';

  @override
  String get userProfileFollowUpdateFailedToast =>
      'Stanja sledenja ni bilo mogoče posodobiti. Poskusi znova.';

  @override
  String userProfileNowFollowingToast(Object name) {
    return 'Sledi: $name';
  }

  @override
  String userProfileUnfollowedToast(Object name) {
    return 'Ne sledi več: $name';
  }

  @override
  String get userProfilePostsStatLabel => 'Objave';

  @override
  String get userProfileFollowersStatLabel => 'Sledilci';

  @override
  String get userProfileFollowingStatLabel => 'Sledim';

  @override
  String get profileViewedFollowingCountLabel => 'Sledi';

  @override
  String get userProfileNoFollowersTitle => 'Še ni sledilcev';

  @override
  String get userProfileNoFollowersDescription =>
      'Deli svoj profil, da pridobiš sledilce';

  @override
  String get userProfileFollowersLoadFailedMessage =>
      'Seznama sledilcev ni bilo mogoče naložiti.';

  @override
  String get userProfileNoFollowingTitle => 'Ne slediš nikomur';

  @override
  String get userProfileNoFollowingDescription =>
      'Odkrij umetnike v Skupnosti.';

  @override
  String get userProfileFollowingLoadFailedMessage =>
      'Seznama sledenih ni bilo mogoče naložiti.';

  @override
  String get userProfileMessageLoginRequiredToast =>
      'Za sporočanje se prijavi.';

  @override
  String get userProfileConversationOpenFailedToast =>
      'Pogovora ni bilo mogoče odpreti.';

  @override
  String get messagingRecipientUnavailableToast =>
      'Temu računu ni mogoče poslati sporočila.';

  @override
  String get userProfileConversationOpenGenericErrorToast =>
      'Pogovora ni bilo mogoče odpreti. Poskusi znova.';

  @override
  String get userProfileAchievementsTitle => 'Značke';

  @override
  String get profileBadgesVerificationTitle => 'Profilne značke';

  @override
  String get walletBadgesVerificationTitle => 'Denarniške značke';

  @override
  String get walletBadgesVerificationSubtitle =>
      'Značke, povezane s to denarnico in njeno aktivnostjo na art.kubus.';

  @override
  String get profileAchievementsPreviewTitle => 'Značke';

  @override
  String get profileAchievementsPreviewSubtitle =>
      'Mejniki, pridobljeni z aktivnostjo na art.kubus.';

  @override
  String userProfileAchievementsProgressLabel(Object completed, Object total) {
    return 'Odklenjenih $completed od $total';
  }

  @override
  String userProfileAchievementsEmptyTitle(Object name) {
    return '$name še nima odklenjenih značk.';
  }

  @override
  String get userProfileAchievementsEmptyDescription =>
      'Začni raziskovati in odkleni značke';

  @override
  String get userProfileAchievementCompletedLabel => 'Zaključeno';

  @override
  String get userProfilePostsTitle => 'Objave';

  @override
  String userProfileRecentActivitySubtitle(Object name) {
    return 'Nedavna aktivnost uporabnika $name';
  }

  @override
  String get userProfilePostsLoadFailedTitle => 'Objav ni bilo mogoče naložiti';

  @override
  String get userProfilePostsLoadFailedDescription =>
      'Objav ni bilo mogoče naložiti.';

  @override
  String get userProfilePostsLoadMoreFailedDescription =>
      'Dodatnih objav ni bilo mogoče naložiti.';

  @override
  String get userProfileNoPostsTitle => 'Brez objav';

  @override
  String userProfileNoPostsDescription(Object name) {
    return '$name še ni delil(-a) objav.';
  }

  @override
  String get userProfileNoMorePostsLabel => 'Ni več objav';

  @override
  String get userProfileViewAllPostsLabel => 'Vse objave';

  @override
  String get userProfileArtistHighlightsTitle => 'Poudarki umetnika';

  @override
  String userProfileArtistHighlightsSubtitle(Object name) {
    return 'Najnovejše objave od $name.';
  }

  @override
  String get userProfileInstitutionHighlightsTitle => 'Poudarki institucije';

  @override
  String userProfileInstitutionHighlightsSubtitle(Object name) {
    return 'Programi in zbirke, ki jih kurira $name.';
  }

  @override
  String get userProfileArtworksTitle => 'Umetnine';

  @override
  String get profilePublicArtAddedTitle => 'Dodana javna umetnost';

  @override
  String get profilePublicArtAddedSubtitle =>
      'Umetnine, ki jih je ta profil dodal na zemljevid. Pripisane so svojim avtorjem.';

  @override
  String get profileAuthoredArtworksCountLabel => 'Avtorska dela';

  @override
  String get userProfileCollectionsTitle => 'Zbirke';

  @override
  String get userProfileEventsTitle => 'Dogodki';

  @override
  String userProfileEventsSubtitleFeaturing(Object name) {
    return 'Prihajajoče izkušnje z $name.';
  }

  @override
  String userProfileNoUpcomingEventsYetLabel(Object name) {
    return 'Za zdaj ni prihajajočih dogodkov od $name.';
  }

  @override
  String userProfileNoArtworksYetLabel(Object name) {
    return '$name še ni objavil(-a) nobene umetnine.';
  }

  @override
  String userProfileNoCollectionsYetLabel(Object name) {
    return '$name še ni kuriral(-a) zbirk.';
  }

  @override
  String userProfileNoItemsTitle(Object title) {
    return 'Brez: $title';
  }

  @override
  String userProfileLikesLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count všečkov',
      few: '$count všečki',
      two: '$count všečka',
      one: '$count všeček',
    );
    return '$_temp0';
  }

  @override
  String userProfileArtworksCountLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count umetnin',
      few: '$count umetnine',
      two: '$count umetnini',
      one: '$count umetnina',
    );
    return '$_temp0';
  }

  @override
  String userProfileCuratedByLabel(Object name) {
    return 'Kuratira $name';
  }

  @override
  String get userProfileCollectionFallbackTitle => 'Zbirka';

  @override
  String get userProfileEventFallbackTitle => 'Dogodek';

  @override
  String get collectionSettingsTitle => 'Nastavitve zbirke';

  @override
  String get artistStudioCreatePrompt => 'Kaj želiš ustvariti?';

  @override
  String get artistStudioCreateOptionArtworkTitle => 'Ustvari umetnino';

  @override
  String get artistStudioCreateOptionArtworkSubtitle =>
      'Naloži medij, nastavi podrobnosti in objavi.';

  @override
  String get artworkCreatorInviteSentSingular =>
      'Umetnina je ustvarjena. Poslano je 1 vabilo.';

  @override
  String artworkCreatorInviteSentPlural(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Umetnina je ustvarjena. Poslanih je $count vabil.',
      few: 'Umetnina je ustvarjena. Poslana so $count vabila.',
      two: 'Umetnina je ustvarjena. Poslani sta $count vabili.',
      one: 'Umetnina je ustvarjena. Poslano je $count vabilo.',
    );
    return '$_temp0';
  }

  @override
  String get artworkCreatorInviteFailedSingular =>
      'Umetnina je ustvarjena. 1 vabila ni bilo mogoče poslati.';

  @override
  String artworkCreatorInviteFailedPlural(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Umetnina je ustvarjena. $count vabil ni bilo mogoče poslati.',
      few: 'Umetnina je ustvarjena. $count vabil ni bilo mogoče poslati.',
      two: 'Umetnina je ustvarjena. $count vabil ni bilo mogoče poslati.',
      one: 'Umetnina je ustvarjena. $count vabila ni bilo mogoče poslati.',
    );
    return '$_temp0';
  }

  @override
  String artworkCreatorInvitePartialResult(int sent, int failed) {
    return 'Umetnina je ustvarjena. Poslanih: $sent, neuspelih: $failed.';
  }

  @override
  String get artworkCreatorCollaborationQueuedSubtitle =>
      'Pripravi vabila pred objavo.';

  @override
  String get artworkCreatorCollaborationManageSubtitle =>
      'Upravljaj sodelavce, ne da zapustiš ustvarjalnik.';

  @override
  String get artworkCreatorCollaborationUnavailableSubtitle =>
      'Sodelovanje trenutno ni na voljo.';

  @override
  String get artworkCreatorCollaborationLockedMessage =>
      'Ko je umetnina shranjena, lahko tukaj povabiš sodelavce, ne da zapustiš ustvarjalnik.';

  @override
  String get artworkCreatorOpenArSetup => 'Odpri nastavitev AR';

  @override
  String get artworkCreatorSaveFirstToUnlockAr => 'Za odklep AR najprej shrani';

  @override
  String get artworkCreatorDraftSavedBadge => 'Osnutek shranjen';

  @override
  String get artworkCreatorSavedWorkspaceSubtitle =>
      'Osnutek je shranjen. Sodelovanje in AR sta na voljo v istem delovnem prostoru.';

  @override
  String get artworkCreatorArSetupAction => 'Nastavitev AR';

  @override
  String get artworkCreatorShellDraftSubtitle =>
      'Oblikuj umetnino in nato v stranski vrstici odkleni sodelovanje in AR.';

  @override
  String get artworkCreatorLiveWorkspaceSubtitle =>
      'Umetnina je objavljena, podrobnosti pa lahko še naprej urejaš v tem delovnem prostoru.';

  @override
  String get artistStudioCreateOptionCollectionTitle => 'Ustvari zbirko';

  @override
  String get artistStudioCreateOptionCollectionSubtitle =>
      'Združi umetnine v zbirko.';

  @override
  String get collectionCreatorTitle => 'Ustvari zbirko';

  @override
  String get collectionCreatorNameRequiredError => 'Ime zbirke je obvezno';

  @override
  String get collectionCreatorCreateFailed => 'Ustvarjanje zbirke ni uspelo.';

  @override
  String get collectionCreatorCreateFailedWithError =>
      'Ustvarjanje zbirke ni uspelo. Poskusi znova.';

  @override
  String get collectionCreatorShellDraftSubtitle =>
      'Oblikuj zbirko in jo shrani za odklep sodelovanja.';

  @override
  String get collectionCreatorShellSavedSubtitle =>
      'Zbirka je shranjena. Nadaljuj kuriranje ali povabi sodelavce v istem kontekstu.';

  @override
  String get collectionCreatorReadyBasicsLabel => 'Osnove zaključene';

  @override
  String get collectionCreatorReadyBasicsDescription =>
      'Ime in opis sta izpolnjena.';

  @override
  String get collectionCreatorReadyCoverLabel => 'Naslovna slika dodana';

  @override
  String get collectionCreatorReadyCoverComplete =>
      'Naslovnica zbirke je pripravljena.';

  @override
  String get collectionCreatorReadyCoverPending =>
      'Neobvezno, a na namizju močno priporočeno.';

  @override
  String get collectionCreatorReadySelectionLabel =>
      'Izbor umetnin pripravljen';

  @override
  String collectionCreatorReadySelectionComplete(int count) {
    return 'Izbranih je $count umetnin.';
  }

  @override
  String get collectionCreatorReadySelectionPending =>
      'Izberi umetnine za jedro zbirke.';

  @override
  String get collectionCreatorReadyVisibilityLabel => 'Vidnost izbrana';

  @override
  String get collectionCreatorReadyVisibilityPublic =>
      'Javna zbirka je vidna vsem.';

  @override
  String get collectionCreatorReadyVisibilityPrivate =>
      'Zasebna zbirka je še vedno dostopna sodelavcem.';

  @override
  String get collectionCreatorStatusSavedSubtitle => 'Shranjena zbirka';

  @override
  String get collectionCreatorStatusDraftSubtitle => 'Osnutek v pripravi';

  @override
  String get collectionCreatorSummaryIdLabel => 'ID zbirke';

  @override
  String get collectionCreatorSummaryNotCreatedYet => 'Še ni ustvarjena';

  @override
  String get collectionCreatorSummarySelectedArtworksLabel =>
      'Izbrane umetnine';

  @override
  String get collectionCreatorSummaryVisibilityLabel => 'Vidnost';

  @override
  String get collectionCreatorReadinessTitle => 'Pripravljenost';

  @override
  String get collectionCreatorReadinessSubtitle =>
      'Hiter pregled pred shranjevanjem.';

  @override
  String get collectionCreatorQuickActionsTitle => 'Hitre akcije';

  @override
  String get collectionCreatorQuickActionsSubtitle =>
      'Ohrani potek dela v tem ustvarjalniku.';

  @override
  String get collectionCreatorQuickActionUpdate => 'Posodobi zbirko';

  @override
  String get collectionCreatorQuickActionSave => 'Shrani zbirko';

  @override
  String get collectionCreatorQuickActionOpen => 'Odpri zbirko';

  @override
  String get collectionCreatorCollaborationReadySubtitle =>
      'Povabi sokuratorje brez zapuščanja delovnega prostora.';

  @override
  String get collectionCreatorCollaborationLockedSubtitle =>
      'Za odklep sodelovanja najprej shrani.';

  @override
  String get collectionCreatorCollaborationLockedMessage =>
      'Ko je zbirka shranjena, lahko tukaj povabiš sodelavce, da kuriranje ostane v kontekstu.';

  @override
  String get collectionCreatorSavedInfoBox =>
      'Zbirka je shranjena. Sodelovanje je na voljo v stranski vrstici, izbor pa lahko še naprej urejaš spodaj.';

  @override
  String get collectionCreatorPartialSuccessToast =>
      'Zbirka je bila morda ustvarjena, vendar je aplikacija še ne more lokalno razrešiti. Pred dodajanjem del osveži zbirke.';

  @override
  String get collectionCreatorPartialSuccessInfoBox =>
      'Strežnik je zbirko sprejel, vendar ni vrnil ID-ja zbirke. Pred pripenjanjem umetnin preveri zbirke ali jih osveži.';

  @override
  String get collectionCreatorPartialSuccessArtworkAttachmentInfo =>
      'Izbrane umetnine niso bile pripete, ker ID zbirke še ni na voljo.';

  @override
  String get collectionCreatorPartialSuccessArtworkAttachmentFailedToast =>
      'Zbirka je shranjena, vendar izbranih umetnin ni bilo mogoče pripeti. Odpri zbirko in jih poskusi dodati znova.';

  @override
  String get collectionCreatorConnectWalletLabel =>
      'Poveži denarnico za nalaganje in kuratoziranje knjižnice umetnin v tem ustvarjalniku.';

  @override
  String get collectionCreatorArtworkLibraryLoadingLabel =>
      'Tvoja knjižnica umetnin se še nalaga. Če je zaledje počasno, lahko nadaljuješ z urejanjem osnovnih podatkov zbirke in se sem vrneš pozneje.';

  @override
  String get collectionCreatorArtworkLibraryPlaceholderLabel =>
      'Naloži svojo knjižnico umetnin, da izbereš dela za to zbirko. Tako je prvo odpiranje hitrejše in brez nepotrebnih klicev API-ja.';

  @override
  String get collectionCreatorLoadingLibraryLabel => 'Nalagam knjižnico…';

  @override
  String get collectionCreatorLoadArtworkLibraryLabel =>
      'Naloži knjižnico umetnin';

  @override
  String get collectionCreatorArtworkSelectedLabel => 'Izbrano';

  @override
  String get collectionCreatorArtworkAddLabel => 'Dodaj';

  @override
  String get collectionCreatorNoArtworksAvailable =>
      'Ni razpoložljivih umetnin';

  @override
  String get collectionCreatorSearchArtworksLabel => 'Iskanje';

  @override
  String get collectionCreatorSearchArtworksHint => 'Iskanje umetnin...';

  @override
  String get collectionCreatorAddArtworksTitle => 'Dodaj umetnine';

  @override
  String get collectionDetailLoadFailedMessage =>
      'Nalaganje podrobnosti zbirke ni uspelo. Poskusi znova.';

  @override
  String get collectionDetailNoArtworksYet => 'Zaenkrat ni umetnin.';

  @override
  String get collectionDetailAddArtwork => 'Dodaj umetnino';

  @override
  String get collectionDetailManage => 'Upravljaj';

  @override
  String get collectionDetailArtworks => 'Umetnine';

  @override
  String get collectionDetailDescription => 'Opis';

  @override
  String get collectionDetailByYou => 'avtor: Ti';

  @override
  String get collectionDetailSharingToast => 'Deljenje zbirke...';

  @override
  String get collectionDetailOpeningEditorToast =>
      'Odpiranje urejevalnika zbirke...';

  @override
  String get collectionDetailAddArtworkFailedToast =>
      'Dodajanje umetnine v zbirko ni uspelo. Poskusi znova.';

  @override
  String get collectionDetailRemoveArtworkFailedToast =>
      'Odstranjevanje umetnine iz zbirke ni uspelo. Poskusi znova.';

  @override
  String get collectionSettingsBasicInfo => 'Osnovni podatki';

  @override
  String get collectionSettingsName => 'Ime zbirke';

  @override
  String get collectionSettingsNameHint => 'Vnesi ime zbirke';

  @override
  String get collectionSettingsDescriptionLabel => 'Opis';

  @override
  String get collectionSettingsDescriptionHint => 'Opiši svojo zbirko...';

  @override
  String get collectionSettingsCategory => 'Kategorija';

  @override
  String get collectionSettingsPrivacy => 'Nastavitve zasebnosti';

  @override
  String get collectionSettingsPublic => 'Javna zbirka';

  @override
  String get collectionSettingsPublicSubtitle => 'Naj bo ta zbirka vidna vsem';

  @override
  String get collectionSettingsCollaboration => 'Sodelovanje';

  @override
  String get collectionSettingsAllowContributions => 'Dovoli prispevke';

  @override
  String get collectionSettingsAllowContributionsSubtitle =>
      'Dovoli drugim umetnikom, da prispevajo k tej zbirki';

  @override
  String get collectionSettingsNotifications => 'Obvestila';

  @override
  String get collectionSettingsUpdates => 'Posodobitve zbirke';

  @override
  String get collectionSettingsUpdatesSubtitle =>
      'Prejemaj obvestila ob dodajanju ali odstranjevanju umetnin';

  @override
  String get collectionSettingsDangerZone => 'Nevarno območje';

  @override
  String get collectionSettingsDeleteTitle => 'Izbriši zbirko';

  @override
  String get collectionSettingsDeleteWarning =>
      'Ko izbrišeš zbirko, ni povratka. Tega dejanja ni mogoče razveljaviti.';

  @override
  String get collectionSettingsDeleteButton => 'Izbriši zbirko';

  @override
  String collectionSettingsSavedToast(Object name) {
    return 'Nastavitve zbirke shranjene za \"$name\"';
  }

  @override
  String get collectionSettingsSaveFailedToast =>
      'Shranjevanje nastavitev zbirke ni uspelo. Poskusi znova.';

  @override
  String get collectionSettingsDeleteDialogTitle => 'Izbriši zbirko';

  @override
  String collectionSettingsDeleteDialogContent(Object name) {
    return 'Ali si prepričan/a, da želiš izbrisati \"$name\"? Tega dejanja ni mogoče razveljaviti.';
  }

  @override
  String get collectionSettingsDeletedToast => 'Zbirka izbrisana';

  @override
  String get userProfileMoreOptionsBlockUser => 'Blokiraj uporabnika';

  @override
  String get userProfileMoreOptionsReportUser => 'Prijavi uporabnika';

  @override
  String get userProfileMoreOptionsCopyLink => 'Kopiraj povezavo do profila';

  @override
  String get userProfileLinkCopiedToast => 'Povezava do profila kopirana';

  @override
  String userProfileBlockDialogTitle(Object name) {
    return 'Želiš blokirati osebo $name?';
  }

  @override
  String get userProfileBlockDialogDescription =>
      'V viru na tej napravi bodo objave te osebe skrite.';

  @override
  String get userProfileUnableToBlockToast => 'Uporabnika ni mogoče blokirati.';

  @override
  String get userProfileBlockFailedToast =>
      'Uporabnika ni bilo mogoče blokirati. Poskusi znova.';

  @override
  String userProfileBlockedToast(Object name) {
    return 'Blokiran(-a): $name';
  }

  @override
  String get userProfileBlockButtonLabel => 'Blokiraj';

  @override
  String userProfileReportDialogTitle(Object name) {
    return 'Prijavi $name';
  }

  @override
  String get userProfileReportDialogQuestion =>
      'Zakaj prijavljaš tega uporabnika?';

  @override
  String get userProfileReportReasonSpam => 'Neželena vsebina';

  @override
  String get userProfileReportReasonInappropriate => 'Neprimerna vsebina';

  @override
  String get userProfileReportReasonHarassment => 'Nadlegovanje';

  @override
  String get userProfileReportReasonOther => 'Drugo';

  @override
  String get userProfileReportSubmittedToast =>
      'Prijava poslana. Hvala za povratne informacije.';

  @override
  String get arDetailModelLabel => 'Model';

  @override
  String get arDetailScaleLabel => 'Merilo';

  @override
  String get arDetailPlacedLabel => 'Postavljeno';

  @override
  String get arShareButtonLabel => 'Deli';

  @override
  String get arLikeButtonLabel => 'Všečkaj';

  @override
  String get arLikedButtonLabel => 'Všečkano';

  @override
  String get arSaveButtonLabel => 'Shrani';

  @override
  String get arSavedButtonLabel => 'Shranjeno';

  @override
  String get arLikeAddedToast => 'Dodano med všečke!';

  @override
  String get arLikeRemovedToast => 'Odstranjeno iz všečkov';

  @override
  String get arSaveAddedToast => 'Shranjeno v tvojo zbirko!';

  @override
  String get arSaveRemovedToast => 'Odstranjeno iz shranjenih';

  @override
  String get arNotSupportedTitle => 'AR ni podprt';

  @override
  String get arNotSupportedMessage =>
      'Tvoja naprava ne podpira funkcij razširjene resničnosti (AR).';

  @override
  String get arPermissionHeading => 'AR potrebuje tvojo kamero.';

  @override
  String get arPermissionBody =>
      'art.kubus jo uporablja za branje kod in za postavljanje del okoli tebe.';

  @override
  String get arPermissionAllow => 'Dovoli kamero';

  @override
  String get arPermissionOpenSettings => 'Odpri nastavitve telefona';

  @override
  String get arPermissionRestricted =>
      'Ta naprava aplikacijam ne dovoli uporabe kamere.';

  @override
  String get arUnsupportedHeading => 'Na tej napravi AR ne deluje.';

  @override
  String get arUnsupportedBody => 'Dela lahko še vedno najdeš na zemljevidu.';

  @override
  String get arInitializationFailedTitle => 'AR se ni zagnal.';

  @override
  String get arInitializationFailedMessage =>
      'Preveri, ali sme art.kubus uporabljati kamero, in poskusi znova.';

  @override
  String get arSessionStoppedTitle => 'AR se je ustavil.';

  @override
  String get arSessionStoppedMessage => 'Poskusi znova.';

  @override
  String get commonRequired => 'obvezno';

  @override
  String commonFileSizeKb(String value) {
    return '$value KB';
  }

  @override
  String commonFileSizeMb(String value) {
    return '$value MB';
  }

  @override
  String get arCreateUploadTitle => 'Naloži AR sredstvo';

  @override
  String get arCreateUploadSubtitle =>
      'Poveži obstoječo umetnino, naloži 3D model (GLB/GLTF/USDZ) in obogatili bomo njen AR označevalec.';

  @override
  String get arCreateSubjectTypeLabel => 'Vrsta subjekta';

  @override
  String arCreateSubjectLabel(String subjectType) {
    return '$subjectType *';
  }

  @override
  String arCreateDefaultDescription(String title) {
    return 'Označevalec za $title';
  }

  @override
  String arCreateNoSubjectsAvailable(String subjectTypeLower) {
    return 'Ni razpoložljivih $subjectTypeLower. Najprej ustvari enega v ustreznem modulu.';
  }

  @override
  String get arCreateMarkerTitleLabel => 'Naslov označevalca *';

  @override
  String get arCreateTitleRequiredError => 'Naslov je obvezen';

  @override
  String get arCreateTitleMinLengthError => 'Naslov mora imeti vsaj 3 znake';

  @override
  String get arCreateDescriptionLabel => 'Opis *';

  @override
  String get arCreateDescriptionRequiredError => 'Opis je obvezen';

  @override
  String get arCreateDescriptionMinLengthError =>
      'Opiši izkušnjo z vsaj 10 znaki';

  @override
  String get arCreateCategoryLabel => 'Kategorija';

  @override
  String get arCreateAttach3dAssetTitle => 'Priloži 3D sredstvo';

  @override
  String get arCreateSelectModelButton => 'Izberi GLB / GLTF / USDZ';

  @override
  String get arCreateReplaceModelButton => 'Zamenjaj model';

  @override
  String get arCreatePublicMarkerTitle => 'Javni označevalec';

  @override
  String get arCreatePublicMarkerSubtitle => 'Viden bližnjim raziskovalcem';

  @override
  String get arCreateUploadingLabel => 'Nalaganje…';

  @override
  String get arCreateUploadAndCreateButton => 'Naloži in ustvari označevalec';

  @override
  String get arSettingsTitle => 'AR nastavitve';

  @override
  String get arFlashControlTitle => 'Nadzor bliskavice';

  @override
  String get arFlashNotAvailableToast =>
      'Bliskavica na tej napravi ni na voljo.';

  @override
  String arModelScaleLabel(Object percent) {
    return 'Merilo modela: $percent%';
  }

  @override
  String get arClearAllArtworksTitle => 'Počisti vse umetnine';

  @override
  String get arAllArtworksClearedToast => 'Vse umetnine so počiščene';

  @override
  String get arResetSessionTitle => 'Ponastavi AR sejo';

  @override
  String get arResetSessionSubtitle => 'Znova zaženi AR sledenje';

  @override
  String get arSessionResetToast => 'AR seja ponastavljena';

  @override
  String get connectWalletSecureAccessTitle => 'Zavaruj denarnico';

  @override
  String get connectWalletChooseTitle => 'Poveži denarnico';

  @override
  String get connectWalletChooseDescription =>
      'Izberi, kako želiš nastaviti denarnico računa. Ustvari ali uvozi lokalno obnovitveno frazo ali poveži zunanjo denarnico za podpisovanje.';

  @override
  String get connectWalletOptionWalletConnectTitle =>
      'Poveži zunanjo denarnico';

  @override
  String get connectWalletOptionWalletConnectDescription =>
      'Uporabi Phantom, Solflare, Backpack ali drugo združljivo Solana denarnico brez uvoza obnovitvene fraze';

  @override
  String get connectWalletOptionSignInTitle => 'Vpiši se';

  @override
  String get connectWalletOptionSignInDescription =>
      'Vpiši se z e-naslovom in geslom';

  @override
  String get connectWalletOptionRegisterTitle => 'Registriraj se';

  @override
  String get connectWalletOptionRegisterDescription =>
      'Registriraj nov račun z e-naslovom ali Google računom';

  @override
  String get connectWalletHybridHelpLink => 'Kaj je WalletConnect?';

  @override
  String get connectWalletLinkExistingTitle => 'Poveži obstoječo denarnico';

  @override
  String get connectWalletAdvancedBadge => 'Napredno';

  @override
  String get connectWalletImportTitle => 'Uvozi denarnico';

  @override
  String get connectWalletImportDescription =>
      'Vnesi 12-besedno obnovitveno frazo, da obnoviš denarnico z druge naprave in znova povežeš svoj račun art.kubus.';

  @override
  String get connectWalletImportHint => 'Vnesi 12 besed, ločenih s presledki';

  @override
  String get connectWalletImportWarning =>
      'Obnovitvene fraze nikoli ne deli. Kdor jo ima, lahko prevzame tvojo denarnico in dostop, vezan nanjo.';

  @override
  String get connectWalletImportButton => 'Uvozi denarnico';

  @override
  String get connectWalletImportEmptyMnemonicError => 'Vnesi obnovitveno frazo';

  @override
  String connectWalletImportInvalidMnemonicWordCountError(Object count) {
    return 'Pričakovano je 12 besed, vnesenih je $count.';
  }

  @override
  String connectWalletImportSuccessToast(Object prefix) {
    return 'Denarnica uvožena: $prefix…';
  }

  @override
  String get connectWalletImportFailedToast =>
      'Uvoz denarnice ni uspel. Poskusi znova.';

  @override
  String get connectWalletCreateTitle => 'Ustvari novo denarnico';

  @override
  String get connectWalletCreateDescription =>
      'Na tej napravi bomo ustvarili novo denarnico, ki jo upravljaš sam, za tvoj račun art.kubus. Obnovitveno frazo shrani takoj, da zaščitiš dolgoročni dostop.';

  @override
  String get connectWalletCreateMissingBackupError =>
      'Ustvarjeni denarnici manjkajo podatki za varnostno kopijo.';

  @override
  String get connectWalletCreateInfoTitle => 'Pomembno';

  @override
  String get connectWalletCreateInfoBody =>
      'Obnovitveno frazo zapiši in jo varno shrani brez povezave. Potrebuješ jo za obnovitev te denarnice, mi pa je ne moremo obnoviti namesto tebe.';

  @override
  String get connectWalletCreateWarning =>
      'Z nadaljevanjem potrjuješ, da razumeš, kako pomembna je obnovitvena fraza.';

  @override
  String get connectWalletCreateGenerateButton => 'Ustvari denarnico';

  @override
  String get connectWalletCreateAlreadyHaveWalletPrefix => 'Že imaš denarnico?';

  @override
  String get connectWalletCreateAlreadyHaveWalletLink => 'Uvozi jo';

  @override
  String get connectWalletCreateSuccessToast =>
      'Denarnica je ustvarjena in profil je nastavljen.';

  @override
  String get connectWalletCreateFailedToast =>
      'Ustvarjanje denarnice ni uspelo. Poskusi znova.';

  @override
  String get connectWalletMnemonicDialogTitle => 'Shrani obnovitveno frazo';

  @override
  String get connectWalletMnemonicDialogWarning => 'Zapiši in varno shrani!';

  @override
  String get connectWalletMnemonicDialogConfirmPrompt =>
      'Potrdi z vnosom obnovitvene fraze:';

  @override
  String get connectWalletMnemonicDialogConfirmHint =>
      'Prilepi ali vnesi obnovitveno frazo';

  @override
  String connectWalletMnemonicDialogAddressLabel(Object address) {
    return 'Naslov denarnice: $address';
  }

  @override
  String get connectWalletMnemonicDialogConfirmButton => 'Shranjeno';

  @override
  String get connectWalletConnectedTitle => 'Denarnica povezana';

  @override
  String get connectWalletConnectedDescription =>
      'Denarnica tvojega računa je zdaj povezana z art.kubus. Podpira dolgoročni dostop, digitalno lastništvo in prihodnje funkcije za umetnike, institucije in sodelovanje skupnosti.';

  @override
  String get connectWalletConnectedStartExploringButton => 'Začni raziskovati';

  @override
  String get connectWalletConnectedDisconnectButton => 'Odklopi denarnico';

  @override
  String get connectWalletWeb3GuideTitle => 'Kaj je denarnica?';

  @override
  String get connectWalletWeb3GuideDescription =>
      'Denarnica tvojega računa ohranja dostop in lastništvo v tvojih rokah. Hkrati omogoča funkcije, ki potrebujejo dokaz lastništva, ne da bi ključe predal nam:';

  @override
  String get connectWalletWeb3GuideFeatureSecureTitle =>
      'Nadzor ostane pri tebi';

  @override
  String get connectWalletWeb3GuideFeatureSecureDescription =>
      'Ključe imaš ti, ne mi';

  @override
  String get connectWalletWeb3GuideFeatureNftsTitle => 'Digitalne izdaje';

  @override
  String get connectWalletWeb3GuideFeatureNftsDescription =>
      'Zbiraj in ohranjaj digitalna dela, povezana z umetniki in kraji';

  @override
  String get connectWalletWeb3GuideFeatureGovernanceTitle => 'Skupnost';

  @override
  String get connectWalletWeb3GuideFeatureGovernanceDescription =>
      'Sodeluj pri skupnostnih odločitvah in prihodnjih pravicah platforme';

  @override
  String get connectWalletWeb3GuideFeatureDefiTitle => 'Prenosljiv dostop';

  @override
  String get connectWalletWeb3GuideFeatureDefiDescription =>
      'Isto denarnico lahko uporabljaš v prihodnjih funkcijah art.kubus in združljivih orodjih';

  @override
  String get connectWalletWeb3GuideGotItButton => 'Razumem!';

  @override
  String get connectWalletWalletConnectTitle => 'Poveži zunanjo denarnico';

  @override
  String get connectWalletWalletConnectDescription =>
      'Poveži Solana denarnico za podpisovanje. Na spletu art.kubus najprej samodejno prednostno ponudi združljive brskalniške denarnice, nato pa po potrebi preide na celoten seznam denarnic Reown.';

  @override
  String get connectWalletWalletConnectSupportedTitle => 'Podprte denarnice';

  @override
  String get connectWalletWalletConnectSupportedList =>
      'Phantom, Solflare, Backpack in druge združljive Solana denarnice';

  @override
  String get connectWalletWalletConnectHowToTitle => 'Kako deluje';

  @override
  String get connectWalletWalletConnectStep1 => 'Izberi denarnico';

  @override
  String get connectWalletWalletConnectStep2 => 'Potrdi Solana povezavo';

  @override
  String get connectWalletWalletConnectStep3 =>
      'Vrni se v art.kubus za zaključek';

  @override
  String get connectWalletBrowserWalletChooserTitle =>
      'Izberi brskalniško denarnico';

  @override
  String get connectWalletBrowserWalletChooserDescription =>
      'Na spletu imajo združljive Solana razširitve prednost. Če jih ni, nadaljuj s tokom za vse denarnice.';

  @override
  String get connectWalletBrowserWalletChooserLocalDescription =>
      'Izberi združljivo denarnico Solana, zaznano v tem brskalniku.';

  @override
  String connectWalletBrowserWalletAutoPrompt(Object walletName) {
    return 'Odpiram $walletName v tvojem brskalniku. Potrdi povezavo v razširitvi ali pa nadaljuj s tokom za vse denarnice.';
  }

  @override
  String connectWalletBrowserWalletAutoPromptLocal(String walletName) {
    return 'Odpiram $walletName v tvojem brskalniku. Potrdi povezavo v razširitvi.';
  }

  @override
  String get connectWalletBrowserWalletNoWalletTitle =>
      'Združljiva brskalniška denarnica ni zaznana';

  @override
  String get connectWalletBrowserWalletNoWalletDescription =>
      'Namesti Phantom ali drugo združljivo Solana brskalniško denarnico ali pa nadaljuj s tokom za vse denarnice.';

  @override
  String get connectWalletBrowserWalletNoWalletLocalDescription =>
      'Namesti ali omogoči MetaMask, Phantom ali drugo združljivo brskalniško denarnico Solana in nato ponovno zaženi iskanje.';

  @override
  String get connectWalletBrowserWalletFallbackButton => 'Odpri vse denarnice';

  @override
  String get connectWalletBrowserWalletRescanButton =>
      'Ponovno preišči brskalnik';

  @override
  String get connectWalletReownUnavailableDescription =>
      'Tok QR za vse denarnice v tej različici ni konfiguriran. V spletu uporabi združljivo brskalniško denarnico ali izberi drugo možnost nastavitve denarnice.';

  @override
  String get connectWalletWalletConnectConnectingLabel => 'Povezujem…';

  @override
  String get connectWalletWalletConnectQuickConnectLabel =>
      'Odpri izbor denarnice';

  @override
  String get connectWalletWalletConnectUriHint => 'Seja zunanje denarnice';

  @override
  String get connectWalletWalletConnectSecurityNote =>
      'Zunanje denarnice podpisujejo v svoji aplikaciji. Šifrirana kopija podpira obnovitev; ni skrbništvo.';

  @override
  String get connectWalletWalletConnectScanQrButton => 'Skeniraj QR kodo';

  @override
  String get connectWalletWalletConnectConnectButton => 'Poveži';

  @override
  String get connectWalletWalletConnectNoWalletPrefix => 'Še nimaš denarnice?';

  @override
  String get connectWalletWalletConnectNoWalletLink => 'Ustvari jo';

  @override
  String get connectWalletWalletConnectScanQrTitle =>
      'Skeniraj WalletConnect QR kodo';

  @override
  String get connectWalletWalletConnectScanQrHint => 'Postavi QR kodo v okvir';

  @override
  String get connectWalletWalletConnectUriRequiredToast =>
      'Vnesi URI WalletConnect';

  @override
  String get connectWalletWalletConnectInvalidUriToast =>
      'Neveljaven URI WalletConnect';

  @override
  String get connectWalletWalletConnectNeedsLocalWalletToast =>
      'Za nadaljevanje izberi zunanjo denarnico';

  @override
  String connectWalletWalletConnectConnectedToast(Object address) {
    return 'Povezano z $address';
  }

  @override
  String get connectWalletWalletConnectConnectionErrorToast =>
      'Napaka pri povezavi. Poskusi znova.';

  @override
  String get connectWalletWalletConnectWaitingApprovalToast =>
      'Čakam na potrditev v zunanji denarnici…';

  @override
  String get walletReloadRequired =>
      'Na voljo je novejša različica. Za nadaljevanje osveži stran.';

  @override
  String get connectWalletWalletConnectFailedToast =>
      'Povezava z zunanjo denarnico ni uspela';

  @override
  String get walletHomeTitle => 'Denarnica';

  @override
  String get walletHomeEditionsAction => 'Izdaje';

  @override
  String get walletHomeDigitalEditionsLabel => 'Digitalne izdaje';

  @override
  String get walletHomeSafetyHeading => 'Je varna?';

  @override
  String get walletHomeSafetySignLabel => 'Ta naprava lahko podpisuje';

  @override
  String get walletHomeSafetyBackupLabel => 'Varnostna kopija';

  @override
  String get walletHomeLatelyHeading => 'Nazadnje';

  @override
  String get walletHomeAllActivity => 'Vsa dejavnost';

  @override
  String get walletHomeTestNetworkLabel => 'Testno omrežje';

  @override
  String get walletHomeHideBalancesAction => 'Skrij stanja';

  @override
  String get walletHomeShowBalancesAction => 'Prikaži stanja';

  @override
  String get walletHomeConnectAnotherAction => 'Poveži drugo denarnico';

  @override
  String get walletHomeLoadingLabel => 'Nalaganje denarnice…';

  @override
  String get walletHomeNoWalletDescription =>
      'Poveži ali obnovi denarnico, ko potrebuješ digitalno lastništvo, pripis ali orodja sodelovanja.';

  @override
  String get walletHomeSignedOutTitle => 'Denarnica ni povezana';

  @override
  String get walletHomeSignedOutDescription =>
      'Prijavi se za uporabo profila. Denarnico poveži ali obnovi, ko želiš stanja, digitalne izdaje ali dejanja, zaščitena z denarnico.';

  @override
  String get walletHomeAccountShellTitle =>
      'Račun je aktiven, denarnica ni povezana';

  @override
  String get walletHomeAccountShellDescription =>
      'Račun deluje tudi brez denarnice. Povežite jo le za dejanja lastništva in sodelovanja, ki zahtevajo denarnico.';

  @override
  String get walletHomeRestoreWalletAction => 'Obnovi denarnico';

  @override
  String get walletHomeCreateWalletAction => 'Ustvari denarnico';

  @override
  String get walletHomeImportWalletAction => 'Uvozi denarnico';

  @override
  String get walletHomeAlreadyConnectedToast => 'Denarnica je že povezana.';

  @override
  String get walletHomeTotalBalanceLabel => 'Skupno stanje';

  @override
  String get walletHomeDesktopSurfaceLabel => 'Namizna denarnica';

  @override
  String walletHomeAddressLabel(Object address) {
    return 'Naslov: $address';
  }

  @override
  String get walletHomeAddressCopiedToast => 'Naslov kopiran v odložišče!';

  @override
  String get walletHomeActionSend => 'Pošlji';

  @override
  String get walletHomeActionReceive => 'Prejmi';

  @override
  String get walletHomeActionSwap => 'Zamenjaj';

  @override
  String get walletHomeActionNfts => 'Digitalne izdaje';

  @override
  String get walletHomeQuickActionsTitle => 'Dejanja denarnice';

  @override
  String get walletHomeQuickActionsSubtitle =>
      'Pošlji, prejmi, zamenjaj ali odpri digitalne izdaje.';

  @override
  String get walletHomeSendAction => 'Pošlji';

  @override
  String get walletHomeReceiveAction => 'Prejmi';

  @override
  String get walletHomeSwapAction => 'Zamenjaj';

  @override
  String get walletHomeDesktopSendSubtitle => 'Prenesi žetone';

  @override
  String get walletHomeDesktopReceiveSubtitle => 'Pridobi svoj naslov';

  @override
  String get walletHomeDesktopSwapSubtitle => 'Zamenjaj žetone';

  @override
  String get walletHomeDesktopNftsSubtitle =>
      'Odpri digitalne izdaje in dela, vezana na račun';

  @override
  String get walletHomeDesktopRailSubtitle =>
      'Stanje denarnice, dejavnost in stanja sredstev ostanejo vidni med delom.';

  @override
  String get walletHomeSecureWalletAction => 'Zaščiti denarnico';

  @override
  String get availabilityNodeTitle => 'kubus Node';

  @override
  String get availabilityNodeNavTitle => 'kubus vozlišče';

  @override
  String get availabilityNodeNavSubtitle =>
      'Javni arhiv, lokalna obdelava in preverjen prispevek.';

  @override
  String get availabilityNodeSubtitle =>
      'Poganjaj del omrežja art.kubus na svoji opremi.';

  @override
  String get kubusNodeHeroTitle =>
      'Poganjaj del omrežja art.kubus na svoji opremi.';

  @override
  String get kubusNodeHeroBody =>
      'kubus Node ohranja javne kulturne zapise dostopne, streže arhivske datoteke prek omrežja in lahko prostorske zajeme obdela lokalno. Zasebne izvorne datoteke ostanejo na tvoji opremi; objavijo se le izbrane obdelane različice.';

  @override
  String get kubusNodePrivacyBody =>
      'Izvorni zajem ostane lokalen. V javno omrežje se doda le prostorski arhiv, ki ga izbereš za objavo.';

  @override
  String get kubusNodeOverview => 'Pregled';

  @override
  String get kubusNodeArchive => 'Arhiv';

  @override
  String get kubusNodeSpatial => 'Prostorsko';

  @override
  String get kubusNodeRewards => 'Prispevek';

  @override
  String get kubusNodeSecuritySetup => 'Varnost / Nastavitve';

  @override
  String get kubusNodeOnline => 'Povezano';

  @override
  String get kubusNodeOffline => 'Brez povezave';

  @override
  String get kubusNodeNotPaired => 'Lokalno vozlišče kubus Node ni povezano';

  @override
  String get kubusNodeUnavailable => 'Vozlišče ni dosegljivo';

  @override
  String get kubusNodeAvailable => 'Na voljo';

  @override
  String get kubusNodeArchiveTitle => 'Ohrani javno umetnost dostopno';

  @override
  String get kubusNodeArchiveBody =>
      'Hrani preverjene zapise javnega arhiva in drugim pomaga do njih med raziskovanjem art.kubus.';

  @override
  String get kubusNodeBytesStored => 'Shranjeno';

  @override
  String get kubusNodeRecords => 'Javni zapisi';

  @override
  String get kubusNodeRetrievalHealth => 'Uspešnost pridobivanja';

  @override
  String get kubusNodeSpatialTitle => 'Lokalno obdela prostorske arhive';

  @override
  String get kubusNodeSpatialBody =>
      'Zajem pretvori v optimiziran prostorski zapis brez nalaganja izvornega gradiva na strežnik za obdelavo.';

  @override
  String get kubusNodeWorker => 'Prostorski procesor';

  @override
  String get kubusNodeGpu => 'Zmogljivost GPU';

  @override
  String get kubusNodeRunningJobs => 'Aktivna opravila';

  @override
  String get kubusNodeLocalCaptures => 'Lokalni zajemi';

  @override
  String get kubusNodeRewardsTitle => 'Preverjen prispevek';

  @override
  String get kubusNodeRewardsBody =>
      'Zapisi prispevkov KUB8 temeljijo na preverjeni dostopnosti arhiva, času delovanja in uspešnem pridobivanju, ne zgolj na zagnani programski opremi.';

  @override
  String get kubusNodeSettledKub8 => 'Poravnani KUB8';

  @override
  String get kubusNodePendingBody =>
      'Izračunano iz preverjene dostopnosti arhiva. Poravnava še ni aktivna.';

  @override
  String get kubusNodePairTitle => 'Poveži to napravo';

  @override
  String get kubusNodePairBody =>
      'V vmesniku kubus Node odpri Naprave in skeniraj prikazano kodo. Ta naprava prejme le omejeno lokalno poverilnico.';

  @override
  String get kubusNodePairingPayload => 'Podatki za povezavo';

  @override
  String get kubusNodePairAction => 'Poveži kubus Node';

  @override
  String get kubusNodeUnpairAction => 'Pozabi povezano vozlišče';

  @override
  String get kubusNodePairedToast => 'kubus Node je povezan';

  @override
  String get kubusNodePairFailed => 'Povezava ni uspela';

  @override
  String get kubusNodeStateContributing => 'Prispeva';

  @override
  String get kubusNodeStateContributingBody =>
      'Sodelovanje v arhivu je aktivno.';

  @override
  String get kubusNodeStateJoining => 'Priključevanje omrežju';

  @override
  String get kubusNodeStateJoiningBody =>
      'kubus Node usklajuje in preverja svoj prispevek k javnemu arhivu.';

  @override
  String get kubusNodeStateDegraded => 'Povezava je prekinjena';

  @override
  String get kubusNodeStateDegradedBody =>
      'Predhodno preverjeno vozlišče je v začasnem obdobju dopuščanja. Če sodelovanje v arhivu ni pravočasno obnovljeno, se obdelava zaklene.';

  @override
  String get kubusNodeStateLocked => 'Potrebno je sodelovanje v omrežju';

  @override
  String get kubusNodeStateLockedBody =>
      'Prostorska obdelava postane na voljo, ko to vozlišče kubus Node dejavno prispeva k javnemu arhivu.';

  @override
  String get kubusNodeStateUnconfigured => 'Potrebna je nastavitev';

  @override
  String get kubusNodeStateUnconfiguredBody =>
      'Za začetek poveži to vozlišče s svojim operaterskim računom art.kubus.';

  @override
  String get kubusNodeStateOffline => 'Vozlišče ni dosegljivo';

  @override
  String get kubusNodeStateOfflineBody =>
      'Aplikacija trenutno ne more doseči tega vozlišča kubus Node. Povezava ostane shranjena in se samodejno vzpostavi znova.';

  @override
  String get kubusNodeReciprocity =>
      'kubus Node ti omogoča lokalno prostorsko obdelavo, tvoje vozlišče pa v zameno prispeva prostor in dostopnost skupnemu javnemu arhivu.';

  @override
  String get kubusNodeCheckStatusAction => 'Preveri stanje vozlišča';

  @override
  String get kubusNodeWorkerReady => 'Pripravljeno';

  @override
  String get kubusNodeWorkerReadyBody =>
      'Rekonstrukcija Gaussian splatting je na voljo.';

  @override
  String get kubusNodeWorkerNoGpu => 'Ni na voljo';

  @override
  String get kubusNodeWorkerNoGpuBody => 'Združljiv GPU NVIDIA ni bil zaznan.';

  @override
  String get kubusNodeWorkerDown => 'Prostorski procesor ni odziven';

  @override
  String get kubusNodeWorkerDownBody =>
      'GPU je zaznan, a se prostorski procesor ne odziva.';

  @override
  String get kubusNodeEntryTitle => 'kubus Node';

  @override
  String get kubusNodeEntrySubtitle =>
      'Poganjaj del omrežja art.kubus na svoji opremi.';

  @override
  String get kubusNodeEntryFeatureArchive => 'Ohranjaj javni arhiv dostopen';

  @override
  String get kubusNodeEntryFeatureSpatial =>
      'Prostorske zajeme obdelaj lokalno';

  @override
  String get kubusNodeEntryFeatureNetwork =>
      'Po potrebi uporabi zmogljivost GPU v omrežju';

  @override
  String get kubusNodeEntryFeatureContribution =>
      'Prejmi preverjene zapise prispevka KUB8';

  @override
  String get kubusNodeEntryConnectCta => 'Poveži ali nastavi kubus Node';

  @override
  String get kubusNodeEntryOpenCta => 'Odpri kubus Node';

  @override
  String get kubusNodeEntryAttention => 'Vozlišče potrebuje pozornost';

  @override
  String get kubusNodeScanTitle => 'Skeniraj kodo za povezavo';

  @override
  String get kubusNodeScanBody =>
      'V vmesniku kubus Node odpri Naprave in skeniraj prikazano kodo.';

  @override
  String get kubusNodeScanManualAction => 'Vnesi kodo ročno';

  @override
  String get kubusNodeScanPermission =>
      'Za skeniranje kode je potreben dostop do kamere.';

  @override
  String get kubusNodeScanInvalid => 'To ni koda za povezavo s kubus Node.';

  @override
  String get kubusNodeConfirmTitle => 'Se želiš povezati s tem vozliščem?';

  @override
  String get kubusNodeConfirmBody =>
      'Ta naprava bo lahko uporabljala vozlišče za prostorsko obdelavo. Povezavo lahko kadar koli prekineš na vozlišču.';

  @override
  String get kubusNodeConfirmAction => 'Poveži';

  @override
  String get kubusNodeConnectedTitle => 'Povezano';

  @override
  String kubusNodeConnectedBody(Object label) {
    return 'Ta naprava lahko zdaj uporablja $label za prostorsko obdelavo.';
  }

  @override
  String get kubusNodeFingerprintLabel => 'Prstni odtis';

  @override
  String get kubusNodeEmptyCapturesTitle => 'Prostorskih zajemov še ni';

  @override
  String get kubusNodeEmptyCapturesBody =>
      'Prostorsko dokumentiraj umetnino in ustvari njen prvi 3D arhiv.';

  @override
  String get kubusNodeEmptyContributionTitle => 'Preverjenega prispevka še ni';

  @override
  String get kubusNodeEmptyContributionBody =>
      'Prispevek se pokaže, ko omrežje preveri dostopnost arhiva ali zaključena računska opravila.';

  @override
  String get kubusNodeEmptyProvidersTitle =>
      'Trenutno ni na voljo nobenega združljivega GPU v omrežju';

  @override
  String get kubusNodeEmptyProvidersBody =>
      'Zajem ohrani lokalno ali ga obdelaj pozneje.';

  @override
  String get kubusNodeNoNodeTitle => 'Nobeno vozlišče kubus Node ni povezano';

  @override
  String get kubusNodeStoredLabel => 'Shranjeno';

  @override
  String get kubusNodeCoverageLabel => 'Pokritost';

  @override
  String get kubusNodePublicRecordsLabel => 'Javni zapisi';

  @override
  String get kubusNodeContribution => 'Prispevek';

  @override
  String get kubusNodeHowCalculated => 'Kako se izračuna prispevek';

  @override
  String get kubusNodeAdvancedDetails => 'Tehnične podrobnosti';

  @override
  String get kubusNodeTitle => 'Vozlišče';

  @override
  String kubusNodeStatusPaired(String name) {
    return '$name · seznanjeno';
  }

  @override
  String get kubusNodeAbout => 'O vozlišču';

  @override
  String get kubusNodeSettings => 'Nastavitve vozlišča';

  @override
  String get kubusNodeJobsCube => 'Opravila';

  @override
  String get kubusNodeNodesCube => 'Vozlišča';

  @override
  String get kubusNodePairCube => 'Poveži';

  @override
  String get kubusNodePairLink => 'Poveži vozlišče';

  @override
  String get kubusNodeSpatialHeading => 'Prostorska obdelava';

  @override
  String kubusNodeRunningCount(int count) {
    return 'V teku: $count';
  }

  @override
  String get kubusNodeCaptureJob => '3D zajem';

  @override
  String get kubusNodeOptimiseJob => '3D optimizacija';

  @override
  String get kubusNodePreviewJob => '3D predogled';

  @override
  String get kubusNodeChecking => 'Preverjam tvoje vozlišče …';

  @override
  String get kubusNodeTryAgain => 'Poskusi znova';

  @override
  String get kubusNodeJobQueued => 'V čakalni vrsti';

  @override
  String kubusNodeStorageUsed(String used, String total) {
    return '$used od $total';
  }

  @override
  String get kubusNodeRemoteHeading => 'Grafična kartica';

  @override
  String get kubusNodeCapturesNote =>
      'Posnetki se obdelajo na tvojem vozlišču. Zapustijo ga samo, če izbereš obdelavo v omrežju, in sicer kot šifrirana kopija za drugo vozlišče.';

  @override
  String get kubusNodePublishNote =>
      'Z objavo se v javno omrežje doda samo prostorski arhiv, ki ga izbereš.';

  @override
  String get kubusNodeSettingsFailed =>
      'Vozlišče nastavitve ni shranilo. Poskusi znova.';

  @override
  String get kubusNodeUnpairBody =>
      'Ta naprava pozabi seznanjeno vozlišče. Vozlišče in to, kar hrani, ostaneta, kot sta.';

  @override
  String kubusNodesOnAccount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Na tem računu: $count vozlišč',
      few: 'Na tem računu: $count vozlišča',
      two: 'Na tem računu: $count vozlišči',
      one: 'Na tem računu: $count vozlišče',
    );
    return '$_temp0';
  }

  @override
  String get kubusNodeAddTitle => 'Dodaj';

  @override
  String get kubusNodePairRefused =>
      'Vozlišča nismo mogli povezati. Preveri kodo in poskusi znova.';

  @override
  String get kubusNodeOfferRemoteGpu => 'Ponudi grafično kartico drugim';

  @override
  String get kubusNodeOfferRemoteGpuHint =>
      'Prostovoljno. Tvoja opravila imajo prednost.';

  @override
  String get kubusNodeJobRunning => 'V teku';

  @override
  String get kubusNodeOtherData => 'Podatki vozlišča';

  @override
  String get kubusNodeAboutCaptures => 'Tvoji posnetki';

  @override
  String get kubusNodeAboutPublishing => 'Objava';

  @override
  String get kubusNodeAboutRewards => 'Nagrade';

  @override
  String get kubusNodeAboutArchiveBody =>
      'Tvoje vozlišče ohranja preverjene javne zapise dostopne, da jih drugi lahko odprejo v art.kubus.';

  @override
  String get kubusNodeAboutCapturesBody =>
      'Obdelajo se na tvojem vozlišču. Zapustijo ga samo, če izbereš obdelavo v omrežju, in sicer kot šifrirana kopija za drugo vozlišče.';

  @override
  String get kubusNodeAboutPublishingBody =>
      'V javno omrežje se doda samo prostorski arhiv, ki ga izbereš.';

  @override
  String get kubusNodeAboutGpuBody =>
      'Ponudba drugim je prostovoljna. Tvoja opravila imajo prednost, prispevek k arhivu pa ostaja obvezen.';

  @override
  String get kubusNodeAboutRewardsBody =>
      'Preverjena opravila za druge se lahko upoštevajo v tvojem zapisu nagrad KUB8.';

  @override
  String get kubusNodeCopiedToast => 'Kopirano';

  @override
  String get spatialStagePreparing => 'Pripravljanje';

  @override
  String get spatialStageProcessingLocally => 'Lokalna obdelava';

  @override
  String get spatialStageOptimising => 'Optimiranje';

  @override
  String get spatialStageCreatingPreview => 'Ustvarjanje predogleda';

  @override
  String get spatialStageComplete => 'Končano';

  @override
  String get spatialStageEncrypting => 'Šifriranje';

  @override
  String get spatialStageSending => 'Pošiljanje na vozlišče';

  @override
  String get spatialStageWaitingForGpu => 'Čakanje na GPU';

  @override
  String get spatialStageProcessing => 'Obdelava';

  @override
  String get spatialStagePreparingArchive =>
      'Pripravljanje prostorskega arhiva';

  @override
  String get spatialStageReceiving => 'Prejemanje rezultata';

  @override
  String get spatialStageVerifying => 'Preverjanje';

  @override
  String get spatialProgressLocalBody =>
      'Obdelava poteka na tvojem vozlišču kubus Node.';

  @override
  String get spatialProgressRemoteBody => 'Obdelava poteka v omrežju kubus.';

  @override
  String get spatialProgressLeaveHint =>
      'Ta zaslon lahko zapustiš. Obdelava se nadaljuje na tvojem vozlišču kubus Node.';

  @override
  String get spatialFailedTitle => 'Obdelava je bila prekinjena';

  @override
  String get spatialFailedRemoteBody =>
      'Ponudnikovo vozlišče je postalo nedosegljivo, preden se je rekonstrukcija zaključila. Tvoj izvorni zajem je še vedno na voljo.';

  @override
  String get spatialFailedLocalBody =>
      'Obdelava se ni zaključila. Tvoj izvorni zajem je še vedno na voljo na vozlišču kubus Node.';

  @override
  String get spatialFailedTryAnother => 'Poskusi z drugim vozliščem';

  @override
  String get spatialFailedProcessLocally => 'Obdelaj lokalno';

  @override
  String get spatialFailedKeepForLater => 'Shrani za pozneje';

  @override
  String get spatialErrorParticipation => 'Potrebno je sodelovanje v omrežju';

  @override
  String get spatialErrorNoProvider =>
      'Trenutno ni na voljo nobenega združljivega GPU v omrežju.';

  @override
  String get spatialErrorExpired =>
      'Zahteva za obdelavo je potekla, preden jo je katero od vozlišč sprejelo.';

  @override
  String get spatialErrorRetrieval =>
      'Obdelovalno vozlišče ni moglo prevzeti šifriranega zajema.';

  @override
  String get spatialErrorSignIn =>
      'Za obdelavo v omrežju se prijavi v art.kubus.';

  @override
  String get spatialErrorGeneric =>
      'Pri obdelavi tega zajema je prišlo do napake.';

  @override
  String get spatialProcessLocallyAction => 'Obdelaj lokalno';

  @override
  String get spatialProcessNetworkAction => 'Uporabi GPU v omrežju';

  @override
  String get kubusNodeAdvancedOperatorSetup => 'Napredne nastavitve operaterja';

  @override
  String get kubusNodeAdvancedOperatorSetupBody =>
      'Izbirna omrežna identiteta, operatorski žeton in nastavitve okolja.';

  @override
  String get availabilityNodeWhatIsTitle => 'Kaj to naredi';

  @override
  String get availabilityNodeIntro =>
      'Ta žeton omogoča, da se vozlišče registrira, pošilja srčni utrip, ustvarja zaveze do CID-jev in bere stanje nagrad. Ne nadzira tvoje denarnice in ne porablja sredstev.';

  @override
  String get availabilityNodeDescription =>
      'Vozlišča razpoložljivosti zaupanja vrednim operaterjem omogočajo poročanje o razpoložljivosti z lastne infrastrukture.';

  @override
  String get availabilityNodeWalletLabel => 'Operatorska denarnica';

  @override
  String get availabilityNodeSecurityNote =>
      'Shrani ga kot geslo. Kadarkoli ga lahko prekličeš.';

  @override
  String get availabilityNodeCreateTitle => 'Ustvari operatorski žeton';

  @override
  String get availabilityNodeDefaultLabel => 'Domače strežniško vozlišče';

  @override
  String get availabilityNodeLabel => 'Oznaka žetona';

  @override
  String get availabilityNodeExpiry => 'Poteče';

  @override
  String availabilityNodeExpiryDaysOption(Object days) {
    return '$days dni';
  }

  @override
  String get availabilityNodeExistingTokensTitle => 'Obstoječi žetoni';

  @override
  String get availabilityNodeEmptyState => 'Še ni operatorskih žetonov.';

  @override
  String get availabilityNodeExpiresLabel => 'poteče';

  @override
  String get availabilityNodeLastUsedLabel => 'nazadnje uporabljen';

  @override
  String get availabilityNodeCreatedTitle => 'Operatorski žeton je ustvarjen';

  @override
  String get availabilityNodeCreatedBody =>
      'Žeton kopiraj zdaj. Pozneje ga ne boš mogel videti.';

  @override
  String get availabilityNodeEnvSnippetLabel => 'Delček .env';

  @override
  String get availabilityNodeCopyTokenButton => 'Kopiraj žeton';

  @override
  String get availabilityNodeCopySnippetButton => 'Kopiraj delček .env';

  @override
  String get availabilityNodeTokenCopiedToast => 'Operatorski žeton kopiran';

  @override
  String get availabilityNodeSnippetCopiedToast => 'Delček .env kopiran';

  @override
  String get availabilityNodeCreateFailedToast =>
      'Ustvarjanje operatorskega žetona ni uspelo';

  @override
  String get availabilityNodeConnectWalletToast => 'Najprej poveži denarnico';

  @override
  String get availabilityNodeSigningRequiredToast =>
      'Za ustvarjanje operatorskega žetona je potrebna seja s podpisom denarnice.';

  @override
  String get availabilityNodeRevokeTitle => 'Prekličem žeton?';

  @override
  String availabilityNodeRevokeBody(Object label) {
    return 'Prekličem \"$label\"? Ta žeton bo takoj prenehal delovati.';
  }

  @override
  String get availabilityNodeStatusTitle => 'Stanje mojega vozlišča';

  @override
  String get availabilityNodeNoNodeTitle => 'Vozlišče še ni registrirano.';

  @override
  String get availabilityNodeRunNodeCta =>
      'Zaženi vozlišče in začni prispevati k javnemu umetniškemu arhivu.';

  @override
  String get availabilityNodeUptimeTodayLabel => 'Razpoložljivost danes';

  @override
  String get availabilityNodePublicCoverageLabel =>
      'Pokritost javnega umetniškega arhiva';

  @override
  String get availabilityNodeContributionScoreLabel => 'Ocena prispevka';

  @override
  String get availabilityNodePendingKub8Label => 'Začasne nagrade KUB8';

  @override
  String get availabilityNodePublicCidsPinnedLabel =>
      'Pripeti javni arhivski zapisi';

  @override
  String get availabilityNodeRewardableCidsPinnedLabel =>
      'Pripeti prioritetni arhivski zapisi';

  @override
  String get availabilityNodeFormulaExplanation =>
      'Replikacija javnega arhiva je osnovni prispevek. Prioritetni arhivski zapisi dodajo dodatno težo. Nagrade so začasni zapisi do vzpostavitve poravnave.';

  @override
  String get availabilityNodeCopyGuiUrlButton => 'Kopiraj URL GUI vozlišča';

  @override
  String get walletHomeSecurityTitle => 'Zaščiti svojo denarnico';

  @override
  String get walletHomeSecuritySubtitle =>
      'Varnostna kopija, dostop do denarnice in stanje obnove so zbrani tukaj.';

  @override
  String get walletHomeYourTokensTitle => 'Tvoji žetoni';

  @override
  String get walletHomeYourTokensSubtitle =>
      'Stanja, trenutno povezana s to denarnico.';

  @override
  String get walletHomeNoTokensTitle => 'Žetonov še ni';

  @override
  String get walletHomeNoTokensDescription =>
      'Stanja žetonov se prikažejo, ko denarnica prejme sredstva.';

  @override
  String get walletHomeRecentTransactionsTitle => 'Nedavne transakcije';

  @override
  String get walletHomeRecentTransactionsSubtitle =>
      'Zadnja dejavnost denarnice in potrditve.';

  @override
  String get walletHomeDesktopRecentActivityTitle => 'Nedavna dejavnost';

  @override
  String get walletHomeDesktopTabAssets => 'Sredstva';

  @override
  String get walletHomeDesktopTabActivity => 'Dejavnost';

  @override
  String get walletHomeDesktopTabNfts => 'Izdaje v lasti';

  @override
  String get walletHomeDesktopTabStaking => 'Zastavljanje';

  @override
  String get walletHomeNftLoadFailedTitle =>
      'Digitalnih izdaj ni bilo mogoče naložiti';

  @override
  String get walletHomeNoCollectiblesDescription =>
      'Digitalne izdaje se prikažejo tukaj, ko so povezane s to denarnico.';

  @override
  String walletHomeCollectibleByline(Object creator) {
    return 'avtor: $creator';
  }

  @override
  String get walletHomeRewardsTitle => 'Priznanja KUB8';

  @override
  String walletHomeRewardsDescription(Object balance) {
    return '$balance KUB8 zabeleženih iz značk';
  }

  @override
  String get walletHomeStakeTitle => 'Priprava za provizije';

  @override
  String get walletHomeStakeDescription =>
      'Pripravi SOL za prihodnje transakcijske provizije, ko jih bodo zahtevala dejanja objavljanja ali digitalnih izdaj.';

  @override
  String get walletHomeStakeAction => 'Nastavi podporo';

  @override
  String get walletHomeRefreshRatesAction => 'Osveži tečaje';

  @override
  String walletHomeApproxTotalValue(Object value) {
    return 'Pribl. $value';
  }

  @override
  String walletHomeTimeAgoDays(Object count) {
    return 'pred $count d';
  }

  @override
  String walletHomeTimeAgoHours(Object count) {
    return 'pred $count h';
  }

  @override
  String walletHomeTimeAgoMinutes(Object count) {
    return 'pred $count min';
  }

  @override
  String get walletHomeTxSwapLabel => 'Zamenjano';

  @override
  String get walletHomeTxStakeLabel => 'Zastavljeno';

  @override
  String get walletHomeTxUnstakeLabel => 'Od-zastavljeno';

  @override
  String get walletHomeTxGovernanceVoteLabel => 'Glasovanje (upravljanje)';

  @override
  String get receiveTokenTitle => 'Prejmi žetone';

  @override
  String get receiveTokenSelectTokenTitle => 'Izberi žeton za prejem';

  @override
  String receiveTokenBalanceLabel(Object amount) {
    return 'Stanje: $amount';
  }

  @override
  String get receiveTokenQrError => 'Napaka QR\nUstvarjanje ni uspelo';

  @override
  String get receiveTokenQrRequiresWallet =>
      'Ustvari ali uvozi denarnico\nza ustvarjanje QR kode';

  @override
  String receiveTokenScanToSend(Object token) {
    return 'Skeniraj za pošiljanje $token';
  }

  @override
  String receiveTokenAnyoneCanSend(Object token) {
    return 'Vsak lahko pošlje $token na ta naslov';
  }

  @override
  String get receiveTokenFinishSetupToShare =>
      'Dokončaj nastavitev denarnice, da lahko deliš naslov.';

  @override
  String receiveTokenYourAddressTitle(Object token) {
    return 'Tvoj naslov za $token';
  }

  @override
  String get receiveTokenShareAddressTooltip => 'Deli naslov';

  @override
  String get receiveTokenCopyAddressTooltip => 'Kopiraj naslov';

  @override
  String get receiveTokenRequiresWalletToReceive =>
      'Za prejem žetonov ustvari ali uvozi denarnico';

  @override
  String get receiveTokenCopyAddressButton => 'Kopiraj naslov';

  @override
  String receiveTokenHowToReceiveTitle(Object token) {
    return 'Kako prejeti $token';
  }

  @override
  String get receiveTokenStep1Title => 'Deli svoj naslov';

  @override
  String receiveTokenStep1Description(Object token) {
    return 'Osebi, ki ti želi poslati $token, pošlji naslov denarnice';
  }

  @override
  String get receiveTokenStep2Title => 'Ali pokaži QR kodo';

  @override
  String get receiveTokenStep2Description =>
      'Naj s svojo denarnico skenirajo zgornjo QR kodo';

  @override
  String get receiveTokenStep3Title => 'Prejmi žetone';

  @override
  String get receiveTokenStep3Description =>
      'Žetoni se bodo prikazali v denarnici, ko bo transakcija potrjena';

  @override
  String receiveTokenWarningOnlySend(Object token) {
    return 'Na ta naslov pošiljaj samo $token in združljive žetone';
  }

  @override
  String get receiveTokenNoWalletAddressToast =>
      'Naslov denarnice še ni na voljo';

  @override
  String receiveTokenShareText(Object token, Object address, Object payload) {
    return 'Pošlji $token na $address\n$payload';
  }

  @override
  String get receiveTokenNoTokensMessage =>
      'Za prikaz žetonov poveži ali uvozi denarnico.';

  @override
  String get receiveTokenSidebarShareTitle => 'Deli podatke za prejem';

  @override
  String get receiveTokenSidebarShareSubtitle =>
      'Kopiraj naslov ali deli vsebino, pripravljeno za QR.';

  @override
  String get receiveTokenSidebarShareAction => 'Deli';

  @override
  String get receiveTokenSidebarActivityTitle => 'Nedavni prilivi';

  @override
  String get receiveTokenSidebarActivitySubtitle =>
      'Nedavne nasprotne strani lahko tukaj preveriš ali znova uporabiš.';

  @override
  String get receiveTokenSidebarNoActivityTitle => 'Še ni prilivov';

  @override
  String get receiveTokenSidebarNoActivityDescription =>
      'Prihajajoči prenosi se bodo prikazali tukaj, ko ta denarnica prejme sredstva.';

  @override
  String receiveTokenSidebarTransferSubtitle(
      Object token, Object amount, Object date) {
    return '$token • $amount • $date';
  }

  @override
  String get sendTokenTitle => 'Pošlji žeton';

  @override
  String get sendTokenScanQrTooltip => 'Skeniraj QR kodo';

  @override
  String get sendTokenQrScannerUnavailableTooltip => 'QR skener ni na voljo';

  @override
  String get sendTokenSelectTokenTitle => 'Izberi žeton';

  @override
  String get sendTokenRecipientAddressTitle => 'Naslov prejemnika';

  @override
  String get sendTokenRecipientAddressHint => 'Vnesi naslov prejemnika';

  @override
  String get sendTokenAmountTitle => 'Znesek';

  @override
  String get sendTokenAmountPlaceholder => '0.0';

  @override
  String get sendTokenMaxButton => 'MAX';

  @override
  String sendTokenAvailableLabel(Object amount, Object token) {
    return 'Na voljo: $amount $token';
  }

  @override
  String get sendTokenTransactionSummaryTitle => 'Povzetek transakcije';

  @override
  String get sendTokenSidebarRecipientsTitle => 'Nedavni prejemniki';

  @override
  String get sendTokenSidebarRecipientsSubtitle =>
      'Ponovno uporabi nedavne cilje, ne da bi zapustil ta tok.';

  @override
  String get sendTokenSidebarNoRecipientsTitle => 'Še ni nedavnih prejemnikov';

  @override
  String get sendTokenSidebarNoRecipientsDescription =>
      'Nedavni cilji za pošiljanje se bodo prikazali tukaj po prvem prenosu.';

  @override
  String sendTokenSidebarRecipientSubtitle(
      Object token, Object amount, Object date) {
    return '$token • $amount • $date';
  }

  @override
  String get sendTokenSidebarSummaryTitle => 'Kontekst pošiljanja';

  @override
  String get sendTokenSidebarSummarySubtitle =>
      'Na hitro preveri stanje, oceno provizije in cilj prenosa.';

  @override
  String get sendTokenSidebarSecuritySubtitle =>
      'Stanje dostopa do denarnice in obnove za ta prenos.';

  @override
  String get sendTokenSummaryAmountLabel => 'Znesek';

  @override
  String sendTokenSummaryFeesLabel(Object percent) {
    return 'kubus provizije (~$percent%)';
  }

  @override
  String get sendTokenSummaryEstimatedDebitLabel => 'Ocenjen odtegljaj';

  @override
  String get sendTokenSummaryUsdValueLabel => 'Vrednost v USD';

  @override
  String get sendTokenSummaryNetworkFeeLabel => 'Omrežna provizija';

  @override
  String get sendTokenNetworkFeeNote =>
      'Omrežne provizije se plačujejo v SOL. Imej nekaj SOL za provizije.';

  @override
  String get sendTokenNoTokensMessage =>
      'Poveži ali ustvari denarnico, da izbereš žetone za pošiljanje.';

  @override
  String get walletTokenMissing =>
      'Tega žetona ni v tvoji denarnici. Izberi drugega.';

  @override
  String get walletFeeIncomplete =>
      'Transakcija je oddana, vendar plačilo dela provizije ni uspelo. Ne pošiljaj je znova.';

  @override
  String get walletAmountPrecision =>
      'Vnesi znesek, ki ga je mogoče natančno izraziti s tem žetonom.';

  @override
  String get walletSubmissionUnknown =>
      'Transakcija je morda uspela. Pred ponovnim pošiljanjem preveri dejavnost v denarnici.';

  @override
  String get walletSplitBalance =>
      'Tvoje stanje je razdeljeno med več računov. Vnesi manjši znesek ali izberi MAX.';

  @override
  String get walletEarlierPaymentArrived =>
      'Prejšnja transakcija je uspela, zato zdaj ni bilo poslano nič. Če želiš enak znesek poslati še enkrat, ga vnesi znova.';

  @override
  String get walletFeeUnknown =>
      'Nakazilo je oddano. Morda je bil plačan tudi del provizije. Preveri dejavnost v denarnici in nakazila ne pošiljaj znova.';

  @override
  String sendTokenButtonLabel(Object token) {
    return 'Pošlji $token';
  }

  @override
  String get sendTokenAddressRequiredError => 'Naslov je obvezen';

  @override
  String get sendTokenAddressInvalidError => 'Vnesi veljaven Solana naslov';

  @override
  String get sendTokenAmountRequiredError => 'Znesek je obvezen';

  @override
  String get sendTokenAmountGreaterThanZeroError =>
      'Znesek mora biti večji od 0';

  @override
  String get sendTokenInsufficientBalanceError => 'Premalo sredstev';

  @override
  String get sendTokenNoBalanceToast => 'Za ta žeton ni na voljo stanja';

  @override
  String get sendTokenMaxAmountComputeFailedToast =>
      'Največjega zneska ni mogoče izračunati. Pusti nekaj sredstev za provizije.';

  @override
  String get sendTokenQrScannerUnsupportedWeb =>
      'Skeniranje QR kod ni na voljo v spletnih brskalnikih. Za to funkcijo uporabi mobilno ali namizno aplikacijo.';

  @override
  String get sendTokenQrScannerUnsupportedDesktop =>
      'Skeniranje QR kod ni na voljo na namiznih platformah. Za to funkcijo uporabi mobilno aplikacijo.';

  @override
  String get sendTokenQrScannerUnsupportedPlatform =>
      'Skeniranje QR kod na tej platformi ni podprto.';

  @override
  String get sendTokenQrUnreadableToast =>
      'Ni mogoče prebrati vsebine QR kode.';

  @override
  String get sendTokenQrInvalidAddressToast =>
      'QR koda ne vsebuje veljavnega naslova.';

  @override
  String get sendTokenQrScannedAddressLabel => 'Naslov skeniran';

  @override
  String sendTokenQrScannedTokenLabel(Object token) {
    return 'Žeton: $token';
  }

  @override
  String sendTokenQrScannedAmountLabel(Object amount) {
    return 'Znesek: $amount';
  }

  @override
  String get sendTokenQrScanErrorToast =>
      'Napaka pri skeniranju QR kode. Poskusi znova.';

  @override
  String sendTokenSendSuccessToast(Object amount, Object token) {
    return 'Uspešno poslano $amount $token';
  }

  @override
  String sendTokenSendSuccessWithSignatureToast(
      Object amount, Object token, Object signature) {
    return '$amount $token oddano. Tx: $signature';
  }

  @override
  String get sendTokenSendFailedToast =>
      'Pošiljanje žetonov ni uspelo. Poskusi znova.';

  @override
  String get sendTokenInsufficientAfterFeesToast =>
      'Premalo sredstev po protokolnih provizijah. Zmanjšaj znesek ali dopolni denarnico.';

  @override
  String get sendTokenNoKeypairToast =>
      'Ni na voljo ključnega para denarnice. Ponovno poveži ali znova uvozi denarnico.';

  @override
  String get sendTokenInvalidAddressBeforeSendToast =>
      'Pred pošiljanjem vnesi veljaven Solana naslov.';

  @override
  String get sendTokenConnectWalletBeforeSendToast =>
      'Pred pošiljanjem žetonov poveži denarnico.';

  @override
  String get qrScannerTitle => 'Skeniraj QR kodo';

  @override
  String get qrScannerWebUnavailableTitle => 'QR skener ni na voljo';

  @override
  String get qrScannerWebUnavailableDescription =>
      'Skeniranje QR kod s kamero ni podprto v spletnih brskalnikih. Namesto tega prilepi ali vnesi naslov ročno.';

  @override
  String get qrScannerGoBackButton => 'Nazaj';

  @override
  String get qrScannerPreparingCameraLabel => 'Pripravljam kamero…';

  @override
  String get qrScannerPermissionNeededTitle => 'Potrebno dovoljenje za kamero';

  @override
  String get qrScannerPermissionNeededDescription =>
      'Omogoči dostop do kamere za varno skeniranje QR kod denarnice.';

  @override
  String get qrScannerOpenSettingsButton => 'Odpri nastavitve';

  @override
  String get qrScannerGrantCameraAccessButton => 'Dovoli dostop do kamere';

  @override
  String get qrScannerCameraErrorTitle => 'Napaka kamere';

  @override
  String get qrScannerCameraErrorDescription =>
      'Kamere ni mogoče zagnati. Preveri dovoljenja in poskusi znova.';

  @override
  String get qrScannerStatusAddressCapturedTitle => 'Naslov zajet';

  @override
  String get qrScannerStatusUnsupportedQrTitle => 'Nepodprta QR koda';

  @override
  String get qrScannerStatusUnsupportedQrDescription =>
      'Ta QR koda ne vsebuje veljavnega Solana naslova.';

  @override
  String get qrScannerStatusReadyTitle => 'Pripravljeno na skeniranje';

  @override
  String get qrScannerStatusReadyDescription =>
      'Poravnaj QR kodo znotraj okvirja, da zajameš Solana naslov.';

  @override
  String get qrScannerMetaAmountLabel => 'Znesek';

  @override
  String get qrScannerMetaMintLabel => 'Izdaja';

  @override
  String get qrScannerInvalidQrToast =>
      'Prosim, skeniraj QR kodo Solana denarnice.';

  @override
  String get qrScannerTorchNotSupportedToast =>
      'Vklop bliskavice na tej napravi ni podprt.';

  @override
  String get qrScannerSwitchCameraFailedToast => 'Kamere ni mogoče zamenjati.';

  @override
  String get qrScannerTorchOnTooltip => 'Vklopi bliskavico';

  @override
  String get qrScannerTorchOffTooltip => 'Izklopi bliskavico';

  @override
  String get qrScannerSwitchCameraTooltip => 'Preklopi kamero';

  @override
  String get commentLikeTooltip => 'Všečkaj komentar';

  @override
  String get commentUnlikeTooltip => 'Odstrani všeček s komentarja';

  @override
  String get artworkNotFound => 'Umetnina ni najdena';

  @override
  String get publicEntityNotFoundMessage =>
      'Ups, tega na kubusu ni več. Je pa tu še veliko umetnosti. Pridi in jo razišči.';

  @override
  String get web3DashboardComingSoon => 'Web3 nadzorna plošča – kmalu';

  @override
  String get artDetailLoadingTitle => 'Nalaganje umetnine';

  @override
  String get artDetailTitle => 'Umetnina';

  @override
  String get artDetailLoadFailedMessage => 'Umetnine ni bilo mogoče naložiti.';

  @override
  String get artDetailArStatusReady => 'AR: pripravljeno';

  @override
  String get artDetailArStatusDraft => 'AR: osnutek';

  @override
  String get artDetailArStatusNeedsAttention => 'AR: potrebna pozornost';

  @override
  String get artDetailArStatusNotSet => 'AR: ni nastavljeno';

  @override
  String get artDetailScanArAction => 'Skeniraj AR';

  @override
  String get artDetailFinishArSetupAction => 'Dokončaj AR nastavitev';

  @override
  String artDetailNavigateToTitle(Object title) {
    return 'Navigiraj do $title';
  }

  @override
  String get artDetailNavigationInApp => 'Navigacija za pešce v aplikaciji';

  @override
  String get artDetailNavigationInDevelopment => 'V razvoju';

  @override
  String get walkingNavigationBeta => 'Beta';

  @override
  String walkingNavigationPreviewNotice(int km) {
    return 'Navodila za hojo so na voljo za cilje do $km km zračne razdalje. Poti so lahko nepopolne. Pazi na okolico.';
  }

  @override
  String get walkingNavigationWaitingForLocation => 'Iščemo tvojo lokacijo…';

  @override
  String get walkingNavigationRequestingPermission =>
      'Zahteva za dostop do lokacije…';

  @override
  String get walkingNavigationCalculating =>
      'Izračun poti za pešce v tej napravi…';

  @override
  String get walkingNavigationRerouting => 'Posodabljanje poti za pešce…';

  @override
  String get walkingNavigationArrived => 'Na cilju si';

  @override
  String get walkingNavigationRouteUnavailable =>
      'Poti za pešce ni bilo mogoče izračunati.';

  @override
  String get walkingNavigationPermissionDenied =>
      'Za začetek navigacije za pešce je potreben dostop do lokacije.';

  @override
  String get walkingNavigationPermissionDeniedPermanently =>
      'Dostop do lokacije je za art.kubus blokiran. Omogoči ga v nastavitvah aplikacije.';

  @override
  String get walkingNavigationServicesDisabled =>
      'Za začetek navigacije za pešce vklopi lokacijske storitve.';

  @override
  String get walkingNavigationLocationUnavailable =>
      'Trenutna lokacija v živo še ni na voljo.';

  @override
  String get walkingNavigationLocationTimedOut =>
      'Pridobivanje lokacije v živo je trajalo predolgo.';

  @override
  String get walkingNavigationNoRoute =>
      'Povezana pot za pešce ni bila najdena.';

  @override
  String walkingNavigationRouteTooLong(int km) {
    return 'Cilj je po zračni črti oddaljen več kot $km km. Za navodila ga odpri v drugi aplikaciji za zemljevide.';
  }

  @override
  String get walkingNavigationRouteSourceTimeout =>
      'Vir poti za pešce se ni pravočasno odzval.';

  @override
  String get walkingNavigationRouteNetworkFailure =>
      'Vira poti za pešce ni bilo mogoče doseči.';

  @override
  String get walkingNavigationRouteMalformed =>
      'Vir poti za pešce je vrnil neveljaven odgovor.';

  @override
  String get walkingNavigationOutOfCoverage =>
      'Navodila za hojo na tem območju še niso na voljo.';

  @override
  String get walkingNavigationRetry => 'Poskusi znova';

  @override
  String get walkingNavigationResume => 'Nadaljuj';

  @override
  String get walkingNavigationEnd => 'Končaj';

  @override
  String get walkingNavigationAllowLocation => 'Dovoli lokacijo';

  @override
  String get walkingNavigationOpenAppSettings => 'Odpri nastavitve aplikacije';

  @override
  String get walkingNavigationOpenLocationSettings =>
      'Odpri nastavitve lokacije';

  @override
  String get walkingNavigationOpenInMapsApp =>
      'Odpri cilj v drugi aplikaciji za zemljevide';

  @override
  String get walkingNavigationViewDestination => 'Prikaži cilj';

  @override
  String get walkingNavigationContinue => 'Nadaljuj po poti';

  @override
  String get walkingNavigationTurnLeft => 'Zavij levo';

  @override
  String get walkingNavigationTurnRight => 'Zavij desno';

  @override
  String get walkingNavigationDepart => 'Začni hoditi';

  @override
  String walkingNavigationRemaining(String distance, String minutes) {
    return '$distance · $minutes';
  }

  @override
  String get walkingNavigationRouteAttribution =>
      'Podatki poti © sodelavci OpenStreetMap, ODbL';

  @override
  String get walkingNavigationRouteAttributionHint =>
      'Odpre stran z avtorskimi pravicami OpenStreetMap v brskalniku';

  @override
  String get artDetailNavigationGoogleMaps => 'Google Zemljevidi';

  @override
  String get artDetailShowOnMap => 'Prikaži na zemljevidu';

  @override
  String get artDetailNavigationAppleMaps => 'Apple Zemljevidi';

  @override
  String get artDetailNavigationOtherMaps => 'Drugi zemljevidi';

  @override
  String get artDetailNavigationCopyCoordinates => 'Kopiraj koordinate';

  @override
  String get artDetailNavigationCouldNotCopyCoordinates =>
      'Koordinat ni bilo mogoče kopirati';

  @override
  String get artDetailNavigationCouldNotOpenGoogleMaps =>
      'Google Zemljevidov ni bilo mogoče odpreti';

  @override
  String get artDetailNavigationCouldNotOpenAppleMaps =>
      'Apple Zemljevidov ni bilo mogoče odpreti';

  @override
  String get artDetailNavigationCouldNotOpenMaps =>
      'Aplikacije zemljevidov ni bilo mogoče odpreti';

  @override
  String artDetailNavigationErrorOpeningGoogleMaps(Object error) {
    return 'Napaka pri odpiranju Google Zemljevidov: $error';
  }

  @override
  String artDetailNavigationErrorOpeningAppleMaps(Object error) {
    return 'Napaka pri odpiranju Apple Zemljevidov: $error';
  }

  @override
  String artDetailNavigationErrorOpeningMaps(Object error) {
    return 'Napaka pri odpiranju zemljevidov: $error';
  }

  @override
  String artDetailCoordinatesCopiedToast(Object coordinates) {
    return 'Koordinate so kopirane v odložišče: $coordinates';
  }

  @override
  String get artDetailNavigationErrorTitle => 'Napaka navigacije';

  @override
  String get artworkDetailLike => 'Všečkaj';

  @override
  String get artworkDetailLiked => 'Všečkano';

  @override
  String get artworkDetailHideComments => 'Skrij komentarje';

  @override
  String get artworkDetailMintNft => 'Ustvari digitalno izdajo';

  @override
  String get eventCreatorNoInstitutionAvailableMessage =>
      'Za ta dogodek ni na voljo nobene institucije.';

  @override
  String get eventCreatorInstitutionLabel => 'Lokacija dogodka na zemljevidu';

  @override
  String get eventCreatorSelectDateLabel => 'Izberi datum';

  @override
  String get eventCreatorSelectTimeLabel => 'Izberi čas';

  @override
  String get eventCreatorNotSelectedLabel => 'Ni izbrano';

  @override
  String get eventCreatorEventTypeWorkshop => 'Delavnica';

  @override
  String get eventCreatorEventTypeTalk => 'Pogovor';

  @override
  String get eventCreatorEventTypePerformance => 'Nastop';

  @override
  String get eventCreatorEventTypeConference => 'Konferenca';

  @override
  String get eventCreatorEventTypeGalleryOpening => 'Otvoritev galerije';

  @override
  String get eventCreatorEventTypeAuction => 'Dražba';

  @override
  String get eventCreatorEventTypeExhibition => 'Razstava';

  @override
  String get eventCreatorCategoryDigitalArt => 'Digitalna umetnost';

  @override
  String get eventCreatorCategoryPhotography => 'Fotografija';

  @override
  String get eventCreatorCategorySculpture => 'Skulptura';

  @override
  String get eventCreatorCategoryMixedMedia => 'Mešana tehnika';

  @override
  String get eventCreatorCategoryInstallation => 'Instalacija';

  @override
  String get eventCreatorCategoryArt => 'Umetnost';

  @override
  String get eventCreatorHelpTitle => 'Pomoč za ustvarjanje dogodka';

  @override
  String get eventCreatorHelpBody =>
      'Izpolni osnove, izberi datum in čas ter preveri povzetek pred shranjevanjem. Sodelovanje se odklene po ustvaritvi dogodka.';

  @override
  String get eventCreatorCapacityLabel => 'Kapaciteta';

  @override
  String get eventCreatorCapacityHint => 'Vnesi kapaciteto';

  @override
  String get eventCreatorCapacityRequiredError =>
      'Kapaciteta dogodka je obvezna';

  @override
  String get eventCreatorPriceLabel => 'Cena';

  @override
  String get eventCreatorPriceHint => 'Neobvezna cena vstopnice';

  @override
  String get eventCreatorPublicEventTitle => 'Javni dogodek';

  @override
  String get eventCreatorPublicEventSubtitle => 'Prikaži dogodek vsem';

  @override
  String get eventCreatorAllowRegistrationTitle => 'Dovoli prijavo';

  @override
  String get eventCreatorAllowRegistrationSubtitle =>
      'Omogoči prijavo udeležencev na dogodek';

  @override
  String get eventCreatorReviewTitle => 'Pregled';

  @override
  String get eventCreatorSavedCollaborationHint =>
      'Dogodek je shranjen. Sodelovanje lahko zdaj urejaš iz stranske vrstice.';

  @override
  String get eventCreatorReviewNotice =>
      'Pred shranjevanjem preveri vse podrobnosti.';

  @override
  String get eventCreatorBasicsTitle => 'Osnove';

  @override
  String get eventCreatorTitleHint => 'Vnesi naslov dogodka';

  @override
  String get eventCreatorTitleRequiredError => 'Naslov dogodka je obvezen';

  @override
  String get eventCreatorDescriptionHint => 'Opiši dogodek...';

  @override
  String get eventCreatorDescriptionRequiredError => 'Opis dogodka je obvezen';

  @override
  String get eventCreatorTitleLabel => 'Naslov';

  @override
  String get eventCreatorDescriptionPlaceholder => 'Opiši dogodek...';

  @override
  String get eventCreatorEventTypeLabel => 'Tip dogodka';

  @override
  String get eventCreatorCategoryLabel => 'Kategorija';

  @override
  String get eventCreatorDateTimeTitle => 'Datum in čas';

  @override
  String get eventCreatorStartDateLabel => 'Začetni datum';

  @override
  String get eventCreatorStartTimeLabel => 'Začetni čas';

  @override
  String get eventCreatorEndDateLabel => 'Končni datum';

  @override
  String get eventCreatorEndTimeLabel => 'Končni čas';

  @override
  String get eventCreatorLocationHint => 'Vnesi lokacijo dogodka';

  @override
  String get eventCreatorLocationRequiredError => 'Lokacija dogodka je obvezna';

  @override
  String get eventCreatorDetailsTitle => 'Podrobnosti';

  @override
  String get eventCreatorReviewTypeLabel => 'Tip';

  @override
  String get eventCreatorReviewCategoryLabel => 'Kategorija';

  @override
  String get eventCreatorReviewLocationLabel => 'Lokacija';

  @override
  String get eventCreatorLocationLabel => 'Lokacija';

  @override
  String get eventCreatorReviewDateLabel => 'Datum';

  @override
  String get eventCreatorReviewTimeLabel => 'Čas';

  @override
  String get eventCreatorReviewCapacityLabel => 'Kapaciteta';

  @override
  String get eventCreatorReviewPriceLabel => 'Cena';

  @override
  String get eventCreatorReviewPublicLabel => 'Javno';

  @override
  String get eventCreatorReviewRegistrationLabel => 'Prijava';

  @override
  String get eventCreatorStartDateMissing => 'Izberi začetni datum.';

  @override
  String get eventCreatorStartTimeMissing => 'Izberi začetni čas.';

  @override
  String get eventCreatorEndDateMissing => 'Izberi končni datum.';

  @override
  String get eventCreatorEndTimeMissing => 'Izberi končni čas.';

  @override
  String get eventCreatorEndOptional => 'Konec lahko ostane prazen.';

  @override
  String get eventCreatorSaveSignedOut =>
      'Tvoja prijava je potekla. Znova se prijavi in shrani.';

  @override
  String get eventCreatorSaveNotAllowed =>
      'Ta račun nima dovoljenja za shranjevanje tega dogodka.';

  @override
  String get artworkDraftPublishSignedOut =>
      'Tvoja prijava je potekla. Znova se prijavi in objavi.';

  @override
  String get artworkDraftPublishNotAllowed =>
      'Ta račun ne more objavljati umetnin. Potrebuje umetniški profil.';

  @override
  String get eventCreatorSelectStartEndDatesToast =>
      'Prosim, izberi začetni in končni datum';

  @override
  String get eventCreatorEnterCapacityToast =>
      'Prosim, vnesi kapaciteto dogodka';

  @override
  String get eventCreatorNoInstitutionAvailableToast =>
      'Nobene institucije ni na voljo';

  @override
  String get eventCreatorSelectedInstitutionNotFoundToast =>
      'Ta institucija ni več na voljo';

  @override
  String get eventCreatorEndTimeAfterStartToast =>
      'Končni čas mora biti po začetnem času';

  @override
  String get eventCreatorUnresolvedVenueTime =>
      'Izberi drug čas. Takrat se na prizorišču prestavi ura.';

  @override
  String get eventCreatorEventUpdatedTitle => 'Dogodek posodobljen';

  @override
  String get eventCreatorEventCreatedTitle => 'Dogodek ustvarjen';

  @override
  String get eventCreatorEventUpdatedBody =>
      'Tvoj dogodek je bil uspešno posodobljen.';

  @override
  String get eventCreatorEventCreatedBody =>
      'Tvoj dogodek je bil uspešno ustvarjen.';

  @override
  String get eventCreatorCreateAnotherButton => 'Ustvari še enega';

  @override
  String get eventCreatorSaveFailedToast =>
      'Shranjevanje dogodka ni uspelo. Poskusi znova.';

  @override
  String get eventCreatorShellEditTitle => 'Uredi dogodek';

  @override
  String get eventCreatorShellCreateTitle => 'Ustvari nov dogodek';

  @override
  String get eventCreatorShellDraftSubtitle =>
      'Izpolni čarovnika tukaj, nato shrani za odklep sodelovanja.';

  @override
  String get eventCreatorShellSavedSubtitle =>
      'Dogodek je shranjen. Nadaljuj z urejanjem ali odpri sodelovanje iz stranske vrstice.';

  @override
  String eventCreatorStepBadge(int step) {
    return 'Korak $step od 4';
  }

  @override
  String get eventCreatorHelpTooltip => 'Pomoč';

  @override
  String get eventCreatorReadyInstitutionLabel =>
      'Lokacija dogodka na zemljevidu';

  @override
  String eventCreatorReadyInstitutionComplete(Object institutionName) {
    return 'Za dogodek uporabimo le lokacijo izbrane institucije ($institutionName). Dogodek bo shranjen v tvojem računu.';
  }

  @override
  String get eventCreatorReadyInstitutionPending =>
      'Izberi institucijo, da določiš, kje bo dogodek na zemljevidu.';

  @override
  String get eventCreatorReadyBasicsLabel => 'Osnove zaključene';

  @override
  String get eventCreatorReadyBasicsDescription =>
      'Naslov, opis in tip dogodka so pripravljeni.';

  @override
  String get eventCreatorReadyDatesLabel => 'Datumi izbrani';

  @override
  String get eventCreatorReadyDatesComplete =>
      'Začetni in končni datum sta nastavljena.';

  @override
  String get eventCreatorReadyDatesPending =>
      'Pred shranjevanjem izberi oba datuma.';

  @override
  String get eventCreatorReadyCapacityLabel => 'Kapaciteta nastavljena';

  @override
  String get eventCreatorReadyCapacityComplete =>
      'Omejitev prijav je pripravljena.';

  @override
  String get eventCreatorReadyCapacityPending =>
      'Dodaj kapaciteto za dokončanje nastavitve.';

  @override
  String get eventCreatorStatusDraftSubtitle => 'Osnutek v pripravi';

  @override
  String get eventCreatorStatusSavedSubtitle => 'Dogodek shranjen';

  @override
  String get eventCreatorSummaryEventId => 'ID dogodka';

  @override
  String get eventCreatorSummaryNotCreatedYet => 'Še ni ustvarjen';

  @override
  String get eventCreatorSummaryEventType => 'Tip dogodka';

  @override
  String get eventCreatorSummaryRegistration => 'Prijava';

  @override
  String get eventCreatorReadinessTitle => 'Pripravljenost';

  @override
  String get eventCreatorReadinessSubtitle =>
      'Hiter pregled pred shranjevanjem.';

  @override
  String get eventCreatorQuickActionsTitle => 'Hitre akcije';

  @override
  String get eventCreatorQuickActionsSubtitle =>
      'Ohrani celoten potek dela v enem delovnem prostoru.';

  @override
  String get eventCreatorQuickActionNextStep => 'Naslednji korak';

  @override
  String get eventCreatorQuickActionCreateEvent => 'Ustvari dogodek';

  @override
  String get eventCreatorQuickActionUpdateEvent => 'Posodobi dogodek';

  @override
  String get eventCreatorQuickActionOpenEvent => 'Odpri dogodek';

  @override
  String get eventCreatorCollaborationReadySubtitle =>
      'Povabi sodelavce brez izhoda iz urejevalnika.';

  @override
  String get eventCreatorCollaborationLockedSubtitle =>
      'Za odklep sodelovanja najprej shrani.';

  @override
  String get eventCreatorCollaborationLockedMessage =>
      'Ko je dogodek shranjen, lahko tukaj povabiš sodelavce, da načrtovanje ostane v kontekstu.';

  @override
  String eventCreatorStepLabel(int step) {
    return 'Korak $step od 4';
  }

  @override
  String get activityNavigationUnableToOpenToast =>
      'Trenutno ni mogoče odpreti te dejavnosti.';

  @override
  String navigationUnableToNavigateToScreen(Object screenName) {
    return 'Ni mogoče odpreti zaslona »$screenName«.';
  }

  @override
  String get arMarkerScannerDefaultArtworkTitle => 'AR umetnina';

  @override
  String get arMarkerScannerInvalidQrFormatToast => 'Neveljavna oblika QR kode';

  @override
  String get arMarkerScannerMissingModelUrlToast =>
      'QR kodi manjka povezava do modela';

  @override
  String arMarkerScannerByArtist(Object artist) {
    return 'Avtor: $artist';
  }

  @override
  String get arMarkerScannerLaunchViewerPrompt => 'Zaženem AR pregledovalnik?';

  @override
  String get arMarkerScannerLaunchFailedInstallPrompt =>
      'AR pregledovalnika ni mogoče zagnati. Namestim Google ARCore?';

  @override
  String get arMarkerScannerProcessingFailedToast =>
      'Obdelava QR kode ni uspela. Poskusi znova.';

  @override
  String get arMarkerScannerProcessingQrLabel => 'Obdelujem QR kodo…';

  @override
  String get arMarkerScannerPointCameraLabel =>
      'Usmeri kamero v QR kodo za odkrivanje AR umetnin';

  @override
  String get arMarkerScannerLaunchingViewerLabel =>
      'Zaganjam AR pregledovalnik…';

  @override
  String get artistGalleryTitle => 'Tvoja galerija';

  @override
  String artistGalleryArtworkCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count umetnin',
      few: '$count umetnine',
      two: '2 umetnini',
      one: '1 umetnina',
    );
    return '$_temp0';
  }

  @override
  String get artistGalleryStatActiveLabel => 'Aktivno';

  @override
  String get artistGalleryStatViewsLabel => 'Ogledi';

  @override
  String get artistGalleryStatLikesLabel => 'Všečki';

  @override
  String get artistGalleryFilterAll => 'Vse';

  @override
  String get artistGalleryFilterActive => 'Aktivno';

  @override
  String get artistGalleryFilterDraft => 'Osnutki';

  @override
  String get artistGalleryFilterSold => 'Prodano';

  @override
  String get artistGallerySortByTitle => 'Razvrsti po';

  @override
  String get artistGallerySortNewest => 'Najnovejše';

  @override
  String get artistGallerySortOldest => 'Najstarejše';

  @override
  String get artistGallerySortMostViews => 'Največ ogledov';

  @override
  String get artistGallerySortMostLikes => 'Največ všečkov';

  @override
  String get artistGallerySearchTitle => 'Išči umetnine';

  @override
  String get artistGallerySearchHint => 'Vnesi naslov umetnine…';

  @override
  String get artistGalleryCreateNewTitle => 'Ustvari novo umetnino';

  @override
  String get artistGalleryCreateNewDescription =>
      'Pojdi na zavihek Ustvari, da naloži in ustvari novo umetnino.';

  @override
  String get artistGalleryGoToCreateButton => 'Pojdi na Ustvari';

  @override
  String get artistGalleryEmptyTitle => 'Še ni umetnin';

  @override
  String get artistGalleryEmptyDescription =>
      'Ustvari svojo prvo umetnino, da začneš.';

  @override
  String artistGalleryEditingToast(Object title) {
    return 'Urejanje: $title';
  }

  @override
  String artistGallerySharingToast(Object title) {
    return 'Deljenje: $title';
  }

  @override
  String artistGalleryPublishSuccessToast(Object title) {
    return '\"$title\" objavljena';
  }

  @override
  String artistGalleryUnpublishSuccessToast(Object title) {
    return '\"$title\" premaknjena v osnutek';
  }

  @override
  String artistGalleryPublishFailedToast(Object title) {
    return 'Objava \"$title\" ni uspela. Poskusi znova.';
  }

  @override
  String artistGalleryUnpublishFailedToast(Object title) {
    return 'Umaknitev objave za \"$title\" ni uspela. Poskusi znova.';
  }

  @override
  String artistGalleryDeletedToast(Object title) {
    return 'Delo »$title« je izbrisano.';
  }

  @override
  String get artistGalleryDeleteArtworkTitle => 'Izbriši umetnino';

  @override
  String get artistGalleryPromoteUnavailableToast =>
      'Promovirati je mogoče le aktivne javne umetnine.';

  @override
  String artistGalleryDeleteConfirmBody(Object title) {
    return 'Želiš izbrisati delo »$title«? Tega dejanja ne moreš razveljaviti.';
  }

  @override
  String get artistCreatorCreateArtworkButton => 'Ustvari umetnino';

  @override
  String get artistCreatorCoverSelectedToast => 'Naslovna slika izbrana';

  @override
  String get artistCreatorPickImageFailedToast =>
      'Izbira slike ni uspela. Poskusi znova.';

  @override
  String get artistCreatorModelSelectedToast => '3D model izbran';

  @override
  String get artistCreatorPickModelFailedToast =>
      'Izbira 3D modela ni uspela. Poskusi znova.';

  @override
  String get artistCreatorSelectImageToast => 'Prosim, izberi sliko';

  @override
  String get artistCreatorConnectWalletToPublishToast =>
      'Za objavo umetnine, vezane na denarnico, poveži denarnico.';

  @override
  String get artistCreatorSelectCoverImageToast =>
      'Prosim, izberi naslovno sliko.';

  @override
  String get artistCreatorUploadModelToEnableArToast =>
      'Naloži 3D model za omogočanje AR.';

  @override
  String get artistCreatorEnterLatLngOrDisableToast =>
      'Vnesi tako zemljepisno širino kot dolžino ali izklopi koordinate.';

  @override
  String get artistCreatorInvalidCoordinatesToast =>
      'Koordinate morajo biti veljavne vrednosti zemljepisne širine/dolžine.';

  @override
  String get artistCreatorCoverUrlMissingToast =>
      'Nalaganje je uspelo, vendar manjka povezava do naslovne slike.';

  @override
  String get artistCreatorSubmittedPendingToast =>
      'Umetnina je poslana. Odgovor strežnika še čaka.';

  @override
  String get artistCreatorSuccessTitle => 'Uspeh!';

  @override
  String get artistCreatorSuccessBody =>
      'Tvoja umetnina je bila uspešno ustvarjena!';

  @override
  String get artistCreatorViewGalleryButton => 'Prikaži galerijo';

  @override
  String get artistCreatorCreateFailedToast =>
      'Ustvarjanje umetnine ni uspelo. Poskusi znova.';

  @override
  String get artistCreatorHelpTitle => 'Ustvarjanje AR označevalca';

  @override
  String get artistCreatorHelpBody =>
      'Sledi 4-koraknemu postopku za ustvarjanje AR umetnine:\n\n1. Naloži: Izberi sliko umetnine\n2. Podrobnosti: Vnesi naslov, opis in ceno\n3. Nastavitve: Nastavi lokacijo in funkcije\n4. Pregled: Potrdi in objavi umetnino';

  @override
  String get artistStudioPageTitle => 'Studio';

  @override
  String get artistStudioArStatLabel => 'v AR';

  @override
  String artistStudioWorksCountLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count del',
      few: '$count dela',
      two: '$count deli',
      one: '$count delo',
    );
    return '$_temp0';
  }

  @override
  String get artistStudioAccountPortfolioInvalid =>
      'Vnesi veljaven spletni naslov, na primer primer.si.';

  @override
  String get artistPromotionRequiresWalletReason =>
      'Poveži odobreno umetniško denarnico za zahtevo promocije profila.';

  @override
  String get artistPromotionConflictWithInstitutionReason =>
      'Institucijske denarnice ne morejo same upravljati promocije umetnika. Uporabi ločeno umetniško denarnico.';

  @override
  String get artistPromotionRequiresApprovalReason =>
      'Promocija profila je na voljo samo za odobrene umetniške denarnice.';

  @override
  String get artistStudioPromoteAction => 'Promoviraj';

  @override
  String get artistStudioPromoteTooltip => 'Promoviraj umetniški profil';

  @override
  String get artistStudioPromoteArtwork => 'Promoviraj umetnino';

  @override
  String get artistStudioPromoteProfile => 'Promoviraj profil';

  @override
  String get artistStudioPromoteCollection => 'Promoviraj zbirko';

  @override
  String get artistStudioPromoteComingSoon =>
      'Orodja za promocijo bodo kmalu na voljo.';

  @override
  String get artistStudioTabGallery => 'Galerija';

  @override
  String get artistStudioTabExhibitions => 'Razstave';

  @override
  String get artistStudioTabAnalytics => 'Analitika';

  @override
  String get artistStudioUnlocksAfterDaoApprovalToast =>
      'Studio za umetnike se odklene, ko je tvoja prijava odobrena.';

  @override
  String get artistStudioLockedTitle => 'Umetniški studio je zaklenjen';

  @override
  String get artistStudioLockedDescription =>
      'Prijavi se kot umetnik in odkleni orodja za objavljanje, predstavljanje in spremljanje svojega dela.';

  @override
  String get institutionHubLockedTitle =>
      'Središče za institucije je zaklenjeno';

  @override
  String get institutionHubLockedDescription =>
      'Prevzemi svojo institucijo ali zahtevaj novo prisotnost in odkleni orodja za dogodke, razstave in analitiko programa.';

  @override
  String get artistStudioSettingsTitle => 'Nastavitve studia';

  @override
  String get artistStudioApplicationFieldPortfolioLabel =>
      'Portfelj ali spletna stran';

  @override
  String get artistStudioApplicationFieldMediumLabel =>
      'Glavni medij ali fokus';

  @override
  String get artistStudioApplicationFieldStatementLabel => 'Umetniška izjava';

  @override
  String get artistStudioApplicationValidationPortfolio =>
      'Prosim, navedi povezavo do svojega dela';

  @override
  String get artistStudioApplicationValidationMedium =>
      'Povej DAO, kaj ustvarjaš';

  @override
  String artistStudioApplicationValidationStatementMinChars(Object min) {
    return 'Deli vsaj $min znakov o svojem delu';
  }

  @override
  String get artistStudioApplicationSubmitButton => 'Oddaj prijavo';

  @override
  String get desktopArtistStudioOverviewTitle => 'Pregled studia';

  @override
  String get desktopArtistStudioQuickActionsTitle => 'Hitre akcije';

  @override
  String get desktopArtistStudioQuickActionInvitesTitle => 'Vabila';

  @override
  String get desktopArtistStudioQuickActionInvitesSubtitle =>
      'Poglej vabila k sodelovanju';

  @override
  String get desktopArtistStudioQuickActionInvitesPendingSubtitle =>
      'Čakajo te vabila k sodelovanju';

  @override
  String get desktopArtistStudioQuickActionCollaborationInvitesTitle =>
      'Vabila k sodelovanju';

  @override
  String get desktopArtistStudioQuickActionExhibitionsTitle => 'Moje razstave';

  @override
  String get desktopArtistStudioQuickActionExhibitionsSubtitle =>
      'Poglej razstave, pri katerih sodeluješ';

  @override
  String get desktopArtistStudioQuickActionCreateArtworkTitle =>
      'Ustvari umetnino';

  @override
  String get desktopArtistStudioQuickActionCreateArtworkSubtitle =>
      'Naloži in izdaj novo umetnino';

  @override
  String get desktopArtistStudioQuickActionMyGalleryTitle => 'Moja galerija';

  @override
  String get desktopArtistStudioQuickActionMyGallerySubtitle =>
      'Prikaži vse umetnine';

  @override
  String get desktopArtistStudioQuickActionAnalyticsTitle => 'Analitika';

  @override
  String get desktopArtistStudioQuickActionAnalyticsSubtitle =>
      'Oglej si statistiko uspešnosti';

  @override
  String get desktopArtistStudioStatisticsTitle => 'Statistika studia';

  @override
  String get desktopArtistStudioRecentActivityTitle => 'Nedavna dejavnost';

  @override
  String get desktopArtistStudioNoRecentActivityLabel =>
      'Ni nedavne dejavnosti';

  @override
  String get desktopArtistStudioPromoteProfileTitle => 'Promoviraj profil';

  @override
  String get desktopArtistStudioPromoteProfileSubtitle =>
      'Povečaj vidnost profila s prednostno umestitvijo';

  @override
  String get desktopArtistStudioCreatorWorkspaceSubtitle =>
      'Odpri namenski ustvarjalni delovni prostor in ostani v toku dela.';

  @override
  String get desktopArtistStudioMyProfile => 'moj profil';

  @override
  String get desktopArtistStudioVerificationNotAppliedTitle => 'Ni prijave';

  @override
  String get desktopArtistStudioVerificationNotAppliedDescription =>
      'Prijavi se za preverjanje umetnika';

  @override
  String get desktopArtistStudioVerificationLoadingTitle => 'Nalagam…';

  @override
  String get desktopArtistStudioVerificationLoadingDescription =>
      'Preverjam stanje preverjanja';

  @override
  String get desktopArtistStudioVerificationApprovedTitle =>
      'Preverjen umetnik';

  @override
  String get desktopArtistStudioVerificationApprovedDescription =>
      'Tvoj studio je preverjen';

  @override
  String get desktopArtistStudioVerificationPendingTitle => 'Pregled v teku';

  @override
  String get desktopArtistStudioVerificationPendingDescription =>
      'Prijava je v pregledu';

  @override
  String get desktopArtistStudioVerificationRejectedTitle =>
      'Prijava zavrnjena';

  @override
  String get desktopArtistStudioVerificationRejectedDescription =>
      'Ponovno oddaj z izboljšavami';

  @override
  String get desktopArtistStudioApplyForVerificationButton =>
      'Prijavi za preverjanje';

  @override
  String get desktopArtistStudioStatArtworks => 'Umetnine';

  @override
  String get desktopArtistStudioStatViews => 'Ogledi';

  @override
  String get desktopArtistStudioStatLikes => 'Všečki';

  @override
  String get desktopArtistStudioStatSales => 'Prodaje';

  @override
  String get desktopInstitutionPromotionWalletRequiredReason =>
      'Za ustvarjanje promocij poveži denarnico.';

  @override
  String get desktopInstitutionPromotionRequiresApprovalReason =>
      'Pred ustvarjanjem promocij je potrebna odobritev institucije.';

  @override
  String get desktopInstitutionPromoteProfileTitle => 'Promoviraj institucijo';

  @override
  String get desktopInstitutionPromoteProfileSubtitle =>
      'Povečaj vidnost institucije s prednostno umestitvijo';

  @override
  String get desktopInstitutionCreatorWorkspaceSubtitle =>
      'Zaženi ustvarjalne delovne prostore institucije kot namenske namizne tokove.';

  @override
  String get desktopInstitutionCreateEventTitle => 'Ustvari dogodek';

  @override
  String get desktopInstitutionCreateEventSubtitle =>
      'Shrani osnutek ali objavi dogodek';

  @override
  String get desktopInstitutionCreateExhibitionSubtitle =>
      'Ustvari kurirano razstavno izkušnjo';

  @override
  String get desktopInstitutionManageEventsTitle => 'Upravljaj dogodke';

  @override
  String get desktopInstitutionManageEventsSubtitle =>
      'Uredi prihajajoče dogodke in podrobnosti udeležbe';

  @override
  String get desktopInstitutionMyExhibitionsTitle => 'Moje razstave';

  @override
  String get desktopInstitutionMyExhibitionsSubtitle =>
      'Preglej in posodobi razstave institucije';

  @override
  String get desktopInstitutionStatsTitle => 'Statistika institucije';

  @override
  String get desktopInstitutionVerificationNotAppliedTitle => 'Ni prijave';

  @override
  String get desktopInstitutionVerificationNotAppliedDescription =>
      'Prijavi se za preverjanje institucije';

  @override
  String get desktopInstitutionVerificationApprovedDescription =>
      'Tvoja institucija je preverjena';

  @override
  String get desktopInstitutionVerificationPendingDescription =>
      'Prijava je v pregledu';

  @override
  String get desktopInstitutionVerificationApplyHint =>
      'Preverjanje odklene orodja za objavljanje in promocije institucije.';

  @override
  String get desktopInstitutionStatVisitors => 'Obiskovalci';

  @override
  String get desktopInstitutionStatRevenue => 'Prihodki';

  @override
  String get desktopInstitutionNoUpcomingEventsLabel =>
      'Ni prihajajočih dogodkov';

  @override
  String get commonRemove => 'Odstrani';

  @override
  String get commonNow => 'Zdaj';

  @override
  String get commonNotAvailableShort => '–';

  @override
  String get eventManagerWord => 'Upravljaj';

  @override
  String get eventManagerTitle => 'Upravljanje dogodkov';

  @override
  String eventManagerCountEvents(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n dogodkov',
      few: '$n dogodki',
      two: '$n dogodka',
      one: '$n dogodek',
    );
    return '$_temp0';
  }

  @override
  String get eventManagerCountEventsLabel => 'Dogodki';

  @override
  String get eventManagerCountOnNow => 'V teku';

  @override
  String get eventManagerStartingSoon => 'Kmalu se začne';

  @override
  String get eventManagerDraft => 'Osnutek';

  @override
  String get eventManagerNoDate => 'Brez datuma';

  @override
  String get eventManagerNothingFound => 'Ni zadetkov.';

  @override
  String eventManagerMoreActions(Object actions) {
    return 'Več: $actions';
  }

  @override
  String get eventManagerEmptyTitle => 'Za zdaj ni dogodkov.';

  @override
  String get eventManagerEmptyDescription => 'Nimaš še nobenega dogodka.';

  @override
  String get eventManagerFilterAll => 'Vsi';

  @override
  String get eventManagerFilterUpcoming => 'Prihodnji';

  @override
  String get eventManagerFilterActive => 'Zdaj';

  @override
  String get eventManagerFilterCompleted => 'Končani';

  @override
  String get eventManagerOptionsSubtitle => 'Izberi dejanje za ta dogodek';

  @override
  String eventManagerStartsSoonAlert(Object title, String time) {
    return '„$title“ se začne čez $time';
  }

  @override
  String get eventManagerSearchHint =>
      'Vnesi ime dogodka ali ključno besedo...';

  @override
  String get eventManagerDeleteTitle => 'Izbriši dogodek';

  @override
  String eventManagerDeleteBody(Object title) {
    return 'Izbrišeš \"$title\"? Tega ne moreš razveljaviti.';
  }

  @override
  String eventManagerDeletedToast(Object title) {
    return 'Dogodek \"$title\" je izbrisan';
  }

  @override
  String get collabRoleLabel => 'Vloga';

  @override
  String get collabRoleViewer => 'Opazovalec';

  @override
  String get collabRoleCurator => 'Kustos';

  @override
  String get collabRoleEditor => 'Urednik';

  @override
  String get collabRolePublisher => 'Objavljalec';

  @override
  String get collabRoleAdmin => 'Administrator';

  @override
  String get exhibitionListDisabledTitle => 'Razstave niso omogočene';

  @override
  String get exhibitionListDisabledSubtitle =>
      'Ta funkcionalnost je trenutno onemogočena.';

  @override
  String get exhibitionListTitle => 'Razstave';

  @override
  String exhibitionListMoreActions(String actions) {
    return 'Več: $actions.';
  }

  @override
  String exhibitionListCounts(int mine, int others) {
    return 'Moje: $mine · Z drugimi: $others';
  }

  @override
  String get exhibitionListOnNow => 'na ogled';

  @override
  String exhibitionListEnded(String date) {
    return 'Zaključek: $date';
  }

  @override
  String get exhibitionListMyExhibitionsTab => 'Moje';

  @override
  String get exhibitionListCollaboratingTab => 'Z drugimi';

  @override
  String get exhibitionListCreateTitle => 'Ustvari razstavo';

  @override
  String get exhibitionListCreateSubtitle =>
      'Kuriraj umetnine in povabi sodelavce';

  @override
  String get exhibitionListCreateNewButton => 'Novo';

  @override
  String get exhibitionListEmptyMineTitle => 'Še ni razstav';

  @override
  String get exhibitionListEmptyMineDescriptionCanCreate =>
      'Ustvari svojo prvo razstavo in povabi sodelavce.';

  @override
  String get exhibitionListEmptyMineDescriptionReadonly =>
      'Tvoje gostujoče razstave se bodo prikazale tukaj.';

  @override
  String get exhibitionListRoleHost => 'Gostitelj';

  @override
  String get exhibitionListEmptyCollaboratingTitle => 'Še ni sodelovanj';

  @override
  String get exhibitionListEmptyCollaboratingDescription =>
      'Ko te nekdo povabi k sodelovanju pri razstavi, se bo prikazala tukaj.';

  @override
  String get exhibitionListRoleCollaborator => 'Sodelavec';

  @override
  String get collabPanelNoInvitePermission =>
      'Nimaš dovoljenja za vabljenje sodelavcev.';

  @override
  String get collabPanelEnterUsernameOrEmail =>
      'Vnesi uporabniško ime ali e-poštni naslov.';

  @override
  String get collabPanelUseUsernameOrEmail =>
      'Za povabilo uporabi uporabniško ime ali e-pošto.';

  @override
  String get collabPanelInviteSent => 'Povabilo je poslano.';

  @override
  String get collabPanelInviteFailed =>
      'Pošiljanje povabila ni uspelo. Poskusi znova.';

  @override
  String get collabPanelRoleUpdated => 'Vloga je posodobljena.';

  @override
  String get collabPanelRoleUpdateFailed => 'Posodobitev vloge ni uspela.';

  @override
  String get collabPanelRemoveConfirmTitle => 'Odstranim sodelavca?';

  @override
  String collabPanelRemoveConfirmBody(Object name) {
    return 'Oseba $name bo izgubila dostop.';
  }

  @override
  String get collabPanelGenericUser => 'tej osebi';

  @override
  String get collabPanelRemoved => 'Odstranjeno.';

  @override
  String get collabPanelRemoveFailed => 'Odstranitev sodelavca ni uspela.';

  @override
  String get collabPanelLoadFailed => 'Nalaganje sodelavcev ni uspelo.';

  @override
  String get collabPanelNoCollaborators => 'Sodelavcev še ni.';

  @override
  String get collabPanelInviteTitle => 'Povabi osebo';

  @override
  String get collabPanelUsernameOrEmailHint => 'Uporabniško ime ali e-pošta';

  @override
  String get collabPanelInviteHint =>
      'Povabi sodelavce z uporabniškim imenom ali e-pošto.';

  @override
  String marketplaceNetworkLabel(Object network) {
    return 'Omrežje: $network';
  }

  @override
  String marketplaceWalletLabel(Object wallet) {
    return 'Denarnica: $wallet';
  }

  @override
  String get marketplaceConnectWalletTitle => 'Povezava denarnice';

  @override
  String get marketplaceConnectWalletDescription =>
      'Denarnico Solana poveži, če želiš videti digitalne izdaje, vezane na račun.';

  @override
  String get marketplaceSettingsShowArOnlyTitle => 'Prikaži samo AR zbirke';

  @override
  String get marketplaceSettingsShowArOnlyDescription =>
      'Filtriraj zbirke, ki zahtevajo AR interakcijo.';

  @override
  String get marketplaceFeaturedTab => 'Izpostavljeno';

  @override
  String get marketplaceTrendingTab => 'V trendu';

  @override
  String get marketplaceMyListingsTab => 'Moje objave';

  @override
  String get marketplaceFeaturedCollectionsTitle => 'Izpostavljene zbirke';

  @override
  String get marketplaceFeaturedCollectionsSubtitle =>
      'Kurirane izdaje in AR serije iz skupnosti.';

  @override
  String get marketplaceNoMintedNftsTitle => 'Digitalnih izdaj še ni';

  @override
  String get marketplaceNoMintedNftsDescription =>
      'Digitalne izdaje se prikažejo, ko umetnina dobi digitalno izdajo.';

  @override
  String get marketplaceTrendingThisWeekTitle => 'V trendu ta teden';

  @override
  String get marketplaceTrendingThisWeekSubtitle =>
      'Objave z največ dejavnosti ta teden.';

  @override
  String get marketplaceNoTrendingNftsTitle =>
      'Aktivnih digitalnih izdaj še ni';

  @override
  String get marketplaceNoTrendingNftsDescription =>
      'Preveri pozneje, ko bo dejavnost digitalnih izdaj večja.';

  @override
  String get marketplaceMyCollectionTitle => 'Moje digitalne izdaje';

  @override
  String marketplaceMyCollectionCount(Object count) {
    return '$count digitalnih izdaj';
  }

  @override
  String get marketplaceListedForSaleTitle => 'Objavljeno za prodajo';

  @override
  String get marketplaceListNftForSaleTitle => 'Objavi digitalno izdajo';

  @override
  String get marketplacePriceKub8Label => 'Cena (KUB8)';

  @override
  String get marketplaceDetailCollectionLabel => 'Zbirka';

  @override
  String get marketplaceDetailArtworkLabel => 'Umetnina';

  @override
  String get marketplaceTokenIdLabel => 'ID žetona';

  @override
  String get marketplaceMintedLabel => 'Izdano kot digitalna izdaja';

  @override
  String get marketplaceTotalSupplyLabel => 'Skupna zaloga';

  @override
  String get marketplaceRarityLabel => 'Redkost';

  @override
  String get marketplaceOwnedNftStatus => 'Digitalna izdaja v lasti';

  @override
  String get marketplaceOwnedNftListedStatus =>
      'Digitalna izdaja v lasti, objavljena';

  @override
  String get marketplaceEmptyCollectionTitle => 'Digitalnih izdaj še ni';

  @override
  String get marketplaceEmptyCollectionDescription =>
      'Ustvari digitalne izdaje iz umetnin in jih hrani tukaj.';

  @override
  String get marketplaceExploreArArtButton => 'Razišči AR umetnost';

  @override
  String get marketplaceListForSaleButton => 'Objavi za prodajo';

  @override
  String get marketplaceListForSaleSuccessToast =>
      'Digitalna izdaja je objavljena.';

  @override
  String get marketplaceListForSaleFailedToast =>
      'Digitalne izdaje trenutno ni mogoče objaviti.';

  @override
  String get marketplaceRemoveFromSaleTitle => 'Odstrani iz prodaje';

  @override
  String get marketplaceRemoveFromSaleConfirmBody =>
      'Odstrani to digitalno izdajo iz objav?';

  @override
  String get marketplaceRemoveFromSaleSuccessToast =>
      'Digitalna izdaja je odstranjena iz objave.';

  @override
  String get marketplaceMintConnectWalletTitle =>
      'Denarnica je potrebna za digitalne izdaje';

  @override
  String get marketplaceMintConnectWalletDescription =>
      'Denarnico poveži, če želiš ustvariti digitalne izdaje iz umetnin.';

  @override
  String get marketplaceMintSuccessTitle => 'Ustvarjanje je uspelo';

  @override
  String get marketplaceMintSuccessDescription =>
      'Tvoja digitalna izdaja je pripravljena. Ogledaš si jo lahko v denarnici.';

  @override
  String get marketplaceViewInWalletButton => 'Ogled v denarnici';

  @override
  String get marketplaceMintFailedTitle => 'Ustvarjanje ni uspelo';

  @override
  String get marketplaceMintFailedDescription =>
      'Digitalne izdaje trenutno ni mogoče ustvariti. Poskusi znova.';

  @override
  String get marketplaceArBadgeLabel => 'AR';

  @override
  String get marketplaceListedForLabel => 'Objavljeno za';

  @override
  String get marketplaceOwnedLabel => 'V lasti';

  @override
  String get marketplacePropertiesTitle => 'Lastnosti';

  @override
  String get marketplaceSoldOutBadgeLabel => 'RAZPRODANO';

  @override
  String get marketplaceCardActionListed => 'Objavljeno';

  @override
  String get marketplaceCardActionMint => 'Kuj';

  @override
  String get marketplaceCardActionView => 'Poglej';

  @override
  String get marketplaceNftArtworkStatus => 'Umetnina digitalne izdaje';

  @override
  String get marketplaceNftArtworkStatusArEnabled =>
      'Umetnina digitalne izdaje - AR omogočen';

  @override
  String get marketplaceMintUnavailableLabel => 'Izdaja ni na voljo';

  @override
  String get marketplaceSoldOutLabel => 'Razprodano';

  @override
  String get marketplacePrimarySoldOutLabel => 'Primarna prodaja razprodana';

  @override
  String get marketplaceMintNftButtonLabel => 'Ustvari digitalno izdajo';

  @override
  String get marketplaceArRequiredTitle => 'AR je obvezen';

  @override
  String get marketplaceArRequiredDescription =>
      'Ta digitalna izdaja zahteva interakcijo z lokacijo umetnine. Obišči umetnino in uporabi AR-skener, če ga je ustvarjalec omogočil.';

  @override
  String get marketplaceGoToArButton => 'Pojdi na AR';

  @override
  String get marketplaceMintDialogTitle => 'Ustvari digitalno izdajo';

  @override
  String marketplaceMintConfirmCollectionDescription(Object collection) {
    return 'Nastala bo digitalna izdaja iz zbirke \"$collection\".';
  }

  @override
  String get marketplaceMintPriceLabel => 'Cena izdaje:';

  @override
  String get marketplaceConfirmMintButton => 'Potrdi izdajo';

  @override
  String marketplaceTokenNumberLabel(String tokenId) {
    return 'Žeton #$tokenId';
  }

  @override
  String get marketplaceHelpTooltip => 'Pomoč za tržnico';

  @override
  String get marketplaceSettingsTooltip => 'Nastavitve tržnice';

  @override
  String marketplaceOpenSeriesDetailsSemantic(Object title) {
    return 'Odpri podrobnosti za $title';
  }

  @override
  String marketplaceOpenCollectibleDetailsSemantic(
      Object title, Object tokenId) {
    return 'Odpri podrobnosti za $title, žeton $tokenId';
  }

  @override
  String get marketplaceShareTooltip => 'Deli zbirko';

  @override
  String get marketplaceListForSaleTooltip => 'Objavi za prodajo';

  @override
  String get marketplaceRemoveFromSaleTooltip => 'Odstrani iz prodaje';

  @override
  String get marketplaceRemoveFromSaleFailedToast =>
      'Digitalne izdaje trenutno ni mogoče odstraniti iz objave.';

  @override
  String get marketplaceValueNotListedLabel => 'Ni objavljeno';

  @override
  String get marketplaceValueLastSaleLabel => 'Zadnja prodaja';

  @override
  String get marketplaceValueMintPriceLabel => 'Cena izdaje';

  @override
  String get marketplaceOwnedCollectionTitle => 'Zbirka v lasti';

  @override
  String get marketplaceOwnedCollectionSubtitle =>
      'Digitalne izdaje, trenutno v tej denarnici.';

  @override
  String get marketplaceListedForSaleSubtitle =>
      'Digitalne izdaje, trenutno vidne na tržnici.';

  @override
  String get marketplaceArOnlyFilterActiveLabel => 'Samo AR';

  @override
  String get marketplaceArOnlyFilterInactiveLabel => 'Vse izdaje';

  @override
  String marketplaceListingDialogDescription(Object title) {
    return 'Nastavi prodajno ceno v KUB8 za $title.';
  }

  @override
  String get marketplacePriceRequiredError => 'Vnesi ceno.';

  @override
  String get marketplacePriceInvalidError => 'Vnesi ceno, večjo od 0.';

  @override
  String get marketplacePropertyMintTimestampLabel => 'Izdano ob';

  @override
  String get marketplacePropertyMintedByLabel => 'Kdo je izdal';

  @override
  String get marketplaceNftCollectibleLabel => 'Digitalna izdaja';

  @override
  String get collectibleRarityCommon => 'Običajno';

  @override
  String get collectibleRarityUncommon => 'Neobičajno';

  @override
  String get collectibleRarityRare => 'Redko';

  @override
  String get collectibleRarityEpic => 'Epsko';

  @override
  String get collectibleRarityLegendary => 'Legendarno';

  @override
  String get collectibleRarityMythic => 'Mitsko';

  @override
  String get collectibleStatusMinted => 'Izdano kot digitalna izdaja';

  @override
  String get collectibleStatusListed => 'Objavljeno';

  @override
  String get collectibleStatusSold => 'Prodano';

  @override
  String get collectibleStatusTransferred => 'Preneseno';

  @override
  String get collectibleStatusBurned => 'Zažgano';

  @override
  String get communityPostingFeatureLabel => 'Objavljanje';

  @override
  String get daoProposalCategoryLabel => 'Kategorija';

  @override
  String get daoCategoryPlatformUpdate => 'Posodobitev platforme';

  @override
  String get daoCategoryNewFeature => 'Nova funkcija';

  @override
  String get daoCategoryPolicyChange => 'Sprememba pravil';

  @override
  String get daoCategoryTreasuryAllocation =>
      'Dodelitev sredstev iz zakladnice';

  @override
  String get daoCategoryCommunityInitiative => 'Pobuda skupnosti';

  @override
  String get daoCategoryTechnicalImprovement => 'Tehnična izboljšava';

  @override
  String get daoProposalTypePlatformUpdate => 'Posodobitev platforme';

  @override
  String get daoProposalTypeRewards => 'Nagrade';

  @override
  String get daoProposalTypeFeatureRequest => 'Zahteva za funkcijo';

  @override
  String get daoProposalTypeGovernance => 'Upravljanje';

  @override
  String get daoProposalTypeCommunity => 'Skupnost';

  @override
  String get daoProposalRequirementsTitle => 'Zahteve za predlog';

  @override
  String get daoProposalRequirementWalletConnected =>
      'Za oddajo je potrebna povezava denarnice';

  @override
  String get daoProposalRequirementClearlyDefined =>
      'Predlog mora biti jasno opredeljen';

  @override
  String get daoProposalRequirementVotingPeriod =>
      'Obdobje glasovanja: 3–14 dni';

  @override
  String get daoProposalRequirementQuorumTargets =>
      'Cilji kvoruma so določeni v nastavitvah DAO';

  @override
  String get daoProposalFillRequiredFieldsToast =>
      'Prosim, izpolni vsa obvezna polja';

  @override
  String get daoProposalWalletRequiredToast =>
      'Za oddajo predlogov poveži denarnico.';

  @override
  String get daoProposalSubmittedToast => 'Predlog je oddan v DAO';

  @override
  String get daoProposalSubmitFailedToast =>
      'Predloga trenutno ni mogoče oddati.';

  @override
  String get daoQuorumReached => 'Kvorum dosežen';

  @override
  String get daoQuorumPending => 'Kvorum ni dosežen';

  @override
  String get daoVoteWalletRequiredToast => 'Pred glasovanjem poveži denarnico.';

  @override
  String get daoVoteSubmittedYesToast => 'Glas ZA oddan';

  @override
  String get daoVoteSubmittedNoToast => 'Glas PROTI oddan';

  @override
  String get daoVoteSubmitFailedToast => 'Glasu trenutno ni mogoče oddati.';

  @override
  String get daoVoteYesButton => 'Glasuj ZA';

  @override
  String get daoVoteNoButton => 'Glasuj PROTI';

  @override
  String daoProposalVotesYesLabel(Object count) {
    return 'Za: $count';
  }

  @override
  String daoProposalVotesNoLabel(Object count) {
    return 'Proti: $count';
  }

  @override
  String daoProposalVotesAbstainLabel(Object count) {
    return 'Vzdržan: $count';
  }

  @override
  String get daoVotingHistoryUnknownProposal => 'Neznan predlog';

  @override
  String get daoVoteChoiceYes => 'Za';

  @override
  String get daoVoteChoiceNo => 'Proti';

  @override
  String get daoVoteChoiceAbstain => 'Vzdržan';

  @override
  String get daoVotingResultPassing => 'Sprejet';

  @override
  String get daoVotingResultNotPassing => 'Ni sprejet';

  @override
  String daoVotingHistoryYourPowerLabel(Object power) {
    return 'Tvoja moč: $power';
  }

  @override
  String get daoVotingHistoryEmptyTitle =>
      'Zaenkrat še ni zgodovine glasovanja';

  @override
  String get daoVotingHistoryEmptyDescription =>
      'Oddaj svoj prvi glas pri aktivnem predlogu';

  @override
  String get daoActiveProposalsEmptyTitle => 'Ni aktivnih predlogov';

  @override
  String get daoActiveProposalsEmptyDescription =>
      'Oddaj predlog ali pregled, da se upravljanje premakne naprej.';

  @override
  String get daoTreasuryTitle => 'Zakladnica DAO';

  @override
  String get daoTreasurySubtitle => 'Sredstva skupnosti za razvoj platforme';

  @override
  String get daoTreasuryInflowLabel => 'Priliv';

  @override
  String get daoTreasuryOutflowLabel => 'Odliv';

  @override
  String get daoTreasuryProposalsLabel => 'Predlogi';

  @override
  String get daoRecentTransactionsTitle => 'Nedavne transakcije';

  @override
  String get daoRecentTransactionsEmptyTitle => 'Ni nedavnih transakcij';

  @override
  String get daoRecentTransactionsEmptyDescription => '';

  @override
  String commonTimeAgoDays(Object count) {
    return 'pred $count d';
  }

  @override
  String commonTimeAgoHours(Object count) {
    return 'pred $count h';
  }

  @override
  String commonTimeAgoMinutes(Object count) {
    return 'pred $count min';
  }

  @override
  String get daoTreasuryProposalsEmptyTitle =>
      'Zaenkrat še ni predlogov zakladnice';

  @override
  String get daoTreasuryProposalsEmptyDescription =>
      'Ustvari predlog zakladnice za podporo pobudam skupnosti.';

  @override
  String get daoTreasuryProposalsTitle => 'Predlogi zakladnice';

  @override
  String get daoCreateProposalButton => 'Ustvari predlog';

  @override
  String get daoVoteDelegationTitle => 'Delegiranje glasovanja';

  @override
  String get daoVoteDelegationSubtitle =>
      'Delegiraj svojo glasovalno moč zaupanja vrednim članom skupnosti';

  @override
  String get daoTopDelegatesTitle => 'Najboljši delegati';

  @override
  String get daoTopDelegatesEmptyTitle => 'Zaenkrat ni delegatov';

  @override
  String get daoTopDelegatesEmptyDescription =>
      'Zaenkrat ni registriranih delegatov.';

  @override
  String get daoDelegateActiveLabel => 'Aktiven';

  @override
  String get daoTapToDelegateHint => 'Tapni za delegiranje';

  @override
  String get daoDelegationActionsTitle => 'Dejanja delegiranja';

  @override
  String get daoDelegationActionsSubtitle =>
      'Izberi, kako želiš uporabiti svojo glasovalno moč';

  @override
  String get daoDelegateToTrustedMembersButton =>
      'Delegiraj zaupanja vrednim članom';

  @override
  String get daoSelfDelegateButton => 'Samodelegiraj';

  @override
  String get daoRevokeButton => 'Prekliči';

  @override
  String get daoDelegateVotingPowerDialogTitle => 'Delegiraj glasovalno moč';

  @override
  String daoDelegateVotingPowerDialogBody(
      Object votingPower, Object delegateName) {
    return 'Ali res želiš delegirati svojo glasovalno moč $votingPower delegatu $delegateName?';
  }

  @override
  String get daoDelegationBenefitsTitle => 'Prednosti delegiranja';

  @override
  String get daoDelegationBenefitsBody =>
      '• Delegat bo glasoval v tvojem imenu\n• Delegiranje lahko kadarkoli prekličeš\n• Tvoja glasovalna moč ostane tvoja';

  @override
  String get daoConfirmDelegationButton => 'Potrdi delegiranje';

  @override
  String daoDelegationSuccessToast(Object delegateName) {
    return 'Glasovalna moč je uspešno delegirana delegatu $delegateName';
  }

  @override
  String get daoDelegationFailedToast =>
      'Delegacije ni bilo mogoče shraniti. Poskusi znova.';

  @override
  String get daoViewDelegationDetailsAction => 'Ogled podrobnosti';

  @override
  String get daoDelegationActiveTitle => 'Delegiranje je aktivno';

  @override
  String get daoDelegationDetailDelegateLabel => 'Delegat';

  @override
  String get daoDelegationDetailVotingPowerLabel => 'Glasovalna moč';

  @override
  String get daoDelegationDetailStatusLabel => 'Status';

  @override
  String get daoDelegationDetailStartedLabel => 'Začetek';

  @override
  String get daoDelegationStatusActive => 'Aktivno';

  @override
  String get daoDelegationStartedJustNow => 'Pravkar';

  @override
  String get daoRevokeDelegationButton => 'Prekliči delegiranje';

  @override
  String get daoDelegationRevokedToast => 'Delegiranje je uspešno preklicano';

  @override
  String get daoSelfDelegationEnabledToast => 'Samodelegiranje omogočeno';

  @override
  String get commonPost => 'Objava';

  @override
  String get commonComments => 'Komentarji';

  @override
  String get postDetailRepliesTitle => 'Odgovori';

  @override
  String get commonLikes => 'Všečki';

  @override
  String get commonReply => 'Odgovori';

  @override
  String get commonSend => 'Pošlji';

  @override
  String get commonYou => 'Ti';

  @override
  String get profilePublicViewLabel => 'Javni profil';

  @override
  String get profilePublicViewNotice => 'Tako te vidijo drugi.';

  @override
  String get profileExitPublicViewLabel => 'Zapri predogled';

  @override
  String get profileAddCoverLabel => 'Dodaj naslovno sliko';

  @override
  String get profileFiguresLabel => 'Številke';

  @override
  String profileCollectionKindLine(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count del',
      few: '$count dela',
      two: '$count deli',
      one: '$count delo',
    );
    return 'Zbirka · $_temp0';
  }

  @override
  String get commonUnknown => 'Neznano';

  @override
  String get commonUnnamed => 'Brez imena';

  @override
  String get commonOwner => 'Lastnik';

  @override
  String get commonJoined => 'V skupini';

  @override
  String get commonJoin => 'Pridruži se';

  @override
  String get commonPublic => 'Javno';

  @override
  String get commonPrivate => 'Zasebno';

  @override
  String get commonRefresh => 'Osveži';

  @override
  String commonMembersCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count članov',
      few: '$count člani',
      two: '$count člana',
      one: '$count član',
    );
    return '$_temp0';
  }

  @override
  String commonCommentsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count komentarjev',
      few: '$count komentarji',
      two: '$count komentarja',
      one: '$count komentar',
    );
    return '$_temp0';
  }

  @override
  String communityPostLikesCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count všečkov',
      few: '$count všečki',
      two: '$count všečka',
      one: '$count všeček',
    );
    return '$_temp0';
  }

  @override
  String communityPostRepostsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ponovnih objav',
      few: '$count ponovne objave',
      two: '$count ponovni objavi',
      one: '$count ponovna objava',
    );
    return '$_temp0';
  }

  @override
  String commonDistanceKmAway(Object value) {
    return '$value km stran';
  }

  @override
  String commonTimeAgoWeeks(Object count) {
    return 'pred $count ted.';
  }

  @override
  String get commonTimeAgoJustNow => 'Pravkar';

  @override
  String get presenceOnlineLabel => 'Na spletu';

  @override
  String presenceLastSeenLabel(Object timeAgo) {
    return 'Nazadnje tu $timeAgo';
  }

  @override
  String presenceLastSeenAtLabel(Object location) {
    return 'Nazadnje tukaj: $location';
  }

  @override
  String get postDetailLoadPostFailedMessage =>
      'Objave ni bilo mogoče naložiti.';

  @override
  String get postDetailMoreOptionsReportAction => 'Prijavi';

  @override
  String get postDetailReportPostDialogTitle => 'Prijavi objavo';

  @override
  String get postDetailReportPostDialogQuestion =>
      'Zakaj prijavljaš to objavo?';

  @override
  String get postDetailEditPostTitle => 'Uredi objavo';

  @override
  String get postDetailPostUpdatedToast => 'Objava posodobljena';

  @override
  String get postDetailUpdatePostFailedToast =>
      'Objave ni bilo mogoče posodobiti.';

  @override
  String get postDetailDeletePostTitle => 'Izbriši objavo';

  @override
  String get postDetailDeletePostBody =>
      'Ali res želiš izbrisati to objavo? Tega dejanja ni mogoče razveljaviti.';

  @override
  String get postDetailPostDeletedToast => 'Objava izbrisana';

  @override
  String get postDetailDeletePostFailedToast =>
      'Objave ni bilo mogoče izbrisati.';

  @override
  String get postDetailPostLikedToast => 'Objava je všečkana';

  @override
  String get postDetailLikeRemovedToast => 'Všeček odstranjen';

  @override
  String get postDetailUndoLikeFailedToast =>
      'Všečka ni bilo mogoče razveljaviti.';

  @override
  String get postDetailUpdateLikeFailedToast =>
      'Všečka ni bilo mogoče posodobiti.';

  @override
  String get postDetailRetryLikeFailedToast => 'Ponovni poskus ni uspel.';

  @override
  String get postDetailCommentAddedToast => 'Komentar dodan';

  @override
  String get postDetailAddCommentFailedToast =>
      'Komentarja ni bilo mogoče dodati.';

  @override
  String get postDetailCommentSendUnconfirmed =>
      'Nismo mogli potrditi, da je komentar poslan. Preden ga pošlješ znova, preveri komentarje.';

  @override
  String get postDetailUpdateCommentLikeFailedToast =>
      'Všečka ni bilo mogoče posodobiti.';

  @override
  String get postDetailLoadLikesFailedMessage =>
      'Všečkov ni bilo mogoče naložiti.';

  @override
  String get postDetailNoLikesTitle => 'Še ni všečkov';

  @override
  String get postDetailNoLikesDescription => 'Bodi prvi, ki všečka to';

  @override
  String get postDetailSharePostTitle => 'Deli objavo';

  @override
  String get postDetailSearchProfilesHint => 'Išči profile…';

  @override
  String get postDetailCopyLink => 'Kopiraj povezavo';

  @override
  String get postDetailLinkCopiedToast => 'Povezava kopirana v odložišče';

  @override
  String get postDetailShareViaEllipsis => 'Deli prek…';

  @override
  String get postDetailNoProfilesFoundTitle => 'Profilov ni bilo mogoče najti';

  @override
  String get postDetailNoProfilesFoundDescription =>
      'Poskusi z drugim iskalnim izrazom';

  @override
  String get postDetailShareDmDefaultMessage => 'Oglej si to objavo!';

  @override
  String postDetailShareSuccessToast(Object username) {
    return 'Objava deljena z @$username';
  }

  @override
  String get postDetailShareFailedToast => 'Deljenje ni uspelo.';

  @override
  String get postDetailRepostTitle => 'Ponovno objavi';

  @override
  String get postDetailRepostButton => 'Ponovno objavi';

  @override
  String get postDetailRepostSuccessToast => 'Ponovno objavljeno!';

  @override
  String get postDetailRepostWithCommentSuccessToast =>
      'Ponovno objavljeno s komentarjem!';

  @override
  String get postDetailRepostFailedToast => 'Ponovna objava ni uspela.';

  @override
  String get postDetailRepostThoughtsHint => 'Dodaj svoje misli (neobvezno)';

  @override
  String get postDetailRepostingLabel => 'Ponovno objavljaš:';

  @override
  String get postDetailNoCommentsTitle => 'Še ni komentarjev';

  @override
  String get postDetailNoCommentsDescription => 'Bodi prvi, ki začne pogovor';

  @override
  String postDetailReplyingToLabel(Object author) {
    return 'Odgovarjaš uporabniku $author';
  }

  @override
  String get postDetailWriteCommentHint => 'Napiši komentar…';

  @override
  String get postDetailLinkedArtworkLabel => 'Povezano umetniško delo';

  @override
  String get postDetailOriginalUnavailableMessage =>
      'Izvirna objava ni več na voljo';

  @override
  String get communityGroupsRefreshFailedToast =>
      'Skupin ni bilo mogoče osvežiti.';

  @override
  String get communityGroupsLoadFailed => 'Skupin ni bilo mogoče naložiti.';

  @override
  String get communityCommentsLoadFailed =>
      'Komentarjev ni bilo mogoče naložiti.';

  @override
  String get communityGroupMembershipUpdateFailedToast =>
      'Članstva ni bilo mogoče posodobiti.';

  @override
  String get communityGroupNoDescription => 'Opis ni na voljo.';

  @override
  String get communityGroupLatestPostLabel => 'Zadnja objava';

  @override
  String get communityOpenGroupFeedButton => 'Odpri vir skupine';

  @override
  String get communityLocationEnableServicesToast =>
      'Vključi lokacijske storitve, da lahko priložiš lokacijo.';

  @override
  String get communityLocationPermissionRequiredToast =>
      'Za to dejanje je potrebno dovoljenje za lokacijo.';

  @override
  String get communityLocationUnableToDetermineToast =>
      'Lokacije ni mogoče določiti. Vklopi lokacijo in poskusi znova.';

  @override
  String get communityLocationUnableToAccessToast =>
      'Do lokacije ni mogoče dostopati.';

  @override
  String get communityArtFeedLocationPermissionRequiredError =>
      'Za umetniški vir je potrebno dovoljenje za lokacijo.';

  @override
  String get communityArtFeedLoadFailedError =>
      'Umetniškega vira ni mogoče naložiti.';

  @override
  String get communityArtFeedLoadFailedToast =>
      'Umetniškega vira trenutno ni mogoče naložiti.';

  @override
  String get communityFollowingFeedUnavailableToast =>
      'Vir Spremljam ni na voljo. Poskusi znova pozneje.';

  @override
  String get communityDiscoverFeedUnavailableToast =>
      'Tvoj vir trenutno ni na voljo. Poskusi znova pozneje.';

  @override
  String get communityScreenTitle => 'Skupnost';

  @override
  String get communityFollowingTab => 'Spremljam';

  @override
  String get communityGroupsTab => 'Skupine';

  @override
  String get communityArtTab => 'Umetnost';

  @override
  String get communityFeedEmptyTitle => 'Še ni objav';

  @override
  String get communityFeedEmptyDescription =>
      'Sledi ustvarjalcem, institucijam in skupinam, da vidiš njihove posodobitve.';

  @override
  String get communityUpdatesSignIn => 'Prijavi se, da vidiš svoje novosti.';

  @override
  String get communityDiscoverEmptyTitle => 'Za zdaj ni nič za odkriti';

  @override
  String get communityDiscoverEmptyDescription =>
      'Kmalu preveri znova za nove objave.';

  @override
  String communityNewPostsBanner(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count novih objav',
      few: '$count nove objave',
      two: '$count novi objavi',
      one: '$count novo objavo',
    );
    return 'Pokaži $_temp0';
  }

  @override
  String get communityGroupsEmptyTitle => 'Še ni skupin';

  @override
  String get communityGroupsEmptyDescription =>
      'Ustvari skupino ali se pridruži obstoječi, da začneš sodelovati.';

  @override
  String communityGroupsEmptySearchDescription(Object query) {
    return 'Ni skupin za \"$query\".';
  }

  @override
  String get communityGroupsEndOfDirectory => 'Konec imenika';

  @override
  String get communityGroupsSearchHint => 'Išči skupine';

  @override
  String get communityGroupsDirectoryTitle => 'Imenik skupin';

  @override
  String get communityGroupsDirectoryDescription =>
      'Poišči osredotočene prostore za kritike, razstave, javno umetnost, dogodke in sodelovanja.';

  @override
  String get communityGroupsJoinedSectionTitle => 'Tvoje skupine';

  @override
  String get communityGroupsDiscoverSectionTitle => 'Poišči javne skupine';

  @override
  String get communityClearSearchTooltip => 'Počisti iskanje';

  @override
  String get communityFabNewPost => 'Nova objava';

  @override
  String get communityFabCreateGroup => 'Ustvari skupino';

  @override
  String get communityFabGroupPost => 'Objava v skupini';

  @override
  String get communityFabArtDrop => 'Deli umetnino';

  @override
  String get communityFabPostReview => 'Ocena umetnine';

  @override
  String get communityGroupIntro =>
      'Ustanovi skupino za skupno ustvarjanje in odkrivanje umetnosti.';

  @override
  String get communityGroupNext => 'Kaj sledi';

  @override
  String get communityGroupOwnership => 'Skupina je tvoja';

  @override
  String get communityGroupOwnerHint => 'Napišeš lahko prvo objavo.';

  @override
  String get communityGroupPublicHeading => 'Javne skupine';

  @override
  String get communityGroupPrivateHeading => 'Zasebne skupine';

  @override
  String get communityCreateGroupTitle => 'Ustvari skupino';

  @override
  String get communityCreateGroupNameLabel => 'Ime skupine';

  @override
  String get communityCreateGroupNameHint => 'npr. Ustvarjalci Ljubljane';

  @override
  String get communityCreateGroupDescriptionLabel => 'Opis';

  @override
  String get communityCreateGroupDescriptionHint => 'O čem je ta skupina?';

  @override
  String get communityCreateGroupPublicLabel => 'Javna skupina';

  @override
  String get communityCreateGroupPublicHint =>
      'Vsak se lahko pridruži in vidi objave.';

  @override
  String get communityCreateGroupPrivateHint =>
      'Skupino in objave v njej vidijo le lastnik in člani.';

  @override
  String get communityCreateGroupButton => 'Ustvari skupino';

  @override
  String get communityCreateGroupFailedToast =>
      'Skupine trenutno ni mogoče ustvariti.';

  @override
  String communityGroupCreatedToast(Object name) {
    return 'Skupina \"$name\" je ustvarjena.';
  }

  @override
  String get communityViewPostButton => 'Odpri objavo';

  @override
  String get communitySearchTypeProfiles => 'Profili';

  @override
  String get communitySearchTypeArtworks => 'Umetnine';

  @override
  String get communitySearchTypeInstitutions => 'Institucije';

  @override
  String get communitySearchTypeScreens => 'Strani';

  @override
  String get communitySearchTypePosts => 'Objave';

  @override
  String get communitySearchTypeEvents => 'Dogodki';

  @override
  String get communitySearchTypeExhibitions => 'Razstave';

  @override
  String get communitySearchTypePlaces => 'Kraji';

  @override
  String get searchResultsSemanticLabel => 'Rezultati iskanja';

  @override
  String get communitySearchHintProfiles => 'Išči ljudi…';

  @override
  String get communitySearchHintArtworks => 'Išči umetnine…';

  @override
  String get communitySearchHintInstitutions => 'Išči institucije…';

  @override
  String get communitySearchHintScreens => 'Išči zaslone…';

  @override
  String get communitySearchHintPosts => 'Išči objave…';

  @override
  String get communitySearchEmptyStartTyping => 'Začni tipkati za iskanje';

  @override
  String get communitySearchEmptyNoResults => 'Ni rezultatov';

  @override
  String get communitySearchSheetHintTags => 'Išči oznake…';

  @override
  String get communitySearchSheetHintProfiles =>
      'Išči uporabnike po imenu ali @uporabniškem…';

  @override
  String get communitySearchSheetHintArtworks => 'Išči umetnine…';

  @override
  String get communitySearchSheetHintDefault => 'Išči…';

  @override
  String get communitySearchUsersTitle => 'Išči uporabnike';

  @override
  String get communitySearchAddNewTag => 'Dodaj kot novo oznako';

  @override
  String communitySearchTagUses(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count uporab',
      one: '1 uporaba',
    );
    return '$_temp0';
  }

  @override
  String get communitySearchFallbackInstitution => 'Institucija';

  @override
  String get communitySearchFallbackScreen => 'Zaslon';

  @override
  String get communityPopularTagsTitle => 'Priljubljene oznake';

  @override
  String get communitySuggestionsTitle => 'Predlogi';

  @override
  String get communityComposerTitle => 'Sestavi';

  @override
  String get communityComposerTextLabel => 'Tvoja objava';

  @override
  String get communityComposerPageTitle => 'Objava';

  @override
  String get communityComposerSendFailedInline =>
      'Objave ni mogoče poslati. Osnutek je še tu.';

  @override
  String get communityComposerTextHint =>
      'Deli, kaj ustvarjaš, odkrivaš ali na čem delaš…';

  @override
  String get communityComposerTagsLabel => 'Oznake';

  @override
  String get communityComposerTagsHint => 'Dodaj temo (npr. kub8, prostorsko)';

  @override
  String get communityComposerMentionsLabel => 'Omembe';

  @override
  String get communityComposerMentionsHint => 'Dodaj @uporabnika';

  @override
  String communityComposerNoChipsYet(Object label) {
    return '$label še ni dodanih';
  }

  @override
  String communityComposerLocationDropLabel(Object lat, Object lng) {
    return 'Objava na $lat, $lng';
  }

  @override
  String get communityComposerCurrentLocationLabel => 'Trenutna lokacija';

  @override
  String get communityComposerTargetGroupLabel => 'Objavi v skupini';

  @override
  String get communityComposerGroupOptionalHelper =>
      'Neobvezno • Pridruži se skupini za dostop do kuratorskih klepetov.';

  @override
  String communityComposerPostingInGroupHelper(Object groupName) {
    return 'Objavljaš v $groupName. Tapni za spremembo ali odstranitev.';
  }

  @override
  String get communityComposerRemoveGroupTooltip => 'Odstrani skupino';

  @override
  String get communityComposerLinkArtworkTitle => 'Poveži umetnino';

  @override
  String get communityComposerLinkArtworkDescription =>
      'Izberi umetnino, ki jo želiš priložiti objavi.';

  @override
  String communityComposerArtworkAttachedDescription(Object title) {
    return 'Priložena umetnina: $title';
  }

  @override
  String get communityComposerRemoveArtworkTooltip => 'Odstrani umetnino';

  @override
  String get communityComposerAttachCurrentLocationButton =>
      'Priloži trenutno lokacijo';

  @override
  String get communityComposerAttachedLocationLabel => 'Priložena lokacija';

  @override
  String get communityComposerRemoveLocationTooltip => 'Odstrani lokacijo';

  @override
  String get communityComposerSubmitPostButton => 'Objavi';

  @override
  String get communityOpenScreenSubtitle => 'Odpri zaslon';

  @override
  String get communityBookmarkAddedToast => 'Objava shranjena!';

  @override
  String get communityBookmarkRemovedToast => 'Zaznamek odstranjen!';

  @override
  String get communityBookmarkUpdateFailedToast =>
      'Zaznamka ni bilo mogoče posodobiti.';

  @override
  String get communityComposerCategoryPostLabel => 'Objava';

  @override
  String get communityComposerCategoryPostDescription =>
      'Deli posodobitev s skupnostjo';

  @override
  String get communityComposerCategoryArtDropLabel => 'Deli umetnino';

  @override
  String get communityComposerCategoryArtDropDescription =>
      'Deli umetnino, razstavo ali zbirko';

  @override
  String get communityComposerCategoryArtReviewLabel => 'Ocena umetnine';

  @override
  String get communityComposerCategoryArtReviewDescription =>
      'Deli oceno ali kritiko';

  @override
  String get communityComposerCategoryEventLabel => 'Dogodek';

  @override
  String get communityComposerCategoryEventDescription =>
      'Napovej dogodek ali srečanje';

  @override
  String get communityComposerCategoryQuestionLabel => 'Vprašanje';

  @override
  String get communityComposerKindLabel => 'Vrsta';

  @override
  String get communityComposerCategoryQuestionDescription => 'Vprašaj skupnost';

  @override
  String get communityGroupFeedEmptyTitle => 'Še ni objav v tej skupini';

  @override
  String get communityGroupFeedEmptyDescription =>
      'Bodi prvi, ki začne pogovor.';

  @override
  String communityGroupFeedShareText(Object authorName, Object groupName) {
    return 'Oglej si objavo uporabnika $authorName v skupini $groupName na art.kubus.';
  }

  @override
  String get communityArtFeedHeaderTitle => 'Skupnostni tok umetnosti';

  @override
  String communityArtFeedRadiusSubtitle(Object radius) {
    return 'Radij: $radius';
  }

  @override
  String communityArtFeedCenterSubtitle(Object lat, Object lng) {
    return 'Središče: $lat, $lng';
  }

  @override
  String get communityArtFeedEnablePreciseLocationHint =>
      'Omogoči natančno lokacijo za boljše rezultate.';

  @override
  String get communityArtFeedLocationNeededTitle => 'Potrebna je lokacija';

  @override
  String get communityArtFeedLocationNeededDescription =>
      'Omogoči lokacijo za ogled umetniških aktivacij v bližini.';

  @override
  String get communityArtFeedNoNearbyActivationsTitle =>
      'Ni umetniških aktivacij v bližini';

  @override
  String get communityArtFeedNoNearbyActivationsDescription =>
      'Poskusi osvežiti lokacijo ali povečati radij.';

  @override
  String get communityArtFeedRefreshLocationButton => 'Osveži lokacijo';

  @override
  String get communityArtFeedAboutTitle => 'O umetniškem viru';

  @override
  String get communityArtFeedAboutBody =>
      'Umetniški vir prikazuje lokacijsko vezane umetniške aktivacije, ki jih delijo člani skupnosti v tvoji bližini.';

  @override
  String get communityArtFeedAboutButton => 'O tem';

  @override
  String communityArtFeedShareText(Object authorName) {
    return 'Oglej si umetniško aktivacijo uporabnika $authorName na art.kubus.';
  }

  @override
  String get communityNameThisPlaceTitle => 'Poimenuj ta kraj';

  @override
  String get communityNamePlaceHint => 'npr. Mestni park';

  @override
  String get communityConnectWalletFirstToast =>
      'Najprej se prijavi; dostop do denarnice je potreben samo za dejanja, vezana nanjo.';

  @override
  String get communityPostingNeedsWalletToast =>
      'Za objavo v skupnosti potrebuješ povezano denarnico. Povežeš jo lahko v razdelku Denarnica.';

  @override
  String get communityUnableToAuthenticateToast =>
      'Overitev ni uspela. Poskusi znova.';

  @override
  String get communityComposerAddContentToast =>
      'Dodaj besedilo, sliko ali video.';

  @override
  String communityComposerSharedInGroupToast(Object groupName) {
    return 'Objavljeno v $groupName';
  }

  @override
  String get communityGroupFallbackName => 'tej skupini';

  @override
  String get communityGroupPickerTitle => 'Izberi skupino';

  @override
  String get communityGroupPickerJoinFirstToast =>
      'Pridruži se skupini, da usmeriš objavo.';

  @override
  String get communityComposerPostCreatedToast => 'Objava ustvarjena';

  @override
  String get communityComposerCreatePostFailedToast =>
      'Objave ni bilo mogoče ustvariti.';

  @override
  String communityUploadRateLimitedSeconds(int seconds) {
    return 'Dosežena je omejitev nalaganja. Poskusi znova čez $seconds s.';
  }

  @override
  String communityUploadRateLimitedMinutes(int minutes) {
    return 'Dosežena je omejitev nalaganja. Poskusi znova čez približno $minutes min.';
  }

  @override
  String get communityUploadRateLimitedGeneric =>
      'Trenutno je preveč nalaganj. Počakaj trenutek in poskusi znova.';

  @override
  String get communityComposerMediaAddPhotos => 'Fotografije';

  @override
  String get communityComposerMediaAddVideo => 'Video';

  @override
  String communityComposerMediaLimitReached(int max) {
    return 'V objavo lahko dodaš največ $max fotografij ali videoposnetkov.';
  }

  @override
  String communityComposerMediaTrimmed(int added, int picked, int max) {
    return 'Dodanih: $added od $picked datotek. Objava vsebuje do $max elementov.';
  }

  @override
  String get communityComposerValidationRejected =>
      'Strežnik objave ni sprejel. Osnutek je še vedno na voljo.';

  @override
  String communityComposerContentRange(String maximum) {
    return 'Objava naj vsebuje od 1 do $maximum znakov. Osnutek je še vedno na voljo.';
  }

  @override
  String get communityComposerFileTooLarge =>
      'Izberi manjšo datoteko. Osnutek je še vedno na voljo.';

  @override
  String communityComposerMediaCount(int count, int max) {
    return 'Izbranih: $count od $max';
  }

  @override
  String get communityComposerMediaMoveEarlier => 'Premakni nazaj';

  @override
  String get communityComposerMediaMoveLater => 'Premakni naprej';

  @override
  String get communityComposerMediaRetry => 'Ponovi nalaganje';

  @override
  String communityComposerMediaUploadFailed(int count) {
    return '$count datotek ni bilo mogoče naložiti. Osnutek je ohranjen, lahko poskusiš znova.';
  }

  @override
  String get communityComposerMediaStatusPending => 'Čaka na nalaganje';

  @override
  String get communityComposerMediaStatusUploading => 'Nalaganje…';

  @override
  String get communityComposerMediaStatusFailed => 'Nalaganje ni uspelo';

  @override
  String get communityComposerMediaStatusDone => 'Naloženo';

  @override
  String communityComposerCharactersRemaining(int count) {
    return 'Še $count znakov';
  }

  @override
  String communityComposerCharacterLimitExceeded(int max) {
    return 'Objava je lahko dolga največ $max znakov. Za objavo skrajšaj besedilo.';
  }

  @override
  String get communityPostShowMore => 'več';

  @override
  String get communityPostShowLess => 'manj';

  @override
  String communityMediaCarouselPosition(int index, int total) {
    return 'Predstavnost $index od $total';
  }

  @override
  String get communityMediaPrevious => 'Prejšnja predstavnost';

  @override
  String get communityMediaNext => 'Naslednja predstavnost';

  @override
  String get communityMediaVideoPlay => 'Predvajaj video';

  @override
  String get communityMediaVideoPause => 'Ustavi video';

  @override
  String get communityMediaVideoMute => 'Utišaj video';

  @override
  String get communityMediaVideoUnmute => 'Vklopi zvok';

  @override
  String get communityMediaVideoUnavailable =>
      'Tega videa tukaj ni mogoče predvajati.';

  @override
  String get communityMediaVideoPreviewUnavailable => 'Predogled ni na voljo';

  @override
  String get communityMediaVideoReplay => 'Ponovno predvajaj video';

  @override
  String get communityMediaVideoRetry => 'Poskusi znova';

  @override
  String get communityMediaVideoLoading => 'Nalaganje videa';

  @override
  String get communityMediaVideoBuffering => 'Medpomnjenje';

  @override
  String get communityMediaVideoSeek => 'Položaj videa';

  @override
  String communityMediaVideoTime(String position, String duration) {
    return '$position od $duration';
  }

  @override
  String get communityMediaVideoVolume => 'Glasnost';

  @override
  String get communityMediaVideoFullscreen => 'Celoten zaslon';

  @override
  String get communityMediaVideoExitFullscreen => 'Zapri celoten zaslon';

  @override
  String get communityMediaVideoControls => 'Video predvajalnik';

  @override
  String get communityMediaImageUnavailable => 'Slika ni na voljo';

  @override
  String get communityPostOpenOriginal => 'Odpri izvirno objavo';

  @override
  String get communityToggleLikeFailedToast =>
      'Všečka ni bilo mogoče posodobiti.';

  @override
  String get communityPostLikesTitle => 'Všečki objave';

  @override
  String get communityCommentLikesTitle => 'Všečki komentarja';

  @override
  String get communityReplyingToCommentLabel => 'Odgovarjaš…';

  @override
  String get communityCommentAuthRequiredToast => 'Za komentiranje se prijavi.';

  @override
  String get communityRepostedByTitle => 'Ponovno objavili';

  @override
  String get communityRepostsLoadFailedMessage =>
      'Ponovnih objav ni bilo mogoče naložiti.';

  @override
  String get communityNoRepostsTitle => 'Še ni ponovnih objav';

  @override
  String get communityNoRepostsDescription => 'Bodi prvi, ki ponovno objavi to';

  @override
  String get communityUnrepostAction => 'Prekliči ponovno objavo';

  @override
  String get communityUnrepostTitle => 'Odstranim ponovno objavo?';

  @override
  String get communityUnrepostConfirmBody =>
      'Ali želiš odstraniti svojo ponovno objavo te objave?';

  @override
  String get communityRepostRemovedToast => 'Ponovna objava odstranjena';

  @override
  String get communityUnrepostFailedToast =>
      'Ponovne objave ni bilo mogoče odstraniti.';

  @override
  String get commonSomethingWentWrong => 'Nekaj je šlo narobe. Poskusi znova.';

  @override
  String get commonGreetingMorning => 'Dobro jutro';

  @override
  String get commonGreetingAfternoon => 'Dober dan';

  @override
  String get commonGreetingEvening => 'Dober večer';

  @override
  String get commonWeekdayMonShort => 'Pon';

  @override
  String get commonWeekdayTueShort => 'Tor';

  @override
  String get commonWeekdayWedShort => 'Sre';

  @override
  String get commonWeekdayThuShort => 'Čet';

  @override
  String get commonWeekdayFriShort => 'Pet';

  @override
  String get commonWeekdaySatShort => 'Sob';

  @override
  String get commonWeekdaySunShort => 'Ned';

  @override
  String get commonIosLabel => 'iOS';

  @override
  String get commonAndroidLabel => 'Android';

  @override
  String downloadAppCouldNotOpenStoreToast(Object url) {
    return 'Strani ni bilo mogoče odpreti. Obišči: $url';
  }

  @override
  String get downloadAppContinueBrowsingButton => 'Nadaljuj brskanje';

  @override
  String get homeDefaultDisplayName => 'prijatelj';

  @override
  String get activityUnreadSemanticLabel => 'Neprebrano';

  @override
  String get homeGuestHeaderTitle => 'Lepo, da si tu';

  @override
  String get homeWelcomeSubtitle =>
      'Odprta umetniška platforma za odkrivanje, ustvarjalce, institucije in skupnost.';

  @override
  String get homeIntroExploreMapAction => 'Raziskuj zemljevid';

  @override
  String get homeExploreWeb3Button => 'Denarnica in Splet 3';

  @override
  String get homeQuickActionsTitle => 'Začni tukaj';

  @override
  String get homeRecentlyUsedLabel => 'Nedavno uporabljeno';

  @override
  String get homeQuickActionsEmptyDescription =>
      'Začni raziskovati in kubus bo tukaj hranil uporabne bližnjice.';

  @override
  String get homeYourStatsTitle => 'Tvoja kulturna dejavnost';

  @override
  String get homeNoStatsAvailableTitle => 'Začni odkrivati lokalno umetnost.';

  @override
  String get homeNoStatsAvailableDescription =>
      'Začni pot odkrivanja in kubus bo tukaj zbiral tvoje obiske.';

  @override
  String get homeStatArtworks => 'Umetnine';

  @override
  String get homeStatFollowers => 'Sledilci';

  @override
  String get homeStatViews => 'Ogledi';

  @override
  String get homeStatLikes => 'Všečki';

  @override
  String get homeStatVisitors => 'Obiskovalci';

  @override
  String get homeStatEventsHosted => 'Dogodki v gostovanju';

  @override
  String get homeStatExhibitions => 'Razstave';

  @override
  String get homeStatProgramViews => 'Ogledi programa';

  @override
  String get homeStatDiscovered => 'Odkrito';

  @override
  String get homeStatArSessions => 'AR seje';

  @override
  String get homeStatFollowing => 'Slediš';

  @override
  String get homeStatLikesGiven => 'Podani všečki';

  @override
  String homeStatsDialogTitle(Object statName) {
    return 'Podrobnosti za $statName';
  }

  @override
  String homeStatsTrendTitle(Object statName) {
    return 'Trend za $statName';
  }

  @override
  String get homeViewAdvancedButton => 'Napredno';

  @override
  String get homeRecentMilestonesTitle => 'Nedavni mejniki';

  @override
  String get homeStatsNoMilestonesYet => 'Še ni mejnikov';

  @override
  String get homeStatsMilestoneArtworks1 => 'Prva ustvarjena umetnina';

  @override
  String get homeStatsMilestoneArtworks2 => '5 ustvarjenih umetnin';

  @override
  String get homeStatsMilestoneArtworks3 => '10 ustvarjenih umetnin';

  @override
  String get homeStatsMilestoneFollowers1 => 'Prvi sledilec';

  @override
  String get homeStatsMilestoneFollowers2 => '10 sledilcev';

  @override
  String get homeStatsMilestoneFollowers3 => '50 sledilcev';

  @override
  String get homeStatsMilestoneViews1 => '100 ogledov';

  @override
  String get homeStatsMilestoneViews2 => '500 ogledov';

  @override
  String get homeStatsMilestoneViews3 => '1.000 ogledov';

  @override
  String get homeRecentActivityTitle => 'Nedavna aktivnost';

  @override
  String get homeNoRecentActivityTitle =>
      'Začni z odprtim zemljevidom umetnosti.';

  @override
  String get homeNoRecentActivityDescription =>
      'Začni pot odkrivanja. kubus bo tukaj zbiral tvoje obiske.';

  @override
  String get homeFeaturedArtworksTitle => 'Izbrane umetnine';

  @override
  String get homeNoFeaturedArtworksTitle => 'Ni izbranih umetnin';

  @override
  String get homeNoFeaturedArtworksDescription =>
      'Vrni se kmalu po skrbno izbrane predloge.';

  @override
  String get homeActivityTitle => 'Aktivnost';

  @override
  String get homeMarkAllReadButton => 'Označi vse kot prebrano';

  @override
  String get homeUnableToLoadNotificationsTitle =>
      'Obvestil ni mogoče naložiti';

  @override
  String get homeNotificationsMayBeOutOfDate =>
      'Tu morda še ne vidiš najnovejših obvestil.';

  @override
  String get homeNoNotificationsTitle => 'Ni obvestil';

  @override
  String get homeAllCaughtUpDescription => 'Vse je pregledano.';

  @override
  String get homeMockNotificationNewArtworkTitle => 'Dodana nova umetnina';

  @override
  String get homeMockNotificationNewArtworkBody =>
      'V galerijo je bila dodana nova umetnina.';

  @override
  String get homeMockNotificationCommunityTitle => 'Posodobitev skupnosti';

  @override
  String get homeMockNotificationCommunityBody =>
      'V skupnosti te čakajo nove objave.';

  @override
  String get homeMockNotificationRewardsTitle => 'Nova priznanja';

  @override
  String get homeMockNotificationRewardsBody =>
      'Imaš nova priznanja, ki jih lahko preveriš.';

  @override
  String get commonExplore => 'Razišči';

  @override
  String get searchFailed => 'Iskanje ni uspelo.';

  @override
  String get searchTryAgain => 'Poskusi znova';

  @override
  String get searchNothingHint =>
      'Poskusi z drugo besedo ali se razglej po zemljevidu.';

  @override
  String get searchOpenMap => 'Odpri zemljevid';

  @override
  String searchNothingFor(String query) {
    return 'Za »$query« ni zadetkov.';
  }

  @override
  String get commonNoSuggestions => 'Ni predlogov';

  @override
  String get commonArShort => 'AR';

  @override
  String get desktopHomeWelcomeFallbackName =>
      'Lepo, da si v aplikaciji art.kubus';

  @override
  String get desktopHomeDiscoverArtTitle => 'Odprta umetniška platforma.';

  @override
  String get desktopHomeDiscoverArtDescription =>
      'Odkrivaj umetnine, kraje, ustvarjalce in institucije v javnem prostoru in na spletu. Orodja denarnice podpirajo atribucijo in digitalne izdaje, AR-plasti pa so v razvoju.';

  @override
  String get desktopHomeYourActivityTitle => 'Tvoja aktivnost';

  @override
  String get desktopHomeYourActivitySubtitle =>
      'Spremljaj svoj napredek in sodelovanje';

  @override
  String get desktopHomeStatArtworksDiscovered => 'Odkrita dela';

  @override
  String get desktopHomeStatArSessions => 'AR seje';

  @override
  String get desktopHomeStatNftsCollected => 'Digitalne izdaje';

  @override
  String get desktopHomeStatKub8Earned => 'KUB8 točke';

  @override
  String get desktopHomeQuickActionsSubtitle =>
      'Na podlagi tvojih nedavnih obiskov';

  @override
  String get desktopHomeQuickActionsEmptySubtitle =>
      'Začni raziskovati, da se tu prikažejo nedavne strani';

  @override
  String get desktopHomeQuickActionsEmptyTitle => 'Za zdaj ni nedavnih obiskov';

  @override
  String get desktopHomeQuickActionsEmptyDescription =>
      'Pojdi na različne zaslone in prikazali se bodo tukaj za hiter dostop. Kartice izginejo po 24 urah neaktivnosti.';

  @override
  String get desktopHomeFeaturedArtworksSubtitle =>
      'Odkrij izbrano umetnost in prihodnje AR plasti';

  @override
  String get desktopHomeWeb3HubTitle => 'Funkcije denarnice';

  @override
  String get desktopHomeWeb3HubSubtitle =>
      'Dostop z denarnico, kontinuiteta računa in prihodnje sodelovanje';

  @override
  String get desktopHomeTrendingArtTitle => 'Priljubljena umetnost';

  @override
  String get desktopHomeTrendingArtLoadFailed =>
      'Priljubljene umetnosti ni mogoče naložiti.';

  @override
  String get desktopHomeTrendingArtEmpty =>
      'Priljubljena dela se bodo prikazala tukaj';

  @override
  String get desktopHomeTopCreatorsTitle => 'Izpostavljeni umetniki';

  @override
  String get desktopHomeTopCreatorsLoadFailed =>
      'Umetnikov ni mogoče naložiti.';

  @override
  String get desktopHomeTopCreatorsEmpty =>
      'Izpostavljeni umetniki se bodo prikazali tukaj';

  @override
  String get desktopHomeCreatorFallbackName => 'Umetnik';

  @override
  String get homeRailsWarmingTitle => 'Odkritja se pripravljajo';

  @override
  String get homeRailArtworksTitle => 'Umetnine';

  @override
  String get homeRailArtistsTitle => 'Umetniki';

  @override
  String get homeRailInstitutionsTitle => 'Institucije';

  @override
  String get homeRailEventsTitle => 'Dogodki';

  @override
  String get homeRailExhibitionsTitle => 'Razstave';

  @override
  String desktopHomePostsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count objav',
      few: '$count objave',
      two: '2 objavi',
      one: '1 objava',
    );
    return '$_temp0';
  }

  @override
  String get desktopHomePlatformStatsTitle => 'Statistika platforme';

  @override
  String get desktopHomePlatformStatsLoadFailed =>
      'Statistike skupnosti ni mogoče naložiti.';

  @override
  String get desktopHomePlatformStatsTotalArtworks => 'Skupaj del';

  @override
  String get desktopHomePlatformStatsArEnabled => 'AR omogočeno';

  @override
  String get desktopHomePlatformStatsCommunityPosts => 'Objave skupnosti';

  @override
  String get desktopHomePlatformStatsActiveGroups => 'Aktivne skupine';

  @override
  String get desktopHomeUnreadNotificationsLabel => 'neprebrana obvestila';

  @override
  String get homeWeb3SectionTitle => 'Denarnica in Splet 3';

  @override
  String get homeAccountRequiredLabel => 'Denarnica';

  @override
  String get homeWeb3DaoTitle => 'Skupnostno upravljanje';

  @override
  String get homeWeb3DaoSubtitle => 'Upravljanje in glasovanje';

  @override
  String get homeWeb3ArtistTitle => 'Umetniški studio';

  @override
  String get homeWeb3ArtistSubtitle => 'Ustvarjaj in upravljaj';

  @override
  String get homeWeb3InstitutionTitle => 'Institucije';

  @override
  String get homeWeb3InstitutionSubtitle => 'Dogodki in zbirke';

  @override
  String get homeWeb3MarketplaceTitle => 'Digitalne izdaje';

  @override
  String get homeWeb3MarketplaceSubtitle => 'Odkrij in zbiraj';

  @override
  String get homeMockNotificationFriendRequestTitle =>
      'Nova prošnja za prijateljstvo';

  @override
  String get homeMockNotificationFriendRequestBody =>
      'Nekdo ti je poslal prošnjo za prijateljstvo.';

  @override
  String get homeMockNotificationFeaturedTitle => 'Danes izpostavljeno';

  @override
  String get homeMockNotificationFeaturedBody =>
      'Oglej si današnjo izbrano umetnino.';

  @override
  String get commonReset => 'Ponastavi';

  @override
  String get season0BannerTitle => 'Sezona 0, Ljubljana (beta)';

  @override
  String get season0BannerTap => 'Več o programu lansiranja';

  @override
  String get season0ScreenTitle => 'Sezona 0';

  @override
  String get season0ScreenSubtitle => 'Beta zagon v Ljubljani';

  @override
  String get season0ScreenDescription =>
      'Pridruži se ustanovnemu programu art.kubus v Ljubljani. Prijavi se kot umetnik ali institucija in soustvarjaj prvo sezono platforme.';

  @override
  String get season0ApplyArtistCta => 'Prijava kot umetnik';

  @override
  String get season0ApplyArtistSubtitle =>
      'Pridruži se kot ustvarjalec ali kolektiv';

  @override
  String get season0ApplyInstitutionCta => 'Prijava kot institucija';

  @override
  String get season0ApplyInstitutionSubtitle =>
      'Registriraj svojo galerijo ali prostor';

  @override
  String get season0NewsletterCta => 'Naroči se na novice';

  @override
  String get season0NewsletterSubtitle =>
      'Prejemaj novice o napredku in dogodkih';

  @override
  String get season0PointsLabel => 'KUB8 točke';

  @override
  String get season0PointsTooltip => 'Točke napredka zunaj verige';

  @override
  String get season0OnChainNote =>
      'Web3 funkcije so trenutno na voljo v dev-net omrežju.';

  @override
  String get mnemonicRevealPageTitle => 'Tvoje besede';

  @override
  String get mnemonicRevealTitle => 'Prikaži obnovitveno frazo';

  @override
  String get mnemonicRevealPrivacyWarning =>
      'Tvoja obnovitvena fraza (naj ostane zasebna)';

  @override
  String get mnemonicRevealBiometricUnavailable =>
      'Biometrično odklepanje ni na voljo. Vnesi PIN, da prikažeš obnovitveno frazo.';

  @override
  String get mnemonicRevealPinError => 'PIN mora imeti vsaj 4 številke';

  @override
  String mnemonicRevealPinLockedError(Object seconds) {
    return 'PIN je zaklenjen za $seconds sekund';
  }

  @override
  String securityPinAttemptsRemaining(Object remaining, Object max) {
    return 'Preostali poskusi: $remaining / $max';
  }

  @override
  String get mnemonicRevealIncorrectPinError => 'Napačen PIN';

  @override
  String get mnemonicRevealCopiedToast =>
      'Obnovitvena fraza je kopirana v odložišče';

  @override
  String get mnemonicRevealShowButton => 'Prikaži';

  @override
  String get mnemonicRevealEnterPinDialogTitle => 'Vnesi PIN';

  @override
  String get walletBackupConfirmAction => 'Frazo sem varno shranil/a';

  @override
  String get walletBackupMarkedCompleteToast =>
      'Varnostna kopija obnovitvene fraze je označena kot zaključena.';

  @override
  String get walletBackupProtectionNoWalletHeadline =>
      'Na tej napravi še ni povezane denarnice.';

  @override
  String get walletBackupProtectionNoWalletBody =>
      'Pred upravljanjem zaščite z varnostno kopijo na tej napravi poveži denarnico.';

  @override
  String get walletBackupProtectionCheckingHeadline =>
      'Preverjamo stanje denarnice…';

  @override
  String get walletBackupProtectionCheckingBody =>
      'Ta naprava preverja, ali je s tvojim računom povezana denarnica. Možnosti za varnostno kopijo se prikažejo po preverjanju.';

  @override
  String get walletBackupProtectionWalletlessHeadline =>
      'S tem računom ni povezana denarnica.';

  @override
  String get walletBackupProtectionWalletlessBody =>
      'Denarnica je izbirna. Ko potrebujete lastništvo ali sodelovanje prek denarnice, jo povežite na zaslonu Denarnica.';

  @override
  String get walletBackupProtectionNoBackupHeadline =>
      'Šifrirana strežniška varnostna kopija še ni nastavljena.';

  @override
  String get walletBackupProtectionNoBackupBody =>
      'Če želiš dodatno možnost obnove prek strežnika, ustvari šifrirano strežniško kopijo in njeno obnovitveno geslo shrani ločeno od obnovitvene fraze.';

  @override
  String get walletBackupProtectionRecoveryPhraseHeadline =>
      'Obnovitveno frazo je še treba varnostno shraniti.';

  @override
  String get walletBackupProtectionRecoveryPhraseBody =>
      'Obnovitveno frazo shrani brez povezave, da ne izgubiš dostopa do te denarnice, kontinuitete računa, digitalnih izdaj, točk in prihodnjih pravic, vezanih nanjo.';

  @override
  String get walletBackupProtectionEncryptedHeadline =>
      'Šifrirana strežniška varnostna kopija je nastavljena.';

  @override
  String get walletBackupProtectionEncryptedBody =>
      'Obnovitveno geslo za šifrirano kopijo hrani ločeno od obnovitvene fraze, da obe poti za obnovitev ostaneta uporabni.';

  @override
  String get walletBackupProtectionEncryptedRestoreHeadline =>
      'Šifrirana kopija je na voljo, vendar podpisovanje na tej napravi ni obnovljeno.';

  @override
  String get walletBackupProtectionEncryptedRestoreBody =>
      'S šifrirano kopijo na tej napravi obnovi dostop do denarnice, preden uporabiš prenose in druga dejanja, zaščitena z denarnico.';

  @override
  String get walletBackupProtectionPasskeyHeadline =>
      'Šifrirana strežniška kopija, zaščitena s passkeyem, je nastavljena.';

  @override
  String get walletBackupProtectionPasskeyBody =>
      'Ta šifrirana strežniška kopija je na spletu zaščitena s passkeyem. Obnovitveno geslo še vedno shrani ločeno od obnovitvene fraze.';

  @override
  String get walletBackupProtectionReadOnlyHeadline =>
      'Ta naprava ima do denarnice dostop samo za branje.';

  @override
  String get walletBackupProtectionReadOnlyBody =>
      'Pred prenosi in drugimi dejanji, zaščitenimi z denarnico, na tej napravi znova poveži ponudnika denarnice ali uvozi obnovitveno frazo.';

  @override
  String get walletSessionStateAccountShellOnly => 'Samo lupina računa';

  @override
  String get walletSessionStateWalletReadOnly =>
      'Identiteta denarnice, samo za branje';

  @override
  String get walletSessionStateLocalSignerReady =>
      'Dostop do denarnice na tej napravi je pripravljen';

  @override
  String get walletSessionStateExternalWalletReady =>
      'Zunanja denarnica je pripravljena';

  @override
  String get walletSessionStateRecoveryNeeded => 'Potrebna je obnova';

  @override
  String get walletSessionStateEncryptedBackupAvailable =>
      'Šifrirana kopija je na voljo';

  @override
  String get walletSecurityStatusTitle => 'Varnostno stanje denarnice';

  @override
  String get walletSecuritySignInMethodLabel => 'Prijava v račun';

  @override
  String get walletSecurityWalletAddressLabel => 'Naslov denarnice';

  @override
  String get walletSecuritySignerStatusLabel => 'Stanje dostopa do denarnice';

  @override
  String get walletSecurityLocalSignerLabel =>
      'Dostop do denarnice na tej napravi';

  @override
  String get walletSecurityExternalWalletLabel => 'Zunanja denarnica';

  @override
  String get walletSecurityEncryptedBackupLabel => 'Šifrirana kopija';

  @override
  String get walletSecurityPasskeyLabel => 'Passkey';

  @override
  String get walletSecurityRecoveryNeededLabel => 'Obnova';

  @override
  String get walletSecurityBackendBackupClarifier =>
      'Prijava z e-pošto ali Googlom lahko obnovi samo dostop do računa. Prenosi še vedno zahtevajo dostop do denarnice na tej napravi ali povezano zunanjo denarnico. Šifrirana kopija na strežniku podpira obnovitev in strežniku nikoli ne omogoči upravljanja tvoje denarnice.';

  @override
  String get walletSecuritySignedOutMethod => 'Brez prijave';

  @override
  String get walletSecuritySignInMethodEmail => 'E-pošta';

  @override
  String walletSecuritySignInMethodEmailWithAddress(Object email) {
    return 'E-pošta ($email)';
  }

  @override
  String get walletSecuritySignInMethodGoogle => 'Google';

  @override
  String walletSecuritySignInMethodGoogleWithAddress(Object email) {
    return 'Google ($email)';
  }

  @override
  String get walletSecuritySignInMethodWallet => 'Podpis denarnice';

  @override
  String get walletSecuritySignInMethodUnknown => 'Prijava je aktivna';

  @override
  String get walletSecurityNotAvailable => 'Ni na voljo';

  @override
  String get walletSecurityAvailable => 'Na voljo';

  @override
  String get walletSecurityUnavailable => 'Ni na voljo';

  @override
  String get walletSecurityUnknown => 'Neznano';

  @override
  String get walletSecurityConnected => 'Povezano';

  @override
  String get walletSecurityDisconnected => 'Ni povezano';

  @override
  String get walletSecurityConfigured => 'Nastavljeno';

  @override
  String get walletSecurityNotConfigured => 'Ni nastavljeno';

  @override
  String get walletSecurityLocalSignerReadyValue => 'Prisoten in pripravljen';

  @override
  String get walletSecurityLocalSignerMissingValue =>
      'Ni obnovljen na tej napravi';

  @override
  String get walletSecuritySignerLocalReadyValue =>
      'Dostop do denarnice na tej napravi je pripravljen';

  @override
  String get walletSecuritySignerExternalReadyValue =>
      'Zunanja denarnica je pripravljena';

  @override
  String get walletSecuritySignerRestoreAvailableValue =>
      'Obnova je na voljo iz šifrirane kopije';

  @override
  String get walletSecuritySignerMissingValue => 'Dostop do denarnice manjka';

  @override
  String walletSecurityExternalWalletConnectedValue(Object walletName) {
    return 'Povezano: $walletName';
  }

  @override
  String get walletSecurityRecoveryNeededValue => 'Potrebna';

  @override
  String get walletSecurityRecoveryNotNeededValue => 'Ni potrebna';

  @override
  String get walletSecurityRestoreSignerAction => 'Obnovi dostop do denarnice';

  @override
  String get walletSecurityConnectExternalAction => 'Poveži zunanjo denarnico';

  @override
  String get walletBackupRecoveryPasswordLabel => 'Obnovitveno geslo';

  @override
  String get walletBackupPasswordTooShortError => 'Uporabi vsaj 8 znakov.';

  @override
  String get walletBackupPasswordsMismatchError => 'Gesli se ne ujemata.';

  @override
  String walletBackupPromptRequiredError(Object field) {
    return '$field je obvezno polje.';
  }

  @override
  String walletBackupPromptTooLongError(Object field) {
    return '$field ima lahko največ 120 znakov.';
  }

  @override
  String get walletBackupProtectionTitle => 'Zaščiti svojo web3 denarnico';

  @override
  String get walletBackupProtectionFeatureLabel => 'Varnostna kopija denarnice';

  @override
  String get walletBackupProtectionUnavailableTitle =>
      'Varnostna kopija denarnice ni na voljo';

  @override
  String get walletBackupProtectionCurrentWalletLabel => 'Trenutna denarnica';

  @override
  String get walletBackupProtectionOfflineReminder =>
      'Obnovitveno frazo shrani brez povezave, obnovitveno geslo šifrirane kopije pa hrani ločeno.';

  @override
  String walletBackupProtectionLastVerifiedLabel(Object date) {
    return 'Nazadnje preverjeno: $date';
  }

  @override
  String get walletBackupProtectionCreateBackupTitle =>
      'Ustvari šifrirano kopijo';

  @override
  String get walletBackupProtectionCreateBackupDescription =>
      'Izberi obnovitveno geslo. To geslo odklene kopijo denarnice na novi napravi.';

  @override
  String get walletBackupProtectionCreateBackupAction => 'Ustvari kopijo';

  @override
  String get walletBackupProtectionBackupSavedToast =>
      'Šifrirana kopija denarnice je shranjena.';

  @override
  String get walletBackupProtectionVerifyBackupTitle =>
      'Preveri šifrirano kopijo';

  @override
  String get walletBackupProtectionVerifyBackupDescription =>
      'Vnesi obnovitveno geslo in preveri, da se šifrirana kopija lahko odklene lokalno.';

  @override
  String get walletBackupProtectionVerifyBackupAction =>
      'Preveri šifrirano kopijo';

  @override
  String get walletBackupProtectionBackupVerifiedToast =>
      'Šifrirana kopija je preverjena.';

  @override
  String get walletBackupProtectionDeleteBackupTitle =>
      'Izbrisati šifrirano kopijo?';

  @override
  String get walletBackupProtectionDeleteBackupBody =>
      'To odstrani šifrirano strežniško kopijo za trenutno denarnico. Prepričaj se, da imaš obnovitveno frazo še vedno varno shranjeno brez povezave.';

  @override
  String get walletBackupProtectionDeleteBackupAction =>
      'Izbriši šifrirano kopijo';

  @override
  String get walletBackupProtectionBackupDeletedToast =>
      'Šifrirana kopija denarnice je izbrisana.';

  @override
  String get walletBackupProtectionRestoreSignerTitle =>
      'Obnovi dostop do denarnice';

  @override
  String get walletBackupProtectionRestoreSignerDescription =>
      'Obnovi možnost podpisovanja na tej napravi. Če je na voljo passkey, ga poskusimo najprej; obnovitveno geslo je nadomestna možnost.';

  @override
  String get walletBackupProtectionRestoreSignerAction =>
      'Obnovi dostop do denarnice';

  @override
  String get walletBackupProtectionSignerRestoredToast =>
      'Dostop do denarnice je na tej napravi obnovljen.';

  @override
  String get walletBackupProtectionSignerRestoredWithPasskeyToast =>
      'Dostop do denarnice je obnovljen s passkeyjem.';

  @override
  String get walletBackupProtectionSignerRestoredWithPasswordToast =>
      'Dostop do denarnice je obnovljen z obnovitvenim geslom.';

  @override
  String get walletBackupProtectionSignerStillMissingToast =>
      'Dostop do denarnice je na tej napravi še vedno samo za branje.';

  @override
  String get walletBackupProtectionRecoveryCancelledToast =>
      'Obnova denarnice je preklicana.';

  @override
  String get walletBackupProtectionSignerRestoreFailedToast =>
      'Dostopa do denarnice ni bilo mogoče obnoviti.';

  @override
  String get walletBackupProtectionUpdateEncryptedBackupButton =>
      'Posodobi šifrirano kopijo';

  @override
  String get walletBackupProtectionCreateEncryptedBackupButton =>
      'Ustvari šifrirano kopijo';

  @override
  String get walletBackupProtectionRevealRecoveryPhraseButton =>
      'Prikaži in kopiraj obnovitveno frazo';

  @override
  String get walletBackupProtectionPasskeysTitle => 'Passkeyji';

  @override
  String get walletBackupProtectionPasskeysBody =>
      'Na spletu passkey najprej poskusimo uporabiti za obnovo denarnice. Obnovitveno geslo ostane na voljo kot nadomestna možnost.';

  @override
  String get securityHubAccountSecurity => 'Varnost računa';

  @override
  String get securityHubTitle => 'Varnostno središče';

  @override
  String get securityHubPinLocalLock => 'PIN / lokalni zaklep';

  @override
  String get securityHubAccountSignInGroup => 'Prijava v račun';

  @override
  String get securityHubSignInLengthTitle => 'Ponovna prijava po';

  @override
  String get securityHubSignInLengthDescription =>
      'Po tem času te vsaka naprava prosi za ponovno prijavo. To ni zaklepanje aplikacije.';

  @override
  String get securityHubSignInLengthStandard => 'Običajno';

  @override
  String get securityHubSignInLengthStandardHint =>
      '7 dni v aplikaciji. V brskalniku: 7 dni brez uporabe, največ 30 dni.';

  @override
  String get securityHubSignInLengthStandardChangeHint =>
      'Če se vrneš na običajno prijavo, sprememba traja 24 ur. Do takrat velja omejitev 1 dan.';

  @override
  String get securityHubSignInLength1Day => '1 dan';

  @override
  String get securityHubSignInLength1DayHint => 'Prijava velja največ 24 ur.';

  @override
  String get securityHubSignInLengthShortenTitle =>
      'Nastaviti prijavo na 1 dan?';

  @override
  String get securityHubSignInLengthShortenConfirm =>
      'Naprave, ki so se prijavile pred več kot enim dnem, tudi ta, te bodo prosile za ponovno prijavo.';

  @override
  String get securityHubSignInEmailsTitle => 'E-pošta ob novi prijavi';

  @override
  String get securityHubSignInEmailsDescription =>
      'Pišemo ti, ko se v tvoj račun prijavi naprava, ki je še ne poznamo.';

  @override
  String securityHubSignInEmailsStopsAt(String date) {
    return 'Ta sporočila se ustavijo $date.';
  }

  @override
  String get securityHubSignInEmailsUnavailable =>
      'Dodaj in potrdi e-naslov, da jih lahko prejemaš.';

  @override
  String get settingsActivityHistoryTitle => 'Zgodovina dejavnosti';

  @override
  String get settingsActivityHistorySubtitle =>
      'Izberi, kako dolgo hranimo zgodovino ogledov in prebrana obvestila.';

  @override
  String get settingsActivityHistoryKeep => 'Dokler ne izbrišem računa';

  @override
  String get settingsActivityHistory2Years => '2 leti';

  @override
  String get settingsActivityHistory1Year => '1 leto';

  @override
  String get settingsActivityHistory6Months => '6 mesecev';

  @override
  String get settingsActivityHistory3Months => '3 mesece';

  @override
  String get settingsActivityHistoryCovers =>
      'Odstranimo zgodovino ogledov umetnin in objav ter prebrana obvestila. Zapise dejavnosti ločimo od tvojega računa. Na našem strežniku in v tej napravi.';

  @override
  String get settingsActivityHistoryNotCovers =>
      'To ne vpliva na tvoje objave, sporočila, odkritja in shranjene vsebine, neprebrana in moderatorska obvestila ter zapise, ki jih hranimo za zaščito računov.';

  @override
  String get settingsActivityHistoryCountsNote =>
      'Številke na tvojem profilu ostanejo enake.';

  @override
  String get settingsActivityHistoryBackups =>
      'V varnostnih kopijah ostane, dokler jih ne zamenjajo nove.';

  @override
  String get settingsActivityHistoryDelayNote =>
      'Krajši čas začne veljati po 24 urah, zato si lahko še premisliš.';

  @override
  String get settingsActivityHistoryMailNote =>
      'Ko ga izbereš, ti pišemo na e-pošto.';

  @override
  String settingsActivityHistoryStartsAt(String date) {
    return 'Od $date odstranjujemo starejšo dejavnost.';
  }

  @override
  String settingsActivityHistoryConfirmTitle(String period) {
    String _temp0 = intl.Intl.selectLogic(
      period,
      {
        'm3': '3 mesecev',
        'm6': '6 mesecev',
        'y1': '1 leta',
        'other': '2 let',
      },
    );
    return 'Odstranim vse, kar je starejše od $_temp0?';
  }

  @override
  String get settingsActivityHistoryConfirmBody =>
      'Tega ni mogoče razveljaviti.';

  @override
  String settingsActivityHistoryLastCleaned(String date) {
    return 'Nazadnje počiščeno $date';
  }

  @override
  String get settingsActivityHistoryTooMany =>
      'Preveč sprememb v kratkem času. Poskusi znova čez eno uro.';

  @override
  String get viewHistoryClearOnDevice => 'Počisti zgodovino v tej napravi';

  @override
  String get viewHistoryClearOnDeviceConfirmTitle =>
      'Počistim zgodovino v tej napravi?';

  @override
  String get settingsActivityHistoryConfirmDelayBody =>
      'Začne se čez 24 ur. Do takrat si lahko še premisliš, potem tega ni mogoče razveljaviti.';

  @override
  String get settingsActivityHistoryConfirmAction => 'Odstrani starejše';

  @override
  String get settingsActivityHistoryGroup => 'Tvoja zgodovina';

  @override
  String securityHubSignInLengthPending(Object date) {
    return 'Običajno trajanje začne veljati $date. Do takrat velja omejitev 1 dan.';
  }

  @override
  String get securityHubAccountSecurityLoadFailed =>
      'Varnostnih nastavitev prijave ni bilo mogoče naložiti.';

  @override
  String get securityHubAccountSecurityChangeFailed =>
      'Nastavitev prijave ni bilo mogoče posodobiti. Prikazana je zadnja potrjena nastavitev.';

  @override
  String get securityHubSignOutEverywhereAction => 'Odjava povsod';

  @override
  String get securityHubSignOutEverywhereConfirmTitle =>
      'Odjava na vseh napravah?';

  @override
  String get securityHubSignOutEverywhereConfirmBody =>
      'Odjavimo te tukaj in na vseh drugih telefonih, računalnikih in brskalnikih. Takoj se lahko spet prijaviš.';

  @override
  String get securityHubSignOutEverywherePasskeysNote =>
      'Tvoji ključi za dostop ostanejo. Odstrani tiste, ki jih ne prepoznaš.';

  @override
  String get securityHubSignOutEverywherePasskeysUnknownNote =>
      'Če imaš ključe za dostop, ostanejo. Odstrani tiste, ki jih ne prepoznaš.';

  @override
  String get securityHubSignOutEverywhereFailed =>
      'Odjava povsod ni uspela. Na tej napravi prijava še velja.';

  @override
  String get securityHubSigningOut => 'Odjavljanje';

  @override
  String get securityHubSignedOutHereUnconfirmed =>
      'Na tej napravi je odjava končana. Drugih naprav nismo mogli potrditi.';

  @override
  String get securityHubSignOutEverywherePasskeysNoteElsewhere =>
      'Tvoji ključi za dostop ostanejo. Tiste, ki jih ne prepoznaš, odstrani na app.kubus.site v brskalniku, ki podpira ključe za dostop.';

  @override
  String get securityHubSignOutEverywherePasskeysUnknownNoteElsewhere =>
      'Če imaš ključe za dostop, ostanejo. Tiste, ki jih ne prepoznaš, odstrani na app.kubus.site v brskalniku, ki podpira ključe za dostop.';

  @override
  String get securityHubAccountSignInPasskey =>
      'Ključ za dostop za prijavo v račun';

  @override
  String get securityHubWalletRecoveryPasskey =>
      'Passkey za obnovitev denarnice';

  @override
  String get securityHubEncryptedServerBackup => 'Šifrirana varnostna kopija';

  @override
  String get securityHubRecoveryPhrase => 'Obnovitvena fraza';

  @override
  String get securityHubAddWalletRecoveryPasskey =>
      'Dodaj passkey za obnovitev denarnice';

  @override
  String get securityHubManageWalletRecoveryPasskeys =>
      'Upravljaj passkeyje za obnovitev denarnice';

  @override
  String get securityHubRemoveWalletRecoveryPasskeyTitle =>
      'Odstrani passkey za obnovitev denarnice?';

  @override
  String get securityHubWalletRecoveryPasskeyRemovedToast =>
      'Passkey za obnovitev denarnice je odstranjen.';

  @override
  String get securityHubWalletRecoveryPasskeyRemoveFailedToast =>
      'Passkeyja za obnovitev denarnice ni bilo mogoče odstraniti. Poskusi znova.';

  @override
  String get securityHubPasskeyAlreadyRegistered =>
      'Ta ključ za dostop je že registriran.';

  @override
  String get securityHubBrowserPromptCancelledOrTimedOut =>
      'Poziv brskalnika je bil preklican ali je potekel.';

  @override
  String get securityHubPasskeyOriginNotAllowed =>
      'Ta naslov aplikacije ni dovoljen za ključe za dostop. Odpri uradno aplikacijo in poskusi znova.';

  @override
  String get securityHubPasskeySetupIncomplete =>
      'Podatki za nastavitev ključa za dostop niso popolni. Poskusi znova.';

  @override
  String get securityHubPasskeyRequestExpired =>
      'Zahteva za ključ za dostop je potekla. Začni znova.';

  @override
  String get securityHubPasskeyCredentialNotFound =>
      'Ta ključ za dostop ni več registriran v računu.';

  @override
  String get securityHubPasskeyVerificationFailed =>
      'Ključa za dostop ni bilo mogoče preveriti. Poskusi znova.';

  @override
  String get securityHubPasskeyTemporarilyUnavailable =>
      'Storitev za ključe za dostop trenutno ni na voljo. Kmalu poskusi znova.';

  @override
  String get securityHubStatusSecured => 'Zavarovano';

  @override
  String get securityHubStatusRecommended => 'Priporočeno';

  @override
  String get securityHubStatusFailed => 'Neuspešno';

  @override
  String get securityHubStatusDestructive => 'Nevarno';

  @override
  String get securityHubStatusActive => 'Aktivno';

  @override
  String get securityHubStatusMissing => 'Manjka';

  @override
  String get securityHubStatusLinked => 'Povezano';

  @override
  String get securityHubStatusChecked => 'Preverjeno';

  @override
  String get securityHubStatusReady => 'Pripravljeno';

  @override
  String get securityHubStatusReadOnly => 'Samo za branje';

  @override
  String get securityHubBackUpOffline => 'Shrani brez povezave';

  @override
  String get securityHubEnableBiometrics => 'Omogoči biometrijo';

  @override
  String get securityHubVerifyBackup => 'Preveri';

  @override
  String get securityHubSavePin => 'Shrani PIN';

  @override
  String get securityHubSetPin => 'Nastavi PIN';

  @override
  String get securityHubSetLocalPin => 'Nastavi lokalni PIN';

  @override
  String get securityHubBiometricUnlock => 'Biometrično odklepanje';

  @override
  String get securityHubBiometricUnlockEnabled =>
      'Biometrično odklepanje je omogočeno.';

  @override
  String get securityHubBiometricsUnavailable =>
      'Biometrija na tej napravi ni na voljo.';

  @override
  String get securityHubBiometricApprovalFailed =>
      'Biometrična potrditev ni uspela.';

  @override
  String get securityHubAuthenticationFailed =>
      'Preverjanje identitete ni uspelo.';

  @override
  String get securityHubActionFailed => 'Dejanje ni uspelo. Poskusi znova.';

  @override
  String get securityHubWalletAccess => 'Dostop do denarnice';

  @override
  String get securityHubWalletAccessState => 'Stanje dostopa do denarnice';

  @override
  String get securityHubLocalSigner => 'Lokalni podpisnik';

  @override
  String get securityHubLocalSignerReady => 'Lokalni podpisnik je pripravljen';

  @override
  String get securityHubSecurityKey => 'Varnostni ključ';

  @override
  String get securityHubSetUpBackupFirst => 'Najprej nastavi kopijo';

  @override
  String get securityHubUpdateBackup => 'Posodobi kopijo';

  @override
  String get securityHubSaveEncryptedBackup => 'Shrani šifrirano kopijo';

  @override
  String get securityHubRestoreAccess => 'Obnovi dostop';

  @override
  String get securityHubAddAccountPasskey => 'Dodaj ključ za dostop do računa';

  @override
  String get securityHubAccountPasskeyAdded =>
      'Ključ za dostop za prijavo v račun je dodan.';

  @override
  String get securityHubAccountPasskeyRemoved =>
      'Ključ za dostop za prijavo v račun je odstranjen.';

  @override
  String get securityHubRemoveAccountPasskeyTitle =>
      'Odstraniti ključ za dostop za prijavo v račun?';

  @override
  String get securityHubSecureThisDevice => 'Zavaruj to napravo';

  @override
  String get securityHubConfirmRequired => 'Potrditev je potrebna';

  @override
  String get securityHubNever => 'Nikoli';

  @override
  String get securityHubLastUsedNever => 'Nazadnje uporabljen: nikoli';

  @override
  String get securityHubLinkedDevice => 'Povezana naprava';

  @override
  String get securityHubRecoveryAvailable => 'Obnova je na voljo';

  @override
  String get securityHubAccountOnly => 'Samo račun';

  @override
  String get securityHubCurrentAccountWallet => 'Trenutna denarnica računa';

  @override
  String get securityHubNoWallet => 'Ni denarnice';

  @override
  String get securityHubLocalSecuritySettingsUnavailable =>
      'Lokalne varnostne nastavitve trenutno niso na voljo.';

  @override
  String get securityHubWalletSecurityStatusRefreshFailed =>
      'Varnostnega stanja denarnice ni bilo mogoče osvežiti.';

  @override
  String get securityHubEncryptedBackupStatusRefreshFailed =>
      'Stanja šifrirane kopije denarnice ni bilo mogoče osvežiti.';

  @override
  String get securityHubAccountPasskeyStatusUnavailable =>
      'Stanje ključa za dostop za prijavo v račun trenutno ni na voljo.';

  @override
  String get securityHubWalletRecoveryPasskeyDefaultName =>
      'Passkey za obnovo denarnice';

  @override
  String get securityHubWalletRecoveryPasskeyDescription =>
      'Služi za obnovo lokalnega dostopa do denarnice iz šifrirane kopije.';

  @override
  String get securityHubAccountSignInDescription =>
      'Uporabi ga za prijavo brez e-pošte, Googla ali podpisa z denarnico.';

  @override
  String get securityHubAccountSignInStoreDescription =>
      'Uporabi ga za prijavo brez e-pošte ali Googla.';

  @override
  String get securityHubPinDescription =>
      'Varuje občutljiva dejanja z računom in denarnico na tej napravi.';

  @override
  String get securityHubPinStoreDescription =>
      'Varuje občutljiva dejanja z računom na tej napravi.';

  @override
  String get securityHubCreateBackupDescription =>
      'Izberi obnovitveno geslo. Z njim se kopija denarnice odklene na novi napravi.';

  @override
  String get securityHubVerifyBackupDescription =>
      'Vnesi obnovitveno geslo, da preveriš, ali se ta kopija lahko odklene lokalno.';

  @override
  String get securityHubBiometricUnlockPromptDescription =>
      'Omogoči biometrično odklepanje na tej napravi ali ga zaenkrat preskoči.';

  @override
  String get securityHubEncryptedBackupDescription =>
      'Ustvari šifrirano kopijo, zaščiteno z geslom, za obnovo.';

  @override
  String get securityHubRecoveryPhraseOfflineDescription =>
      'Preden se zaneseš na to denarnico, obnovitveno frazo shrani brez povezave.';

  @override
  String get securityHubDeleteBackupRowDescription =>
      'Odstrani šifrirano strežniško kopijo za trenutno denarnico.';

  @override
  String get securityHubDeleteBackupDialogBody =>
      'To odstrani šifrirano strežniško kopijo za trenutno denarnico. Obnovitveno frazo hrani varno brez povezave.';

  @override
  String get securityHubRemoveWalletRecoveryPasskeyBody =>
      'Ta passkey za napravo ne bo več odklepal šifrirane kopije denarnice.';

  @override
  String get securityHubRemoveRecoveryPasskeyAction =>
      'Odstrani passkey za obnovo';

  @override
  String get securityHubRemoveAccountPasskeyBody =>
      'Ta ključ za dostop se ne bo več uporabljal za prijavo v art.kubus na tem računu.';

  @override
  String get securityHubRestoreSigningBeforeTransfers =>
      'Pred prenosi obnovi podpisovanje';

  @override
  String get securityHubEncryptedBackupRestoreDescription =>
      'Šifrirana kopija lahko obnovi lokalni dostop do denarnice.';

  @override
  String get securityHubEncryptedBackupAvailableDescription =>
      'Šifrirana kopija denarnice je na voljo za obnovo.';

  @override
  String get securityHubEncryptedBackupDisabledDescription =>
      'Šifrirana kopija denarnice je v tej različici onemogočena.';

  @override
  String get securityHubSetUpLocalUnlockDescription =>
      'Pred občutljivimi dejanji z denarnico in računom nastavi lokalno odklepanje.';

  @override
  String get securityHubSetUpLocalUnlockStepsDescription =>
      'Pred nadaljevanjem nastavi lokalno odklepanje, passkeye in obnovo denarnice.';

  @override
  String get securityHubSummaryDescription =>
      'Prijavo v račun, odklepanje naprave, dostop do denarnice, šifrirane kopije in obnovitvene poverilnice upravljaj na enem mestu.';

  @override
  String get securityHubLocalWalletCanSign =>
      'Lokalna denarnica lahko podpisuje';

  @override
  String get securityHubLocalWalletSignerAvailable =>
      'Lokalni podpisnik denarnice je na tej napravi na voljo.';

  @override
  String get securityHubNoLocalSignerAvailable =>
      'Na tej napravi lokalni podpisnik ni na voljo.';

  @override
  String get securityHubNoExternalSignerConnected =>
      'Zunanji podpisnik denarnice ni povezan.';

  @override
  String get securityHubNoRecoveryPhraseActionRequired =>
      'Trenutno ni potrebno nobeno dejanje z obnovitveno frazo.';

  @override
  String get securityHubNoWalletConnectedOnDevice =>
      'Na tej napravi ni povezane denarnice.';

  @override
  String get securityHubNoWalletRecoveryPasskeys =>
      'Ni registriranih passkeyjev za obnovo denarnice.';

  @override
  String get securityHubPinStaysOnDevice =>
      'PIN ostane na tej napravi in varuje občutljiva dejanja z denarnico.';

  @override
  String get securityHubPrfSupported => 'PRF je podprt';

  @override
  String get securityHubPrfNotSupported => 'PRF ni podprt';

  @override
  String get securityHubRecoveryMaterialEncrypted =>
      'Obnovitveni podatki so šifrirani';

  @override
  String get securityHubNoEncryptedRecoveryMaterial =>
      'Ni šifriranih obnovitvenih podatkov';

  @override
  String get securityHubWalletRecoveryPasskeyUnfinished =>
      'Ta ključ ni bil dokončan in ne more odpreti varnostne kopije.';

  @override
  String get securityHubSignInRecoverySeparate =>
      'Prijava in obnova denarnice se upravljata ločeno';

  @override
  String get securityHubPrfUnsupportedBrowser =>
      'Ta brskalnik ne podpira PRF za obnovo denarnice.';

  @override
  String get securityHubThisDeviceCanSign =>
      'Ta naprava lahko podpisuje dejanja z denarnico.';

  @override
  String get securityHubWalletAccessReadOnlyOrNotConnected =>
      'Dostop do denarnice je samo za branje ali ni povezan.';

  @override
  String securityHubWalletRecoveryPasskeyAdded(Object passkeyName) {
    return 'Passkey za obnovo denarnice \"$passkeyName\" je dodan.';
  }

  @override
  String securityHubCreatedOn(Object date) {
    return 'Ustvarjeno $date';
  }

  @override
  String securityHubCreatedAndLastUsed(
      Object createdDate, Object lastUsedDate) {
    return 'Ustvarjeno $createdDate. Nazadnje uporabljeno $lastUsedDate.';
  }

  @override
  String securityHubLastUsedOn(Object date) {
    return 'Nazadnje uporabljeno $date';
  }

  @override
  String securityHubLastVerifiedOn(Object date) {
    return 'Nazadnje preverjeno $date';
  }

  @override
  String securityHubPasskeyStatusSummary(
      Object lastActivity, Object prfLabel, Object recoveryMaterial) {
    return '$lastActivity. $prfLabel. $recoveryMaterial.';
  }

  @override
  String securityHubPasskeyCounts(int accountCount, int recoveryCount) {
    return '$accountCount za račun / $recoveryCount za obnovo';
  }

  @override
  String securityHubRegisteredCount(int count) {
    return 'Registrirano: $count';
  }

  @override
  String securityHubPasskeyPurpose(Object purpose) {
    return 'Namen: $purpose';
  }

  @override
  String securityHubPasskeyPurposePrfCapable(Object purpose) {
    return 'Namen: $purpose - podpira PRF';
  }

  @override
  String securityHubExternalWalletHelper(Object walletName) {
    return 'Zunanja denarnica: $walletName';
  }

  @override
  String get securityHubExternalWalletConnected =>
      'Zunanja denarnica je povezana.';

  @override
  String get securityHubExternalSignerConnected =>
      'Zunanji podpisnik je povezan';

  @override
  String get securityHubDeleteBackupAction => 'Izbriši kopijo';

  @override
  String get securityHubBiometricUnlockDescription =>
      'Uporablja biometrično potrditev te naprave, potem ko obstaja lokalni PIN.';

  @override
  String get walletRecoveryFallbackTitle => 'Obnovi dostop do denarnice';

  @override
  String get walletRecoveryPasskeyFailedTitle =>
      'Obnova s passkeyjem ni uspela';

  @override
  String get walletRecoveryPasskeyUnavailableTitle =>
      'Obnova s passkeyjem ni na voljo';

  @override
  String get walletRecoveryPasswordFailedTitle => 'Obnovitveno geslo ni uspelo';

  @override
  String get walletRecoveryNoBackupTitle => 'Šifrirana kopija ni najdena';

  @override
  String get walletRecoveryFallbackDescription =>
      'Izberi drug način za obnovo podpisovanja denarnice na tej napravi.';

  @override
  String get walletRecoveryPasskeyUnavailableDeviceDescription =>
      'Passkey ni na voljo na tej napravi. Poskusi obnoviti dostop do denarnice z obnovitvenim geslom ali obnovitveno frazo.';

  @override
  String get walletRecoveryUsePasswordAction => 'Uporabi obnovitveno geslo';

  @override
  String get walletRecoveryImportPhraseAction => 'Uvozi obnovitveno frazo';

  @override
  String get walletRecoveryContinueReadOnlyAction => 'Nadaljuj brez denarnice';

  @override
  String get walletRecoveryReadOnlyDescription =>
      'Še vedno lahko brskaš po računu, vendar bodo dejanja denarnice zaklenjena, dokler ne obnoviš podpisnika.';

  @override
  String get walletRecoveryPhraseMustMatchDescription =>
      'Uvožena obnovitvena fraza se mora ujemati z denarnico računa.';

  @override
  String get walletRecoveryPhraseOtherWalletDescription =>
      'Ta obnovitvena fraza pripada drugi denarnici.';

  @override
  String get walletRecoveryPhraseLabel => 'Obnovitvena fraza';

  @override
  String get walletBackupProtectionAddPasskeyTitle => 'Dodaj passkey';

  @override
  String get walletBackupProtectionPasskeyNameLabel => 'Ime passkeyja';

  @override
  String get walletBackupProtectionAddPasskeyDescription =>
      'Passkeyju dodaj oznako za poznejše prepoznavanje naprave ali brskalnika.';

  @override
  String get walletBackupProtectionDefaultPasskeyName => 'Ta naprava';

  @override
  String get walletBackupProtectionAddPasskeyAction => 'Dodaj passkey';

  @override
  String walletBackupProtectionPasskeyAddedToast(Object passkey) {
    return 'Passkey \"$passkey\" je dodan.';
  }

  @override
  String get walletBackupProtectionStoredPasskeyLabel => 'Shranjeni passkey';

  @override
  String walletBackupProtectionPasskeyTransports(Object transports) {
    return 'Prenosi: $transports';
  }

  @override
  String get walletBackupBannerTitle => 'Varnostno shrani obnovitveno frazo';

  @override
  String get walletBackupBannerSubtitle =>
      'Varno jo shrani brez povezave. Potrebuješ jo za obnovitev denarnice in dolgoročni dostop.';

  @override
  String get walletBackupBannerAction => 'Shrani zdaj';

  @override
  String get walletReconnectSuccessToast => 'Seja denarnice je obnovljena.';

  @override
  String get walletReconnectReadOnlyToast =>
      'Seja je osvežena. Podpisovanje v tej napravi še vedno ni na voljo.';

  @override
  String get walletReconnectManualRequiredToast =>
      'Za podpisovanje se znova poveži prek ponudnika denarnice.';

  @override
  String get walletSwapTitle => 'Zamenjava žetonov';

  @override
  String get walletSwapTemporarilyDisabledTitle =>
      'Zamenjava je začasno nedosegljiva';

  @override
  String get walletSwapTemporarilyDisabledDescription =>
      'Zamenjava žetonov je v tej različici aplikacije izključena. Še vedno lahko uporabljaš Pošlji in Prejmi, polni potek zamenjave pa lahko kasneje znova omogočimo.';

  @override
  String get walletSwapSwitchTokensTooltip => 'Zamenjaj žetona';

  @override
  String get walletSwapNoTokensTitle => 'Trenutno še ni žetonov za zamenjavo';

  @override
  String get walletSwapNoTokensDescription =>
      'Dodaj sredstva ali prejmi žetone, da omogočiš zamenjave. Ko boš imel podprta sredstva, se bodo tukaj prikazala samodejno.';

  @override
  String get walletSwapYouPayLabel => 'Plačaš';

  @override
  String get walletSwapYouReceiveLabel => 'Prejmeš';

  @override
  String get walletSwapMaxAction => 'MAKS';

  @override
  String get walletSwapAmountPlaceholder => '0.0';

  @override
  String get walletSwapSelectTokenAction => 'Izberi';

  @override
  String walletSwapBalanceLabel(Object balance) {
    return 'Stanje: $balance';
  }

  @override
  String get walletSwapInvalidAmountTitle => 'Neveljaven znesek';

  @override
  String get walletSwapRouteUnavailableTitle => 'Poti ni bilo mogoče pridobiti';

  @override
  String get walletSwapSearchingRouteLabel =>
      'Iščem najboljšo pot na Jupiterju…';

  @override
  String get walletSwapEnterAmountTitle => 'Vnesi znesek';

  @override
  String get walletSwapEnterAmountDescription =>
      'Ko vneseš znesek, bomo pridobili žive ponudbe s provizijami in minimalnim prejemom.';

  @override
  String get walletSwapQuotePreviewTitle => 'Predogled ponudbe';

  @override
  String get walletSwapQuoteSidebarTitle => 'Podrobnosti ponudbe';

  @override
  String get walletSwapQuoteSidebarSubtitle =>
      'Pot, zdrs in izhodni znesek se posodabljajo ob vsaki spremembi.';

  @override
  String get walletSwapRecentPairsTitle => 'Nedavni pari';

  @override
  String get walletSwapRecentPairsSubtitle =>
      'Vrni se na nedavne poti brez ponovne sestave obrazca.';

  @override
  String walletSwapRecentPairSubtitle(Object amount, Object date) {
    return '$amount • $date';
  }

  @override
  String get walletSwapSecuritySubtitle =>
      'Izvedba zamenjave je še vedno odvisna od dostopa do denarnice in stanja obnove.';

  @override
  String get walletSwapEstimatedOutputLabel => 'Ocenjen izhod';

  @override
  String get walletSwapMinReceivedLabel => 'Najmanj prejeto (po zdrsu)';

  @override
  String get walletSwapPriceImpactLabel => 'Vpliv na ceno';

  @override
  String get walletSwapSlippageLabel => 'Zdrs';

  @override
  String get walletSwapProtocolFeeLabel => 'Provizija protokola';

  @override
  String walletSwapProtocolFeeValue(Object percent) {
    return '$percent% se uporabi za izhodni žeton';
  }

  @override
  String get walletSwapRouteFallbackLabel => 'Pot';

  @override
  String get walletSwapSlippageToleranceLabel => 'Toleranca zdrsa';

  @override
  String get walletSwapEnterAmountCta => 'Vnesi znesek';

  @override
  String walletSwapSubmitLabel(Object fromToken, Object toToken) {
    return 'Zamenjaj $fromToken → $toToken';
  }

  @override
  String get walletSwapNoHistoryTitle => 'Zamenjav še ni';

  @override
  String get walletSwapNoHistoryDescription =>
      'Izvedene zamenjave se bodo tukaj prikazale s podrobnim stanjem, ko bodo zaključene.';

  @override
  String get walletSwapPositiveAmountError => 'Vnesi pozitiven znesek';

  @override
  String get walletSwapPositiveAmountDetailedError =>
      'Vnesi znesek, večji od nič';

  @override
  String get walletSwapSelectTokensError => 'Za nadaljevanje izberi oba žetona';

  @override
  String get walletSwapDifferentTokensError => 'Izberi dva različna žetona';

  @override
  String walletSwapSubmittedToast(Object fromToken, Object toToken) {
    return 'Zamenjava oddana: $fromToken → $toToken';
  }

  @override
  String walletSwapSubmittedToastWithSignature(
      Object fromToken, Object toToken, Object signature) {
    return 'Zamenjava oddana: $fromToken → $toToken. Tx: $signature';
  }

  @override
  String walletTransactionConfirmationsLabel(int count) {
    return '$count potrditev';
  }

  @override
  String get walletTransactionExplorerAction => 'Odpri raziskovalec';

  @override
  String get walletTransactionSignatureLabel => 'ID transakcije';

  @override
  String get walletTransactionFromLabel => 'Od';

  @override
  String get walletTransactionToLabel => 'Za';

  @override
  String get walletTransactionCounterpartyLabel => 'Nasprotna stran';

  @override
  String get walletTransactionSlotLabel => 'Slot';

  @override
  String get walletTransactionFinalityLabel => 'Finalnost';

  @override
  String get walletTransactionNetworkFeeLabel => 'Omrežnina';

  @override
  String get walletTransactionAssetChangesLabel => 'Spremembe sredstev';

  @override
  String get walletTransactionRelatedActionsLabel => 'Povezana dejanja';

  @override
  String get walletTransactionCopiedToast => 'ID transakcije je kopiran.';

  @override
  String get walletTransactionExplorerUnavailableToast =>
      'Raziskovalca ni mogoče odpreti.';

  @override
  String get walletTransactionFeeTransferTitle => 'Prenos provizije';

  @override
  String get walletTransactionMovedTitle => 'Premaknjeno';

  @override
  String walletTransactionSwapSubtitle(Object fromToken, Object toToken) {
    return '$fromToken v $toToken';
  }

  @override
  String get walletTransactionStatusSubmitted => 'Oddano';

  @override
  String get walletTransactionStatusPending => 'V teku';

  @override
  String get walletTransactionStatusConfirmed => 'Potrjeno';

  @override
  String get walletTransactionStatusFinalized => 'Finalizirano';

  @override
  String get walletTransactionStatusFailed => 'Neuspelo';

  @override
  String get walletTransactionFinalityUnknown => 'Neznano';

  @override
  String get walletTransactionFinalityProcessed => 'Obdelano';

  @override
  String get walletTransactionFinalityConfirmed => 'Potrjeno';

  @override
  String get walletTransactionFinalityFinalized => 'Finalizirano';

  @override
  String get walletTransactionCopySignatureTooltip => 'Kopiraj ID transakcije';

  @override
  String walletSwapFailedToast(Object message) {
    return 'Zamenjava ni uspela: $message';
  }

  @override
  String walletSwapTokenOptionSubtitle(Object symbol, Object balance) {
    return '$symbol • Stanje $balance';
  }

  @override
  String get manageMarkersTitle => 'Označevalci';

  @override
  String get manageMarkersCardSubtitle =>
      'Ustvari, objavi in uredi svoje označevalce na zemljevidu';

  @override
  String get manageMarkersQuickActionSubtitle =>
      'Ustvari, objavi in uredi označevalce';

  @override
  String get manageMarkersSearchHint => 'Išči označevalce';

  @override
  String get manageMarkersDrawingOnMap => 'Risba na zemljevidu';

  @override
  String get manageMarkersNotLinked => 'Ni povezano. Izberi zapis.';

  @override
  String manageMarkersDrawingNumber(int number) {
    return 'Risba $number';
  }

  @override
  String get manageMarkersRefreshTooltip => 'Osveži';

  @override
  String get manageMarkersStatusDraft => 'Osnutek';

  @override
  String get manageMarkersStatusPublic => 'Javno';

  @override
  String get manageMarkersStatusPrivate => 'Zasebno';

  @override
  String get manageMarkersEmptyTitle => 'Ni še označevalcev';

  @override
  String get manageMarkersEmptySubtitle =>
      'Na zemljevid postavi delo, kraj ali dogodek.';

  @override
  String get manageMarkersSelectTitle => 'Izberi označevalec';

  @override
  String get manageMarkersSelectSubtitle =>
      'Izberi označevalec s seznama ali ustvari novega.';

  @override
  String get manageMarkersLoadFailedTitle => 'Označevalcev ni mogoče naložiti';

  @override
  String get manageMarkersLoadFailedSubtitle =>
      'Preveri povezavo in poskusi znova.';

  @override
  String get manageMarkersRetryButton => 'Poskusi znova';

  @override
  String get manageMarkersNewButton => 'Nov označevalec';

  @override
  String get manageMarkersEditTitle => 'Uredi označevalec';

  @override
  String get manageMarkersCloseTooltip => 'Zapri';

  @override
  String get manageMarkersCreateButton => 'Ustvari';

  @override
  String get manageMarkersSaveButton => 'Shrani';

  @override
  String get manageMarkersSaveFailed => 'Shranjevanje označevalca ni uspelo';

  @override
  String get manageMarkersCreatedToast => 'Označevalec ustvarjen';

  @override
  String get manageMarkersUpdatedToast => 'Označevalec posodobljen';

  @override
  String get manageMarkersDeleteConfirmTitle => 'Izbrišem označevalec?';

  @override
  String get manageMarkersDeleteConfirmBody => 'Tega ni mogoče razveljaviti.';

  @override
  String get manageMarkersDeleteButton => 'Izbriši';

  @override
  String get manageMarkersCancelButton => 'Prekliči';

  @override
  String get manageMarkersDeleteFailed => 'Brisanje označevalca ni uspelo';

  @override
  String get manageMarkersDeletedToast => 'Označevalec izbrisan';

  @override
  String get manageMarkersActivationRadiusLabel => 'Aktivacijski radij (m)';

  @override
  String get manageMarkersPublishedToggleTitle => 'Objavljeno';

  @override
  String get manageMarkersRequiresProximityTitle => 'Zahteva bližino';

  @override
  String get manageMarkersRequiresProximitySubtitle =>
      'Uporabnik mora biti blizu označevalca za aktivacijo AR';

  @override
  String get manageMarkersSearchNoResults => 'Ni rezultatov';

  @override
  String get manageMarkersPickArtworkSentence => 'Izberi umetnino.';

  @override
  String get manageMarkersPickStreetArtSentence => 'Izberi ulično umetnino.';

  @override
  String get manageMarkersPickExhibitionSentence => 'Izberi razstavo.';

  @override
  String get manageMarkersPickInstitutionSentence => 'Izberi institucijo.';

  @override
  String get manageMarkersPickEventSentence => 'Izberi dogodek.';

  @override
  String get manageMarkersPickGroupSentence => 'Izberi skupino.';

  @override
  String get manageMarkersPickMiscSentence => 'Izberi drugo lokacijo.';

  @override
  String get manageMarkersSearchSubjectsHint => 'Išči subjekte';

  @override
  String get manageMarkersPickArAssetTitle => 'Izberi AR sredstvo';

  @override
  String get manageMarkersSearchArAssetsHint => 'Išči AR sredstva';

  @override
  String get manageMarkersClearSelectionTooltip => 'Počisti izbor';

  @override
  String get artworkCommentAddButton => 'Dodaj komentar';

  @override
  String get artworkCommentAddTitle => 'Dodaj komentar';

  @override
  String get artworkCommentAddHint => 'Deli svoje misli o tej umetnini...';

  @override
  String get artworkCommentPostButton => 'Objavi komentar';

  @override
  String get artworkCommentAddedToast => 'Komentar je dodan!';

  @override
  String get profilePostsEmptySentence => 'Objav še ni.';

  @override
  String get profileFieldOfWorkLabel => 'Področje dela';

  @override
  String get profileYearsActiveLabel => 'Leta delovanja';

  @override
  String profileYearsActiveValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count let',
      few: '$count leta',
      two: '$count leti',
      one: '$count leto',
    );
    return '$_temp0';
  }

  @override
  String get manageMarkersPickArAssetPlaceholder => 'Izberi AR sredstvo';

  @override
  String get commonExhibition => 'Razstava';

  @override
  String get commonCollection => 'Zbirka';

  @override
  String get commonInstitution => 'Institucija';

  @override
  String get badgeArtistLabel => 'Umetnik';

  @override
  String get badgeInstitutionLabel => 'Institucija';

  @override
  String get commonDetails => 'Podrobnosti';

  @override
  String communitySubjectLinkedLabel(Object subjectType) {
    return 'Povezano: $subjectType';
  }

  @override
  String get communitySubjectSelectTitle => 'Poveži predmet';

  @override
  String get communitySubjectSelectPrompt => 'Poveži vsebino';

  @override
  String get communitySubjectRemoveTooltip => 'Odstrani predmet';

  @override
  String get communitySubjectNoneLabel => 'Brez predmeta';

  @override
  String get communitySubjectPickerTitle => 'Izberi predmet';

  @override
  String get communitySubjectPickerSearchHint => 'Išči po imenu';

  @override
  String get communitySubjectPickerSearchPrompt =>
      'Začni tipkati za iskanje institucij';

  @override
  String get communitySubjectPickerLoadFailed =>
      'Ni mogoče naložiti predmetov.';

  @override
  String get communitySubjectPickerEmptyArtwork => 'Ni najdenih umetnin.';

  @override
  String get communitySubjectPickerEmptyExhibition => 'Ni najdenih razstav.';

  @override
  String get communitySubjectPickerEmptyCollection => 'Ni najdenih zbirk.';

  @override
  String get communitySubjectPickerEmptyInstitution =>
      'Ni najdenih institucij.';

  @override
  String get supportSectionTitle => 'Podpri';

  @override
  String get supportSectionSubtitle =>
      'Pomagaj nam graditi art.kubus. Vsaka donacija šteje.';

  @override
  String get supportSectionMoreInfo => 'Več informacij';

  @override
  String get supportMethodKofi => 'Ko-fi';

  @override
  String get supportMethodKofiHint => 'Podpora v velikosti kave';

  @override
  String get supportMethodPaypal => 'PayPal';

  @override
  String get supportMethodPaypalHint => 'Doniraj prek PayPala';

  @override
  String get supportMethodGithubSponsors => 'GitHub Sponsors';

  @override
  String get supportMethodGithubSponsorsHint => 'Podpri prek GitHuba';

  @override
  String get supportDialogTitle => 'Kaj omogoča tvoja podpora';

  @override
  String get supportDialogSubtitle =>
      'Tri ravni - vsaka je pomembna. Hvala, ker nam pomagaš graditi naprej.';

  @override
  String get supportTier5Amount => '5 €';

  @override
  String get supportTier5Body =>
      'Pomaga pokriti mesečne stroške infrastrukture.';

  @override
  String get supportTier15Amount => '15 €';

  @override
  String get supportTier15Body => 'Podpira stalne tedenske izboljšave.';

  @override
  String get supportTier50Amount => '50 €';

  @override
  String get supportTier50Body =>
      'Financira eno osredotočeno razvojno sejo (nova funkcija / popravki / posodobitve vsebin).';

  @override
  String get commonChange => 'Spremeni';

  @override
  String get commonOpen => 'Odpri';

  @override
  String get commonLoading => 'Nalagam';

  @override
  String get artworkPrivatePreviewDenied =>
      'Prijavite se z računom, ki si lahko ogleda ta osnutek.';

  @override
  String get artworkPrivatePreviewUnavailable => 'Ta predogled ni na voljo.';

  @override
  String get artworkPrivatePreviewRetry =>
      'Ta predogled je začasno nedosegljiv. Poskusi pozneje.';

  @override
  String get desktopShellNavHome => 'Domov';

  @override
  String get desktopShellNavExplore => 'Raziskuj';

  @override
  String get desktopShellNavConnect => 'Poveži';

  @override
  String get desktopShellNavMessages => 'Sporočila';

  @override
  String get desktopShellNavCreate => 'Ustvari';

  @override
  String get desktopShellNavOrganize => 'Organiziraj';

  @override
  String get desktopShellNavGovern => 'Upravljaj';

  @override
  String get desktopShellNavTrade => 'Digitalne izdaje';

  @override
  String get desktopShellNavNode => 'Node';

  @override
  String get desktopShellNavWeb3 => 'Infrastruktura';

  @override
  String get navigationScreenCreateAr => 'Ustvari AR';

  @override
  String get navigationScreenExploreMap => 'Raziskuj zemljevid';

  @override
  String get navigationScreenCommunity => 'Skupnost';

  @override
  String get navigationScreenProfile => 'Profil';

  @override
  String get navigationScreenMarketplace => 'Digitalne izdaje';

  @override
  String get navigationScreenWallet => 'Denarnica';

  @override
  String get navigationScreenAnalytics => 'Analitika';

  @override
  String get navigationScreenSettings => 'Nastavitve';

  @override
  String get navigationScreenMyStats => 'Moja statistika';

  @override
  String get navigationScreenAchievements => 'Značke';

  @override
  String get navigationScreenDaoHub => 'Skupnostno upravljanje';

  @override
  String get navigationScreenArtistStudio => 'Umetniški studio';

  @override
  String get navigationScreenInstitutionHub => 'Institucijsko središče';

  @override
  String get mobileNavMap => 'Zemljevid';

  @override
  String get mobileNavAr => 'AR';

  @override
  String get mobileNavCommunity => 'Skupnost';

  @override
  String get mobileNavHome => 'Domov';

  @override
  String get mobileNavProfile => 'Profil';

  @override
  String get mobileNavAccount => 'Račun';

  @override
  String get mobileNavSemanticLabel => 'Glavna navigacija';

  @override
  String mobileNavCommunityUnreadSemantics(int count) {
    return 'neprebranih vsebin: $count';
  }

  @override
  String desktopMessagesUnreadSemantics(int count) {
    return 'Neprebrana sporočila: $count';
  }

  @override
  String notificationDirectMessageTitle(String senderName) {
    return 'Novo sporočilo od uporabnika $senderName';
  }

  @override
  String get notificationDirectMessageEmptyBody => 'Imaš novo sporočilo.';

  @override
  String get notificationMessagesChannelName => 'Sporočila';

  @override
  String get messagesNotificationConversationUnavailable =>
      'Ta pogovor ni več na voljo.';

  @override
  String get desktopNavWalletEntry => 'Denarnica';

  @override
  String get daoHubAppBarTitle => 'Skupnostno upravljanje';

  @override
  String get labsDaoSemanticLabel => 'Skupnostno upravljanje';

  @override
  String get labsMarketplaceSemanticLabel => 'Digitalne izdaje';

  @override
  String get daoHubHeaderSubtitle =>
      'Eksperimentalno odločanje za umetnike, institucije in kulturno sodelovanje';

  @override
  String get daoHubInfoDialogTitle => 'Kako deluje skupnostno upravljanje';

  @override
  String get daoHubInfoDialogBody =>
      'Ta laboratorij skupnosti daje pregleden način za predlaganje, pregledovanje in razpravo o odločitvah platforme. KUB8 beleži sodelovanje in priznanje; ni finančna vrednost.';

  @override
  String get daoHubTabActiveProposals => 'Predlogi';

  @override
  String get daoHubTabVotingHistory => 'Zgodovina glasovanja';

  @override
  String get daoHubTabCreateProposal => 'Ustvari';

  @override
  String get daoHubTabTreasury => 'Zakladnica';

  @override
  String get daoHubTabDelegation => 'Delegiranje';

  @override
  String get daoCreateProposalTitle => 'Ustvari nov predlog';

  @override
  String get daoCreateProposalSubtitle =>
      'Oddaj predlog, o katerem bo skupnost glasovala';

  @override
  String get daoCreateProposalFieldTitleLabel => 'Naslov predloga';

  @override
  String get daoCreateProposalFieldTitleHint => 'Vnesi jasen, opisni naslov';

  @override
  String get daoCreateProposalFieldDescriptionHint =>
      'Dodaj podrobno razlago predloga';

  @override
  String get daoCreateProposalFieldVotingPeriodLabel =>
      'Obdobje glasovanja (dni)';

  @override
  String get daoCreateProposalFieldVotingPeriodHint =>
      'Koliko dni naj bo glasovanje odprto?';

  @override
  String get daoCreateProposalSubmitButtonLabel => 'Oddaj predlog';

  @override
  String get daoProposalCategoryPlatformUpdate => 'Posodobitev platforme';

  @override
  String get daoProposalCategoryNewFeature => 'Nova funkcija';

  @override
  String get daoProposalCategoryPolicyChange => 'Sprememba pravil';

  @override
  String get daoProposalCategoryTreasuryAllocation => 'Razporeditev zakladnice';

  @override
  String get daoProposalCategoryCommunityInitiative => 'Skupnostna pobuda';

  @override
  String get daoProposalCategoryTechnicalImprovement => 'Tehnična izboljšava';

  @override
  String get daoVoteResultPassed => 'Sprejeto';

  @override
  String get daoVoteResultFailed => 'Ni sprejeto';

  @override
  String get daoVotingHistoryInfoDateLabel => 'Datum';

  @override
  String get daoVotingHistoryInfoYourVoteLabel => 'Tvoj glas';

  @override
  String get daoVotingHistoryInfoParticipationLabel => 'Udeležba';

  @override
  String get daoVotingHistoryInfoYourVotingPowerLabel => 'Tvoja glasovalna moč';

  @override
  String get desktopGovernanceSidebarOverviewTitle => 'Pregled DAO';

  @override
  String get desktopGovernanceSidebarQuickActionsTitle => 'Hitre akcije';

  @override
  String get desktopGovernanceQuickActionCreateProposalTitle =>
      'Ustvari predlog';

  @override
  String get desktopGovernanceQuickActionCreateProposalSubtitle =>
      'Oddaj novo idejo za upravljanje';

  @override
  String get desktopGovernanceQuickActionVoteTitle => 'Glasuj o predlogih';

  @override
  String get desktopGovernanceQuickActionVoteSubtitle =>
      'Sodeluj pri upravljanju';

  @override
  String get desktopGovernanceQuickActionAnalyticsTitle => 'Analitika';

  @override
  String get desktopGovernanceQuickActionAnalyticsSubtitle =>
      'Oglej si uspešnost DAO';

  @override
  String get desktopGovernanceAnalyticsScreenTitle => 'DAO analitika';

  @override
  String get desktopGovernanceSidebarStatisticsTitle => 'DAO statistika';

  @override
  String get desktopGovernanceSidebarRecentActivityTitle => 'Nedavna aktivnost';

  @override
  String get desktopGovernanceAcquireKub8Hint =>
      'Gradi sodelovanje in priznanje za vključitev v upravljanje';

  @override
  String get profileEditTitle => 'Uredi profil';

  @override
  String get profileEditSaveChanges => 'Shrani spremembe';

  @override
  String get profileEditCoverImageClickToUpload =>
      'Klikni za nalaganje naslovne slike';

  @override
  String get profileEditCoverImageTapToAdd =>
      'Tapni za dodajanje naslovne slike';

  @override
  String profileEditCoverImageRecommendedSize(String size) {
    return 'Priporočena velikost: $size';
  }

  @override
  String get profileChangePictureLabel => 'Zamenjaj sliko';

  @override
  String get profileEditProfilePictureTitle => 'Profilna slika';

  @override
  String get profileEditBasicInformationTitle => 'Osnovni podatki';

  @override
  String get profileEditPublicProfileDetailsSubtitle =>
      'Podrobnosti javnega profila';

  @override
  String get profileEditUsernameLabel => 'Uporabniško ime';

  @override
  String get profileEditUsernameHint => 'Vnesi uporabniško ime';

  @override
  String get profileEditUsernameRequiredError => 'Uporabniško ime je obvezno';

  @override
  String get profileEditUsernameMinLengthError =>
      'Uporabniško ime mora imeti vsaj 3 znake';

  @override
  String get profileEditUsernameMaxLengthError =>
      'Uporabniško ime ima lahko največ 50 znakov';

  @override
  String get profileEditUsernameReservedError =>
      'To uporabniško ime je rezervirano. Izberi drugega.';

  @override
  String get profileEditUsernameTakenError =>
      'To uporabniško ime je že zasedeno. Izberi drugega.';

  @override
  String get profileEditUsernameInvalidError =>
      'Uporabi 3 do 50 malih črk, številk, pik, vezajev ali podčrtajev.';

  @override
  String get profileEditUsernameWalletLikeError =>
      'To je videti kot naslov denarnice. Izberi berljivo uporabniško ime.';

  @override
  String get authUsernameAlreadyTaken => 'Uporabniško ime je že zasedeno';

  @override
  String get profileEditDisplayNameLabel => 'Prikazno ime';

  @override
  String get profileEditDisplayNameHint => 'Vnesi prikazno ime';

  @override
  String get profileEditDisplayNameRequiredError => 'Prikazno ime je obvezno';

  @override
  String get profileEditBioLabel => 'Bio';

  @override
  String get profileEditBioHint => 'Povej nekaj o sebi...';

  @override
  String get profileEditSocialLinksTitle => 'Družabne povezave';

  @override
  String get profileEditSocialLinksSubtitle => 'Poveži svoje družabne profile';

  @override
  String get profileEditSocialHandleHint => 'ime';

  @override
  String get profileEditStillSaving => 'Še shranjujem. Počakaj trenutek.';

  @override
  String get profileEditSocialTwitterLabel => 'Twitter';

  @override
  String get profileEditSocialInstagramLabel => 'Instagram';

  @override
  String get profileEditSocialWebsiteLabel => 'Spletna stran';

  @override
  String get profileEditSocialWebsiteHint => 'example.com';

  @override
  String get profileEditSocialUrlInvalidError =>
      'Vnesi veljaven naslov spletne strani';

  @override
  String get profileEditArtistInformationTitle => 'Podatki o umetniku';

  @override
  String get profileEditArtistSpecialtiesLabel => 'Specialnosti';

  @override
  String get profileEditArtistSpecialtiesHint => 'npr. kiparstvo';

  @override
  String get profileEditArtistSpecialtiesHelper =>
      'Več specialnosti loči z vejicami';

  @override
  String get profileEditArtistYearsActiveLabel => 'Leta delovanja';

  @override
  String get profileEditArtistYearsActiveHint => 'npr. 8';

  @override
  String get profileEditArtistYearsActiveInvalidError =>
      'Vnesi veljavno število';

  @override
  String get profileEditInstitutionInformationTitle => 'Podatki o instituciji';

  @override
  String get profileEditInstitutionDetailsSubtitle =>
      'Podrobnosti o tvoji instituciji';

  @override
  String get profileEditArtistDetailsSubtitle =>
      'Dodatne podrobnosti o tvoji umetniški praksi';

  @override
  String get profileEditInstitutionFocusAreasLabel => 'Področja fokusa';

  @override
  String get profileEditInstitutionEstablishedYearLabel => 'Leto ustanovitve';

  @override
  String get profileEditPrivacyVisibilityTitle => 'Zasebnost in vidnost';

  @override
  String get profileEditPrivacyVisibilitySubtitle =>
      'Določi, kdo vidi tvojo vsebino';

  @override
  String get profileEditInstitutionAboutTitle => 'O instituciji';

  @override
  String get profileEditInstitutionAboutBody =>
      'Uporabi bio in družabne povezave zgoraj za opis institucije. Razstave in dogodke lahko upravljaš v Institucijskem središču.';

  @override
  String get profileEditVerifiedStatusTitle => 'Preverjen status';

  @override
  String get profileEditVerifiedArtistTitle => 'Preverjen status umetnika';

  @override
  String get profileEditVerifiedInstitutionTitle =>
      'Preverjen status institucije';

  @override
  String get profileEditVerifiedArtistSubtitle =>
      'Tvoj status umetnika potrdi DAO';

  @override
  String get profileEditVerifiedInstitutionSubtitle =>
      'Status tvoje institucije potrdi DAO';

  @override
  String get profileEditVerifiedArtistReview =>
      'Tvoj status umetnika potrdimo po pregledu.';

  @override
  String get profileEditVerifiedInstitutionReview =>
      'Status tvoje institucije potrdimo po pregledu.';

  @override
  String get profileEditProfileUpdatedToast => 'Profil uspešno posodobljen!';

  @override
  String get profileEditPrivacySaveFailedToast =>
      'Profil je shranjen, nastavitev zasebnosti pa ne. Poskusi znova v Nastavitvah.';

  @override
  String get profileEditErrorToast => 'Nekaj je šlo narobe. Poskusi znova.';

  @override
  String get profileEditNoWalletUploadAvatarToast =>
      'Najprej se prijavi; dostop do denarnice je potreben samo za dejanja profila, vezana nanjo.';

  @override
  String get profileEditNoWalletUploadCoverToast =>
      'Najprej se prijavi; dostop do denarnice je potreben samo za dejanja profila, vezana nanjo.';

  @override
  String get profileEditAvatarCopiedToClipboardToast =>
      'URL avatarja kopiran v odložišče';

  @override
  String get profileEditAvatarUploadedSavedToast =>
      'Avatar naložen in shranjen!';

  @override
  String get profileEditAvatarUploadedLocalToast =>
      'Avatar naložen lokalno (shranjevanje ni uspelo)';

  @override
  String get profileEditAvatarUploadFailedToast =>
      'Nalaganje avatarja ni uspelo. Poskusi znova.';

  @override
  String get profileEditAvatarUploadTimeoutToast =>
      'Nalaganje profilne slike je poteklo. Poskusi z manjšo sliko ali znova.';

  @override
  String get profileEditErrorSignInAgainToast =>
      'Seja je potekla. Znova se prijavi, da shraniš profil.';

  @override
  String get profileEditErrorOwnershipMismatchToast =>
      'Ta profil pripada drugemu računu. Prijavi se z lastniškim računom in poskusi znova.';

  @override
  String get profileEditAvatarErrorTooLargeToast =>
      'Ta slika je prevelika. Izberi manjšo sliko in poskusi znova.';

  @override
  String get profileEditAvatarErrorUnsupportedTypeToast =>
      'Ta format slike ni podprt. Izberi sliko JPG, PNG, WebP ali GIF.';

  @override
  String get profileEditAvatarErrorRateLimitedToast =>
      'Trenutno je preveč nalaganj. Počakaj trenutek in poskusi znova.';

  @override
  String get profileEditCoverUploadedSavedToast => 'Naslovna slika naložena!';

  @override
  String get profileEditCoverUploadedLocalToast =>
      'Naslovna slika naložena lokalno';

  @override
  String get profileEditCoverUploadFailedToast =>
      'Nalaganje naslovne slike ni uspelo. Poskusi znova.';

  @override
  String get profileEditCoverUploadTimeoutToast =>
      'Nalaganje naslovne slike je poteklo. Poskusi z manjšo sliko ali znova.';

  @override
  String get profileEditSaveTimeoutToast =>
      'Shranjevanje profila je poteklo. Povezava je morda počasna. Poskusi znova.';

  @override
  String get profileEditPickImageFailedToast =>
      'Slike ni bilo mogoče izbrati. Poskusi znova.';

  @override
  String get profileEditUploadDebugInfoTitle =>
      'Razhroščevalni podatki nalaganja';

  @override
  String get profileEditUploadDebugInfoCopiedToast =>
      'Razhroščevalni podatki kopirani v odložišče';

  @override
  String get desktopCommunityTabDiscover => 'Odkrij';

  @override
  String get desktopCommunityTabFollowing => 'Slediš';

  @override
  String get desktopCommunityTabGroups => 'Skupine';

  @override
  String get desktopCommunityTabArt => 'Umetnost';

  @override
  String get desktopCommunityHeaderTitle => 'Skupnost';

  @override
  String get desktopCommunityHeaderSubtitle =>
      'Poveži se z ustvarjalci, institucijami in skupnostjo';

  @override
  String get desktopCommunitySearchHint => 'Išči objave, uporabnike, oznake...';

  @override
  String get desktopCommunitySearchMinCharsHint =>
      'Za iskanje vpiši vsaj 2 znaka';

  @override
  String get desktopCommunitySearchNoResults => 'Ni rezultatov';

  @override
  String get desktopCommunityFilterAllPosts => 'Vse objave';

  @override
  String get desktopCommunityFilterFollowing => 'Slediš';

  @override
  String get desktopCommunityFilterArOnly => 'Samo AR';

  @override
  String get desktopCommunitySortPopularity => 'Priljubljenost';

  @override
  String get desktopCommunitySortRecent => 'Najnovejše';

  @override
  String get desktopCommunitySortHybrid => 'Mešano';

  @override
  String get desktopCommunityShow => 'Prikaži';

  @override
  String get desktopCommunityYourGroups => 'Tvoje skupine';

  @override
  String get desktopCommunityNewGroup => 'Nova skupina';

  @override
  String get desktopCommunityComingUp => 'Kmalu';

  @override
  String get desktopCommunityNoAr =>
      'Tukaj še ni objav z obogateno resničnostjo.';

  @override
  String get desktopCommunityNoTags => 'Za zdaj še ni priljubljenih oznak.';

  @override
  String get desktopCommunityNoSuggestions => 'Trenutno ni novih predlogov.';

  @override
  String desktopCommunityTagCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count objav',
      few: '$count objave',
      two: '$count objavi',
      one: '$count objava',
    );
    return '$_temp0';
  }

  @override
  String get desktopCommunitySortTitle => 'Razvrsti';

  @override
  String get desktopCommunitySortTop => 'Top';

  @override
  String get desktopCommunityFollowButton => 'Sledi';

  @override
  String get desktopCommunityFollowingButton => 'Slediš';

  @override
  String get desktopCommunityBackToFeedTooltip => 'Nazaj na objave';

  @override
  String get desktopCommunitySortedByPopularityTooltip =>
      'Razvrščeno po priljubljenosti';

  @override
  String get desktopCommunitySortedByRecentTooltip =>
      'Razvrščeno po najnovejših';

  @override
  String desktopCommunityTaggedPostsLabel(String count) {
    return '$count objav z oznako';
  }

  @override
  String get desktopCommunityTagUnavailableTitle => 'Oznaka ni na voljo';

  @override
  String get desktopCommunityTagUnavailableBody =>
      'Te oznake ni bilo mogoče odpreti. Morda je bila odstranjena ali trenutno ni na voljo.';

  @override
  String desktopCommunityPopularForTagTitle(String tag) {
    return 'Priljubljeno za #$tag';
  }

  @override
  String get desktopCommunityLoadingPostsLabel => 'Nalagam objave...';

  @override
  String get desktopCommunityEmptyDiscoverTitle => 'Še ni objav';

  @override
  String get desktopCommunityEmptyDiscoverBody =>
      'Objave ustvarjalcev z vsega sveta se bodo prikazale tukaj.';

  @override
  String get desktopCommunityEmptySearchBody =>
      'Nobena objava se ne ujema z iskanjem.';

  @override
  String get desktopCommunityEmptyFollowingTitle => 'Tu še ni objav.';

  @override
  String get desktopCommunityEmptyFollowingBody =>
      'Tu so objave ljudi, ki jim slediš.';

  @override
  String get communityFeedMore => 'Pokaži starejše objave';

  @override
  String get desktopCommunityLoadingNearbyArtLabel =>
      'Nalagam bližnjo umetnost...';

  @override
  String get desktopCommunityEmptyNearbyArtTitle => 'Ni bližnje umetnosti';

  @override
  String get desktopCommunityEmptyNearbyArtBody =>
      'Razišči okolico in odkrij lokacijsko vezano umetnost.';

  @override
  String get desktopCommunityEmptySearchTitle =>
      'Nobena objava se ne ujema z iskanjem';

  @override
  String get desktopCommunityEmptySearchSubtitle =>
      'Poskusi z drugačnimi ključnimi besedami.';

  @override
  String get desktopCommunityLoadingGroupsLabel => 'Nalagam skupine...';

  @override
  String get desktopCommunityEmptyGroupsTitle => 'Še ni skupin';

  @override
  String get desktopCommunityEmptyGroupsBody =>
      'Pridruži se ali ustvari skupine za povezovanje z ljubitelji umetnosti.';

  @override
  String get desktopCommunityCreateFabLabel => 'Ustvari';

  @override
  String get desktopCommunityCreateFabCloseLabel => 'Zapri';

  @override
  String get desktopCommunityCreateOptionCreateGroup => 'Ustvari skupino';

  @override
  String get desktopCommunityCreateOptionGroupPost => 'Objava v skupini';

  @override
  String get desktopCommunityCreateOptionArtDrop => 'Umetniški drop';

  @override
  String get desktopCommunityCreateOptionPostReview => 'Ocena objave';

  @override
  String get desktopCommunityCreateOptionPost => 'Objava';

  @override
  String get desktopCommunityComposerTypePostLabel => 'Objava';

  @override
  String get desktopCommunityComposerTypePostDescription =>
      'Deli novost s skupnostjo';

  @override
  String get desktopCommunityComposerTypeArtDropLabel => 'Umetniški drop';

  @override
  String get desktopCommunityComposerTypeArtDropDescription =>
      'Izpostavi lokacijsko aktivacijo';

  @override
  String get desktopCommunityComposerTypeArtReviewLabel => 'Ocena umetnine';

  @override
  String get desktopCommunityComposerTypeArtReviewDescription =>
      'Deli svoje mnenje o umetnini';

  @override
  String get desktopCommunityComposerTypeEventLabel => 'Dogodek';

  @override
  String get desktopCommunityComposerTypeEventDescription =>
      'Najavi srečanja in druženja';

  @override
  String get desktopCommunityComposerTypeQuestionLabel => 'Vprašanje';

  @override
  String get desktopCommunityComposerTypeQuestionDescription =>
      'Vprašaj skupnost za povratne informacije';

  @override
  String get desktopNavigationExpandTooltip => 'Razširi navigacijo';

  @override
  String get desktopNavigationCollapseTooltip => 'Skrči navigacijo';

  @override
  String get desktopNavigationSubtitle => 'Umetniška platforma';

  @override
  String get profilePersonaArtEnthusiast => 'Ljubitelj umetnosti';

  @override
  String get userProfileAchievementCategoryEvents => 'Dogodki';

  @override
  String get userProfileAchievementCategoryDiscovery => 'Odkritja';

  @override
  String get userProfileAchievementCategoryAr => 'AR';

  @override
  String get userProfileAchievementCategoryNft => 'Digitalne izdaje';

  @override
  String get userProfileAchievementCategoryCommunity => 'Skupnost';

  @override
  String get userProfileAchievementCategorySocial => 'Družabno';

  @override
  String get userProfileAchievementCategoryTrading => 'Trgovanje';

  @override
  String get userProfileAchievementCategorySpecial => 'Posebno';

  @override
  String get userProfileAchievementCategoryStreetArt => 'Ulična umetnost';

  @override
  String get daoHubStatYourVotingPowerLabel => 'Tvoja glasovalna moč';

  @override
  String get daoHubStatActiveProposalsLabel => 'Aktivni predlogi';

  @override
  String get daoHubStatTotalDelegatesLabel => 'Skupaj delegatov';

  @override
  String get daoDelegationCurrentStatusTitle => 'Tvoj status delegiranja';

  @override
  String get daoDelegationDelegatorsLabel => 'Delegatorji';

  @override
  String get daoDelegationSelfLabel => 'Jaz';

  @override
  String get commonDialogSemanticLabel => 'Dialog';

  @override
  String get commonFailedToLoadLabel => 'Nalaganje ni uspelo';

  @override
  String get commonSubmit => 'Pošlji';

  @override
  String get commonUser => 'Uporabnik';

  @override
  String commonTimeAgoMonths(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'pred $count mes.',
      one: 'pred 1 mes.',
    );
    return '$_temp0';
  }

  @override
  String commonTimeAgoYears(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'pred $count let',
      one: 'pred 1 leto',
    );
    return '$_temp0';
  }

  @override
  String get postDetailPostUnlikedToast => 'Všeček odstranjen';

  @override
  String get communityBookmarkSaveForLaterTooltip => 'Shrani za pozneje';

  @override
  String get communityBookmarkRemoveTooltip => 'Odstrani zaznamek';

  @override
  String get communityQuickRepostAction => 'Hitro ponovno objavi';

  @override
  String get communityRepostWithCommentAction => 'Ponovno objavi s komentarjem';

  @override
  String get communityRepostWithCommentHint => 'Dodaj svoje misli (neobvezno)';

  @override
  String get communityRepostButtonLabel => 'Ponovno objavi';

  @override
  String get communityComposeAuthAction => 'objavi prispevek';

  @override
  String get communityCreateGroupAuthAction => 'ustvari skupino';

  @override
  String get communityPostActionLike => 'Všečkaj';

  @override
  String get communityPostActionComment => 'Komentiraj';

  @override
  String get communityPostStateLiked => 'všečkano';

  @override
  String get communityPostStateNotLiked => 'ni všečkano';

  @override
  String get communityPostStateSaved => 'shranjeno';

  @override
  String get communityPostStateNotSaved => 'ni shranjeno';

  @override
  String get communityRepostedToast => 'Ponovno objavljeno';

  @override
  String get communityRepostedWithCommentToast =>
      'Ponovno objavljeno s komentarjem';

  @override
  String get desktopCommunityActiveCommunitiesTitle => 'Aktivne skupnosti';

  @override
  String get desktopCommunityNoCommunitiesFoundLabel => 'Ni najdenih skupnosti';

  @override
  String desktopCommunityViewAllCommunitiesButtonLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count skupnosti',
      one: '1 skupnost',
    );
    return 'Prikaži vse $_temp0';
  }

  @override
  String get desktopCommunityGroupJoinedLabel => 'Pridruženo';

  @override
  String get desktopCommunityGroupsSearchHint => 'Išči skupine';

  @override
  String desktopCommunityGroupMembersLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count članov',
      few: '$count člani',
      two: '2 člana',
      one: '1 član',
    );
    return '$_temp0';
  }

  @override
  String desktopCommunityLatestLabel(Object timeAgo) {
    return 'Najnovejše: $timeAgo';
  }

  @override
  String get desktopCommunitySearchMessagesHint => 'Išči sporočila...';

  @override
  String get desktopCommunitySelectCommunityDialogTitle => 'Izberi skupnost';

  @override
  String get desktopCommunitySearchUsersHint => 'Išči uporabnike...';

  @override
  String get desktopCommunityNewMessageTitle => 'Novo sporočilo';

  @override
  String get desktopCommunitySearchFailedTryAgain =>
      'Iskanje ni uspelo. Poskusi znova.';

  @override
  String get desktopCommunityMessagesEmptyTitle => 'Še ni sporočil';

  @override
  String get desktopCommunityMessagesNoMatchesTitle => 'Ni zadetkov';

  @override
  String desktopCommunityMessagesNoResultsBody(Object query) {
    return 'Nismo našli nobenih pogovorov, članov ali sporočil, ki bi se ujemali z \"$query\".';
  }

  @override
  String desktopCommunityMessagesSearchResultsLabel(num count, Object query) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rezultatov',
      few: '$count rezultate',
      two: '$count rezultata',
      one: '$count rezultat',
    );
    return 'Prikazujem $_temp0 za \"$query\"';
  }

  @override
  String get desktopCommunityAddHandleButtonLabel => 'Dodaj handle';

  @override
  String get desktopCommunityAddTagDialogTitle => 'Dodaj oznako';

  @override
  String get desktopCommunityAddTagDialogHint =>
      'Vnesi oznako (npr. art, fotografija)';

  @override
  String get desktopCommunityAddTagHint => 'Dodaj oznako';

  @override
  String get desktopCommunityMentionDialogTitle => 'Omeni nekoga';

  @override
  String get desktopCommunitySearchPeopleHint =>
      'Išči ustvarjalce, institucije ali denarnice';

  @override
  String get desktopCommunityMentionHint => 'Omeni';

  @override
  String get desktopCommunityBrowseTagsTooltip => 'Prebrskaj oznake';

  @override
  String get desktopCommunityFindProfilesTooltip => 'Poišči profile';

  @override
  String get desktopCommunityAddToPostTooltip => 'Dodaj objavi';

  @override
  String get desktopCommunityTagLocationButtonLabel => 'Označi lokacijo';

  @override
  String get desktopCommunityTagLocationDialogTitle => 'Označi lokacijo';

  @override
  String get desktopCommunityLocationSearchHint => 'npr. Ljubljana, Slovenija';

  @override
  String get desktopCommunityClearSelectionButtonLabel => 'Počisti izbor';

  @override
  String get desktopCommunityJoinGroupToPostToast =>
      'Pridruži se skupini za objavo.';

  @override
  String get desktopCommunityTargetCommunityOptionalTitle =>
      'Izberi skupnost (neobvezno)';

  @override
  String get desktopCommunityTargetCommunityNoGroupHint =>
      'Objave deljene v skupine takoj obvestijo člane.';

  @override
  String desktopCommunityTargetCommunityPostingToLabel(Object groupName) {
    return 'Objavljaš v $groupName';
  }

  @override
  String get desktopCommunityRemoveGroupTooltip => 'Odstrani skupino';

  @override
  String get desktopCommunityArAttachmentsTitle => 'AR priloge';

  @override
  String get desktopCommunityArAttachmentsBody =>
      'AR sredstva dodaj s telefona ali tablice. Objavo lahko še vedno označiš in nadaljuješ z urejanjem tukaj.';

  @override
  String get desktopCommunityDownloadAppTitle => 'Prenesi aplikacijo';

  @override
  String get desktopCommunityDownloadAppButtonLabel => 'Prenesi aplikacijo';

  @override
  String get desktopCommunitySharedPhotoFallbackContent =>
      'Delil(-a) fotografijo';

  @override
  String get desktopCommunityPostPublishedToast => 'Objava objavljena!';

  @override
  String get desktopCommunityPostPublishFailedToast =>
      'Objave ni bilo mogoče objaviti.';

  @override
  String get desktopCommunityPostCreatedSuccessToast =>
      'Objava uspešno ustvarjena!';

  @override
  String get desktopCommunityPostCreateFailedToast =>
      'Ustvarjanje objave ni uspelo.';

  @override
  String get desktopCommunityCreatePostTitle => 'Ustvari objavo';

  @override
  String get desktopCommunityComposerPromptHint =>
      'Deli, kaj gradiš, odkrivaš ali o čem razmišljaš...';

  @override
  String get desktopCommunityComposerWhatsHappeningHint => 'Kaj se dogaja?';

  @override
  String get desktopCommunityComposerPhotoLabel => 'Fotografija';

  @override
  String get desktopCommunityComposerLocationLabel => 'Lokacija';

  @override
  String get desktopCommunityComposerTagLabel => 'Oznaka';

  @override
  String get desktopCommunityComposerMentionLabel => 'Omeni';

  @override
  String get desktopCommunityComposerAddImageTooltip => 'Dodaj sliko';

  @override
  String get desktopCommunityComposerAddArContentTooltip => 'Dodaj AR vsebino';

  @override
  String get desktopCommunityComposerAddLocationTooltip => 'Dodaj lokacijo';

  @override
  String get desktopCommunityComposerMentionUserTooltip => 'Omeni uporabnika';

  @override
  String get desktopCommunityComposerAddEmojiTooltip => 'Dodaj emoji';

  @override
  String get desktopCommunityCreateGroupNameLabel => 'Ime skupine';

  @override
  String get desktopCommunityCreateGroupDescriptionLabel => 'Opis (neobvezno)';

  @override
  String get desktopCommunityArtUseCurrentAreaButton =>
      'Uporabi trenutno območje';

  @override
  String get desktopCommunityArtWiderRadiusButton => 'Širši radij';

  @override
  String get desktopCommunityArArtworkLabel => 'AR umetnina';

  @override
  String get desktopCommunityArArtworkSubtitle => 'AR predogled v razvoju';

  @override
  String desktopCommunityTagFeedLoadingPostsLabel(Object tag) {
    return 'Nalagam objave za #$tag...';
  }

  @override
  String desktopCommunityTagFeedEmptyTitle(Object tag) {
    return 'Ni objav za #$tag';
  }

  @override
  String desktopCommunityTagFeedEmptyBody(Object tag) {
    return 'Ustvari ali odkrij objave z oznako #$tag, da se prikažejo tukaj.';
  }

  @override
  String desktopCommunityTagFeedNoPostsFoundError(Object tag) {
    return 'Ni objav za #$tag';
  }

  @override
  String desktopCommunityTagFeedTopPostsTitle(Object tag) {
    return 'Najboljše objave za #$tag';
  }

  @override
  String get desktopCommunityTagFeedSortedByPopularityDescription =>
      'Razvrščeno po priljubljenosti (všečki, delitve, komentarji in ogledi).';

  @override
  String desktopCommunityTagFeedTaggedPostsAcrossCommunityLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count objav z oznako v skupnosti',
      few: '$count objave z oznako v skupnosti',
      two: '2 objavi z oznako v skupnosti',
      one: '1 objava z oznako v skupnosti',
    );
    return '$_temp0';
  }

  @override
  String get desktopCommunityTrendingTitle => 'Trendi';

  @override
  String get desktopCommunityTrendingLoadFailedTapToRetry =>
      'Trendov ni bilo mogoče naložiti. Tapni za ponovni poskus.';

  @override
  String get desktopCommunityTrendingEmptyLabel =>
      'Še ni trendovskih oznak. Sodeluj v skupnosti, da se pojavijo trendi.';

  @override
  String get desktopCommunityTrendingBasedOnRecentPostsLabel =>
      'Na podlagi nedavnih objav';

  @override
  String get desktopCommunityWhoToFollowTitle => 'Komu slediti';

  @override
  String get desktopCommunitySuggestionsLoadFailedTapToRetry =>
      'Predlogov ni bilo mogoče naložiti. Tapni za ponovni poskus.';

  @override
  String get desktopCommunitySuggestionsEmptyLabel =>
      'Sledi umetnikom, da prilagodiš svoj feed.';

  @override
  String get profileInvitesTooltip => 'Vabila';

  @override
  String get profileConnectWalletToSeeProfileLabel =>
      'Poveži denarnico za ogled profila';

  @override
  String get profileMoreOptionsTitle => 'Več možnosti';

  @override
  String get profileNoBioYetTitle => 'Brez opisa';

  @override
  String get profileNoBioYetDescription =>
      'Tapni \"Uredi profil\" za dodajanje kratkega opisa.';

  @override
  String get profileNoPostsYetDescription => 'Ni še objav.';

  @override
  String get profileUpcomingEventsTitle => 'Prihajajoči dogodki';

  @override
  String get profileUpcomingEventsEmptyLabel =>
      'Načrtuj dogodek ali delavnico in vključi svoje občinstvo.';

  @override
  String get profileArtistHighlightsSubtitle =>
      'Naj bodo tvoje umetnine in zbirke vedno v ospredju.';

  @override
  String get profileArtistArtworksEmptyLabel =>
      'Naloži svojo prvo umetnino, da jo predstaviš tukaj.';

  @override
  String get profileArtistCollectionsEmptyLabel =>
      'Ustvari zbirko za kuriranje svoje zgodbe.';

  @override
  String get profileInstitutionHighlightsSubtitle =>
      'Pokaži prihajajoče dogodke in izbrane zbirke.';

  @override
  String get profileInstitutionEventsEmptyLabel =>
      'Tukaj deli svojo naslednjo razstavo ali srečanje.';

  @override
  String get profileInstitutionCollectionsEmptyLabel =>
      'Kuratiraj institucionalne zbirke za izpostavitev.';

  @override
  String profileShowcaseEmptyTitle(Object title) {
    return 'Ni $title';
  }

  @override
  String get profileArtworkMediumFallback => 'Digitalna umetnost';

  @override
  String get profileCollectionFallbackTitle => 'Nova zbirka';

  @override
  String get profileCollectionCuratedByYouFooter => 'Kurirano od tebe';

  @override
  String get profileEventFallbackTitle => 'Dogodek';

  @override
  String get profileEventLocationTba => 'Še ni določeno';

  @override
  String get profilePerformanceSectionTitle => 'Uspešnost';

  @override
  String get profilePerformanceArtworksViewedTitle => 'Ogledane umetnine';

  @override
  String get profilePerformanceDiscoveriesTitle => 'Odkritja';

  @override
  String get profilePerformanceCreatedOwnedTitle => 'Ustvarjeno / v lasti';

  @override
  String get profilePerformanceFollowersFollowingTitle => 'Sledilci / sledenje';

  @override
  String get profilePerformancePublicStreetArtAddedTitle =>
      'Dokumentirana javna umetnost';

  @override
  String get profileMenuSavedItemsTitle => 'Shranjene vsebine';

  @override
  String get savedItemsSummarySubtitleEmpty => 'Nič še ni shranjeno.';

  @override
  String get savedKiwiLine => '';

  @override
  String get savedItemsEmptyLibraryTitle => 'Tu še ni shranjenih vsebin';

  @override
  String get savedItemsLibraryNotion => 'Tvoja knjižnica';

  @override
  String savedItemsSummarySubtitleLastSaved(Object timestamp) {
    return 'Zadnje shranjeno $timestamp';
  }

  @override
  String savedItemsSummaryCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count shranjenih elementov',
      few: '$count shranjeni elementi',
      two: '$count shranjena elementa',
      one: '1 shranjen element',
    );
    return '$_temp0';
  }

  @override
  String get savedItemsClearAllTooltip => 'Počisti shranjene vsebine';

  @override
  String get savedItemsClearAllDialogTitle => 'Počistim vse shranjene vsebine?';

  @override
  String get savedItemsClearAllDialogMessage =>
      'Te vsebine lahko pozneje znova shraniš.';

  @override
  String get savedItemsClearAllDialogAction => 'Počisti vse';

  @override
  String get savedItemsClearedToast => 'Vse shranjene vsebine so počiščene';

  @override
  String get savedItemsRemoveDialogTitle => 'Odstranim shranjeni element?';

  @override
  String get savedItemsRemoveDialogMessage =>
      'Odstranim ta shranjeni element iz shranjenih vsebin?';

  @override
  String get savedItemsRemoveDialogAction => 'Odstrani';

  @override
  String get savedItemsRemovedToast => 'Odstranjeno iz shranjenih vsebin';

  @override
  String get savedItemsGone => 'Ni več na voljo.';

  @override
  String get savedMarkersHeading => 'Označevalci';

  @override
  String savedItemsSavedAtLabel(Object timestamp) {
    return 'Shranjeno $timestamp';
  }

  @override
  String savedItemsSectionTitle(Object itemType) {
    return 'Shranjeni $itemType';
  }

  @override
  String savedItemsEmptySectionTitle(Object itemType) {
    return 'Ni še shranjenih $itemType';
  }

  @override
  String savedItemsEmptySectionDescription(Object itemType) {
    return 'Ko jih shraniš, te $itemType čakajo tukaj.';
  }

  @override
  String get savedItemsEmptyInstitutionsTitle => 'Ni še shranjenih institucij';

  @override
  String get savedItemsEmptyInstitutionsDescription =>
      'Shrani institucije, da jih pozneje najdeš na enem mestu.';

  @override
  String get profileMenuViewHistoryTitle => 'Zgodovina ogledov';

  @override
  String get profileMenuHelpSupportTitle => 'Pomoč in podpora';

  @override
  String get profileHelpSupportTitle => 'Pomoč in podpora';

  @override
  String get profileHelpDocumentationOption => 'Dokumentacija';

  @override
  String get profileHelpContactSupportOption => 'Kontaktiraj podporo';

  @override
  String get profileHelpReportBugOption => 'Prijavi napako';

  @override
  String get profileHelpAboutOption => 'O art.kubus';

  @override
  String get profileHelpOpeningDocumentationToast => 'Odpiram dokumentacijo...';

  @override
  String get profileContactSupportTitle => 'Kontaktiraj podporo';

  @override
  String get profileContactSupportSubtitle => 'Pomoč naše podpore:';

  @override
  String get profileContactSupportEmailLabel => 'E-pošta';

  @override
  String get profileContactSupportLiveChatLabel => 'Klepet v živo';

  @override
  String get profileContactSupportLiveChatAvailability =>
      'Na voljo Pon-Pet 9:00-17:00';

  @override
  String get profileContactSupportWebsiteLabel => 'Spletna stran';

  @override
  String get profileReportBugTitle => 'Prijavi napako';

  @override
  String get profileReportBugSubtitle => 'Opiši težavo, na katero si naletel:';

  @override
  String get profileReportBugHint => 'Vnesi opis napake...';

  @override
  String get profileReportBugEmailSubject => 'Prijava napake';

  @override
  String get profileAnalyticsProfileTitle => 'Analitika profila';

  @override
  String get profileAnalyticsCommunityTitle => 'Analitika skupnosti';

  @override
  String get profileAboutTitle => 'O art.kubus';

  @override
  String profileAboutVersionLabel(Object version) {
    return 'Različica $version';
  }

  @override
  String get profileAboutDescription =>
      'Odprta umetniška platforma za odkrivanje javne umetnosti ter povezovanje umetnikov, institucij in skupnosti. AR plasti so v razvoju.';

  @override
  String get profileAboutCopyright => 'Avtorske pravice (c) 2024 kubus Project';

  @override
  String get groupFeedSignInToPostLabel => 'Prijavi se za objavo.';

  @override
  String get communityOfflinePosting => 'Nisi na spletu. Objava ostane tukaj.';

  @override
  String get groupFeedJoinToPostLabel =>
      'Pridruži se skupini, da lahko objavljaš.';

  @override
  String get analyticsDisabledTitle => 'Analitika onemogočena';

  @override
  String get analyticsDisabledDescription =>
      'Ta funkcija je trenutno izklopljena.';

  @override
  String get analyticsNoProfileSelectedTitle => 'Profil ni izbran';

  @override
  String get analyticsNoProfileSelectedDescription =>
      'Manjka naslov denarnice.';

  @override
  String get analyticsPausedTitle => 'Analitika začasno ustavljena';

  @override
  String get analyticsPausedDescription =>
      'Omogoči analitiko v nastavitvah za prikaz grafov.';

  @override
  String get analyticsUnableToLoadTitle => 'Ni bilo mogoče naložiti';

  @override
  String get analyticsUnableToLoadDescription => 'Poskusi znova pozneje.';

  @override
  String get analyticsNoDataYetTitle => 'Za zdaj ni podatkov';

  @override
  String get analyticsNoDataYetDescription =>
      'Graf se bo zapolnil, ko bo aktivnost na voljo.';

  @override
  String get analyticsTimeframeLabel => 'Obdobje';

  @override
  String get analyticsMetricLabel => 'Meritev';

  @override
  String get analyticsYourAnalyticsTitle => 'Tvoja analitika';

  @override
  String get analyticsPublicAnalyticsTitle => 'Javna analitika';

  @override
  String get analyticsPostsCreatedTitle => 'Ustvarjene objave';

  @override
  String get analyticsMetricLikesReceivedLabel => 'Prejeti všečki';

  @override
  String get analyticsMetricViewsReceivedLabel => 'Prejeti ogledi';

  @override
  String get analyticsMetricEngagementLabel => 'Vključenost';

  @override
  String get analyticsMetricViewsGivenLabel => 'Oddani ogledi';

  @override
  String get analyticsTabOverview => 'Pregled';

  @override
  String get analyticsTabTrends => 'Trendi';

  @override
  String get analyticsTabInsights => 'Vpogledi';

  @override
  String get analyticsTabCompare => 'Primerjava';

  @override
  String get analyticsHomeContextLabel => 'Domov';

  @override
  String get analyticsHomeSubtitle =>
      'Poenotena osebna analitika dosega, aktivnosti in zagona v celotni aplikaciji.';

  @override
  String get analyticsProfileSubtitle =>
      'Enotna analitika profila z javnimi meritvami in meritvami za lastnika.';

  @override
  String get analyticsCommunitySubtitle =>
      'Isti analitični sistem, prilagojen objavam skupnosti in odzivnim signalom.';

  @override
  String get analyticsShowFiltersAction => 'Prikaži filtre';

  @override
  String get analyticsHideFiltersAction => 'Skrij filtre';

  @override
  String get analyticsThisPeriodLabel => 'To obdobje';

  @override
  String analyticsVsPreviousPeriod(Object period) {
    return 'v primerjavi s prejšnjim obdobjem $period';
  }

  @override
  String analyticsChartOverTimeTitle(Object metric) {
    return '$metric skozi čas';
  }

  @override
  String get analyticsSectionKeyMetrics => 'Ključne meritve';

  @override
  String get analyticsSectionGoalProgress => 'Napredek do cilja';

  @override
  String analyticsPercentComplete(Object percent) {
    return '$percent dokončano';
  }

  @override
  String analyticsTargetValue(Object value) {
    return 'Cilj: $value';
  }

  @override
  String get analyticsSectionTrendAnalysis => 'Analiza trenda';

  @override
  String get analyticsTrendOverall => 'Splošni trend';

  @override
  String get analyticsTrendGrowthRate => 'Stopnja rasti';

  @override
  String get analyticsTrendVolatility => 'Volatilnost';

  @override
  String get analyticsTrendMomentum => 'Zagon';

  @override
  String get analyticsSectionSeasonalityPattern => 'Sezonski vzorec';

  @override
  String get analyticsNotEnoughDataTitle => 'Ni dovolj podatkov';

  @override
  String get analyticsSeasonalityEmptyDescription =>
      'Sezonski vzorec bo na voljo, ko bo zabeležene več aktivnosti.';

  @override
  String get analyticsSectionGrowthProjections => 'Projekcije rasti';

  @override
  String get analyticsGrowthProjectionEmptyDescription =>
      'Projekcije zahtevajo dovolj zgodovinskih podatkov v izbranem obdobju.';

  @override
  String get analyticsSectionInsights => 'Vpogledi';

  @override
  String get analyticsInsightsEmptyTitle => 'Vpogledov še ni';

  @override
  String get analyticsInsightsEmptyDescription =>
      'Začni uporabljati platformo, da se začnejo ustvarjati analitični vpogledi.';

  @override
  String get analyticsSectionPerformanceBreakdown => 'Razčlenitev uspešnosti';

  @override
  String get analyticsSectionRecommendations => 'Priporočila';

  @override
  String get analyticsRecommendationsEmptyDescription =>
      'Priporočila se prikažejo, ko je na voljo dovolj analitičnih podatkov.';

  @override
  String get analyticsSectionPeriodComparison => 'Primerjava obdobij';

  @override
  String get analyticsComparisonsEmptyDescription =>
      'Primerjave zahtevajo dovolj analitičnih podatkov.';

  @override
  String get analyticsSectionPeerAnalysis => 'Primerjava z drugimi';

  @override
  String get analyticsPeerAnalysisEmptyDescription =>
      'Primerjava z drugimi zahteva agregirane podatke platforme.';

  @override
  String get analyticsSectionMarketPosition => 'Tržni položaj';

  @override
  String get analyticsMarketPositionEmptyDescription =>
      'Vpogledi v tržni položaj zahtevajo agregirane podatke platforme.';

  @override
  String get analyticsTrendStable => 'Stabilno';

  @override
  String get analyticsTrendUpward => 'Narašča';

  @override
  String get analyticsTrendDownward => 'Pada';

  @override
  String get analyticsVolatilityLow => 'Nizka';

  @override
  String get analyticsVolatilityMedium => 'Srednja';

  @override
  String get analyticsVolatilityHigh => 'Visoka';

  @override
  String get analyticsMomentumStrong => 'Močan';

  @override
  String get analyticsMomentumWeak => 'Šibek';

  @override
  String get analyticsKeyMetricHourlyAverage => 'Povp. na uro';

  @override
  String get analyticsKeyMetricDailyAverage => 'Povp. na dan';

  @override
  String get analyticsKeyMetricPeakHour => 'Vrh ure';

  @override
  String get analyticsKeyMetricPeak => 'Vrh';

  @override
  String get analyticsKeyMetricConsistency => 'Doslednost';

  @override
  String get analyticsProjectionNext7Days => 'Naslednjih 7 dni';

  @override
  String get analyticsProjectionNext30Days => 'Naslednjih 30 dni';

  @override
  String analyticsPeakBucket(Object value) {
    return 'Najmočnejši interval: $value';
  }

  @override
  String analyticsAveragePerBucket(Object metric, Object bucket, Object value) {
    return 'Povprečno $metric na $bucket: $value';
  }

  @override
  String analyticsConsistencyValue(Object value) {
    return 'Doslednost: $value';
  }

  @override
  String get analyticsPerformanceStability => 'Stabilnost';

  @override
  String get analyticsPerformanceGrowth => 'Rast';

  @override
  String get analyticsPerformanceActivity => 'Aktivnost';

  @override
  String get analyticsRecommendationImproveConsistency =>
      'Izboljšaj doslednost';

  @override
  String analyticsRecommendationConsistencyDescription(
      Object activeBuckets, Object totalBuckets) {
    return 'Aktivnost je bila zabeležena v $activeBuckets od $totalBuckets intervalov.';
  }

  @override
  String get analyticsRecommendationReverseDecline => 'Obrni padec';

  @override
  String get analyticsRecommendationReverseDeclineDescription =>
      'To obdobje zaostaja za prejšnjim obdobjem.';

  @override
  String get analyticsRecommendationMaintainMomentum => 'Ohrani zagon';

  @override
  String get analyticsRecommendationMaintainMomentumDescription =>
      'To obdobje presega prejšnje obdobje.';

  @override
  String get analyticsComparisonTotal => 'Skupaj';

  @override
  String get analyticsComparisonAveragePerHour => 'Povp. / ura';

  @override
  String get analyticsComparisonAveragePerDay => 'Povp. / dan';

  @override
  String analyticsSharePeriodValue(Object period) {
    return 'Obdobje: $period';
  }

  @override
  String analyticsShareChangeValue(Object change) {
    return 'Sprememba: $change';
  }

  @override
  String analyticsShareTrendValue(Object trend) {
    return 'Trend: $trend';
  }

  @override
  String get analyticsShareUnavailable =>
      'Analitike v tej napravi ni mogoče deliti.';

  @override
  String get analyticsBucketHour => 'uro';

  @override
  String get analyticsBucketDay => 'dan';

  @override
  String get userProfileCollectionsDesktopSubtitle => 'Kurirani izbori del';

  @override
  String get userProfileNoCollectionsTitle => 'Še ni zbirk';

  @override
  String get userProfileNoCollectionsDescription =>
      'Tvoje zbirke se bodo prikazale tukaj';

  @override
  String get desktopProfileHeaderSubtitle =>
      'Upravljaj svojo identiteto in vsebino';

  @override
  String get desktopProfileShareProfileLabel => 'Deli profil';

  @override
  String get desktopProfilePortfolioTitle => 'Portfelj';

  @override
  String get desktopProfilePortfolioSubtitle =>
      'Tvoje umetnine in ustvarjalno delo';

  @override
  String get desktopProfileNoCollectionsDescription =>
      'Ustvari zbirke za organizacijo in kuriranje svojega dela.';

  @override
  String get desktopProfileEventsTitle => 'Dogodki';

  @override
  String get desktopProfileEventsSubtitle =>
      'Tvoji prihajajoči in pretekli dogodki';

  @override
  String get desktopProfileNoEventsTitle => 'Še ni dogodkov';

  @override
  String get desktopProfileNoEventsDescription =>
      'Načrtuj razstave, delavnice ali srečanja za povezovanje s skupnostjo.';

  @override
  String get desktopProfileInstitutionProgramsTitle => 'Razstave in programi';

  @override
  String get desktopProfileInstitutionProgramsSubtitle =>
      'Tvoje izpostavljene razstave in dogodki';

  @override
  String get desktopProfileNoExhibitionsTitle => 'Še ni razstav';

  @override
  String get desktopProfileNoExhibitionsDescription =>
      'Ustvari razstave in programe za predstavitev institucionalnih aktivnosti.';

  @override
  String get desktopProfilePermanentCollectionTitle => 'Stalna zbirka';

  @override
  String get desktopProfilePermanentCollectionSubtitle =>
      'Izpostavljena dela v tvoji zbirki';

  @override
  String get desktopProfilePermanentCollectionEmptyDescription =>
      'Kuriraj zbirke za poudarek institucionalnih del.';

  @override
  String get desktopProfileRecentlyViewedTitle => 'Nedavno ogledano';

  @override
  String get desktopProfileRecentlyViewedSubtitle =>
      'Umetnine, ki si jih odkril(-a)';

  @override
  String get desktopProfileNoViewedArtworksTitle => 'Še ni ogledanih umetnin';

  @override
  String get desktopProfileNoViewedArtworksDescription =>
      'Umetnine, ki jih odpreš, so zbrane tukaj.';

  @override
  String get desktopProfilePerformanceSubtitle =>
      'Tvoja aktivnost in metrika vključenosti';

  @override
  String get desktopProfilePerformanceCreatedTitle => 'Ustvarjeno';

  @override
  String get desktopProfilePerformanceNftsOwnedTitle =>
      'Digitalne izdaje v lasti';

  @override
  String get desktopProfileAchievementsSubtitle => 'Tvoj napredek in mejniki';

  @override
  String get desktopProfileYourPostsTitle => 'Tvoje objave';

  @override
  String get desktopProfileYourPostsSubtitle =>
      'Vsebina, ki si jo delil s skupnostjo';

  @override
  String get commonUnknownArtist => 'Neznan umetnik';

  @override
  String get daoAnalyticsTitle => 'DAO analitika';

  @override
  String get daoAnalyticsProposalsByTypeTitle => 'Predlogi po vrsti';

  @override
  String get daoAnalyticsProposalsByStatusTitle => 'Predlogi po statusu';

  @override
  String get daoAnalyticsNoProposalsYetLabel => 'Še ni predlogov.';

  @override
  String get daoTreasuryTotalLabel => 'Skupaj';

  @override
  String get daoTreasuryTotalValueLabel => 'Skupna vrednost zakladnice';

  @override
  String get daoDelegationSelectDelegateTitle => 'Izberi delegata';

  @override
  String get daoDelegationSelectDelegateSubtitle =>
      'Izberi zaupanja vrednega člana skupnosti, ki bo glasoval v tvojem imenu';

  @override
  String daoDelegationDelegatorsCountLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count delegatorjev',
      few: '$count delegatorji',
      two: '2 delegatorja',
      one: '1 delegator',
    );
    return '$_temp0';
  }

  @override
  String daoDelegationParticipationRateLabel(Object percent) {
    return '$percent% udeležbe';
  }

  @override
  String daoProposalVotesSupportSummaryLabel(
      Object totalVotes, Object supportPct) {
    return '$totalVotes glasov • $supportPct% podpore';
  }

  @override
  String get commonSearchHint => 'Išči…';

  @override
  String get onboardingWelcomeDiscoverTitle => 'Odkrij umetnost s kubusom';

  @override
  String get onboardingWelcomeDiscoverBody =>
      'Raziskuj umetnine, razstave, javna dela, institucije in ustvarjalne prostore na odprtem zemljevidu umetnosti.';

  @override
  String get onboardingWelcomeCreateTitle => 'Prispevaj v arhiv';

  @override
  String get onboardingWelcomeCreateBody =>
      'Deli prakso, objavi umetnine, dodaj kontekst in sodeluj v skupnostno vodenem kulturnem arhivu.';

  @override
  String get onboardingWelcomeJoinTitle => 'Želiš začeti?';

  @override
  String get onboardingWelcomeJoinBody =>
      'Začni raziskovati, profil pa ustvari, ko želiš sodelovati.';

  @override
  String get promotionBuilderTitle => 'Povečaj vidnost';

  @override
  String get promotionBuilderSelectTierTitle => 'Izberi nivo umestitve';

  @override
  String get promotionBuilderTierPremium => 'Premium mesto';

  @override
  String get promotionBuilderTierPremiumDesc =>
      'Zagotovljene 3 najboljše pozicije na domačem zaslonu';

  @override
  String get promotionBuilderTierFeatured => 'Izpostavljeno';

  @override
  String get promotionBuilderTierFeaturedDesc =>
      'Prednostna umestitev za premium mesti';

  @override
  String get promotionBuilderTierBoost => 'Pospešek';

  @override
  String get promotionBuilderTierBoostDesc =>
      'Pogostejša rotacija v virih odkrivanja';

  @override
  String promotionBuilderPerDay(Object price) {
    return '$price/dan';
  }

  @override
  String promotionBuilderSlotsAvailable(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count prostih mest',
      few: '$count prosta mesta',
      two: '$count prosti mesti',
      one: '$count prosto mesto',
    );
    return '$_temp0 na voljo';
  }

  @override
  String get promotionBuilderDurationTitle => 'Trajanje';

  @override
  String promotionBuilderDurationDays(num days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days dni',
      few: '$days dni',
      two: '$days dneva',
      one: '$days dan',
    );
    return '$_temp0';
  }

  @override
  String get promotionBuilderQuickPick3Days => '3 dni';

  @override
  String get promotionBuilderQuickPick1Week => '1 teden';

  @override
  String get promotionBuilderQuickPick2Weeks => '2 tedna';

  @override
  String get promotionBuilderQuickPick1Month => '1 mesec';

  @override
  String promotionBuilderDiscountBadge(Object percent) {
    return '$percent% popusta';
  }

  @override
  String get promotionBuilderSelectSlotTitle => 'Izberi režo';

  @override
  String promotionBuilderSlotLabel(Object index) {
    return 'Reža $index';
  }

  @override
  String get promotionBuilderSlotAvailable => 'Na voljo';

  @override
  String promotionBuilderSlotBookedUntil(Object date) {
    return 'Zasedeno do $date';
  }

  @override
  String get promotionBuilderAlternativeDates => 'Poskusi te proste datume';

  @override
  String get promotionBuilderStartDateTitle => 'Začetni datum';

  @override
  String get promotionBuilderStartImmediately => 'Začni takoj';

  @override
  String get promotionBuilderStartScheduled => 'Načrtuj za pozneje';

  @override
  String get promotionBuilderPriceSummaryTitle => 'Povzetek cene';

  @override
  String get promotionBuilderPriceBaseRate => 'Osnovna cena';

  @override
  String get promotionBuilderPriceSubtotal => 'Vmesni seštevek';

  @override
  String get promotionBuilderPriceDiscount => 'Količinski popust';

  @override
  String get promotionBuilderPriceTotal => 'Skupaj';

  @override
  String get promotionBuilderPaymentFiat => 'Plačilo s kartico';

  @override
  String get promotionBuilderPaymentKub8 => 'Plačilo s KUB8';

  @override
  String promotionBuilderKub8Balance(Object amount) {
    return 'Stanje: $amount KUB8';
  }

  @override
  String get promotionBuilderCancellationNote =>
      'Polno vračilo ob preklicu 24+ ur pred začetkom';

  @override
  String get promotionBuilderSubmitButton => 'Oddaj v pregled';

  @override
  String get promotionBuilderSubmitting => 'Oddajanje...';

  @override
  String get promotionBuilderSubmitSuccess => 'Zahteva za promocijo je oddana!';

  @override
  String get promotionBuilderSubmitError => 'Oddaja ni uspela. Poskusi znova.';

  @override
  String get promotionBuilderLoadingRates => 'Nalaganje možnosti promocije...';

  @override
  String get promotionBuilderNoRatesAvailable =>
      'Za ta tip vsebine ni razpoložljivih promocijskih možnosti.';

  @override
  String promotionBuilderPromoteEntityTitle(Object entityLabel) {
    return 'Promoviraj: $entityLabel';
  }

  @override
  String get promotionBuilderHeaderSubtitle =>
      'Izberi nivo promocije, trajanje in način plačila';

  @override
  String get promotionBuilderSelectedSlotUnavailable =>
      'Izbrana reža ni na voljo';

  @override
  String get promotionBuilderOpeningCheckout => 'Odpiram plačilno stran...';

  @override
  String get promotionBuilderCheckoutOpenFailed =>
      'Zahteva je ustvarjena, vendar plačilne strani ni bilo mogoče odpreti. Poskusi znova.';

  @override
  String get promotionBuilderContinuePayment => 'Nadaljuj na plačilo';

  @override
  String get promotionBuilderScheduledTitle => 'Načrtovane promocije';

  @override
  String get promotionBuilderCancelDialogTitle => 'Prekličem promocijo?';

  @override
  String get promotionBuilderCancelDialogBody =>
      'Ali res želiš preklicati to promocijo? Ob preklicu 24+ ur pred začetkom prejmeš polno vračilo.';

  @override
  String get promotionBuilderCancelKeepAction => 'Obdrži';

  @override
  String get promotionBuilderCancelConfirmAction => 'Prekliči promocijo';

  @override
  String get promotionBuilderCancelRefundProcessed =>
      'Preklicano, vračilo obdelano';

  @override
  String get promotionBuilderCancelSuccess => 'Promocija preklicana';

  @override
  String get promotionBuilderCancelFailed => 'Preklic promocije ni uspel';

  @override
  String promotionBuilderStartsOn(Object date) {
    return 'Začetek: $date';
  }

  @override
  String get promotionBuilderCancelTooltip => 'Prekliči promocijo';

  @override
  String get promotionBuilderPremiumSlotsHint =>
      'Premium reže zagotavljajo vrhnje pozicije';

  @override
  String get promotionBuilderNoAlternativeDates =>
      'V izbranem oknu ni razpoložljivih datumov';

  @override
  String get promotionBuilderNoRefundNote =>
      'Vračilo ni na voljo (začetek je kmalu)';

  @override
  String promotionBuilderInsufficientKub8Balance(Object amount) {
    return 'Premalo stanja KUB8 ($amount)';
  }

  @override
  String promotionBuilderGuaranteedSlots(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count zagotovljenih rež',
      few: '$count zagotovljene reže',
      two: '$count zagotovljeni reži',
      one: '$count zagotovljena reža',
    );
    return '$_temp0';
  }

  @override
  String get promotionBuilderQuoteExpired =>
      'Ponudba je potekla. Ceno smo osvežili.';

  @override
  String get promotionBuilderPaymentConfirming =>
      'Plačilo je poslano. Čakamo na potrditev omrežja.';

  @override
  String get promotionBuilderVerifyPayment => 'Preveri plačilo';

  @override
  String get promotionBuilderWalletSessionMismatch =>
      'Povezana denarnica se je spremenila. Znova jo poveži in poskusi znova.';

  @override
  String get promotionBuilderConnectWalletForKub8 =>
      'Za plačilo s KUB8 povežite denarnico, ki lahko podpisuje.';

  @override
  String get promotionBuilderKub8Unavailable =>
      'Plačila s KUB8 trenutno niso na voljo.';

  @override
  String get promotionBuilderKub8Required => 'Potrebno';

  @override
  String get promotionBuilderKub8Available => 'Na voljo';

  @override
  String get promotionActionPromote => 'Promoviraj';

  @override
  String get promotionActionBoost => 'Pospeši';

  @override
  String get promotionFeaturedLabel => 'Izpostavljeno';

  @override
  String get promotionCampaignLabel => 'Kampanja';

  @override
  String get promotionCheckoutLabel => 'Plačilo';

  @override
  String get profileAchievementsProgressOnlyTitle => 'Zabeležen mejnik';

  @override
  String get recognitionBadgePanelLoadFailed =>
      'Priznanj trenutno ni mogoče naložiti.';

  @override
  String get recognitionBadgePanelEmpty =>
      'Za zdaj še ni priznanj. Obišči dogodke in sodeluj pri odobritvah, da si prislužiš značke.';

  @override
  String get recognitionBadgePanelAttendance => 'Obiski';

  @override
  String get recognitionBadgePanelParticipation => 'Sodelovanje';

  @override
  String get recognitionBadgePanelApproval => 'Odobritve';

  @override
  String get recognitionBadgePanelCuratorial => 'Kuratorsko';

  @override
  String get recognitionBadgePanelInstitutional => 'Institucionalno';

  @override
  String get recognitionBadgePanelCollectibleProof => 'Dokaz izdaje';

  @override
  String get recognitionBadgePanelMinted => 'Izdano';

  @override
  String get exhibitionDetailPromoteTooltip => 'Promoviraj razstavo';

  @override
  String get eventDetailPromoteLabel => 'Promoviraj';

  @override
  String get eventDetailPromoteTooltip => 'Promoviraj dogodek';

  @override
  String get eventDetailInvitesLabel => 'Povabila';

  @override
  String get eventDetailInvitesTooltip => 'Deli možnosti povabila';

  @override
  String get eventDetailLinkedExhibitionsLabel => 'Povezane razstave';

  @override
  String eventScheduleStatus(String status) {
    String _temp0 = intl.Intl.selectLogic(
      status,
      {
        'scheduled': 'Načrtovan',
        'postponed': 'Prestavljen',
        'cancelled': 'Odpovedan',
        'other': '',
      },
    );
    return '$_temp0';
  }

  @override
  String get eventDataAdaptation => 'Podatki so prirejeni za prikaz dogodka.';

  @override
  String eventDetailOfficialSource(String source) {
    return 'Uradni vir · $source';
  }

  @override
  String eventDetailScheduleTimeZone(String zone) {
    return 'Časovni pas dogodka · $zone';
  }

  @override
  String eventDetailVerifiedVenue(String venue) {
    return 'Preverjeno prizorišče · $venue';
  }

  @override
  String get eventDetailVenueDataLicence => 'Licenca podatkov o prizorišču';

  @override
  String get eventDetailLinkedExhibitionsEmpty =>
      'Za ta dogodek še ni povezanih razstav.';

  @override
  String eventDetailLinkedExhibitionsSummary(Object count) {
    return 'Povezane razstave: $count';
  }

  @override
  String get eventDetailPoapAggregationHint =>
      'Za prevzem značke odpri razstavo.';

  @override
  String programmeFromDay(String day) {
    return 'Od · $day';
  }

  @override
  String programmeUntilDay(String day) {
    return 'Do · $day';
  }

  @override
  String programmeUntilTime(String time) {
    return 'Do $time';
  }

  @override
  String get programmeBadgeLoadFailed => 'Značke ni bilo mogoče naložiti.';

  @override
  String get programmeLinkedExhibitionsLoadFailed =>
      'Povezanih razstav ni bilo mogoče naložiti.';

  @override
  String get programmeProgramLoadFailed => 'Programa ni bilo mogoče naložiti.';

  @override
  String get programmeWorksLoadFailed => 'Del ni bilo mogoče naložiti.';

  @override
  String programmeEndsDay(String day) {
    return 'konec $day';
  }

  @override
  String get programmeEnded => 'Končano';

  @override
  String get programmeMapCoordinates => 'Odpri koordinate na zemljevidu';

  @override
  String get programmeConfirmNote => 'S potrditvijo zabeležiš obisk.';

  @override
  String programmeCancelledSummary(String title) {
    return 'Odpovedano · $title';
  }

  @override
  String exhibitionDetailHostedBy(Object name) {
    return 'Gostitelj: $name';
  }

  @override
  String get recordFactStarts => 'Začetek';

  @override
  String get recordFactEnds => 'Konec';

  @override
  String get recordSoonTitle => 'Kmalu';

  @override
  String get recordFactWhere => 'Kje';

  @override
  String get recordFactOpenToday => 'Danes odprto';

  @override
  String get recordFactWorks => 'Dela';

  @override
  String get recordFactHostedBy => 'Organizator';

  @override
  String get recordOpeningInvite => 'Povabi';

  @override
  String get exhibitionDetailManagementTitle => 'Upravljanje';

  @override
  String get exhibitionDetailPoapTitle => 'Zapis prisotnosti';

  @override
  String get exhibitionDetailPoapDescription =>
      'Prevzemi ta dokaz obiska in ga dodaj v svojo zgodovino priznanj.';

  @override
  String get exhibitionDetailPoapClaimedStatus => 'Prevzeto';

  @override
  String get exhibitionDetailPoapNotClaimedStatus => 'Na voljo za prevzem';

  @override
  String get exhibitionDetailPoapSignedOutHint =>
      'Za prevzem značke obiska se prijavi.';

  @override
  String get exhibitionDetailPoapClaimAction => 'Prevzemi značko';

  @override
  String get exhibitionDetailPoapClaimingAction => 'Prevzemanje…';

  @override
  String get exhibitionDetailPoapClaimSuccessToast => 'Značka prevzeta.';

  @override
  String get exhibitionDetailPoapClaimFailedToast =>
      'Značka trenutno ni mogoče prevzeti.';

  @override
  String get scanProofDetectedToast => 'Zaznan je sken.';

  @override
  String get scanProofVerifiedToast => 'Dokaz je preverjen.';

  @override
  String get scanProofClaimingToast => 'Prevzemam dokaz obiska.';

  @override
  String get scanProofAlreadyClaimedToast => 'Dokaz obiska je že prevzet.';

  @override
  String get scanProofExpiredToast => 'Dokaz je potekel. Skeniraj znova.';

  @override
  String get exhibitionDetailPoapAttendanceHint =>
      'Obisk potrdi na prizorišču.';

  @override
  String get exhibitionDetailPoapEligibilityClaimed => 'Že prevzeto';

  @override
  String get exhibitionDetailPoapEligibilityVerified => 'Prisotnost potrjena';

  @override
  String get exhibitionDetailPoapEligibilityVisitRequired => 'Zahtevan obisk';

  @override
  String get exhibitionDetailPoapEligibilitySignedOut => 'Zahtevana je prijava';

  @override
  String get exhibitionDetailPoapEligibilityClaimReadyHint =>
      'Tvoja prisotnost je potrjena. Značko lahko zdaj prevzameš.';

  @override
  String get exhibitionDetailPoapEligibilityNotPublished => 'Ni objavljeno';

  @override
  String get exhibitionDetailPoapEligibilityNotPublishedHint =>
      'Preden lahko udeleženci prevzamejo značko, razstavo objavi.';

  @override
  String get exhibitionDetailPoapEligibilityMarkerLinkRequired =>
      'Povezava do označevalca je potrebna';

  @override
  String get exhibitionDetailPoapEligibilityMarkerLinkHint =>
      'Odpri povezani označevalec ali pot QR, da odkleniš možnost prevzema.';

  @override
  String get exhibitionDetailPoapEligibilityAttendanceRequired =>
      'Potrebna je prisotnost';

  @override
  String get exhibitionDetailPoapEligibilityAttendanceHint =>
      'Pred prevzemom značke potrdi obisk na prizorišču.';

  @override
  String get exhibitionDetailPoapProofTypeMarkerAttendance =>
      'Prisotnost pri označevalcu';

  @override
  String get exhibitionDetailPoapLinkedMarkersLabel => 'Povezani označevalci';

  @override
  String get exhibitionDetailPoapLatestCheckInLabel => 'Zadnja prijava';

  @override
  String get exhibitionDetailAttendanceConfirmAction => 'Potrdi prisotnost';

  @override
  String get exhibitionDetailAttendanceConfirmingAction => 'Potrjujem…';

  @override
  String get exhibitionDetailAttendanceAlreadyCheckedIn =>
      'Prisotnost je že zabeležena';

  @override
  String get exhibitionDetailAttendanceMoveCloserHint =>
      'Približaj se za potrditev prisotnosti.';

  @override
  String get exhibitionDetailAttendanceConfirmedToast => 'Prisotnost potrjena.';

  @override
  String get exhibitionDetailAttendanceAlreadyCheckedInToast =>
      'Prisotnost je že zabeležena.';

  @override
  String get exhibitionDetailAttendanceUnableToConfirmToast =>
      'Prisotnosti ni mogoče potrditi.';

  @override
  String exhibitionDetailAttendanceRewardPending(Object amount) {
    return '+$amount priznanja KUB8 (v obdelavi)';
  }

  @override
  String get mapMarkerMoreInfo => 'Več informacij';

  @override
  String get exhibitionDetailOpenPageCta => 'Odpri stran razstave';

  @override
  String get exhibitionNotFound => 'Razstave ni mogoče najti';

  @override
  String get exhibitionDetailProgramTitle => 'Program';

  @override
  String get exhibitionDetailProgramEmpty =>
      'Tej razstavi še ni dodanih dogodkov.';

  @override
  String get exhibitionDetailProgramOpenEvent => 'Odpri dogodek';

  @override
  String get exhibitionDetailProgramLinkEvent => 'Poveži dogodek';

  @override
  String get exhibitionDetailProgramCreateEvent => 'Ustvari dogodek';

  @override
  String get exhibitionDetailProgramManage => 'Uredi program';

  @override
  String get exhibitionDetailProgramRemoveEvent => 'Odstrani iz programa';

  @override
  String get exhibitionDetailPoapNoneConfiguredOwnerHint =>
      'Zapis prisotnosti še ni nastavljen. Vklopi ga v urejevalniku razstave.';

  @override
  String get eventRelationTypeOpening => 'Otvoritev';

  @override
  String get eventRelationTypeArtistTalk => 'Pogovor z umetnikom';

  @override
  String get eventRelationTypeGuidedTour => 'Vodeni ogled';

  @override
  String get eventRelationTypeWorkshop => 'Delavnica';

  @override
  String get eventRelationTypePerformance => 'Performans';

  @override
  String get eventRelationTypeLecture => 'Predavanje';

  @override
  String get eventRelationTypeScreening => 'Projekcija';

  @override
  String get eventRelationTypeProgram => 'Program';

  @override
  String get eventRelationTypeOther => 'Drugo';

  @override
  String get eventDetailLinkedExhibitionsTitle => 'Povezane razstave';

  @override
  String get eventDetailOpenExhibitionCta => 'Odpri razstavo';

  @override
  String get eventDetailLinkExhibition => 'Poveži razstavo';

  @override
  String get eventDetailCreateExhibition => 'Ustvari razstavo';

  @override
  String get eventDetailManageLinks => 'Uredi povezave';

  @override
  String get eventDetailUnlinkExhibition => 'Odstrani povezavo z razstavo';

  @override
  String get eventDetailPoapTitle => 'Zapis prisotnosti';

  @override
  String get eventDetailPoapDescription => 'Značka prisotnosti za ta dogodek.';

  @override
  String get eventDetailPoapEligibilityNotPublished => 'Dogodek ni objavljen';

  @override
  String get eventDetailPoapEligibilityNotPublishedHint =>
      'Zapis prisotnosti bo mogoče shraniti, ko bo dogodek objavljen.';

  @override
  String get eventDetailPoapScanProofRequired =>
      'Potrebno je dokazilo s skeniranjem';

  @override
  String get eventDetailPoapScanProofRequiredHint =>
      'Za prevzem značke skeniraj QR kodo na dogodku.';

  @override
  String get eventDetailPoapCheckInFirstHint =>
      'Za prevzem značke se najprej prijavi na lokaciji dogodka.';

  @override
  String get eventDetailPoapClaimFailedToast =>
      'Zapisa prisotnosti ni bilo mogoče shraniti. Poskusi znova.';

  @override
  String get eventDetailPoapClaimSuccessToast =>
      'Zapis prisotnosti je shranjen.';

  @override
  String get creatorPoapSectionTitle => 'Značka prisotnosti';

  @override
  String get creatorPoapSectionSubtitle =>
      'Nagradi obiskovalce z značko prisotnosti.';

  @override
  String get creatorPoapEnableTitle => 'Omogoči značko prisotnosti';

  @override
  String get creatorPoapEnableSubtitle =>
      'Obiskovalci lahko prevzamejo značko prisotnosti.';

  @override
  String get creatorPoapTitleLabel => 'Naslov značke';

  @override
  String get creatorPoapDescriptionLabel => 'Opis značke';

  @override
  String get creatorPoapIconLabel => 'Ikona značke';

  @override
  String get creatorPoapRarityLabel => 'Redkost';

  @override
  String get creatorPoapRewardLabel => 'Nagrada KUB8';

  @override
  String get creatorPoapProofTypeLabel => 'Dokazilo za prevzem';

  @override
  String get creatorPoapProofMarkerAttendance => 'Prisotnost pri označevalcu';

  @override
  String get creatorPoapProofScan => 'Dokazilo QR / skeniranje';

  @override
  String get creatorPoapPreviewLabel => 'Predogled';

  @override
  String get creatorPoapTitleRequired => 'Naslov značke je obvezen';

  @override
  String get creatorPoapSyncFailedWarning =>
      'Shranjeno, vendar značke prisotnosti ni bilo mogoče posodobiti. Poskusi znova v urejevalniku.';

  @override
  String get creatorRelationSyncFailedWarning =>
      'Shranjeno, vendar povezovanja ni bilo mogoče dokončati. Poskusi znova v urejevalniku.';

  @override
  String get creatorDescriptionTooLongError =>
      'Opis je predolg (največ 10.000 znakov).';

  @override
  String get markerEditorSavedLinkSyncingToast =>
      'Označevalec je shranjen, povezava z razstavo se usklajuje …';

  @override
  String get markerEditorLinkSyncFailedWarning =>
      'Označevalec je shranjen, vendar povezave z razstavo ni bilo mogoče uskladiti. Poskusi znova v urejevalniku.';

  @override
  String exhibitionCreatorProgramLinkedCount(Object count) {
    return 'Povezani dogodki: $count';
  }

  @override
  String get poapRarityCommon => 'Običajna';

  @override
  String get poapRarityUncommon => 'Neobičajna';

  @override
  String get poapRarityRare => 'Redka';

  @override
  String get poapRarityEpic => 'Epska';

  @override
  String get poapRarityLegendary => 'Legendarna';

  @override
  String get eventCreatorLinkedExhibitionsTitle => 'Povezane razstave';

  @override
  String get eventCreatorLinkedExhibitionsSubtitle =>
      'Poveži ta dogodek z eno ali več razstavami.';

  @override
  String get eventCreatorLinkedExhibitionsEmpty =>
      'Nobena razstava ni izbrana.';

  @override
  String get eventCreatorAddExhibition => 'Poveži razstavo';

  @override
  String get eventCreatorCreateExhibitionForEvent =>
      'Ustvari razstavo za ta dogodek';

  @override
  String get eventCreatorNoExhibitionsToLink =>
      'Ne upravljaš še nobene razstave.';

  @override
  String get exhibitionCreatorProgramTitle => 'Program';

  @override
  String get exhibitionCreatorProgramSubtitle =>
      'Dodaj otvoritve, pogovore, vodene oglede in druge dogodke.';

  @override
  String get exhibitionCreatorProgramEmpty => 'Ni še povezanih dogodkov.';

  @override
  String get exhibitionCreatorAttachEvent => 'Poveži dogodek';

  @override
  String get exhibitionCreatorCreateEventForExhibition => 'Ustvari dogodek';

  @override
  String get exhibitionCreatorNoEventsToLink =>
      'Ne upravljaš še nobenega dogodka.';

  @override
  String get exhibitionCreatorRelationTypeLabel => 'Vrsta povezave';

  @override
  String get selectEventsDialogTitle => 'Izberi dogodke';

  @override
  String get selectExhibitionsDialogTitle => 'Izberi razstave';

  @override
  String get authVerifyEmailSuccessTitle => 'E-pošta potrjena';

  @override
  String get authVerifyEmailSuccessBodyAutoContinue =>
      'Odpiramo tvoje art.kubus okolje…';

  @override
  String authVerifyEmailSuccessBodyAutoContinueWithEmail(String email) {
    return '$email je potrjen. Odpiramo tvoje art.kubus okolje…';
  }

  @override
  String get authVerifyEmailSuccessBodyManual =>
      'Tvoj e-poštni naslov je potrjen. Nadaljuj z nastavitvijo računa art.kubus.';

  @override
  String authVerifyEmailSuccessBodyManualWithEmail(String email) {
    return '$email je potrjen. Nadaljuj z nastavitvijo računa art.kubus.';
  }

  @override
  String get authVerifyEmailContinueNow => 'Nadaljuj zdaj';

  @override
  String get authVerifyEmailContinue => 'Nadaljuj';

  @override
  String get authVerifyEmailSessionFailed =>
      'Nadaljevanje po potrditvi ni uspelo. Poskusi znova.';

  @override
  String get walletSetupTitle => 'Zaščiti svojo art.kubus identiteto';

  @override
  String get walletSetupSubtitle =>
      'Ustvari denarnico. Nadzor ostane v tvojih rokah.';

  @override
  String get walletSetupAccountNote =>
      'Še naprej se prijavljaš s svojim računom — denarnica postane tvoja javna identiteta.';

  @override
  String get walletSetupCreateTitle => 'Ustvari novo art.kubus denarnico';

  @override
  String get walletSetupCreateBody =>
      'Ustvari novo denarnico in jo poveži z računom, ki si ga pravkar ustvaril.';

  @override
  String get walletSetupCreateAction => 'Ustvari denarnico';

  @override
  String get walletSetupAlreadyHaveWallet => 'Denarnico že imam';

  @override
  String walletSetupSignedInAs(String name) {
    return 'Račun: $name';
  }

  @override
  String get walletSetupImportTitle => 'Uvozi obstoječo denarnico';

  @override
  String get walletSetupImportBody =>
      'Uporabi obnovitveno frazo za denarnico, ki jo že imaš.';

  @override
  String get walletSetupImportAction => 'Uvozi denarnico';

  @override
  String get walletSetupImportLinkAction => 'Poveži uvoženo denarnico';

  @override
  String get walletSetupConnectTitle => 'Poveži zunanjo denarnico';

  @override
  String get walletSetupConnectBody =>
      'Poveži brskalniško ali mobilno denarnico, ki jo že uporabljaš.';

  @override
  String get walletSetupConnectAction => 'Poveži denarnico';

  @override
  String get walletSetupRecoveryPhraseLabel => 'Obnovitvena fraza';

  @override
  String get walletSetupEnterRecoveryPhraseInline =>
      'Vnesi obnovitveno frazo za uvoz denarnice.';

  @override
  String get walletSetupDisabledError =>
      'Povezava denarnice je trenutno onemogočena.';

  @override
  String get walletSetupSessionMissingError =>
      'Seje tvojega računa ni bilo mogoče potrditi. Pojdi korak nazaj in se znova prijavi — ne ustvarjaj novega računa.';

  @override
  String get walletSetupGenericLinkError =>
      'Ni bilo mogoče potrditi, ali je denarnica povezana. Pred ponovnim poskusom preveri stanje denarnice v svojem računu.';

  @override
  String get walletSetupStatusLoginAccount => 'Prijavni račun';

  @override
  String walletSetupStatusAccountId(String id) {
    return 'ID računa $id';
  }

  @override
  String get walletSetupStatusAuthenticatedAccount => 'Preverjen račun';

  @override
  String get walletSetupStatusLocalWallet => 'Lokalna denarnica';

  @override
  String get walletSetupStatusAccountLink => 'Povezava računa';

  @override
  String get walletSetupStatusVerification => 'Preverjanje';

  @override
  String walletSetupStatusVerifiedLinked(String wallet) {
    return 'Potrjena povezana denarnica $wallet';
  }

  @override
  String get walletSetupPhaseReady => 'Izberi dejanje za nadaljevanje.';

  @override
  String get walletSetupPhaseCreating => 'Ustvarjam lokalno denarnico…';

  @override
  String get walletSetupPhaseWalletReady =>
      'Lokalna denarnica je pripravljena — pripravljam povezavo računa.';

  @override
  String get walletSetupPhaseLinking =>
      'Povezujem denarnico z računom in preverjam…';

  @override
  String get walletSetupPhaseLinked => 'Denarnica je povezana s tem računom.';

  @override
  String get walletSetupDifferentWallet =>
      'S tem računom je povezana druga denarnica.';

  @override
  String get walletSetupPhaseFailed => 'Preveri stanje povezave denarnice';

  @override
  String get onboardingStageWelcome => 'Dobrodošlica';

  @override
  String get onboardingStageAccount => 'Račun';

  @override
  String get onboardingStageProfile => 'Profil';

  @override
  String get onboardingStageWallet => 'Denarnica';

  @override
  String get onboardingStageSecure => 'Zaščita';

  @override
  String get onboardingStageEnter => 'Vstopi v art.kubus';

  @override
  String onboardingStageProgress(int current, int total) {
    return 'Korak $current od $total';
  }

  @override
  String get analyticsMetricFollowersLabel => 'Sledilci';

  @override
  String get analyticsMetricFollowersDescription =>
      'Osebe, ki sledijo temu profilu.';

  @override
  String get analyticsMetricFollowingLabel => 'Sledim';

  @override
  String get analyticsMetricFollowingDescription =>
      'Profili, ki jim ta denarnica sledi.';

  @override
  String get analyticsMetricPostsLabel => 'Objave';

  @override
  String get analyticsMetricPostsDescription =>
      'Objave v skupnosti, ki jih je objavil ta profil.';

  @override
  String get analyticsMetricCommentsLabel => 'Komentarji';

  @override
  String get analyticsMetricCommentsDescription =>
      'Komentarji, ki jih je napisal ta profil.';

  @override
  String get analyticsMetricArtworksLabel => 'Umetnine';

  @override
  String get analyticsMetricArtworksDescription =>
      'Aktivne umetnine, pripisane temu profilu.';

  @override
  String get analyticsMetricPublicStreetArtAddedLabel => 'Ulična umetnost';

  @override
  String get analyticsMetricPublicStreetArtAddedDescription =>
      'Javne oznake ulične umetnosti, ki jih je dodal ta profil.';

  @override
  String get analyticsMetricArEnabledArtworksLabel => 'AR umetnine';

  @override
  String get analyticsMetricArEnabledArtworksDescription =>
      'Objavljene umetnine z omogočenim AR.';

  @override
  String get analyticsMetricCollectionsLabel => 'Zbirke';

  @override
  String get analyticsMetricCollectionsDescription =>
      'Zbirke, ki jih je ustvaril ta profil.';

  @override
  String get analyticsMetricLikesGivenLabel => 'Oddani všečki';

  @override
  String get analyticsMetricLikesGivenDescription =>
      'Všečki, ki jih je ta profil oddal.';

  @override
  String get analyticsMetricAchievementsUnlockedLabel => 'Značke';

  @override
  String get analyticsMetricAchievementsUnlockedDescription =>
      'Odklenjene značke.';

  @override
  String get analyticsMetricLikesReceivedDescription =>
      'Prejeti všečki na javnih delih in objavah.';

  @override
  String get analyticsMetricViewsReceivedDescription =>
      'Ogledi javnih del, objav, dogodkov in razstav.';

  @override
  String get analyticsMetricEventsHostedLabel => 'Gostovani dogodki';

  @override
  String get analyticsMetricEventsHostedDescription =>
      'Dogodki v lasti ali gostovanju tega profila.';

  @override
  String get analyticsMetricVisitorsReceivedLabel => 'Obiskovalci';

  @override
  String get analyticsMetricVisitorsReceivedDescription =>
      'Ogledi gostovanih dogodkov in razstav.';

  @override
  String get analyticsMetricExhibitionsLabel => 'Razstave';

  @override
  String get analyticsMetricExhibitionsDescription =>
      'Razstave, v katerih sodeluje ta profil.';

  @override
  String get analyticsMetricExhibitionArtworksLabel => 'Razstavljene umetnine';

  @override
  String get analyticsMetricExhibitionArtworksDescription =>
      'Umetnine, vključene v lastne razstave.';

  @override
  String get analyticsMetricArtworksDiscoveredLabel => 'Odkritja';

  @override
  String get analyticsMetricArtworksDiscoveredDescription =>
      'Umetnine, ki jih je ta profil odkril.';

  @override
  String get analyticsMetricArSessionsLabel => 'AR seje';

  @override
  String get analyticsMetricArSessionsDescription =>
      'AR seje, ki jih je začel ta profil.';

  @override
  String get analyticsMetricViewsGivenDescription =>
      'Ogledi vsebin s tega profila.';

  @override
  String get analyticsMetricEngagementDescription =>
      'Uteženi všečki, komentarji, deljenja in shranjevanja.';

  @override
  String get analyticsMetricViewsLabel => 'Ogledi';

  @override
  String get analyticsMetricViewsDescription => 'Ogledi izbrane entitete.';

  @override
  String get analyticsMetricLikesLabel => 'Všečki';

  @override
  String get analyticsMetricLikesDescription => 'Všečki izbrane entitete.';

  @override
  String get analyticsMetricSharesLabel => 'Deljenja';

  @override
  String get analyticsMetricSharesDescription => 'Deljenja izbrane entitete.';

  @override
  String get analyticsMetricSavesLabel => 'Shranjevanja';

  @override
  String get analyticsMetricSavesDescription =>
      'Shranjeni zaznamki izbrane entitete.';

  @override
  String get analyticsMetricUsersLabel => 'Uporabniki';

  @override
  String get analyticsMetricUsersDescription =>
      'Število registriranih uporabnikov.';

  @override
  String get analyticsMetricProfilesLabel => 'Profili';

  @override
  String get analyticsMetricProfilesDescription => 'Število javnih profilov.';

  @override
  String get analyticsMetricGroupsLabel => 'Skupine';

  @override
  String get analyticsMetricGroupsDescription => 'Javne skupine skupnosti.';

  @override
  String get analyticsMetricFollowsLabel => 'Sledenja';

  @override
  String get analyticsMetricFollowsDescription =>
      'Sledilske povezave na platformi.';

  @override
  String get analyticsMetricDaoTotalProposalsLabel => 'Vsi predlogi';

  @override
  String get analyticsMetricDaoTotalProposalsDescription =>
      'Predlogi upravljanja, ustvarjeni v DAO.';

  @override
  String get analyticsMetricDaoActiveProposalsLabel => 'Aktivni predlogi';

  @override
  String get analyticsMetricDaoActiveProposalsDescription =>
      'Predlogi, trenutno odprti za glasovanje.';

  @override
  String get analyticsMetricDaoVotesCastLabel => 'Oddani glasovi';

  @override
  String get analyticsMetricDaoVotesCastDescription =>
      'Glasovi, oddani pri predlogih DAO.';

  @override
  String get analyticsMetricDaoDelegatesLabel => 'Delegati';

  @override
  String get analyticsMetricDaoDelegatesDescription =>
      'Delegati, na katere je mogoče prenesti glasovalno moč.';

  @override
  String get analyticsMetricDaoAverageVotingPowerLabel =>
      'Povpr. glasovalna moč';

  @override
  String get analyticsMetricDaoAverageVotingPowerDescription =>
      'Povprečna glasovalna moč delegatov.';

  @override
  String get analyticsMetricDaoTreasuryAmountLabel => 'Zakladnica';

  @override
  String get analyticsMetricDaoTreasuryAmountDescription =>
      'Trenutna vrednost zakladnice DAO.';

  @override
  String get analyticsMetricDaoTreasuryInflowLabel => 'Prilivi v zakladnico';

  @override
  String get analyticsMetricDaoTreasuryInflowDescription =>
      'Prilivi sredstev v zakladnico DAO.';

  @override
  String get analyticsMetricDaoTreasuryOutflowLabel => 'Odlivi iz zakladnice';

  @override
  String get analyticsMetricDaoTreasuryOutflowDescription =>
      'Odlivi sredstev iz zakladnice DAO.';

  @override
  String get analyticsMetricDaoRecentTransactionsLabel => 'Nedavne transakcije';

  @override
  String get analyticsMetricDaoRecentTransactionsDescription =>
      'Nedavna aktivnost zakladnice in izvrševanja DAO.';

  @override
  String get analyticsPresetProfileTitle => 'Analitika profila';

  @override
  String get analyticsPresetProfileScopeLabel => 'Profil';

  @override
  String get analyticsPresetProfileSubtitle =>
      'Občinstvo, objavljanje in vključenost profila.';

  @override
  String get analyticsPresetCommunityTitle => 'Analitika skupnosti';

  @override
  String get analyticsPresetCommunityScopeLabel => 'Skupnost';

  @override
  String get analyticsPresetCommunitySubtitle =>
      'Objave, pogovori in odziv skupnosti.';

  @override
  String get analyticsPresetArtistTitle => 'Analitika umetnika';

  @override
  String get analyticsPresetArtistScopeLabel => 'Umetniški studio';

  @override
  String get analyticsPresetInstitutionTitle => 'Analitika institucije';

  @override
  String get analyticsPresetInstitutionScopeLabel => 'Središče institucije';

  @override
  String get analyticsPresetPlatformTitle => 'Analitika platforme';

  @override
  String get analyticsPresetPlatformScopeLabel => 'Platforma';

  @override
  String get analyticsPresetPlatformSubtitle =>
      'Zdravje in uporaba platforme (samo za skrbnike).';

  @override
  String get analyticsPresetDaoTitle => 'Analitika DAO';

  @override
  String get analyticsPresetDaoScopeLabel => 'DAO';

  @override
  String get analyticsPresetDaoSubtitle =>
      'Predlogi upravljanja, glasovanje, delegati in tok zakladnice.';

  @override
  String get analyticsScopePublicLabel => 'Javno';

  @override
  String get analyticsScopePrivateLabel => 'Zasebno';

  @override
  String get analyticsBlockedWalletRequiredTitle => 'Poveži denarnico';

  @override
  String get analyticsBlockedWalletRequiredDescription =>
      'Analitika je na voljo, ko je denarnica povezana.';

  @override
  String get analyticsBlockedDisabledTitle => 'Analitika je onemogočena';

  @override
  String get analyticsBlockedDisabledDescription =>
      'V nastavitvah omogoči analitiko za prikaz grafov in vpogledov.';

  @override
  String get analyticsBlockedOpenSettings => 'Odpri nastavitve';

  @override
  String get analyticsProfileDisabledMessage =>
      'Tvoje številke so izklopljene. Vklopi jih in poglej, kolikokrat so odprli tvoja dela.';

  @override
  String get analyticsBlockedUnavailableTitle => 'Analitika ni na voljo';

  @override
  String get analyticsBlockedUnavailableDescription =>
      'Analitika v tej različici aplikacije ni na voljo.';

  @override
  String get analyticsBlockedAdminRequiredTitle => 'Skrbniška analitika';

  @override
  String get analyticsBlockedAdminRequiredDescription =>
      'Analitika platforme zahteva skrbniško sejo.';

  @override
  String get analyticsBlockedOwnerRequiredTitle => 'Zasebna analitika';

  @override
  String get analyticsBlockedOwnerRequiredDescription =>
      'Uporabi denarnico, ki je lastnica tega delovnega prostora.';

  @override
  String get analyticsBlockedPrivateOnlyTitle => 'Zasebna analitika';

  @override
  String get analyticsBlockedPrivateOnlyDescription =>
      'Ta analitični prostor je na voljo samo lastniku.';

  @override
  String get analyticsBlockedArtistPendingTitle =>
      'Preverjanje umetnika je v teku';

  @override
  String get analyticsBlockedArtistPendingDescription =>
      'Analitika umetnika se odklene po odobritvi DAO.';

  @override
  String get analyticsBlockedArtistRejectedTitle =>
      'Preverjanje umetnika je zavrnjeno';

  @override
  String get analyticsBlockedArtistRejectedDescription =>
      'Za uporabo analitike umetnika je potrebna odobrena umetniška vloga.';

  @override
  String get analyticsBlockedArtistApprovalRequiredTitle =>
      'Potrebna je odobritev umetnika';

  @override
  String get analyticsBlockedArtistApprovalRequiredDescription =>
      'Za odklep analitike umetnika oddaj vlogo za DAO preverjanje umetnika.';

  @override
  String get analyticsBlockedInstitutionPendingTitle =>
      'Preverjanje institucije je v teku';

  @override
  String get analyticsBlockedInstitutionPendingDescription =>
      'Številke se odprejo, ko bo tvoja ustanova odobrena.';

  @override
  String get analyticsBlockedInstitutionRejectedTitle =>
      'Preverjanje institucije je zavrnjeno';

  @override
  String get analyticsBlockedInstitutionRejectedDescription =>
      'Za uporabo analitike je potrebna odobrena vloga institucije.';

  @override
  String get analyticsBlockedInstitutionApprovalRequiredTitle =>
      'Potrebna je odobritev institucije';

  @override
  String get analyticsBlockedInstitutionApprovalRequiredDescription =>
      'Za te številke oddaj vlogo za pregled ustanove.';

  @override
  String get analyticsNoMetricsTitle => 'Ni podprtih metrik';

  @override
  String get analyticsNoMetricsDescription =>
      'Ta analitični pogled nima metrik za trenutni obseg.';

  @override
  String get analyticsSeriesUnavailableTitle => 'Časovna vrsta ni na voljo';

  @override
  String get analyticsSeriesUnavailableDescription =>
      'Ta metrika je na voljo samo kot trenutni posnetek.';

  @override
  String get analyticsLoadingLabel => 'Nalaganje analitike';

  @override
  String get analyticsRefreshingLabel => 'Posodabljanje …';

  @override
  String get analyticsExportAction => 'Izvozi';

  @override
  String analyticsTrendTitle(Object metric) {
    return '$metric – trend';
  }

  @override
  String analyticsTrendComparedSubtitle(Object timeframe) {
    return '$timeframe v primerjavi s prejšnjim obdobjem';
  }

  @override
  String get analyticsTrendErrorTitle => 'Trenda ni mogoče naložiti';

  @override
  String get analyticsTrendErrorDescription =>
      'Poskusi z drugo metriko ali drugim obdobjem.';

  @override
  String get analyticsSeriesCurrentLabel => 'Trenutno';

  @override
  String get analyticsSeriesPreviousLabel => 'Prejšnje';

  @override
  String get analyticsComparisonSectionTitle => 'Primerjava';

  @override
  String get analyticsComparisonsEmptyTitle => 'Primerjave še ni';

  @override
  String get analyticsBreakdownSectionTitle => 'Razčlenitev';

  @override
  String analyticsPreviousValueLabel(Object value) {
    return 'Prejšnje: $value';
  }

  @override
  String get analyticsComparisonAverageBucketLabel => 'Povprečje na interval';

  @override
  String get analyticsComparisonActivityCoverage => 'Pokritost aktivnosti';

  @override
  String analyticsInsightActivePatternTitle(Object timeframe) {
    return 'Vzorec aktivnosti ($timeframe)';
  }

  @override
  String analyticsInsightActivePatternDescription(
      Object activeBuckets, Object totalBuckets, Object metric) {
    return '$activeBuckets od $totalBuckets intervalov je zabeležilo: $metric.';
  }

  @override
  String get analyticsInsightPeakTitle => 'Najmočnejši interval';

  @override
  String analyticsInsightPeakDescription(Object value) {
    return 'Najmočnejši interval je dosegel $value.';
  }

  @override
  String get analyticsInsightMomentumUpTitle => 'Zagon se je okrepil';

  @override
  String get analyticsInsightMomentumDownTitle => 'Zagon se je umiril';

  @override
  String analyticsInsightMomentumDescription(Object metric, Object change) {
    return '$metric: $change glede na prejšnje obdobje.';
  }

  @override
  String analyticsShareMetricValue(Object metric) {
    return 'Metrika: $metric';
  }

  @override
  String analyticsShareTotalValue(Object total) {
    return 'Skupaj: $total';
  }

  @override
  String analyticsExportSubjectLabel(Object preset, Object metric) {
    return 'Izvoz: $preset – $metric';
  }

  @override
  String analyticsCardSemanticsLabel(Object metric) {
    return 'Analitika: $metric';
  }

  @override
  String get analyticsFilterSheetTitle => 'Filtri analitike';

  @override
  String get analyticsFilterTimeframeSectionTitle => 'Časovno obdobje';

  @override
  String get analyticsFilterSummaryTooltip => 'Prilagodi filtre analitike';

  @override
  String get analyticsTimeframeLabel24h => 'Zadnjih 24 ur';

  @override
  String get analyticsTimeframeLabel7d => 'Zadnjih 7 dni';

  @override
  String get analyticsTimeframeLabel30d => 'Zadnjih 30 dni';

  @override
  String get analyticsTimeframeLabel90d => 'Zadnjih 90 dni';

  @override
  String get analyticsTimeframeLabel1y => 'Zadnje leto';

  @override
  String get desktopProfileAnalyticsDialogIntro =>
      'Odpri enotno analitiko in začni v kontekstu, ki ga želiš pregledati.';

  @override
  String get desktopProfileAnalyticsProfileSubtitle =>
      'Doseg profila, rast sledilcev, ogledi in lastni signali.';

  @override
  String get desktopProfileAnalyticsCommunitySubtitle =>
      'Objave v skupnosti, všečki in vključenost v isti analitiki.';

  @override
  String get profileAccountHealthTitle => 'Zdravje računa';

  @override
  String get profileAccountHealthAdvisoryLabel => 'Predlogi za račun';

  @override
  String get commonNotNow => 'Ne zdaj';

  @override
  String get commonDismiss => 'Opusti';

  @override
  String get authSecureAccountBannerCta => 'Zavaruj';

  @override
  String get spatialProcessTitle => 'Obdelaj prostorski zajem';

  @override
  String get spatialProcessLocalTitle => 'To vozlišče kubus Node';

  @override
  String get spatialProcessLocalPrivacy =>
      'Izvorni zajem ostane na strojni opremi, ki jo nadzoruješ.';

  @override
  String get spatialProcessNetworkTitle => 'Omrežje kubus';

  @override
  String spatialProcessNetworkAvailable(int count) {
    return 'Na voljo je $count združljivih vozlišč';
  }

  @override
  String get spatialProcessNetworkPrivacy =>
      'Zajem se šifrirano prenese in začasno obdela na izbranem ponudnikovem vozlišču.';

  @override
  String get spatialProcessMaximumPrivacy =>
      'Za največ zasebnosti izberi lokalno obdelavo.';

  @override
  String get spatialProcessNoLocalGpu => 'Združljiv lokalni GPU ni bil zaznan.';

  @override
  String get spatialProcessKeepLocal => 'Ohrani zajem lokalno';

  @override
  String get spatialProcessStart => 'Začni obdelavo';

  @override
  String get spatialProcessAutoSelect => 'Samodejno izberi najboljše vozlišče';

  @override
  String get spatialProcessAdvanced => 'Izberi vozlišče';

  @override
  String get spatialProcessReady => 'Pripravljeno';

  @override
  String spatialProcessJobsAhead(int count) {
    return 'Pred tabo je $count nalog';
  }

  @override
  String spatialProcessSuccessRate(Object rate) {
    return '$rate % uspešno zaključenih nalog';
  }

  @override
  String get spatialRemotePrivacyTitle =>
      'Želiš uporabiti GPU v omrežju kubus?';

  @override
  String get spatialRemotePrivacyBody =>
      'Zajem se šifrirano prenese na izbrano računsko vozlišče, kjer se izvorni podatki začasno dešifrirajo za izvedbo obdelave. Izvorni zajem se ne objavi v javnem arhivu.';

  @override
  String get spatialRemotePrivacyConfirm => 'Nadaljuj z omrežnim GPU-jem';

  @override
  String get spatialResultReviewTitle => 'Prostorski rezultat je pripravljen';

  @override
  String get spatialResultReviewBody =>
      'Pred objavo preglej neobjavljeni rezultat. Z objavo izbrane prostorske različice dodaš v javni arhiv art.kubus, kjer jih sodelujoča vozlišča ohranjajo na voljo. Izvorni zajem ostane lokalno na tvojem vozlišču kubus Node. Če rezultat ostane neobjavljen, potrdiš zaključeno računsko nalogo, ne da bi ga dodal v javni arhiv; njegov CID v Kubo je nenaveden, ne pa kriptografsko zaseben, če ga izve druga oseba.';

  @override
  String get spatialResultKeepPrivate => 'Ohrani neobjavljeno';

  @override
  String get spatialResultReject => 'Zavrni rezultat';

  @override
  String get spatialResultPublish => 'Objavi prostorski arhiv';

  @override
  String get kubusNodeCompute => 'Računsko omrežje';

  @override
  String get kubusNodeComputeTitle => 'Računsko omrežje';

  @override
  String get kubusNodeComputeBody =>
      'Deljenje GPU-ja je prostovoljno. Lokalna opravila imajo prednost, prispevek k arhivu pa ostaja obvezen.';

  @override
  String get kubusNodeOfferGpu => 'Ponudi GPU omrežju kubus';

  @override
  String get kubusNodeOfferGpuBody =>
      'Sprejemaj nova združljiva prostorska opravila drugih uporabnikov art.kubus.';

  @override
  String get kubusNodePauseRemoteJobs =>
      'Začasno ustavi sprejem novih oddaljenih opravil';

  @override
  String get kubusNodeMaxRemoteJobs => 'Največ sočasnih oddaljenih opravil';

  @override
  String get kubusNodeArchiveContribution => 'Prispevek k arhivu';

  @override
  String get kubusNodeComputeContribution => 'Računski prispevek';

  @override
  String get kubusNodePendingTotal => 'Skupaj v čakanju';

  @override
  String get kubusNodeSettlementPending =>
      'Omrežje nagrade trenutno le beleži. Poravnava še ni aktivna.';

  @override
  String get kubusNodeVerifiedArchiveCopy =>
      'Zapisi o prispevku KUB8 se izračunajo iz preverjene razpoložljivosti javnega arhiva, zdravega sodelovanja in uspešnega pridobivanja vsebin.';

  @override
  String get kubusNodeVerifiedComputeCopy =>
      'Če prostovoljno ponudiš prosto zmogljivost GPU-ja, se uspešno zaključena in preverjena omrežna računska opravila lahko upoštevajo v tvojem zapisu nagrad KUB8.';

  @override
  String get kubusNodeParticipationContributing => 'Prispeva';

  @override
  String get kubusNodeParticipationDegraded => 'Povezava je prekinjena';

  @override
  String get kubusNodeParticipationLocked =>
      'Potrebno je sodelovanje v omrežju';

  @override
  String get kubusNodeRemoteJobsCompleted => 'Zaključena oddaljena opravila';

  @override
  String get spatialArchiveTitle => 'Prostorski arhiv';

  @override
  String get spatialViewIn3d => 'Prikaži v 3D';

  @override
  String spatialCaptureCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count prostorskih zajemov',
      few: '$count prostorski zajemi',
      two: '$count prostorska zajema',
      one: '$count prostorski zajem',
    );
    return '$_temp0';
  }

  @override
  String spatialCapturedOn(String date) {
    return 'Zajeto $date';
  }

  @override
  String get spatialHistoryTitle => 'Prostorska zgodovina';

  @override
  String get spatialLoadArchiveQuality => 'Naloži arhivsko kakovost';

  @override
  String spatialLoadArchiveQualityWithSize(String size) {
    return 'Naloži arhivsko kakovost ($size)';
  }

  @override
  String get spatialArchiveConsentBody =>
      'Arhivska različica je zajem v polni podrobnosti. Je velika in lahko porabi veliko podatkov, zato se naloži le, ko to želiš.';

  @override
  String get spatialArchiveConfirmTitle => 'Naložim velik arhiv?';

  @override
  String spatialArchiveConfirmBody(String size) {
    return 'Prenos je velik približno $size. Nadaljuj le na povezavi, ki jo želiš uporabiti.';
  }

  @override
  String get spatialArchiveConfirmBodyUnknownSize =>
      'Prenos je velik, njegova velikost pa ni znana. Nadaljuj le na povezavi, ki jo želiš uporabiti.';

  @override
  String get spatialLoadFullQuality => 'Naloži polno kakovost';

  @override
  String spatialLoadFullQualityWithSize(String size) {
    return 'Naloži polno kakovost ($size)';
  }

  @override
  String get spatialLoadFullQualitySemantics =>
      'Naloži model v polni kakovosti. Prenos je večji.';

  @override
  String get spatialFullConfirmTitle => 'Naložim model v polni kakovosti?';

  @override
  String get spatialFullConsentBody =>
      'Model v polni kakovosti je velik in lahko porabi veliko podatkov, zato se naloži le, ko to želiš.';

  @override
  String get spatialReviewLightweightNotice =>
      'Prikazan je lažji predogled, primeren za to napravo.';

  @override
  String get spatialQualityMobile => 'Optimizirano';

  @override
  String get spatialQualityPreview => 'Predogled';

  @override
  String get spatialQualityArchive => 'Arhivsko';

  @override
  String get spatialViewerReset => 'Ponastavi pogled';

  @override
  String get spatialViewerFullscreen => 'Celozaslonsko';

  @override
  String get spatialViewerRetry => 'Poskusi znova';

  @override
  String get spatialViewerUnavailable =>
      'Ta prostorski arhiv trenutno ni na voljo.';

  @override
  String get spatialViewerLoading => 'Nalaganje 3D pogleda …';

  @override
  String get spatialViewerActivate => 'Dotakni se za upravljanje';

  @override
  String get spatialViewerDragHint => 'Povleci za pogled naokoli';

  @override
  String get spatialViewerFallback => 'Poskušam drugo pot do arhiva …';

  @override
  String get spatialViewerWebSafety =>
      'Odpri javni arhiv v združljivem pregledovalniku. Varna spletna stran ne vzpostavlja povezave z vozlišči v lokalnem omrežju.';

  @override
  String get spatialCaptureFinish => 'Zaključi zajem';

  @override
  String get spatialCaptureGuideStart =>
      'Počasi se premikaj okoli umetniškega dela.';

  @override
  String get spatialCaptureGuideOverlap =>
      'Umetniško delo naj ostane v kadru, posnetki pa naj se prekrivajo.';

  @override
  String get spatialCaptureGuideDetails =>
      'Zajemi še stranice in podrobnosti, ki jih nisi pokril.';

  @override
  String get spatialCaptureGuideReady =>
      'Pokritost je zadostna. Zajem lahko zaključiš ali dodaš še nekaj kotov.';

  @override
  String get spatialCaptureDepthAvailable => 'globina je na voljo';

  @override
  String get spatialCaptureRgbPose => 'RGB in položaj kamere';

  @override
  String spatialCaptureTrackedViews(int count, String detail) {
    return '$count sledenih pogledov · $detail';
  }

  @override
  String get mapSpatialAvailable => 'Prostorski arhiv je na voljo';

  @override
  String get arErrorCameraUnavailable =>
      'Kamera trenutno ni na voljo. Poskusi znova.';

  @override
  String get arErrorArcoreInstallRequired =>
      'AR potrebuje Storitve Google Play za AR. Namesti jih za nadaljevanje.';

  @override
  String get arErrorArcoreUpdateRequired =>
      'Google Play storitve za AR je treba posodobiti za nadaljevanje.';

  @override
  String get arErrorAppUpdateRequired =>
      'Za uporabo AR je treba posodobiti aplikacijo.';

  @override
  String get arErrorArcoreUnsupportedDevice => 'Ta naprava ne podpira AR.';

  @override
  String get arErrorArcoreInstallDeclined =>
      'AR potrebuje Storitve Google Play za AR. Lahko jih namestiš in poskusiš znova.';

  @override
  String get arErrorSessionUnavailable =>
      'AR trenutno ni na voljo. Poskusi znova.';

  @override
  String get arErrorCameraPermissionRequired =>
      'AR potrebuje dostop do kamere. Dovoli ga za nadaljevanje.';

  @override
  String get arTrackingInitializing =>
      'AR še določa svoj položaj. Telefon premikaj počasi.';

  @override
  String get arTrackingInsufficientLight =>
      'Več svetlobe bo AR pomagalo razumeti prostor.';

  @override
  String get arTrackingExcessiveMotion => 'Telefon premikaj počasneje.';

  @override
  String get arTrackingInsufficientFeatures =>
      'Kamero usmeri v območje z več vidnimi podrobnostmi.';

  @override
  String get arTrackingBadState => 'AR se obnavlja.';

  @override
  String get arPlacementSelectArtwork => 'Izberi umetnino za postavitev.';

  @override
  String get arPlacementFindingSurface =>
      'Telefon premikaj počasi, da najdeš površino.';

  @override
  String get arPlacementTapToPlace =>
      'Dotakni se površine, da postaviš umetnino.';

  @override
  String get arPlacementAdjustOrConfirm =>
      'Povleci za premik, zavrti za prilagoditev, nato potrdi.';

  @override
  String get arPlacementRotate => 'Zavrti';

  @override
  String get spatialCaptureGuideIdle =>
      'Za začetek usmeri telefon v umetnino. Na posnetku je lahko viden obraz osebe ali njen dom.';

  @override
  String get spatialCaptureGuidePaused =>
      'Zajem je začasno ustavljen. Nadaljuj, ko ti ustreza.';

  @override
  String get spatialCaptureFinishFailed =>
      'Shranjevanje ni uspelo. Tvoj zajem je še tu. Preveri, ali je na telefonu dovolj prostora, in ga znova zaključi.';

  @override
  String get spatialCaptureGuideTrackingLost =>
      'AR je izgubil sled prostora. Za nadaljevanje počasi premikaj telefon.';

  @override
  String get spatialCaptureGuideFull =>
      'Zajem je poln. Zaključi zajem, da ga lahko obdelaš.';

  @override
  String get spatialCaptureResume => 'Nadaljuj zajem';

  @override
  String get spatialCaptureStart => 'Začni zajem';

  @override
  String get spatialCaptureContributorOnly =>
      'Prostorski zajem je na voljo potrjenim sodelujočim, umetnikom in institucijam.';

  @override
  String get spatialCaptureChooseArtwork =>
      'Pred začetkom prostorskega zajema izberi umetnino.';

  @override
  String get spatialCaptureNotReadyToast =>
      'Pred zaključkom zajemi še nekaj kotov.';

  @override
  String get spatialCaptureNodeRequired =>
      'Izvorni zajem ostane na tej napravi. Povežite kubus Node s prostorsko zmogljivostjo za prenos in lokalno obdelavo.';

  @override
  String get spatialCaptureNodeOutdated =>
      'Ta kubus Node ne more prejeti pretočnega zajema. Posodobi vozlišče in poskusi znova.';

  @override
  String get spatialCaptureTransferFailed =>
      'Zajema nismo mogli prenesti. Še vedno je na tej napravi, zato lahko poskusiš znova.';

  @override
  String get spatialCaptureRetryTransfer => 'Ponovi prenos';

  @override
  String get spatialTransferPreparing => 'Pripravljam zajem …';

  @override
  String get spatialTransferCommitting => 'Zaključujemo na tvojem vozlišču…';

  @override
  String spatialTransferUploading(int done, int total) {
    return 'Nalagam $done od $total datotek';
  }

  @override
  String get spatialArchiveEmptyTitle => 'Prostorski arhiv';

  @override
  String get spatialArchiveEmptyBody =>
      'Objavljeni in lokalno obdelani prostorski zapisi se bodo sčasoma pojavili tukaj.';

  @override
  String get spatialArchiveRecord => 'Prostorski zapis';

  @override
  String get spatialRecoveryTitle => 'Nedokončan zajem';

  @override
  String spatialRecoveryBody(int count) {
    return '$count sledenih pogledov iz prekinjenega zajema je še vedno na tej napravi.';
  }

  @override
  String get spatialRecoveryResume => 'Nadaljuj zajem';

  @override
  String get spatialRecoveryDiscard => 'Zavrzi zajem';

  @override
  String get spatialRecoveryKeep => 'Shrani za pozneje';

  @override
  String get arPlacementScaleUp => 'Večje';

  @override
  String get arPlacementScaleDown => 'Manjše';

  @override
  String get arPlacementReposition => 'Premakni';

  @override
  String get arPlacementConfirm => 'Potrdi postavitev';

  @override
  String get arPlacementRepositionHint =>
      'Dotakni se druge površine, da premakneš umetnino.';

  @override
  String get arPlacementAdjustHint =>
      'Za spremembo velikosti približaj ali razmakni prsta, za vrtenje povleci, nato potrdi.';

  @override
  String get arPlacementTrackingLost =>
      'AR je izgubil sled prostora. Postavitev je ohranjena. Za nadaljevanje se premikaj počasi.';

  @override
  String get arPlacementPreviewFailed =>
      'Predogleda umetnine nismo mogli prikazati. Poskusi znova izbrati površino.';

  @override
  String get arCameraSwitching => 'Preklapljam kamero …';

  @override
  String get spatialCaptureDiscardAndRestart => 'Zavrzi in začni znova';

  @override
  String get spatialCaptureGuideFullUnusable =>
      'Zajem je dosegel omejitev, preden je zajel dovolj umetnine. Začni znova in se več premikaj okoli nje.';

  @override
  String get arCaptureFrameFailed => 'Zajem sličice ni uspel. Poskusi znova.';

  @override
  String get spatialCaptureSaved =>
      'Zajeto zasebno na tem telefonu. Obdelaj zdaj ali pozneje v Prostorski knjižnici.';

  @override
  String get spatialLibraryTitle => 'Prostorska knjižnica';

  @override
  String get spatialLibraryOpen => 'Odpri knjižnico';

  @override
  String get spatialLibraryOnPhone =>
      '3D posnetki so shranjeni na telefonu, ki jih je posnel.';

  @override
  String get spatialLibrarySignIn => 'Prijavi se, da vidiš svoje posnetke.';

  @override
  String get spatialLibraryOtherAccount =>
      'Na tem telefonu so tudi posnetki drugega računa. Prijavi se z njim, da jih vidiš.';

  @override
  String get spatialLibraryDeleteHeldWarning =>
      'Zajem tega zapisa je še odprt. Z izbrisom zavržeš tudi ta zajem.';

  @override
  String get spatialLibraryDeleteWhileSaving =>
      'Nič ni bilo izbrisano. Zajem se še shranjuje. Poskusi znova čez trenutek.';

  @override
  String get spatialCaptureRecordGoneTitle => 'Ni več na tem telefonu';

  @override
  String get spatialCaptureRecordGoneSave =>
      'Zapisa, ki ga dopolnjuješ, ni več na tem telefonu. Posneto lahko shraniš kot nov zajem.';

  @override
  String get spatialCaptureRecordGoneRestart =>
      'Posnetkov tega zajema ni več na tem telefonu. Začni znova.';

  @override
  String get spatialCaptureSaveAsNew => 'Shrani kot nov zajem';

  @override
  String get spatialLibraryEmpty =>
      'Tvoji zasebni prostorski zajemi se prikažejo tukaj.';

  @override
  String get spatialLibraryFilterAll => 'Vse';

  @override
  String get spatialLibraryFilterCaptured => 'Zajeto';

  @override
  String get spatialLibraryFilterProcessing => 'Obdelava';

  @override
  String get spatialLibraryFilterReady => 'Pripravljeno';

  @override
  String get spatialLibraryFilterPublished => 'Objavljeno';

  @override
  String get spatialLibraryStatusCaptured => 'Zajeto';

  @override
  String get spatialLibraryStatusWaiting => 'Čaka na Node';

  @override
  String get spatialLibraryStatusUploading => 'Nalaganje';

  @override
  String get spatialLibraryStatusQueued => 'V čakalni vrsti';

  @override
  String get spatialLibraryStatusProcessing => 'Obdelava';

  @override
  String get spatialLibraryStatusDownloading => 'Prenašanje';

  @override
  String get spatialLibraryStatusReady => 'Pripravljeno';

  @override
  String get spatialLibraryStatusPublished => 'Objavljeno';

  @override
  String get spatialLibraryStatusFailed => 'Neuspešno';

  @override
  String get spatialLibraryPrivate => 'Zasebno';

  @override
  String get spatialLibraryPublic => 'Javno';

  @override
  String get spatialLibraryRawStorage => 'Izvorni zajem';

  @override
  String get spatialLibraryProcessedStorage => 'Obdelano';

  @override
  String get spatialLibraryTotalStorage => 'Skupaj';

  @override
  String get spatialLibraryNodeConnected => 'Node povezan';

  @override
  String get spatialLibraryNodeConnect => 'Poveži Node';

  @override
  String get spatialLibraryProcess => 'Obdelaj';

  @override
  String get spatialLibraryRetryUpload => 'Ponovi nalaganje';

  @override
  String get spatialLibraryRetryProcessing => 'Ponovi obdelavo';

  @override
  String get spatialLibraryView => 'Ogled';

  @override
  String get spatialLibraryPublish => 'Objavi';

  @override
  String get spatialLibraryShare => 'Deli';

  @override
  String get spatialLibraryDeleteRaw => 'Izbriši izvorni zajem';

  @override
  String get spatialLibraryDeleteProcessed =>
      'Izbriši lokalni obdelani rezultat';

  @override
  String get spatialLibraryDeleteRecord => 'Izbriši lokalni zapis';

  @override
  String get spatialLibraryDeleteRecordWarning =>
      'To izbriše samo lokalni zapis. Objavljeni javni arhiv bo ostal objavljen.';

  @override
  String get spatialLibraryProcessorUnavailable =>
      'Nobena možnost obdelave ni na voljo. Tvoj zasebni zajem ostaja varno shranjen.';

  @override
  String get spatialLibraryOperationFailed =>
      'Dejanja nismo mogli dokončati. Tvoj zasebni izvorni zajem ostaja nedotaknjen.';

  @override
  String get arStatusTracking => 'Sledenje';

  @override
  String get arStatusScanning => 'Iskanje kode';

  @override
  String get arStatusFindingSurface => 'Iskanje površine';

  @override
  String get arStatusCapturing => 'Zajemanje';

  @override
  String get arStatusPaused => 'Zaustavljeno';

  @override
  String get arStatusError => 'Napaka';

  @override
  String get arStatusSwitching => 'Preklapljanje';

  @override
  String get arBackToMap => 'Nazaj na zemljevid';

  @override
  String get arCameraViewLabel => 'Pogled kamere';

  @override
  String get arChooseWorkAction => 'Izberi delo';

  @override
  String get arMoreActions => 'Več dejanj';

  @override
  String get arToggleFlash => 'Bliskavica';

  @override
  String get arOpenArSettings => 'Nastavitve AR';

  @override
  String get arCreateMarkerHint => 'Uporablja kraj, kjer zdaj stojiš.';

  @override
  String get spatialTargetPickerTitle => 'Izberi umetniško delo';

  @override
  String get spatialTargetPickerSubtitle =>
      'Vsak prostorski zajem je shranjen pod eno umetniško delo.';

  @override
  String get spatialTargetSearchHint => 'Iskanje umetniških del';

  @override
  String get spatialTargetNoArtworksTitle => 'Ni umetniških del';

  @override
  String get spatialTargetNoArtworksBody =>
      'Najprej dodaj umetniško delo, nato zanj zajemi prostorske podatke.';

  @override
  String get spatialTargetNoResultsTitle => 'Ni zadetkov';

  @override
  String get spatialTargetNoResultsBody =>
      'Nobeno umetniško delo ne ustreza iskanju.';

  @override
  String get spatialTargetMarkerTitle => 'Izberi označevalec';

  @override
  String get spatialTargetMarkerSubtitle =>
      'Neobvezno. Zajem poveže z določeno lokacijo ali označevalcem AR.';

  @override
  String get spatialTargetNoMarker => 'Brez določenega označevalca';

  @override
  String get spatialTargetChangeArtwork => 'Zamenjaj umetniško delo';

  @override
  String get spatialMarkerKindLocation => 'Lokacija na zemljevidu';

  @override
  String get spatialMarkerKindConfiguration => 'Označevalec AR';

  @override
  String get spatialLibraryStatusReprocessNeeded =>
      'Potrebna je ponovna obdelava';

  @override
  String get spatialLibraryStatusPublishing => 'Objavljanje';

  @override
  String get spatialNetworkStateRequested => 'Zahtevano';

  @override
  String get spatialNetworkStateSearching => 'Iskanje obdelovalca';

  @override
  String get spatialNetworkStateOffered => 'Ponudnik je na voljo';

  @override
  String get spatialNetworkStateAccepted => 'Ponudnik je sprejel';

  @override
  String get spatialNetworkStateVerifying => 'Preverjanje';

  @override
  String get spatialNetworkStateExpired => 'Zahteva je potekla';

  @override
  String get spatialNetworkStateCancelled => 'Zahteva je preklicana';

  @override
  String spatialLibraryVersionLabel(int version) {
    return 'r$version';
  }

  @override
  String get spatialLibraryArtworkUnavailable => 'Umetniško delo ni na voljo';

  @override
  String get spatialLibraryMarkerUnavailable => 'Označevalec ni na voljo';

  @override
  String get spatialLibraryLinkedTo => 'Povezano z';

  @override
  String get spatialLibraryArtworkLabel => 'Umetniško delo';

  @override
  String get spatialLibraryMarkerLabel => 'Označevalec';

  @override
  String get spatialLibrarySectionCapture => 'Zajem';

  @override
  String get spatialLibrarySectionProcessing => 'Obdelava';

  @override
  String get spatialLibrarySectionArchive => 'Arhiv';

  @override
  String get spatialLibraryCoverage => 'Pokritost';

  @override
  String spatialLibraryCoveragePercent(int percent) {
    return '$percent % pokritosti';
  }

  @override
  String spatialLibraryTrackedViews(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sledenih pogledov',
      one: '1 sledeni pogled',
    );
    return '$_temp0';
  }

  @override
  String get spatialLibraryDepthAvailable => 'Globina je na voljo';

  @override
  String get spatialLibraryDepthUnavailable => 'Ni podatkov o globini';

  @override
  String get spatialLibraryRawSource => 'Izvorni zajem';

  @override
  String get spatialLibraryRawSourceDeleted => 'Izvorni zajem je izbrisan';

  @override
  String get spatialLibraryContinueCapture => 'Nadaljuj zajem';

  @override
  String get spatialLibraryEditAssociation => 'Uredi povezavo';

  @override
  String get spatialLibraryEditMetadata => 'Preimenuj ali dodaj opombo';

  @override
  String get spatialLibraryProcessScene => 'Obdelaj prizor';

  @override
  String get spatialLibraryNotProcessed => 'Ni obdelano';

  @override
  String get spatialLibraryViewResult => 'Ogled rezultata';

  @override
  String get spatialLibraryViewPublicArchive => 'Ogled javnega arhiva';

  @override
  String get spatialLibraryNewRevision => 'Dodaj prostorsko posodobitev';

  @override
  String get spatialLibraryMoreActions => 'Več';

  @override
  String get spatialLibraryCancelRequest => 'Prekliči zahtevo';

  @override
  String get spatialLibraryChangeProcessor => 'Zamenjaj obdelovalca';

  @override
  String get spatialLibraryVersionsTitle => 'Različice';

  @override
  String get spatialLibraryCurrentPublicVersion => 'Trenutna javna različica';

  @override
  String get spatialLibraryLocalDraft => 'Lokalni osnutek';

  @override
  String spatialLibraryRevisionOf(int revision) {
    return 'Revizija $revision';
  }

  @override
  String get spatialLibraryStaleResultWarning =>
      'Zajem vsebuje nove podatke, dodane po nastanku tega rezultata. Znova ga obdelaj, da osvežiš prizor.';

  @override
  String get spatialLibraryStorageTitle => 'Shramba';

  @override
  String get spatialLibraryCapturedOnLabel => 'Zajeto';

  @override
  String get spatialEditMetadataTitle => 'Podrobnosti zajema';

  @override
  String get spatialEditDisplayNameLabel => 'Ime';

  @override
  String get spatialEditDisplayNameHint =>
      'Na primer: Severna fasada, večerni zajem';

  @override
  String get spatialEditNoteLabel => 'Opomba';

  @override
  String get spatialEditAssociationTitle => 'Spremeni povezavo';

  @override
  String get spatialEditAssociationProcessedWarning =>
      'Ta zajem že ima obdelan rezultat. Sprememba umetniškega dela spremeni metapodatke, s katerimi bi bil objavljen.';

  @override
  String get spatialEditAssociationPublishedWarning =>
      'Ta zajem je objavljen. Sprememba ustvari nov osnutek revizije, objavljena različica pa ostane nespremenjena.';

  @override
  String get spatialEditAssociationConfirm => 'Spremeni povezavo';

  @override
  String get spatialProcessOwnNodeSubtitle =>
      'Uporabi svoje povezano vozlišče kubus Node.';

  @override
  String get spatialProcessOwnNodeRemote => 'Povezano na daljavo';

  @override
  String get spatialProcessOwnNodeLocal => 'V tvojem omrežju';

  @override
  String get spatialProcessOwnNodeUnpaired =>
      'Ni povezano. Dotakni se za povezavo.';

  @override
  String get spatialProcessConnectOwnNode => 'Poveži moj Node';

  @override
  String get spatialProcessNetworkSubtitle =>
      'Zahtevaj obdelavo pri razpoložljivem ponudniku GPU.';

  @override
  String get spatialProcessRequestNetwork => 'Zahtevaj obdelavo v omrežju';

  @override
  String get spatialProcessNoProviderNow =>
      'Trenutno ni na voljo nobenega ponudnika. Zahteva ostane odprta, dokler se kateri ne pojavi.';

  @override
  String spatialProviderQueueAhead(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Opravila pred tabo: $count',
      one: '1 opravilo pred tabo',
      zero: 'Ni opravil pred tabo',
    );
    return '$_temp0';
  }

  @override
  String spatialProviderEstimatedDuration(int minutes) {
    return 'Približno $minutes min';
  }

  @override
  String spatialProviderEstimatedCost(String amount) {
    return 'Približno $amount KUB8';
  }

  @override
  String get spatialProviderNoEstimate => 'Ni navedeno';

  @override
  String get spatialProviderLabel => 'Ponudnik';

  @override
  String get spatialFailureNodeUnavailable => 'Vozlišče ni dosegljivo';

  @override
  String get spatialFailureUploadInterrupted => 'Nalaganje je bilo prekinjeno';

  @override
  String get spatialFailureProcessorDeclined =>
      'Obdelovalec je opravilo zavrnil';

  @override
  String get spatialFailureProcessingFailed => 'Obdelava ni uspela';

  @override
  String get spatialFailureResultDownload => 'Prenos rezultata ni uspel';

  @override
  String get spatialFailureResultVerification =>
      'Preverjanje rezultata ni uspelo';

  @override
  String get spatialFailureRequestExpired =>
      'Zahteva je potekla, preden jo je prevzel obdelovalec';

  @override
  String get spatialFailureGeneric => 'Prišlo je do napake';

  @override
  String get spatialFailureRawIntact =>
      'Tvoj izvorni zajem ostaja nedotaknjen.';

  @override
  String get spatialCaptureSavedTitle => 'Shranjeno v prostorsko knjižnico';

  @override
  String get spatialCaptureContinueLater => 'Nadaljuj pozneje';

  @override
  String get spatialCaptureTargetRequired =>
      'Pred začetkom zajema izberi umetniško delo.';

  @override
  String spatialCaptureTargetLabel(String title) {
    return 'Zajem za $title';
  }

  @override
  String get spatialCaptureSourceUnavailable =>
      'Izvornega zajema tega zapisa ni več na tej napravi.';

  @override
  String get spatialCaptureContinueFailed =>
      'Tega zajema ni bilo mogoče znova odpreti.';

  @override
  String get spatialArtworkDraftsTitle => 'Tvoji prostorski osnutki';

  @override
  String get spatialArtworkDraftsSubtitle =>
      'Osnutki ostanejo zasebni v tej napravi, dokler jih ne objaviš.';

  @override
  String get spatialArtworkAddUpdate => 'Dodaj prostorsko posodobitev';

  @override
  String get spatialArtworkCaptureCta => 'Zajemi prostorske podatke';

  @override
  String get spatialViewOnMap => 'Pokaži na zemljevidu';

  @override
  String get spatialCaptureAnotherOpen =>
      'Zajem za drugo umetniško delo je še odprt. Preden začneš novega, ga dokončaj ali zavrzi.';

  @override
  String get collectionCreatorConnectWalletToLoad =>
      'Poveži denarnico za nalaganje in kuratoziranje knjižnice umetnin v tem ustvarjalniku.';

  @override
  String get collectionCreatorLoadingLibrary => 'Nalagam knjižnico…';

  @override
  String get collectionCreatorLoadArtworkLibrary => 'Naloži knjižnico umetnin';

  @override
  String get collectionCreatorLibraryStillLoading =>
      'Tvoja knjižnica umetnin se še naklanja. Če je backend počasen, lahko nadaljuješ s kuratoiranjem osnovnih podatkov zbirke in se vrneš sem kasneje.';

  @override
  String get collectionCreatorLoadBeforeSave =>
      'Naloži svojo knjižnico umetnin, da izabereš dela za to zbirko. To izboljša hitrost prvega odpiranja in izogniti se nepotrebnih klicev API-ja.';

  @override
  String get collectionCreatorArtworkSelected => 'Izbrano';

  @override
  String get collectionCreatorArtworkAdd => 'Dodaj';

  @override
  String get walletHomeNoCollectiblesTitle => 'Digitalnih izdaj še ni';

  @override
  String get artworkCreatorOptionalExtensionsDescription =>
      'Umetnino najprej objavi, nato pa po potrebi dodaj AR- ali prostorske plasti, značke prisotnosti ali digitalne izdaje.';

  @override
  String get artworkCreatorCreateDigitalEdition => 'Ustvari digitalno izdajo';

  @override
  String get artworkCreatorDigitalEditionUnavailable =>
      'Ustvarjanje digitalne izdaje trenutno ni na voljo.';

  @override
  String get artworkCreatorCreateEditionSeries =>
      'Ustvari serijo digitalnih izdaj';

  @override
  String get artworkEditionSeriesDialogTitle =>
      'Ustvari serijo digitalnih izdaj';

  @override
  String get artworkEditionSeriesDialogDescription =>
      'Za to umetnino ustvari serijo digitalnih izdaj.';

  @override
  String get artworkEditionSeriesNameLabel => 'Ime serije digitalnih izdaj';

  @override
  String get artworkEditionSizeLabel => 'Velikost izdaje';

  @override
  String get artworkEditionPriceLabel => 'Cena izdaje (SOL)';

  @override
  String get artworkEditionCreateAction => 'Ustvari digitalno izdajo';

  @override
  String get artworkCreatorExtensionsTitle => 'Razširitve umetnine';

  @override
  String get artworkCreatorDigitalEditionWalletRequired =>
      'Po objavi lahko ustvariš neobvezno digitalno izdajo. Za to funkcijo potrebuješ denarnico.';

  @override
  String get artworkEditionSeriesDescriptionLabel => 'Opis serije';

  @override
  String get artworkEditionDefaultsToArtworkTitle =>
      'Privzeto se uporabi naslov umetnine';

  @override
  String get artworkEditionDefaultsToArtworkDescription =>
      'Privzeto se uporabi opis umetnine';

  @override
  String get artworkEditionPriceKub8Label => 'Cena izdaje (KUB8)';

  @override
  String get artworkEditionCreatorRoyaltyLabel => 'Avtorski delež (%)';

  @override
  String get artworkEditionCreatorRoyaltyHelp =>
      'Uporabi se pri nadaljnjih prodajah';

  @override
  String get artworkEditionTypeLabel => 'Vrsta digitalne izdaje';

  @override
  String get artworkEditionTypeStandard => 'Standardna digitalna izdaja';

  @override
  String get artworkEditionTypeAttendanceRecord => 'Zapis prisotnosti';

  @override
  String get artworkEditionTypeAchievement => 'Zapis značke';

  @override
  String get artworkEditionTypeLimited => 'Omejena digitalna izdaja';

  @override
  String get artworkCreatorAttendanceRecordsTitle => 'Značka prisotnosti';

  @override
  String get artworkCreatorAttendanceNoneTitle => 'Brez značke prisotnosti';

  @override
  String get artworkCreatorAttendanceNoneDescription =>
      'Objavi brez značke prisotnosti.';

  @override
  String get artworkCreatorAttendanceExistingTitle =>
      'Uporabi obstoječo značko prisotnosti';

  @override
  String get artworkCreatorAttendanceExistingDescription =>
      'Dodaj ID dogodka ali povezavo do značke iz obstoječe nastavitve prisotnosti.';

  @override
  String get artworkCreatorAttendanceCreateTitle => 'Ustvari z art.kubus';

  @override
  String get artworkCreatorAttendanceCreateDescription =>
      'art.kubus po objavi ustvari povezavo do značke prisotnosti.';

  @override
  String get artworkCreatorAttendanceEventIdLabel => 'ID dogodka prisotnosti';

  @override
  String get artworkCreatorAttendanceEventIdHint =>
      'Prilepi obstoječi ID dogodka.';

  @override
  String get artworkCreatorAttendanceRecordLinkHint =>
      'Povezava, ki jo lahko obiskovalci odprejo in shranijo značko prisotnosti.';

  @override
  String get artworkCreatorAttendanceRecognitionAmountLabel =>
      'Količina priznanja (KUB8)';

  @override
  String get artworkCreatorAttendanceClaimWindowLabel =>
      'Obdobje prevzema (dni)';

  @override
  String get artworkCreatorAttendanceBadgeTitleLabel =>
      'Naslov značke prisotnosti';

  @override
  String get artworkCreatorAttendanceBadgeDescriptionLabel =>
      'Opis značke prisotnosti';

  @override
  String get artworkCreatorAttendanceBadgeImageLabel =>
      'Slika značke prisotnosti';

  @override
  String get artworkCreatorAttendanceUsesArtworkCover =>
      'Privzeto se uporabi naslovna slika umetnine.';

  @override
  String get artworkCreatorCustomImageLabel => 'Lastna slika';

  @override
  String get artworkCreatorAttendanceUseCoverInstead =>
      'Uporabi naslovno sliko umetnine';

  @override
  String get artworkCreatorAttendanceGeneratedAfterPublish =>
      'Povezava do značke prisotnosti se ustvari ob objavi.';

  @override
  String get artworkCreatorEnableAr => 'Omogoči AR';

  @override
  String get artworkCreatorArAfterPublish =>
      'Po objavi lahko ustvariš ali naložiš oznako.';

  @override
  String get artworkCreatorArUnavailable =>
      'AR na tej platformi trenutno ni na voljo.';

  @override
  String get artworkCreatorManageAr => 'Ustvari ali upravljaj AR';

  @override
  String get artworkCreatorWord => 'Delo';

  @override
  String creatorStepCount(int step, int total, String name) {
    return '$step od $total · $name';
  }

  @override
  String get walletGalleryConnectTitle => 'Poveži denarnico';

  @override
  String get walletGalleryConnectDescription =>
      'Poveži denarnico za ogled svojih digitalnih izdaj.';

  @override
  String get walletGalleryConnectAction => 'Poveži denarnico';

  @override
  String get walletGalleryDigitalEditionFallbackTitle => 'Digitalna izdaja';

  @override
  String walletGalleryTokenId(Object tokenId) {
    return 'Žeton št. $tokenId';
  }

  @override
  String walletGalleryTransaction(Object hash) {
    return 'Transakcija: $hash';
  }

  @override
  String get walletGalleryTransactionUnavailable => 'Transakcija ni na voljo';

  @override
  String get walletGalleryStatusMinted => 'Izdana';

  @override
  String get walletGalleryStatusListed => 'V prodaji';

  @override
  String get walletGalleryStatusSold => 'Prodana';

  @override
  String get walletGalleryStatusTransferred => 'Prenesena';

  @override
  String get kubusMyNodesTitle => 'Moja vozlišča';

  @override
  String get kubusNodeOwnedNodesHeading => 'Na tem računu';

  @override
  String get kubusNodeConnectAction => 'Poveži vozlišče';

  @override
  String get kubusNodeRailSubtitle => 'Tvoja oprema v omrežju';

  @override
  String get kubusNodeConnectHandoffBody =>
      'Odpri svoje vozlišče in prikazalo bo enkratno kodo. Enkrat jo skeniraj, da vozlišče povežeš s tem računom. Kode potem ne potrebuješ več.';

  @override
  String get kubusConnectionNearby => 'Povezano v bližini';

  @override
  String get kubusConnectionRemote => 'Povezano na daljavo';

  @override
  String get kubusComputeAuthorizationRequired =>
      'Za omrežno obdelavo posodobi dovoljenja tega vozlišča. Vozlišče ostaja seznanjeno.';

  @override
  String get kubusConnectionIdentityMismatch =>
      'Preverjanje identitete vozlišča ni uspelo. Povezava je bila zavrnjena, shranjena identiteta pa je ohranjena.';

  @override
  String get kubusNetworkStagingExplanation =>
      'Omrežna obdelava trenutno uporablja tvoje vozlišče kubus za varno pripravo šifriranega zajema.';

  @override
  String get kubusMyNodesDiscoveryFailed =>
      'Tvojih vozlišč nismo mogli naložiti. Preveri povezavo, prijavi se in poskusi znova.';

  @override
  String get kubusMyNodesEmpty =>
      'Ta račun nima registriranih vozlišč. Za nadaljevanje nastavi vozlišče kubus.';

  @override
  String get kubusMyNodesAvailable => 'Na voljo za oddaljeno povezavo';

  @override
  String get kubusMyNodesUnavailable =>
      'Oddaljena povezava ni na voljo. Zaženi svoje vozlišče in preveri različico programske opreme ter dovoljenja za signalizacijo.';

  @override
  String get kubusMyNodesAttaching => 'Varno povezovanje…';

  @override
  String get kubusMyNodesAttachFailed =>
      'Varne povezave ni bilo mogoče vzpostaviti. Shranjena seznanitev je ohranjena.';

  @override
  String get kubusMyNodesLocalPairing => 'Lokalna seznanitev s kodo QR';

  @override
  String get walletGalleryStatusBurned => 'Umaknjena';

  @override
  String get artworkCreatorFeeEstimateTitle => 'Predvideni stroški omrežja';

  @override
  String get artworkCreatorFeeEstimateUnavailable => 'Ni na voljo';

  @override
  String get artworkCreatorAttendanceImageTooSmall =>
      'Slika značke prisotnosti mora biti na krajši stranici velika vsaj 256 px.';

  @override
  String get kubusAddNodeTitle => 'Dodaj vozlišče';

  @override
  String get kubusAddNodeIntro =>
      'Namesti kubus Node na računalnik in vpiši kodo, ki jo pokaže.';

  @override
  String get kubusAddNodeCodeLabel => 'Koda za nastavitev';

  @override
  String get kubusAddNodeLookup => 'Poišči vozlišče';

  @override
  String get kubusAddNodeNotFound =>
      'Za to kodo ne čaka nobeno vozlišče. Preveri kodo na strani za nastavitev ali znova zaženi nastavitev.';

  @override
  String get kubusAddNodeReview => 'Ali pooblastiš to vozlišče?';

  @override
  String get kubusAddNodeFingerprint => 'Prstni odtis vozlišča';

  @override
  String get kubusAddNodeGrants =>
      'S pooblastitvijo vozlišče dobi poverilnico za razpoložljivost arhiva, usklajevanje povezav in omrežno računanje. Posnetki se obdelajo na tvojem vozlišču. Zapustijo ga samo, če izbereš obdelavo v omrežju, in sicer kot šifrirana kopija.';

  @override
  String get kubusAddNodeAuthorize => 'Pooblasti';

  @override
  String get kubusAddNodeDecline => 'Zavrni';

  @override
  String get kubusAddNodeAuthorized =>
      'Pooblaščeno. Vozlišče zaključuje nastavitev in se bo kmalu pojavilo med Mojimi vozlišči.';

  @override
  String get kubusAddNodeDeclined =>
      'Zavrnjeno. Nobena poverilnica ni bila izdana.';

  @override
  String get kubusAddNodeFailed =>
      'Pooblastitve nismo mogli dokončati. Poverilnica ni bila izdana. Poskusi znova.';

  @override
  String get kubusNodeDidNotLoad => 'To se ni naložilo.';

  @override
  String get kubusAddNodeUnknown => 'Ni znano, ali je uspelo.';

  @override
  String get kubusAddNodeLookAgain => 'Poglej še enkrat';

  @override
  String get kubusPermissionUpdateTitle => 'Posodobi dovoljenja';

  @override
  String get kubusPermissionUpdateBody =>
      'To vozlišče je bilo nastavljeno pred trenutnimi dovoljenji. Pooblasti posodobljeno poverilnico za omrežno računanje. Njegova identiteta, seznanitve, zajemi in arhiv ostanejo nespremenjeni.';

  @override
  String get kubusPermissionUpdateAction => 'Posodobi dovoljenja';

  @override
  String get kubusPermissionUpdateWorking =>
      'Posodabljanje dovoljenj vozlišča …';

  @override
  String get kubusPermissionUpdateDone =>
      'Dovoljenja so posodobljena. Vozlišče se ponovno zaganja, da jih uporabi.';

  @override
  String get kubusPermissionUpdateDeclined =>
      'Posodobitev je zavrnjena. Vozlišče ohrani trenutna dovoljenja.';

  @override
  String get kubusPermissionUpdateFailed =>
      'Dovoljenj ni bilo mogoče posodobiti. Vozlišče je ohranilo obstoječo poverilnico.';

  @override
  String get spatialTransferValidating =>
      'Preverjamo nalaganje na tvojem vozlišču…';

  @override
  String get spatialTransferRepairing => 'Dokončujem nalaganje …';

  @override
  String get spatialTransferWaiting => 'Čakamo na tvoje vozlišče…';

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
    return 'Še približno $duration';
  }

  @override
  String spatialTransferFiles(int done, int total) {
    return '$done / $total datotek';
  }

  @override
  String get spatialTransferRouteLocal => 'Lokalno omrežje';

  @override
  String get spatialTransferRouteRemote => 'Varna internetna povezava';

  @override
  String get spatialTransferRouteDirect => 'Neposredna povezava';

  @override
  String get spatialTransferRouteRelay => 'Posredovana povezava';

  @override
  String spatialDurationSeconds(int seconds) {
    return '$seconds s';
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
      'Temu zajemu na tej napravi manjkajo datoteke';

  @override
  String get spatialFailureSourceUnrepairable =>
      'Tega zajema ni mogoče obdelati';

  @override
  String get spatialFailureNodeCaptureIncomplete => 'Nalaganje se ni dokončalo';

  @override
  String get spatialFailureNodeValidation =>
      'Tvoje vozlišče tega zajema ni moglo sprejeti';

  @override
  String get spatialUploadIncompleteTitle => 'Nalaganje zajema ni dokončano';

  @override
  String spatialUploadIncompleteBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count datotek',
      few: '$count datoteke',
      two: '$count datoteki',
      one: '1 datoteko',
    );
    return 'Za ta zajem tvoje vozlišče potrebuje še $_temp0.';
  }

  @override
  String spatialUploadAvailableFiles(int available, int expected) {
    return 'Na voljo $available / $expected datotek';
  }

  @override
  String get spatialUploadResume => 'Nadaljuj nalaganje';

  @override
  String get formShowPassword => 'Pokaži geslo';

  @override
  String get formHidePassword => 'Skrij geslo';

  @override
  String get formSelectDate => 'Izberi datum';

  @override
  String get formSelectTime => 'Izberi čas';

  @override
  String get formNoValueSelected => 'Ni nastavljeno';

  @override
  String get formAddImage => 'Dodaj sliko';

  @override
  String get formFixHighlightedFields =>
      'Nekatera polja je treba popraviti. Preberi sporočila pod njimi.';

  @override
  String get stateNetworkTitle =>
      'Povezave z art.kubus ni bilo mogoče vzpostaviti';

  @override
  String get stateNetworkDescription =>
      'Zahteva se ni zaključila. Preveri povezavo in poskusi znova.';

  @override
  String get stateOfflineTitle => 'Nimaš povezave';

  @override
  String get stateOfflineDescription =>
      'Za to potrebuješ internetno povezavo. Znova se poveži in poskusi še enkrat.';

  @override
  String get stateServerTitle => 'art.kubus ima težave';

  @override
  String get stateServerDescription =>
      'Storitev se ni pravilno odzvala. Na tvoji strani je vse v redu. Poskusi znova čez trenutek.';

  @override
  String get stateAuthTitle => 'Za nadaljevanje se prijavi';

  @override
  String get stateAuthDescription =>
      'Tvoja seja je potekla ali pa se moraš še prijaviti.';

  @override
  String get statePermissionTitle => 'Do tega nimaš dostopa';

  @override
  String get statePermissionDescription =>
      'To je na voljo samo lastniku ali potrjenim vlogam. Če potrebuješ dostop, piši lastniku.';

  @override
  String get stateNotFoundTitle => 'Ni najdeno';

  @override
  String get stateNotFoundDescription =>
      'Morda je bilo odstranjeno ali nastavljeno kot zasebno.';

  @override
  String get stateValidationTitle => 'Nekatere podatke je treba popraviti';

  @override
  String get stateValidationDescription =>
      'Zahteva v tej obliki ni bila sprejeta. Preveri podatke in poskusi znova.';

  @override
  String get stateRateLimitTitle => 'Preveč poskusov';

  @override
  String get stateRateLimitDescription =>
      'Pred naslednjim poskusom počakaj minuto.';

  @override
  String get stateWalletTitle => 'Denarnica ni pripravljena';

  @override
  String get stateWalletDescription =>
      'Znova poveži ali odkleni denarnico in poskusi znova.';

  @override
  String get stateUnsupportedTitle => 'Tu ni na voljo';

  @override
  String get stateUnsupportedDescription =>
      'Ta funkcija na tej napravi ali v tej različici ni podprta.';

  @override
  String get stateUnknownTitle => 'Nekaj je šlo narobe';

  @override
  String get stateUnknownDescription =>
      'Tega nismo mogli dokončati. Poskusi znova.';

  @override
  String get errorBuildPartFailed =>
      'Ta del se ni naložil. Vrni se in poskusi znova.';

  @override
  String get stateLoadingMore => 'Nalaganje dodatnih vsebin';

  @override
  String get peopleRoleArtist => 'Umetnik';

  @override
  String get peopleRoleInstitution => 'Institucija';

  @override
  String profilePeopleNotPublic(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count profilov ni javnih.',
      few: '$count profili niso javni.',
      two: '$count profila nista javna.',
      one: '$count profil ni javen.',
    );
    return '$_temp0';
  }

  @override
  String get peopleVerifiedLabel => 'Preverjeno';

  @override
  String peopleFollowToggleSemantic(String name) {
    return 'Sledi: $name';
  }

  @override
  String get collabInboxIntro =>
      'Sprejmi povabilo in pomagaj upravljati dogodek, razstavo, umetnino ali zbirko.';

  @override
  String get collabInviteNotion => 'Povabilo';

  @override
  String get collabEntityEvent => 'Dogodek';

  @override
  String get collabEntityExhibition => 'Razstava';

  @override
  String get collabEntityArtwork => 'Umetnina';

  @override
  String get collabEntityCollection => 'Zbirka';

  @override
  String get collabEntityItem => 'Vsebina';

  @override
  String collabInviteFrom(String name) {
    return 'Pošiljatelj: $name';
  }

  @override
  String collabInviteRole(String role) {
    return 'Tvoja vloga: $role';
  }

  @override
  String collabInviteReceived(String date) {
    return 'Prejeto $date';
  }

  @override
  String collabInviteExpires(String date) {
    return 'Poteče $date';
  }

  @override
  String get collabUnknownSender => 'Nekdo';

  @override
  String get collabAccept => 'Sprejmi';

  @override
  String get collabDecline => 'Zavrni';

  @override
  String get collabAcceptedToast =>
      'Povabilo je sprejeto. Zdaj lahko pomagaš pri upravljanju.';

  @override
  String get collabDeclinedToast => 'Povabilo je zavrnjeno.';

  @override
  String get collabAcceptFailedToast =>
      'Povabila nismo mogli sprejeti. Poskusi znova.';

  @override
  String get collabDeclineFailedToast =>
      'Povabila nismo mogli zavrniti. Poskusi znova.';

  @override
  String get collabCannotOpenItemToast =>
      'To povabilo ne kaže na vsebino, ki jo je mogoče odpreti tukaj.';

  @override
  String get collabEmptyTitle =>
      'Trenutno ni povabil. Ko te kdo povabi k sodelovanju, bo tukaj.';

  @override
  String get collabEmptyAction => 'Odpri Skupnost';

  @override
  String collabInviteSemantic(String entity, String role, String name) {
    return 'Povabilo: $entity, vloga $role, pošiljatelj $name';
  }

  @override
  String get studioNotionPractice => 'Ustvarjanje';

  @override
  String get institutionNotionProgramme => 'Program';

  @override
  String venueProgrammeExhibitionsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count razstav',
      few: '$count razstave',
      two: '$count razstavi',
      one: '$count razstava',
    );
    return '$_temp0';
  }

  @override
  String venueProgrammeEventsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dogodkov',
      few: '$count dogodki',
      two: '$count dogodka',
      one: '$count dogodek',
    );
    return '$_temp0';
  }

  @override
  String venueProgrammeOnNow(String summary) {
    return 'Zdaj: $summary';
  }

  @override
  String get dashboardNotionNumbers => 'Številke';

  @override
  String get dashboardNotionInfrastructure => 'Infrastruktura';

  @override
  String get dashboardNumbersCaption =>
      'Številke temeljijo na dejavnosti na tvojem javnem profilu art.kubus.';

  @override
  String get institutionStatProgrammeViews => 'Ogledi strani programa';

  @override
  String get walletNetworkLabel => 'Omrežje';

  @override
  String get walletAddressHeading => 'Naslov';

  @override
  String walletAddressSemantic(String address) {
    return 'Naslov denarnice $address';
  }

  @override
  String get walletCopyAddressTooltip => 'Kopiraj naslov';

  @override
  String get walletReadOnlyStatus => 'Seja samo za branje';

  @override
  String get walletKub8BalanceLabel => 'Stanje KUB8';

  @override
  String get walletSolBalanceLabel => 'Stanje SOL';

  @override
  String walletBalanceAmountSemantic(String label, String amount, String unit) {
    return '$label: $amount $unit';
  }

  @override
  String get walletActionsTitle => 'Dejanja';

  @override
  String get walletTechnicalTitle => 'Tehnično';

  @override
  String marketplaceListingValueSemantic(
      String source, String amount, String currency, String state) {
    return '$source: $amount $currency. $state';
  }

  @override
  String promotionBuilderSwitchNetwork(String cluster) {
    return 'Denarnico preklopi na omrežje $cluster, ki ga zahteva ta ponudba, in poskusi znova.';
  }

  @override
  String get promotionStatusPendingReview => 'Čaka na pregled';

  @override
  String get promotionStatusApproved => 'Odobreno';

  @override
  String get promotionStatusActive => 'Aktivno';

  @override
  String get daoProposalStatusDraft => 'Osnutek';

  @override
  String get daoProposalStatusActive => 'Aktivno';

  @override
  String get daoProposalStatusVoting => 'Glasovanje odprto';

  @override
  String get daoProposalStatusPassed => 'Sprejeto';

  @override
  String get daoProposalStatusFailed => 'Ni sprejeto';

  @override
  String get daoProposalStatusExecuted => 'Izvedeno';

  @override
  String daoVotingEndsLabel(String date) {
    return 'Glasovanje se konča $date';
  }

  @override
  String daoVotingEndedLabel(String date) {
    return 'Glasovanje se je končalo $date';
  }

  @override
  String daoQuorumRequirementLabel(String percent) {
    return 'Potrebna sklepčnost: $percent % glasovalne moči';
  }

  @override
  String get daoResultsNotion => 'Rezultati';

  @override
  String get daoNotEligibleTitle => 'Ta denarnica nima glasovalne moči';

  @override
  String get daoNotEligibleBody =>
      'Glasovi so uteženi s KUB8 v vaši denarnici v trenutku glasovanja. Denarnica brez KUB8 ne more glasovati.';

  @override
  String get daoTreasuryOnChainLabel => 'Stanje zakladnice na verigi';

  @override
  String get daoTreasuryLedgerLabel => 'Zabeleženi premiki zakladnice';

  @override
  String get artworkEditArtistLabel => 'Umetnik / avtor';

  @override
  String get artworkEditArtistHelper =>
      'Navedi osebo, skupino ali kolektiv, ki je ustvaril delo. V to polje sodi avtor dela. Fotograf in oseba, ki je delo naložila, imata drugi vlogi. Pusti prazno, če avtor ni znan.';

  @override
  String get artworkEditArtistLockedHelper =>
      'Zaklenjeno, dokler je vklopljeno »Sem ustvarjalec«. Izklopi ga, če želiš vpisati ime.';

  @override
  String get artworkEditScaleInvalid =>
      'Vpiši merilo kot število, na primer 1 ali 0,5.';

  @override
  String get artworkEditNoChanges => 'Nič ni spremenjeno.';

  @override
  String get artworkEditSaveFailed =>
      'Spremembe niso shranjene. Besedilo in datoteke so še tukaj. Poskusi znova.';

  @override
  String get artworkDraftArtistHelper => 'Pusti prazno, če avtor ni znan.';

  @override
  String get communitySearchTypeCollections => 'Zbirke';

  @override
  String searchCollectionArtworkCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count umetnin',
      few: '$count umetnine',
      two: '$count umetnini',
      one: '$count umetnina',
    );
    return '$_temp0';
  }

  @override
  String communityComposerRateLimitedSeconds(int seconds) {
    return 'Objavljanje je začasno omejeno. Poskusi znova čez $seconds s. Osnutek je ohranjen.';
  }

  @override
  String get communityComposerRateLimitedGeneric =>
      'Objavljanje je začasno omejeno. Pred ponovnim poskusom počakaj. Osnutek je ohranjen.';

  @override
  String get communityComposerDiscardDraft => 'Želiš zavreči ta osnutek?';

  @override
  String get communityComposerAlreadyCommitted =>
      'Objava je morda že v viru. Osnutek je ohranjen. Preden ga izbrišeš ali začneš novo objavo, preveri vir objav.';

  @override
  String get communityComposerCheckFeed => 'Preveri vir objav';

  @override
  String get supportCenterSectionFaq => 'Vprašanja';

  @override
  String get supportCenterSectionContact => 'Piši nam';

  @override
  String get supportCenterSectionBug => 'Prijavi težavo';

  @override
  String get supportCenterSectionRequests => 'Tvoji zahtevki';

  @override
  String get supportFaqQuestion1 => 'Kaj je art.kubus?';

  @override
  String get supportFaqAnswer1 =>
      'Odprt zemljevid za raziskovanje umetniških del, razstav in kulturnih prostorov.';

  @override
  String get supportFaqQuestion2 => 'Lahko brskam brez prijave?';

  @override
  String get supportFaqAnswer2 =>
      'Da. Javno vsebino lahko raziskuješ brez računa. Dejanja, ki spreminjajo vsebino, zahtevajo prijavo.';

  @override
  String get supportFaqQuestion3 => 'Ali potrebujem denarnico?';

  @override
  String get supportFaqAnswer3 =>
      'Za brskanje po javnem zemljevidu denarnica ni potrebna.';

  @override
  String get supportFaqQuestion4 => 'Kako prijavim težavo?';

  @override
  String get supportFaqAnswer4 =>
      'Izberi Prijavi težavo in opiši korake, s katerimi jo lahko ponoviš. Prijavo lahko spremljaš pod Tvoji zahtevki.';

  @override
  String get supportFaqQuestion5 => 'Kje so odgovori podpore?';

  @override
  String get supportFaqAnswer5 =>
      'Odpri Tvoji zahtevki in izberi zahtevek. Tam lahko prebereš odgovore in odgovoriš.';

  @override
  String get supportFaqQuestion6 =>
      'Imam pravice do nečesa, kar je tu prikazano. Kako zahtevam odstranitev?';

  @override
  String get supportFaqAnswer6 =>
      'Piši na support@kubus.site ali uporabi gumb za prijavo pri objavi ali profilu in izberi Avtorske ali druge pravice. Navedi, za kakšno delo gre, katero pravico imaš in kje je prikazano. Brezplačno je in ne zahteva sodnega postopka. Kaj sledi, opisujejo Pogoji uporabe.';

  @override
  String get supportFormSubjectLabel => 'Zadeva';

  @override
  String get supportFormMessageLabel => 'Sporočilo';

  @override
  String get supportFormSubmitContact => 'Pošlji zahtevek';

  @override
  String get supportFormSubmitBug => 'Pošlji prijavo napake';

  @override
  String get supportFormSending => 'Pošiljanje…';

  @override
  String get supportFormRequiredError => 'To polje je obvezno.';

  @override
  String get supportFormSubjectTooLong => 'Uporabi največ 255 znakov.';

  @override
  String get supportFormMessageTooLong => 'Uporabi največ 5000 znakov.';

  @override
  String get supportFormReportTooLong =>
      'Poročilo je predolgo. Skrajšaj ga na 5000 znakov.';

  @override
  String get supportBugWhatHappenedLabel => 'Kaj se je zgodilo?';

  @override
  String get supportBugStepsLabel => 'Koraki za ponovitev';

  @override
  String get supportBugExpectedLabel => 'Pričakovano delovanje';

  @override
  String get supportBugActualLabel => 'Dejansko delovanje';

  @override
  String get supportBugPlatformLabel => 'Vključi platformo naprave';

  @override
  String supportBugPlatformHint(String platform) {
    return 'Neobvezno. V prijavo doda to vrstico: Platform (consented): $platform';
  }

  @override
  String get supportRequestSentToast => 'Zahtevek je poslan podpori.';

  @override
  String get supportBugSentToast => 'Prijava napake je poslana. Hvala.';

  @override
  String get supportRequestsEmpty => 'Zahtevkov še ni.';

  @override
  String get supportRequestsRefresh => 'Osveži';

  @override
  String supportRequestUpdatedOn(Object date) {
    return 'Posodobljeno $date';
  }

  @override
  String supportRequestOpenedOn(Object date) {
    return 'Odprto $date';
  }

  @override
  String get supportRequestKindSupport => 'Zahtevek za podporo';

  @override
  String get supportRequestKindBug => 'Prijava napake';

  @override
  String get supportStatusOpen => 'Odprt';

  @override
  String get supportStatusPending => 'Čaka na tvoj odgovor';

  @override
  String get supportStatusResolved => 'Rešen';

  @override
  String get supportStatusClosed => 'Zaprt';

  @override
  String get supportSenderYou => 'Ti';

  @override
  String get supportSenderSupport => 'Ekipa podpore';

  @override
  String get supportReplyLabel => 'Odgovor';

  @override
  String get supportReplySend => 'Pošlji odgovor';

  @override
  String get supportClosedTitle => 'Zahtevek je zaprt';

  @override
  String get supportClosedHint =>
      'Zaprte zahtevke lahko samo prebereš. Če še potrebuješ pomoč, pošlji nov zahtevek.';

  @override
  String get supportClosedNewRequest => 'Napiši novega';

  @override
  String get supportErrorLoadRequests =>
      'Zahtevkov nismo mogli naložiti. Preveri povezavo in poskusi znova.';

  @override
  String get supportErrorLoadRequest =>
      'Tega zahtevka nismo mogli odpreti. Preveri povezavo in poskusi znova.';

  @override
  String get supportErrorNotFound =>
      'Zahtevka ni bilo mogoče najti. Morda je bil odstranjen.';

  @override
  String get supportErrorInvalid => 'Preveri označena polja in poskusi znova.';

  @override
  String get supportErrorNotSent =>
      'Tega ni bilo mogoče poslati v tej obliki. Popravi in poskusi znova.';

  @override
  String get supportErrorRateLimited =>
      'Preveč zahtev. Poskusi znova čez približno uro.';

  @override
  String get supportErrorClosedReply =>
      'Zahtevek je zaprt, zato nanj ni mogoče odgovoriti.';

  @override
  String get supportReplySentNotRefreshed =>
      'Tvoj odgovor je poslan, pogovora pa ni bilo mogoče osvežiti.';

  @override
  String get supportErrorGeneric =>
      'Prišlo je do napake. Preveri povezavo in poskusi znova.';

  @override
  String get supportRetry => 'Poskusi znova';

  @override
  String get supportUnavailable =>
      'Zahtevki za podporo trenutno niso na voljo. Vprašanja so še vedno odprta.';

  @override
  String get supportSignInTitle => 'Prijavi se za stik s podporo';

  @override
  String get supportSignInBody =>
      'Zahtevki za podporo so povezani s tvojim računom. Vprašanja lahko bereš tudi brez prijave.';

  @override
  String get supportSignInAction => 'Prijava';

  @override
  String get supportSignInActionLabel => 'pošlješ zahtevek za podporo';

  @override
  String get supportSignInRequired =>
      'Za pošiljanje zahtevkov in ogled zgodovine se prijavi.';

  @override
  String get supportErrorAccountIdentity =>
      'Tvoje seje ne moremo uporabiti za zahtevke za podporo. Odjavi se, znova se prijavi in poskusi znova.';

  @override
  String get communityPostDeleteSessionExpired =>
      'Seja je potekla. Za izbris objave se znova prijavi.';

  @override
  String get communityPostDeleteNotAllowed =>
      'Izbrišeš lahko samo svoje objave.';

  @override
  String get communityPostDeleteConflict =>
      'Te objave trenutno ni mogoče izbrisati. Osveži vir in poskusi znova.';

  @override
  String get communityPostDeleteNetwork =>
      'Povezava z art.kubus ni uspela. Preveri povezavo in poskusi znova.';

  @override
  String get communityArtDiscoveryTitle => 'Odkrij umetnost';

  @override
  String get communityArtDiscoverySubtitleMap =>
      'Okoli območja, ki si ga ogledoval na zemljevidu';

  @override
  String get communityArtDiscoverySubtitleDevice => 'V bližini tvoje lokacije';

  @override
  String get communityArtDiscoverySubtitleSaved =>
      'Okoli zadnjega uporabljenega območja';

  @override
  String get communityArtDiscoverySubtitlePublic =>
      'Umetnost in pogovori s celotne platforme';

  @override
  String communityArtDiscoveryWithin(Object distance) {
    return 'V razdalji $distance';
  }

  @override
  String get communityArtDiscoveryUseMyLocation => 'Uporabi mojo lokacijo';

  @override
  String get communityArtDiscoveryReasonForYou => 'Zate';

  @override
  String get communityArtDiscoveryReasonNearby => 'V bližini';

  @override
  String get communityArtDiscoveryReasonFollowed => 'Od umetnika, ki mu slediš';

  @override
  String get communityArtDiscoveryReasonNewArtwork => 'Novo delo';

  @override
  String get communityArtDiscoveryReasonDiscussion => 'Pogovor skupnosti';

  @override
  String get communityArtDiscoveryReasonReview => 'Nedavna recenzija';

  @override
  String get communityArtDiscoveryReasonExhibition => 'Razstava';

  @override
  String get communityArtDiscoveryEmptyTitle => 'Tu še ni ničesar';

  @override
  String get communityArtDiscoveryEmptyBody =>
      'Trenutno ni mogoče najti javnih del, recenzij ali razstav. Poskusi znova čez trenutek ali raziskuj zemljevid.';

  @override
  String get communityArtDiscoveryErrorTitle =>
      'Odkrivanja ni bilo mogoče naložiti';

  @override
  String get communityArtDiscoveryErrorBody =>
      'Preveri povezavo in poskusi znova.';

  @override
  String get communityArtDiscoveryLoadMore => 'Pokaži več';

  @override
  String get contributionHeadline =>
      'Umetnost je povsod. Pomagaj jo postaviti na zemljevid.';

  @override
  String get contributionBody =>
      'Odkrij lokalno umetnost, dokumentiraj, kar najdeš, in spoznaj ljudi, ki jo ustvarjajo.';

  @override
  String get contributionJoin => 'Pridruži se art.kubus';

  @override
  String get contributionDocument => 'Dokumentiraj umetnost v javnem prostoru';

  @override
  String get contributionArtwork => 'Dodaj umetniško delo';

  @override
  String get contributionExhibition => 'Dodaj razstavo ali dogodek';

  @override
  String get contributionApplication => 'Preveri stanje prijave';

  @override
  String get arMarkerManagerTitle => 'AR označevalec';

  @override
  String get arMarkerManagerSubtitle =>
      'Nastavi označevalec za tisk, da ga drugi lahko skenirajo in odklenejo AR izkušnjo.';

  @override
  String get arMarkerManagerOnlyPngToast => 'Podprti so le PNG označevalci.';

  @override
  String get arMarkerManagerSquareRequiredToast =>
      'Označevalec mora biti kvadraten (širina == višina).';

  @override
  String arMarkerManagerTooSmallToast(int minPx) {
    return 'Označevalec je premajhen. Najmanj $minPx×${minPx}px.';
  }

  @override
  String arMarkerManagerTooLargeToast(int maxPx) {
    return 'Označevalec je prevelik. Največ $maxPx×${maxPx}px.';
  }

  @override
  String get arMarkerManagerModeTitle => 'Način označevalca';

  @override
  String get arMarkerManagerAutoGenerateTitle => 'Samodejno ustvari';

  @override
  String get arMarkerManagerAutoGenerateSubtitle =>
      'kubus ustvari označevalec za to umetnino.';

  @override
  String get arMarkerManagerUploadOwnTitle => 'Naloži svojega';

  @override
  String arMarkerManagerUploadOwnSubtitle(int minPx, int maxPx) {
    return 'Naloži kvadratni PNG označevalec ($minPx–${maxPx}px).';
  }

  @override
  String get arMarkerManagerSizeLabel => 'Velikost označevalca (px)';

  @override
  String get arMarkerManagerGenerateButton => 'Ustvari';

  @override
  String get arMarkerManagerRegenerateButton => 'Ustvari znova';

  @override
  String get arMarkerManagerRequirementsTitle => 'Zahteve za nalaganje';

  @override
  String arMarkerManagerRequirementsBody(int minPx, int maxPx) {
    return 'Samo PNG • Kvadratno • $minPx–${maxPx}px • Visok kontrast • Pusti varen rob za tiskanje.';
  }

  @override
  String get arMarkerManagerSelectPngButton => 'Izberi PNG';

  @override
  String get arMarkerManagerChangeFileButton => 'Zamenjaj datoteko';

  @override
  String get arMarkerManagerUploadButton => 'Naloži označevalec';

  @override
  String get arMarkerManagerPreviewTitle => 'Predogled';

  @override
  String get arMarkerManagerDownloadButton => 'Prenesi označevalec';

  @override
  String get arMarkerManagerSavedToast => 'AR nastavitev je shranjena.';

  @override
  String get arMarkerManagerSaveFailedToast =>
      'AR-nastavitev ni shranjena. Tvoja izbira je še tukaj. Poskusi znova.';

  @override
  String get promotionCheckoutOpenAppButton => 'Odpri aplikacijo';

  @override
  String get arCreateArtworkLocationMarkerTitle =>
      'Ustvari lokacijski označevalec umetnine';

  @override
  String get mnemonicRevealCopyUnavailableToast =>
      'Obnovitvene fraze na tej napravi ni mogoče kopirati.';

  @override
  String get promotionCheckoutReturnAppBarTitle => 'Plačilo promocije';

  @override
  String get promotionCheckoutReturnDefaultTitle => 'Plačilo promocije';

  @override
  String get promotionCheckoutReturnSuccessTitle =>
      'Plačilo za promocijo je prejeto';

  @override
  String get promotionCheckoutReturnSuccessBody =>
      'Plačilo je prejeto. Zahteva za promocijo zdaj čaka na pregled administratorja.';

  @override
  String get promotionCheckoutReturnCancelledTitle =>
      'Plačilo za promocijo je preklicano';

  @override
  String get promotionCheckoutReturnCancelledBody =>
      'Plačilo ni bilo izvedeno. Ko boste pripravljeni, se vrnite v aplikacijo in promocijo znova oddajte.';

  @override
  String get promotionCheckoutReturnDefaultBody =>
      'Vrni se v aplikacijo in preveri trenutno stanje zahteve za promocijo.';

  @override
  String promotionCheckoutReturnSessionLabel(String sessionId) {
    return 'Seja Stripe: $sessionId';
  }

  @override
  String get artistPortfolioSectionPublicArt => 'Tvoji vnosi javne umetnosti';

  @override
  String get artistPortfolioSectionCollections => 'Zbirke in razstave';

  @override
  String get artistPortfolioAuthoredUnsupported =>
      'Avtorskih del na tem strežniku zaenkrat ni mogoče prikazati ločeno.';

  @override
  String get artistPortfolioPublicArtUnsupported =>
      'Na tem strežniku še ne moremo ločeno prikazati dodanih del javne umetnosti. Tvoji prispevki na zemljevidu so še vedno vidni.';

  @override
  String get artistPortfolioLoadMore => 'Naloži več';

  @override
  String get artistPortfolioPublicArtEmptyDescription =>
      'Zabeležena na zemljevidu. Avtorstvo ostane pri umetniku.';

  @override
  String get artistPortfolioCollectionsEmptyDescription =>
      'Zbirke in razstave, ki jih ustvariš, se prikažejo tukaj.';

  @override
  String artistPortfolioCardActionsLabel(String title) {
    return 'Dejanja za $title';
  }

  @override
  String get institutionDetailKindMuseum => 'Muzej';

  @override
  String get institutionDetailKindGallery => 'Galerija';

  @override
  String get institutionDetailKindArtsCentre => 'Umetniški center';

  @override
  String get institutionDetailKindExhibitionSpace => 'Razstavni prostor';

  @override
  String get institutionDetailKindCulturalCentre => 'Kulturni center';

  @override
  String get institutionDetailKindOther => 'Drug prostor';

  @override
  String get institutionDetailVerifiedChip => 'Preverjeno';

  @override
  String institutionDetailCoverSemanticLabel(Object name) {
    return 'Naslovna slika: $name';
  }

  @override
  String institutionDetailLogoSemanticLabel(Object name) {
    return 'Logotip: $name';
  }

  @override
  String get institutionDetailCreditsTitle => 'Avtorstvo slik';

  @override
  String get institutionDetailPhotoCreditsAction => 'Avtorstvo fotografije';

  @override
  String get institutionDetailCoverPhotoLabel => 'Naslovna fotografija';

  @override
  String get institutionDetailLogoLabel => 'Logotip';

  @override
  String institutionDetailCoverPhotoCredit(Object author) {
    return 'Naslovna fotografija: $author';
  }

  @override
  String institutionDetailLogoCredit(Object author) {
    return 'Logotip: $author';
  }

  @override
  String institutionDetailDepictedArchitecture(Object author) {
    return 'Arhitektura: $author';
  }

  @override
  String institutionDetailDepictedArtwork(Object author) {
    return 'Umetniško delo: $author';
  }

  @override
  String get institutionDetailLicenceFallback => 'Licenca';

  @override
  String get institutionDetailPublicDomain => 'Javna last';

  @override
  String get institutionDetailSourceLink => 'Vir';

  @override
  String institutionDetailLicenceLinkSemantics(Object licence) {
    return 'Licenca slike $licence, odpre se v brskalniku';
  }

  @override
  String get institutionDetailSourceLinkSemantics =>
      'Vir slike, odpre se v brskalniku';

  @override
  String get institutionDetailDataSourcesTitle => 'Viri podatkov';

  @override
  String get institutionDetailDataSourceOsm =>
      'Podatki © OpenStreetMap contributors (ODbL)';

  @override
  String get institutionDetailDataSourceLicenceLink => 'Licenca ODbL 1.0';

  @override
  String get institutionDetailDataSourceCopyrightLink =>
      'Avtorske pravice OpenStreetMap';

  @override
  String get institutionDetailDataSourceObjectLink => 'Objekt OpenStreetMap';

  @override
  String get institutionDetailDataSourceExportLink =>
      'Prenesi podatke, izpeljane iz OpenStreetMap (ODbL)';

  @override
  String institutionDetailDataSourceLinkSemantics(Object label) {
    return '$label, odpre se v brskalniku';
  }

  @override
  String get institutionDetailVisitTitle => 'Obisk';

  @override
  String get institutionDetailOpeningHours => 'Odpiralni čas';

  @override
  String get institutionDetailAdmission => 'Vstopnina';

  @override
  String get institutionDetailAdmissionFree => 'Brezplačno';

  @override
  String get institutionDetailAdmissionPaid => 'Plačljivo';

  @override
  String get institutionDetailAdmissionMixed => 'Brezplačno in plačljivo';

  @override
  String get institutionDetailAccessibility => 'Dostopnost';

  @override
  String get institutionDetailBookingLink => 'Rezerviraj obisk';

  @override
  String get institutionDetailVisitorSourceLink =>
      'Uradne informacije za obiskovalce';

  @override
  String get institutionDetailStatArtworkViews => 'Ogledi umetnin';

  @override
  String get institutionDetailStatVisitors => 'Obiskovalci';

  @override
  String get institutionDetailFallbackTitle => 'Institucija';

  @override
  String get institutionDetailNotFoundTitle => 'Institucije ni mogoče najti';

  @override
  String get institutionDetailNotFoundDescription =>
      'Te institucije ni bilo mogoče najti.';

  @override
  String get institutionDetailLoadErrorTitle =>
      'Institucije ni mogoče naložiti';

  @override
  String get institutionDetailLoadErrorDescription =>
      'Institucije trenutno ni mogoče naložiti.';

  @override
  String get institutionImportedNoticeTitle => 'Ni uradni profil';

  @override
  String get institutionImportedNoticeMessage =>
      'Ta profil je bil sestavljen iz javnih virov na internetu (OpenStreetMap, Wikidata) in ni uraden. Institucija ga ni preverila.';

  @override
  String get institutionClaimButton => 'Prevzemi ta profil';

  @override
  String get institutionClaimButtonSemantics =>
      'Prevzemi profil te institucije';

  @override
  String get institutionClaimAuthAction => 'prevzeli ta profil';

  @override
  String get institutionClaimPendingTitle =>
      'Zahtevek za prevzem je v obravnavi';

  @override
  String get institutionClaimPendingMessage =>
      'Tvoj zahtevek za prevzem tega profila je oddan. Skrbnik ga pregleduje.';

  @override
  String institutionClaimSheetTitle(String name) {
    return 'Prevzem: $name';
  }

  @override
  String get institutionClaimSheetIntro =>
      'Povejte nam, kako ste povezani s to institucijo. Skrbnik pregleda vsak zahtevek, preden se profil kakor koli spremeni.';

  @override
  String get institutionClaimTitleLabel =>
      'Tvoja vloga v instituciji (neobvezno)';

  @override
  String get institutionClaimMessageLabel => 'Sporočilo pregledovalcu *';

  @override
  String institutionClaimMessageMinError(int min) {
    return 'Napiši vsaj $min znakov.';
  }

  @override
  String get institutionClaimEvidenceLabel =>
      'Povezava do dokazila o tvoji povezanosti z institucijo (neobvezno)';

  @override
  String get institutionClaimEvidenceInvalid =>
      'Vnesi celoten spletni naslov, ki se začne s https://';

  @override
  String get institutionClaimSubmit => 'Pošlji zahtevek';

  @override
  String get institutionClaimSubmittedToast =>
      'Zahtevek poslan. Skrbnik ga bo pregledal.';

  @override
  String get institutionClaimAlreadyOpenToast =>
      'Za ta profil že imaš odprt zahtevek.';

  @override
  String get institutionClaimUnavailableToast =>
      'Zahtevki za prevzem še niso odprti. Poskusi znova pozneje.';

  @override
  String get institutionClaimFailedToast =>
      'Zahtevka nismo mogli poslati. Poskusi znova.';

  @override
  String get institutionClaimClosedTitle => 'Prevzem še ni odprt';

  @override
  String get institutionClaimClosedMessage =>
      'Zahtevki za prevzem uvoženih profilov še niso odprti. Kmalu preveri znova.';

  @override
  String get institutionDetailAccountProfileAction => 'Odpri profil računa';

  @override
  String get venueFollowAccount => 'Sledi računu';

  @override
  String get venueUnfollowAccount => 'Nehaj slediti računu';

  @override
  String get settingsExportDownloadButton => 'Prenesi';

  @override
  String get settingsExportPreparing => 'Pripravljam tvoje podatke …';

  @override
  String get settingsExportReady =>
      'Datoteka s tvojimi podatki je pripravljena.';

  @override
  String get settingsExportSignInRequired => 'Za prenos podatkov se prijavi.';

  @override
  String get settingsExportTooManyRequests =>
      'Preveč zahtev. Poskusi znova pozneje.';

  @override
  String get settingsExportFailed =>
      'Podatkov ni bilo mogoče pripraviti. Poskusi znova ali piši na support@kubus.site.';

  @override
  String get settingsExportTooLarge =>
      'Tvojih podatkov je preveč, da bi jih pripravili tukaj. Piši na support@kubus.site in poslali ti jih bomo.';

  @override
  String get messagesAttachmentUnavailable => 'Priloga ni na voljo.';

  @override
  String get accountClosureStatusTitle => 'Stanje zaprtja računa';

  @override
  String get accountClosureReceived => 'Zahtevo smo prejeli';

  @override
  String get accountClosureProcessing => 'Obdelava poteka';

  @override
  String get accountClosureReviewRequired => 'Potreben je pregled';

  @override
  String get accountClosureCompletedManaged =>
      'Zaključeno v sistemih, ki jih upravljamo';

  @override
  String get accountClosureLimitations =>
      'Zaprtje zajema sisteme, ki jih upravljamo. Nekateri zapisi lahko zahtevajo zakonito hrambo ali pregled. Neodvisne kopije in že razširjena javna vsebina lahko ostanejo.';

  @override
  String get accountClosureLawfulRetention =>
      'Nekatere zapise hranimo na dokumentirani pravni podlagi in ob pregledu roka hrambe.';

  @override
  String get accountClosureStatusUnavailable =>
      'Stanja ni bilo mogoče potrditi. Poskusi pozneje ali preveri potrdilo. To ne pomeni, da je postopek zaključen.';

  @override
  String get accountClosureCopyReceipt => 'Kopiraj potrdilo';

  @override
  String get accountClosureReceiptPrivacy =>
      'Potrdilo hrani zasebno. Vsakdo, ki ga ima, lahko preveri stanje zaprtja. V brskalniku shrani kopijo pred zaprtjem ali ponovnim nalaganjem strani; brskalnik ga hrani samo v pomnilniku.';

  @override
  String get accountClosureRefresh => 'Preveri stanje';

  @override
  String get accountClosurePasteReceipt => 'Imaš potrdilo? Prilepi ga sem';

  @override
  String get accountClosureContinue => 'Nadaljuj na pozdravni zaslon';

  @override
  String get accountClosureRemoveReceipt =>
      'Odstrani to potrdilo iz te naprave';

  @override
  String get accountClosureRemoveReceiptHint =>
      'Dokler je potrdilo shranjeno tukaj, je prijava v njegov račun blokirana. Z odstranitvijo se blokada odpravi, ta naprava pa stanja zaprtja ne bo mogla več preverjati.';

  @override
  String get reportContentTitle => 'Prijavi vsebino';

  @override
  String get reportContentCategoryLabel => 'Kaj je težava?';

  @override
  String get reportCategoryIllegalContent => 'Nezakonita vsebina';

  @override
  String get reportCategoryCopyright => 'Avtorske ali druge pravice';

  @override
  String get reportCategoryPrivacy => 'Zasebnost';

  @override
  String get reportCategoryHarassment => 'Nadlegovanje';

  @override
  String get reportCategorySpam => 'Neželena vsebina';

  @override
  String get reportCategoryImpersonation => 'Lažno predstavljanje';

  @override
  String get reportCategorySafety => 'Varnostna skrb';

  @override
  String get reportCategoryOther => 'Drugo';

  @override
  String get reportContentDetailsLabel => 'Podrobnosti';

  @override
  String get reportContentDetailsRequired =>
      'Pojasnite, kaj je narobe in kje. Za to vrsto prijave je to obvezno.';

  @override
  String get reportContentGoodFaith =>
      'V dobri veri izjavljam, da so podatki v tej prijavi točni in popolni.';

  @override
  String get reportContentContactLabel => 'E-pošta za stik (neobvezno)';

  @override
  String get reportContentContactInvalid => 'Vnesi veljaven e-poštni naslov.';

  @override
  String get reportContentRightsNote =>
      'To prijavo prebere oseba iz naše ekipe. Če se zdi utemeljena, lahko vsebino med pregledom skrijemo, o odločitvi pa vas obvestimo. Obravnava je brezplačna in ne zahteva sodnega postopka. Pišete nam lahko tudi na support@kubus.site.';

  @override
  String get reportContentAccountNote =>
      'Vaša prijava je povezana z vašim računom, da vam lahko sporočimo, kaj je bilo odločeno.';

  @override
  String get reportContentSubmit => 'Pošlji prijavo';

  @override
  String get moderationScreenTitle => 'Prijave in odločitve';

  @override
  String get moderationEntrySubtitle =>
      'Tvoje oddane prijave in odločitve o tvoji vsebini';

  @override
  String get moderationReportsHeading => 'Tvoje oddane prijave';

  @override
  String get moderationDecisionsHeading => 'Odločitve o tvoji vsebini';

  @override
  String get moderationNoReports => 'Nimaš oddanih prijav.';

  @override
  String get moderationNoDecisions =>
      'Nobena odločitev ne vpliva na tvojo vsebino.';

  @override
  String get moderationStatusOpen => 'Prejeto';

  @override
  String get moderationStatusTriaged => 'V pregledu';

  @override
  String get moderationStatusResolved => 'Odločeno';

  @override
  String get moderationStatusClosed => 'Zaključeno';

  @override
  String get moderationOutcomeNoAction => 'Brez ukrepa';

  @override
  String get moderationOutcomeContentRemoved => 'Vsebina odstranjena';

  @override
  String get moderationOutcomeContentRestricted => 'Vsebina omejena';

  @override
  String get moderationOutcomeAccountAction => 'Ukrep v zvezi z računom';

  @override
  String get moderationOutcomeReferred => 'Posredovano';

  @override
  String get moderationOutcomeOther => 'Druga odločitev';

  @override
  String get moderationReasonsLabel => 'Razlogi';

  @override
  String get moderationRequestReconsideration => 'Zaprosi za ponovni pregled';

  @override
  String get moderationReconsiderationRequested => 'Ponovni pregled zahtevan';

  @override
  String get moderationAppeal => 'Pritoži se na odločitev';

  @override
  String get moderationAppealSent => 'Pritožba poslana';

  @override
  String get moderationAppealUpheld => 'Rezultat pritožbe: odločitev potrjena';

  @override
  String get moderationAppealReversed =>
      'Rezultat pritožbe: odločitev razveljavljena';

  @override
  String get moderationNoteHint => 'Povej nam, zakaj';

  @override
  String get moderationNoteRequired => 'Pojasni svojo pritožbo.';

  @override
  String get moderationActionSent => 'Poslano.';

  @override
  String get moderationActionAlreadySent => 'To je bilo že poslano.';

  @override
  String get moderationActionUnavailable => 'Ta odločitev ni več na voljo.';

  @override
  String get moderationSignInRequired =>
      'Prijavi se, da vidiš svoje prijave in odločitve.';

  @override
  String get moderationLoadFailed =>
      'Prijav nismo mogli naložiti. Poskusi znova.';

  @override
  String get moderationContentRestricted => 'Ta vsebina ni javno prikazana.';

  @override
  String get moderationContentRestored => 'Ta vsebina je bila obnovljena.';

  @override
  String get moderationRestorationUnderReview =>
      'Vsebina še ni obnovljena; obnova se pregleduje.';

  @override
  String get verificationArtistCardTitle => 'Preverjanje umetnikov';

  @override
  String get verificationArtistCardSubtitle =>
      'Uredniki pregledajo vsakega umetnika, preden lahko objavlja izvirna dela. Za prijavo denarnica ni potrebna.';

  @override
  String get storeArtistReview =>
      'Uredniki pregledajo vsakega umetnika, preden lahko objavlja izvirna dela.';

  @override
  String get storeArtistApply => 'Pošlji portfolio, medij in kratko izjavo.';

  @override
  String get storeStudioGallery => 'Naloži, uredi in opiši svoje umetnine.';

  @override
  String get verificationStatusNotApplied => 'NI PRIJAVE';

  @override
  String get verificationStatusPending => 'ČAKA NA PREGLED';

  @override
  String get verificationStatusApproved => 'PREVERJENO';

  @override
  String get verificationStatusRejected => 'NI ODOBRENO';

  @override
  String get verificationStatusRevoked => 'UMAKNJENO';

  @override
  String get verificationArtistDetailNotApplied =>
      'Pošlji portfolio, medij in kratko izjavo. Denarnica ni potrebna.';

  @override
  String get verificationArtistDetailPending =>
      'Tvoja prijava čaka na pregled. Obvestili te bomo, ko bo odločeno.';

  @override
  String get verificationArtistDetailApproved =>
      'Si preverjen umetnik. Studio je pripravljen.';

  @override
  String get verificationArtistDetailRejected =>
      'Ta prijava ni bila odobrena. Lahko pošlješ novo.';

  @override
  String get verificationArtistDetailRevoked =>
      'Preverjanje umetnika je bilo umaknjeno. Lahko se znova prijaviš.';

  @override
  String get verificationArtistCtaApply => 'Prijavi se kot umetnik';

  @override
  String get verificationArtistCtaPending => 'Preverjanje poteka';

  @override
  String get verificationArtistCtaApproved => 'Preverjen umetnik';

  @override
  String get verificationArtistCtaReapply => 'Prijavi se znova';

  @override
  String get verificationCtaRetry => 'Poskusi znova';

  @override
  String get verificationUnavailable =>
      'Stanje preverjanja trenutno ni na voljo. Poskusi pozneje.';

  @override
  String get verificationArtistFormTitle => 'Prijava kot umetnik';

  @override
  String get verificationArtistFormSubtitle =>
      'Deli utrinek svoje prakse. Uredniki pregledajo vsako prijavo.';

  @override
  String get verificationArtistSubmitted => 'Prijava je poslana v pregled.';

  @override
  String get verificationSubmitFailed => 'Pošiljanje ni uspelo. Poskusi znova.';

  @override
  String get verificationInstitutionCardTitle => 'Dostop za institucije';

  @override
  String get verificationInstitutionCardSubtitle =>
      'Uredniki pregledajo institucije, preden lahko upravljajo svojo prisotnost na art.kubus. Denarnica ni potrebna.';

  @override
  String get verificationInstitutionClaimTitle => 'Prevzemi obstoječ profil';

  @override
  String get verificationInstitutionClaimBody =>
      'Poišči svojo institucijo in pošlji dokazila. Urednik jih pregleda, preden dobiš dostop.';

  @override
  String get verificationInstitutionRequestTitle =>
      'Zahtevaj novo prisotnost institucije';

  @override
  String get verificationInstitutionRequestBody =>
      'Ne najdeš svoje institucije? Povej nam o njej. Nič ni objavljeno, dokler urednik ne odobri.';

  @override
  String get verificationInstitutionSearchHint => 'Poišči institucijo po imenu';

  @override
  String get verificationInstitutionSearchEmpty =>
      'Ni zadetkov. Lahko zahtevaš novo prisotnost.';

  @override
  String get verificationInstitutionClaimAction => 'Prevzemi ta profil';

  @override
  String get verificationInstitutionActingFor => 'Deluješ za';

  @override
  String get verificationInstitutionRoleOwner => 'Lastnik';

  @override
  String get verificationInstitutionRoleAdmin => 'Skrbnik';

  @override
  String get verificationInstitutionRoleEditor => 'Urednik';

  @override
  String get verificationInstitutionRoleViewer => 'Bralec';

  @override
  String get verificationInstitutionLegacyNotice =>
      'Tvoj račun je imel vlogo institucije, preden so obstajala članstva. Prevzemi ali zahtevaj svojo institucijo, da jo upravljaš.';

  @override
  String get verificationInstitutionRequestsTitle => 'Tvoje zahteve';

  @override
  String get verificationRequestStatusSubmitted => 'Čaka na pregled';

  @override
  String get verificationRequestStatusUnderReview => 'V pregledu';

  @override
  String get verificationRequestStatusApproved => 'Odobreno';

  @override
  String get verificationRequestStatusRejected => 'Ni odobreno';

  @override
  String get verificationRequestStatusWithdrawn => 'Umaknjeno';

  @override
  String get verificationRequestStatusRevoked => 'Dostop umaknjen';

  @override
  String get verificationRequestWithdraw => 'Umakni zahtevo';

  @override
  String get verificationRequestKindClaim => 'Prevzem';

  @override
  String get verificationRequestKindPresence => 'Nova prisotnost';

  @override
  String get verificationPresenceFieldName => 'Ime institucije';

  @override
  String get verificationPresenceFieldKind => 'Vrsta';

  @override
  String get verificationPresenceFieldWebsite => 'Spletna stran';

  @override
  String get verificationPresenceFieldLocation => 'Kraj';

  @override
  String get verificationPresenceFieldRole => 'Tvoja vloga v instituciji';

  @override
  String get verificationPresenceFieldMessage => 'Kaj naj vedo uredniki?';

  @override
  String get verificationPresenceFieldEvidence =>
      'Povezava do dokazila (neobvezno)';

  @override
  String get verificationPresenceValidationName => 'Vnesi ime institucije.';

  @override
  String get verificationPresenceValidationContact =>
      'Dodaj spletno stran ali povezavo do dokazila.';

  @override
  String get verificationPresenceValidationMessage => 'Napiši vsaj 20 znakov.';

  @override
  String get verificationPresenceSubmit => 'Pošlji zahtevo';

  @override
  String get verificationPresenceSubmitted =>
      'Zahteva je poslana. Urednik jo bo pregledal.';

  @override
  String get verificationPresenceDuplicateTitle => 'Ti profili že obstajajo';

  @override
  String get verificationPresenceDuplicateBody =>
      'Če je ena od njih tvoja institucija, jo raje prevzemi.';

  @override
  String get verificationPresenceDuplicateContinue =>
      'Nobena od teh, pošlji mojo zahtevo';

  @override
  String get verificationPresenceTooMany =>
      'Imaš preveč odprtih zahtev. Najprej eno umakni.';

  @override
  String get verificationClaimSent =>
      'Zahtevek za prevzem je poslan. Urednik ga bo pregledal.';

  @override
  String get verificationOnboardingTitle => 'Preverjanje';

  @override
  String get verificationOnboardingArtistBody =>
      'Prijavi se kot umetnik, da te uredniki preverijo. To lahko storiš tudi pozneje v studiu.';

  @override
  String get verificationOnboardingInstitutionBody =>
      'Prevzemi profil svoje institucije ali zahtevaj novo prisotnost. To lahko storiš tudi pozneje v središču.';

  @override
  String get verificationOnboardingPending =>
      'Tvoja zahteva je pri urednikih. Lahko nadaljuješ.';

  @override
  String get verificationOnboardingApproved =>
      'Preverjen si. Lahko nadaljuješ.';

  @override
  String get verificationInstitutionAlreadyManaged => 'Že upravljan profil';

  @override
  String artworkAuthorOpenProfile(String name) {
    return 'Odpri profil: $name';
  }

  @override
  String get artworkAuthoredBySelfLabel => 'Sem ustvarjalec';

  @override
  String get artworkAuthoredBySelfHelper =>
      'Ime umetnika se nastavi na ime tvojega profila, delo pa se pripiše tvojemu profilu.';

  @override
  String get artworkAuthoredBySelfUnavailable =>
      'Prijavi se in dodaj prikazno ime v svoj profil, da lahko delo pripišeš sebi.';

  @override
  String get artworkAuthoredBySelfFieldHelper =>
      'Nastavljeno iz imena tvojega profila.';

  @override
  String get analyticsConsentPromptTitle => 'Dovoliš izbirno analitiko?';

  @override
  String get analyticsConsentPromptBody =>
      'Ali smemo beležiti, kako uporabljaš aplikacijo, na primer katere zaslone odpreš in korake, kot je registracija, da jo izboljšamo? Brez tvojega soglasja ne zbiramo ničesar. Izbiro lahko kadar koli spremeniš v nastavitvah.';

  @override
  String get analyticsConsentPromptAccept => 'Sprejmi';

  @override
  String get analyticsConsentPromptDecline => 'Zavrni';

  @override
  String get analyticsConsentPromptSemanticsLabel => 'Izbira izbirne analitike';

  @override
  String get galleryTitle => 'Galerija';

  @override
  String get galleryCurate => 'Uredi galerijo';

  @override
  String get galleryModeWall => 'Galerijska stena';

  @override
  String get galleryModeRooms => 'Zgibani prostori';

  @override
  String get galleryModeField => 'Bralno polje';

  @override
  String get galleryModeLabel => 'Postavitev';

  @override
  String get galleryPublished => 'Objavljeno';

  @override
  String get galleryUnpublished => 'Neobjavljen osnutek';

  @override
  String get galleryUnsaved => 'Neshranjene spremembe';

  @override
  String get galleryArtworkOrder => 'Vrstni red del';

  @override
  String get gallerySectionOrder => 'Vrstni red razdelkov';

  @override
  String get galleryMoveEarlier => 'Premakni navzgor';

  @override
  String get galleryMoveLater => 'Premakni navzdol';

  @override
  String get galleryHideSection => 'Skrij razdelek';

  @override
  String get gallerySaveDraft => 'Shrani osnutek';

  @override
  String get galleryPublish => 'Objavi galerijo';

  @override
  String get galleryResetToAutomatic => 'Ponastavi na samodejno';

  @override
  String get galleryDiscard => 'Zavrzi spremembe';

  @override
  String get galleryDiscardPrompt =>
      'Želiš zavreči neshranjene spremembe galerije?';

  @override
  String get galleryConflict =>
      'Galerija je bila spremenjena drugje. Pred ponovnim shranjevanjem jo znova naloži.';

  @override
  String get galleryUnavailable => 'Galerija ni dostopna.';

  @override
  String get galleryArtworkUnavailable => 'Delo ni dostopno';

  @override
  String get galleryEmpty => 'Ni del za prikaz.';

  @override
  String get galleryMore => 'Prikaži več del';

  @override
  String get gallerySectionIdentity => 'Predstavitev';

  @override
  String get gallerySectionStats => 'Statistika';

  @override
  String get gallerySectionWork => 'Dela in projekti';

  @override
  String get gallerySectionPublicArt => 'Umetnost v javnem prostoru';

  @override
  String get gallerySectionActivity => 'Dejavnost';

  @override
  String get gallerySectionRecognition => 'Priznanja';

  @override
  String get gallerySectionProgram => 'Program';

  @override
  String get gallerySectionPoap => 'Zapis prisotnosti';

  @override
  String get gallerySectionVisit => 'Obisk';

  @override
  String get gallerySectionEvents => 'Dogodki';

  @override
  String get gallerySectionCredits => 'Zasluge';

  @override
  String get galleryPersonalPreview => 'Predogled osnutka';

  @override
  String get galleryReload => 'Znova naloži galerijo';

  @override
  String get galleryArtworkSizing => 'Velikost in umestitev dela';

  @override
  String get gallerySizeSmall => 'Majhno';

  @override
  String get gallerySizeStandard => 'Običajno';

  @override
  String get gallerySizeLead => 'Veliko';

  @override
  String get galleryMakeLead => 'Nastavi kot vodilno delo';

  @override
  String get galleryClearLead => 'Odstrani oznako vodilnega dela';

  @override
  String get galleryPublishNotAllowed =>
      'Galerijo lahko urejate, vendar je ne morete objaviti.';

  @override
  String get galleryRefreshFailed =>
      'Sprememba je shranjena, galerije pa ni bilo mogoče osvežiti.';

  @override
  String galleryMovedTo(int position, int total) {
    return 'Premaknjeno na mesto $position od $total';
  }

  @override
  String get artworkPublishHeldWithdrawn =>
      'Uredništvo je umaknilo to delo. Le uredništvo ga lahko znova objavi.';

  @override
  String get artworkPublishHeldInReview =>
      'Delo čaka na uredniški pregled. Ko ga uredništvo odobri, ga lahko objaviš.';

  @override
  String get artworkPublishHeldGeneric =>
      'Delo lahko objaviš, ko uredništvo odpravi omejitev.';

  @override
  String get publicLinksCity => 'Mesto';

  @override
  String get publicLinksNearbyArtworks => 'Umetnine v bližini';

  @override
  String get publicLinksMoreByArtist => 'Druga dela istega avtorja';

  @override
  String get publicLinksInstitutionsWithArtwork => 'Institucije s to umetnino';

  @override
  String get publicLinksNearbyInstitutions => 'Institucije v bližini';

  @override
  String get publicLinksOtherInstitutionsInCity =>
      'Druge institucije v tem mestu';

  @override
  String get publicLinksArtworksHere => 'Umetnine tukaj';

  @override
  String get publicLinksCityInstitutions => 'Institucije';

  @override
  String get publicLinksCityArtworks => 'Umetnine';

  @override
  String get publicLinksCityEmpty =>
      'V tem mestu zaenkrat ni ničesar navedenega.';

  @override
  String get spatialDraftUploadTitle => 'Prostorski zapis';

  @override
  String get spatialUploadWord => 'Model';

  @override
  String get spatialReviewWord => 'Predogled';

  @override
  String get spatialMaskWord => 'Zakrito';

  @override
  String get spatialMaskCovered => 'Zakrito';

  @override
  String get spatialPhotosWord => 'Fotografije';

  @override
  String get spatialDraftUploadEditorSummary =>
      'Naloži pripravljen 3D-model kot zasebni osnutek.';

  @override
  String get spatialDraftUploadPrivateTitle => 'Zasebni prostorski osnutek';

  @override
  String get spatialDraftUploadIntro =>
      'V napravi izberi pripravljen gaussovski model. Naložena datoteka ostane zasebna. Nalaganje lahko začasno ustaviš in nadaljuješ z izbiro iste datoteke.';

  @override
  String get spatialDraftUploadFormats =>
      'PLY, SPZ, SPLAT ali KSPLAT, največ 512 MiB.';

  @override
  String get spatialDraftUploadLoading => 'Nalaganje prostorskega osnutka …';

  @override
  String get spatialDraftUploadChecking => 'Preverjanje datoteke …';

  @override
  String get spatialDraftUploadSending => 'Nalaganje prostorskega modela …';

  @override
  String get spatialDraftUploadReady =>
      'Nalaganje je končano. Model je shranjen kot zasebni osnutek.';

  @override
  String get spatialReviewNeedMarker => 'Izberi označevalec.';

  @override
  String get spatialReviewNoMarker =>
      'To delo še nima označevalca. Najprej ga dodaj na zemljevidu.';

  @override
  String get spatialReviewNeedDate => 'Nastavi datum zajema.';

  @override
  String get spatialReviewDateOutside =>
      'Datum zajema je zunaj obdobja dovoljenja.';

  @override
  String get spatialReviewNeedConfirm => 'Potrdi izjavo.';

  @override
  String get spatialReviewNeedPreview => 'Najprej odpri predogled.';

  @override
  String get spatialReviewWithdrawn => 'Umaknjeno';

  @override
  String get spatialReviewNewCandidate => 'Začni nov osnutek';

  @override
  String get spatialReviewPlacement => 'Matrika postavitve (neobvezno)';

  @override
  String get spatialReviewPlacementHelp =>
      'Prilepi 16 vrednosti iz zajema Node, po stolpcih.';

  @override
  String get spatialReviewPlacementInvalid =>
      'Vnesi veljavno matriko postavitve.';

  @override
  String get spatialSourceTitle => 'Ustvari iz fotografij ali videa';

  @override
  String get spatialSourceFormats =>
      'Naloži fotografije JPEG ali PNG, posnetke MP4 ali MOV ali kombinacijo obojega. Skupna omejitev je 2 GiB.';

  @override
  String get spatialSourceProviderDisclosure =>
      'Vozlišče kubus Node, ki je zahtevalo obdelavo, lahko bere izvirne datoteke. Ponudnik GPU lahko dešifrira samo pripravljen, zakrit nabor in dostopa do rezultatov.';

  @override
  String get spatialSourceProcessingPaused =>
      'Oddaljena rekonstrukcija je zaustavljena. Datoteke lahko že naložiš in preveriš.';

  @override
  String get spatialSourceTooLarge =>
      'Izberi največ 256 datotek v skupni velikosti do 2 GiB.';

  @override
  String get spatialSourceChoose => 'Izberi datoteke ali nadaljuj nalaganje';

  @override
  String get spatialSourceVerified => 'Preverjeno';

  @override
  String spatialSourcePermission(String operator) {
    return 'Strinjam se, da $operator te fotografije in posnetke obdela na svojem računalniku.';
  }

  @override
  String get spatialSourcePermissionChanged =>
      'Fotografije so se spremenile. Preberi posodobljene pogoje in pred začetkom znova označi polje.';

  @override
  String get spatialSourceDelete => 'Izbriši izvorne datoteke zdaj';

  @override
  String get spatialSourceDeleteFile => 'Izbriši to izvorno datoteko';

  @override
  String get spatialSourceDeleteFileQuestion => 'Želiš izbrisati to datoteko?';

  @override
  String get spatialSourceDeleteConfirmation =>
      'Vse fotografije in posnetki iz tega zasebnega delovnega prostora bodo izbrisani.';

  @override
  String get spatialReconstructionFree => 'Med pilotnim preizkusom brezplačno';

  @override
  String get spatialReconstructionFreeDetail =>
      'Za obdelavo potrebuješ le račun kubus: brez denarnice in brez plačila.';

  @override
  String get spatialReconstructionStart => 'Ustvari rekonstrukcijo';

  @override
  String get spatialReconstructionAddViews =>
      'Dodaj več pogledov in poskusi znova';

  @override
  String get spatialReconstructionCancel => 'Prekliči rekonstrukcijo';

  @override
  String get spatialReconstructionCancelling =>
      'Preklic poteka. kubus Node ustavlja opravilo.';

  @override
  String get spatialReconstructionQueued => 'V vrsti za obdelavo.';

  @override
  String get spatialReconstructionPreparing =>
      'Pripravljamo tvoje fotografije in posnetke: zakrivamo obraze in določamo položaje kamere.';

  @override
  String get spatialReconstructionWaiting =>
      'Čakamo na vozlišče. Trenutno nobeno ustrezno vozlišče kubus Node nima prostih zmogljivosti. Tvoje datoteke ostanejo preverjene.';

  @override
  String get spatialReconstructionProcessing =>
      'Obdelava poteka na vozlišču kubus Node.';

  @override
  String get spatialReconstructionImporting =>
      'Preverjeni rezultat uvažamo kot zasebnega kandidata.';

  @override
  String get spatialReconstructionReady =>
      'Rekonstrukcija je pripravljena. Je zasebni kandidat poleg morebitnega naloženega splata; objavljeni model se ne spremeni.';

  @override
  String get spatialReconstructionOpen => 'Predogled in oddaja';

  @override
  String spatialReconstructionNeedsViews(int usable, int required) {
    return 'Uporabnih pogledov je premalo: $usable od potrebnih $required. Dodaj fotografije ali posnetke, ki se prekrivajo, in poskusi znova.';
  }

  @override
  String get spatialReconstructionNeedsViewsGeneric =>
      'Iz datotek ni bilo mogoče sestaviti 3D-modela. Dodaj več fotografij ali posnetkov, ki se dobro prekrivajo in so posneti z različnih kotov, in poskusi znova.';

  @override
  String get spatialReconstructionFailed =>
      'Obdelava ni uspela. Tvoje preverjene datoteke ostanejo shranjene, zato lahko poskusiš znova.';

  @override
  String get spatialReconstructionCancelled =>
      'Rekonstrukcija je preklicana. Tvoje preverjene datoteke ostanejo shranjene.';

  @override
  String get spatialMaskReviewAwaiting =>
      'Preden se obdelava nadaljuje, je treba preveriti zakrita območja.';

  @override
  String get spatialMaskReviewOpen => 'Preveri zakrita območja';

  @override
  String get spatialMaskReviewExpired =>
      'Zakrita območja niso bila pravočasno pregledana, zato se je ta poskus končal. Za nov poskus izberi možnost Poskusi znova.';

  @override
  String get spatialMaskReviewUnsupported =>
      'To vozlišče kubus Node še ne podpira pregleda zakritih območij. Posodobi ga in poskusi znova.';

  @override
  String get spatialMaskReviewFailed =>
      'Priprava zakritih območij za pregled ni uspela. Tvoje preverjene datoteke ostanejo shranjene, zato lahko poskusiš znova.';

  @override
  String get spatialMaskReviewIncomplete =>
      'Pri nekaterih zakritih območjih ni bilo odločitve, zato se je obdelava ustavila. Tvoje preverjene datoteke ostanejo shranjene, zato lahko poskusiš znova.';

  @override
  String get spatialMaskReviewInvalid =>
      'Odločitev o zakritih območjih ni bilo mogoče upoštevati, zato se je obdelava ustavila. Tvoje preverjene datoteke ostanejo shranjene, zato lahko poskusiš znova.';

  @override
  String get spatialMaskReviewTooManyRegions =>
      'Ena fotografija ima več zakritih območij, kot jih je mogoče pregledati. Zamenjaj jo z jasnejšo in poskusi znova.';

  @override
  String get spatialMaskReviewTooLarge =>
      'Fotografij z zakritimi območji je preveč, da bi jih bilo mogoče pregledati naenkrat. Uporabi manj fotografij in poskusi znova.';

  @override
  String get spatialFaceMaskingFailed =>
      'Zakrivanje obrazov na tem zajemu ni uspelo, zato se je obdelava ustavila. Tvoje preverjene datoteke ostanejo shranjene, zato lahko poskusiš znova.';

  @override
  String get spatialMaskReviewTitle => 'Preveri zakrita območja';

  @override
  String get spatialMaskLeaveTitle => 'Želiš zapustiti brez pošiljanja?';

  @override
  String get spatialMaskLeaveBody => 'Tvoje odločitve se bodo izgubile.';

  @override
  String get spatialMaskReviewIntro =>
      'Odpri fotografije z zakritimi območji in jih obdrži ali izpusti.';

  @override
  String get spatialMaskReviewNotice =>
      'Zakrita območja med obdelavo ostanejo zakrita.';

  @override
  String get spatialMaskReviewNoticeAccept =>
      'Obvestilo razumem in ga pri svojih odločitvah upoštevam.';

  @override
  String get spatialMaskReviewUnfinished =>
      'Pred pošiljanjem se odloči o vseh območjih, ki čakajo na odločitev, in potrdi obvestilo.';

  @override
  String get spatialMaskReviewKeepOne =>
      'Ohrani vsaj eno fotografijo ali sličico iz videa, da lahko pošlješ odločitve.';

  @override
  String get spatialMaskReviewSubmit => 'Pošlji odločitve';

  @override
  String get spatialMaskReviewSummaryTitle => 'Želiš poslati te odločitve?';

  @override
  String get spatialMaskReviewSummaryBody =>
      'Ko jih pošlješ, jih ni več mogoče spremeniti. Obdelava se nato nadaljuje z njimi.';

  @override
  String spatialMaskReviewSummaryLeftOut(int count) {
    return 'Izpuščene fotografije in sličice: $count';
  }

  @override
  String spatialMaskReviewSummaryBlurred(int count) {
    return 'Območja, ki ostanejo zakrita: $count';
  }

  @override
  String get spatialMaskReviewTileLeftOut => 'Izpuščeno';

  @override
  String get spatialMaskReviewTileNeedsDecision => 'Čaka na odločitev';

  @override
  String spatialMaskReviewTileBlurred(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count zakritih območij',
      few: '$count zakrita območja',
      two: '$count zakriti območji',
      one: '$count zakrito območje',
    );
    return '$_temp0';
  }

  @override
  String get spatialMaskReviewTileNone => 'Brez zakritih območij';

  @override
  String get spatialMaskReviewLeaveOut => 'Izpusti to fotografijo';

  @override
  String get spatialMaskReviewLeaveOutFrame => 'Izpusti to sličico iz videa';

  @override
  String spatialMaskReviewFrameAt(int seconds) {
    return 'Sličica iz videa pri $seconds s';
  }

  @override
  String get spatialMaskReviewNoRegions => 'Na tej sliki ni zakritih območij.';

  @override
  String spatialMaskReviewAreaTitle(int number) {
    return 'Območje $number';
  }

  @override
  String spatialMaskReviewAreaSemantics(int number, String status) {
    return 'Območje $number: $status';
  }

  @override
  String get spatialMaskReviewChoiceBlur => 'Ohrani zakrito';

  @override
  String get spatialMaskReviewChoiceBlurFlagged => 'Zakrij to območje';

  @override
  String get spatialMaskReviewChooseOne => 'Za nadaljevanje zakrij to območje.';

  @override
  String get spatialMaskReviewClosed =>
      'V tem pregledu ni več mogoče odločati.';

  @override
  String get spatialMaskReviewNoticeChanged =>
      'Ta pregled uporablja obvestilo, ki ga ta različica aplikacije ne more upoštevati. Za odločanje posodobi aplikacijo.';

  @override
  String get spatialMaskReviewSubmitFailed =>
      'Odločitev ni bilo mogoče poslati. Poskusi jih poslati znova.';

  @override
  String get spatialMaskReviewChoicesCleared =>
      'Fotografije so bile znova pripravljene, zato so se tvoje odločitve izbrisale. Zakrita območja preveri še enkrat.';

  @override
  String get spatialMaskReviewImageFailed =>
      'Te slike ni bilo mogoče naložiti.';

  @override
  String get spatialMaskReviewFaceUnconfirmed =>
      'Pri nekaterih obrazih ni bilo mogoče potrditi, da so zakriti, zato se je obdelava ustavila. Tvoje preverjene datoteke ostanejo shranjene, zato lahko poskusiš znova.';

  @override
  String spatialSourceUsableViews(int count) {
    return 'Uporabni pogledi: $count';
  }

  @override
  String get spatialSourceNotUsable => 'Ni uporabno';

  @override
  String get spatialReconstructionFaceReview =>
      'Na nekaterih fotografijah ali posnetkih je morda videti obraz osebe. Odstrani ali zamenjaj označene datoteke in poskusi znova.';

  @override
  String get spatialSourceFaceReview => 'Morda prikazuje obraz';

  @override
  String spatialSourceFaceReviewSemantics(String name) {
    return '$name: morda prikazuje obraz osebe. Odstrani ali zamenjaj to datoteko.';
  }

  @override
  String get spatialSourceLocked =>
      'Datoteke so med rekonstrukcijo zaklenjene.';

  @override
  String get spatialSourceRetention =>
      'Po neuspelem ali pretečenem poskusu lahko neprekrite izvorne fotografije ostanejo na vozlišču kubus Node, ki je poskus zahtevalo, do sedem dni. Ko vozlišče miruje, jih lahko izbrišeš prej.';

  @override
  String get spatialReviewOpen => 'Odpri pregled';

  @override
  String get spatialReviewTitle => 'Predogled in oddaja';

  @override
  String get spatialReviewPreview => 'Odpri zasebni predogled';

  @override
  String get spatialReviewClosePreview => 'Zapri predogled';

  @override
  String get spatialReviewRefresh => 'Osveži stanje';

  @override
  String get spatialReviewPublishing => 'Objavljanje';

  @override
  String get spatialReviewDeliveryFailed =>
      'Dostava ni uspela. Pregledovalec jo lahko ponovi.';

  @override
  String get spatialReviewPublished => 'Objavljeno';

  @override
  String get spatialReviewPending => 'Čaka na neodvisni pregled';

  @override
  String get spatialReviewChanges => 'Zahtevane so spremembe';

  @override
  String get spatialReviewHeld => 'Objava je zadržana';

  @override
  String get spatialReviewFailed =>
      'Zahteve ni bilo mogoče dokončati. Osveži pregled in poskusi znova.';

  @override
  String get spatialReviewGrantRequired =>
      'Pred oddajo mora biti vpisano veljavno dovoljenje.';

  @override
  String get spatialReviewMarker => 'Označevalec dela';

  @override
  String get spatialReviewDate => 'Datum zajema';

  @override
  String get spatialReviewAttribution =>
      'Javna navedba avtorstva zajema (neobvezno)';

  @override
  String get spatialReviewEvidence => 'Zasebni povzetek dovoljenj';

  @override
  String get spatialReviewDocument => 'Zasebni sklic na zapis o dovoljenju';

  @override
  String get spatialReviewRequiredField => 'Vnesi ta podatek';

  @override
  String get spatialReviewConfirm =>
      'Potrjujem umetnino, označevalec, datum zajema in navedbo avtorstva. Imam dovoljenje za zajem in reproduciranje dela, izdelavo modela ter njegovo javno prikazovanje, prenos in distribucijo prek IPFS po vsem svetu po odobritvi.';

  @override
  String get spatialReviewProcessingConsentTitle =>
      'Ločeno dovoljujem upravljano obdelavo te rekonstrukcije.';

  @override
  String get spatialReviewProcessingConsent =>
      'To velja za izvorno delo, izvorne medije in prostorsko predstavitev. Vozlišče kubus Node, ki je zahtevalo obdelavo, lahko dostopa do izvirnih datotek. Ponudnik GPU lahko dešifrira samo pripravljen, zakrit nabor in dostopa do rezultatov.';

  @override
  String get spatialReviewPublicConsequences =>
      'Po odobritvi je model lahko javno prikazan, prenesen in razširjan prek IPFS po vsem svetu. Kopije zunaj kubusa so lahko po umiku še vedno dostopne.';

  @override
  String get spatialReviewSubmit => 'Oddaj v pregled';

  @override
  String spatialReviewVariantFull(String size) {
    return 'Polna kakovost ($size)';
  }

  @override
  String spatialReviewVariantLightweight(String size) {
    return 'Lažji predogled ($size)';
  }

  @override
  String get spatialReviewVariantExplainer =>
      'Lažji predogled ohrani osnovno barvo, izpusti pa barvne odtenke, ki se spreminjajo s kotom gledanja. Naložijo ga telefoni in domača stran.';

  @override
  String get spatialReviewVariantsRequired =>
      'Pred oddajo odpri obe različici: polno kakovost in lažji predogled.';

  @override
  String get spatialReviewVariantsNotReviewed =>
      'Oddaja v pregled ni uspela. Odpri obe različici, polno kakovost in lažji predogled, nato oddaj znova.';

  @override
  String get spatialReviewCandidateChanged =>
      'Rekonstrukcija se je po odprtju spremenila. Znova odpri obe različici in jo nato oddaj.';

  @override
  String spatialReviewVariantsConfirmed(
      String fullSize, String lightweightSize) {
    return 'Pregled zajema obe različici: polno kakovost ($fullSize) in lažji predogled ($lightweightSize).';
  }

  @override
  String get spatialPilotNodeExplanation =>
      'Umetniki z združljivim kubus Node lahko model rekonstruirajo na svoji opremi in sem naložijo dokončane podatke splat.';

  @override
  String get kubusNodeDownloadAction => 'Prenesi kubus Node';

  @override
  String get kubusNodeInstallAction => 'Navodila za namestitev';

  @override
  String get kubusNodePairGuideAction => 'Poveži vozlišče';

  @override
  String get kubusNodeHardwareGuide =>
      'Gostovanje arhiva potrebuje lokalno shrambo in zanesljivo omrežno povezavo. Za prostorsko rekonstrukcijo potrebuješ združljivo grafično kartico NVIDIA in prostorski procesni modul. Pripravljene podatke splat lahko umetniki naložijo v brskalniku brez namestitve vozlišča.';

  @override
  String get kubusNodeComputeRewardGuide =>
      'Lokalna rekonstrukcija sama po sebi ne prinaša nagrade za računsko delo. Upravljavci so lahko upravičeni do nagrade za ustrezne arhivske prispevke ali preverjeno delo za druge upravljavce. Evidentirani prispevki v obdelavi in poravnani KUB8 so prikazani ločeno.';

  @override
  String get spatialDraftUploadIncomplete =>
      'Nalaganje ni končano. Za nadaljevanje izberi isto datoteko.';

  @override
  String get spatialDraftUploadUnavailable =>
      'Ta strežnik trenutno ne sprejema prostorskih modelov.';

  @override
  String get spatialAccountSignInRequired =>
      'Za nadaljevanje se prijavi z računom, s katerim je bil ta zaslon odprt.';

  @override
  String get spatialDraftUploadFailed =>
      'Zahteve ni bilo mogoče dokončati. Že naloženi deli ostanejo shranjeni.';

  @override
  String get spatialDraftUploadUnsupported =>
      'Izberi neprazno datoteko PLY, SPZ, SPLAT ali KSPLAT.';

  @override
  String get spatialDraftUploadTooLarge => 'Datoteka presega omejitev 512 MiB.';

  @override
  String get spatialDraftUploadDifferentFile =>
      'Za nadaljevanje izberi isto datoteko. Če želiš naložiti drugo, odstrani osnutek.';

  @override
  String get spatialDraftUploadPause => 'Začasno ustavi nalaganje';

  @override
  String get spatialDraftUploadChoose => 'Izberi datoteko in jo naloži';

  @override
  String get spatialDraftUploadResume => 'Izberi isto datoteko';

  @override
  String get spatialDraftUploadRemoveTitle => 'Odstrani zasebni osnutek';

  @override
  String get spatialDraftUploadRemoveBody =>
      'Želiš iz zasebnega osnutka odstraniti model in vse že naložene dele?';

  @override
  String get artistStudioNewWorkLabel => 'Novo delo';

  @override
  String get artistStudioNewWorkTileDescription =>
      'Dodaj slike, vpiši podatke, objavi';

  @override
  String get islandGroupPlaces => 'Mesta';

  @override
  String get islandGroupYours => 'Tvoje';

  @override
  String get islandGroupLabs => 'Labs, devnet';

  @override
  String get islandStudio => 'Umetniški studio';

  @override
  String get islandInstitution => 'Institucijsko središče';

  @override
  String get islandGovernance => 'Upravljanje';

  @override
  String get islandSaved => 'Shranjeno';

  @override
  String get islandEverything => 'Vsa mesta';

  @override
  String islandNotificationsUnread(int count) {
    return 'neprebrana: $count';
  }

  @override
  String islandInvitesWaiting(int count) {
    return 'čaka: $count';
  }

  @override
  String get familyTitle => 'Družina kubus';

  @override
  String get familyOverviewLine => 'vsa družina';

  @override
  String get familyArtLine => 'umetnost na zemljevidu';

  @override
  String get familyNodeLine => 'zaženi svoje vozlišče';

  @override
  String get familyAppLine => 'tukaj si';

  @override
  String get familySentinelLine => 'družina v številkah';

  @override
  String get pushArArtworkNearbyTitle => 'Umetnina v AR je blizu';

  @override
  String pushArArtworkNearbyBody(Object artworkTitle, Object distanceMeters) {
    return '»$artworkTitle« je $distanceMeters m stran.';
  }

  @override
  String pushCommunityNewPostTitle(Object authorName) {
    return '$authorName: nova objava';
  }

  @override
  String pushCommunityNewPostBody(Object postPreview) {
    return '$postPreview';
  }

  @override
  String get pushTradeOfferReceivedTitle => 'Nova ponudba';

  @override
  String pushTradeOfferReceivedBody(
      Object buyerName, Object amount, Object artworkTitle) {
    return '$buyerName: ponudba za »$artworkTitle« v višini $amount SOL.';
  }

  @override
  String get pushAchievementUnlockedTitle => 'Nova značka';

  @override
  String pushAchievementUnlockedBody(
      Object title, Object description, Object rewardTokens) {
    return '$title: $description (+$rewardTokens KUB8)';
  }

  @override
  String get pushCollectionAddedTitle => 'Dodano v zbirko';

  @override
  String pushCollectionAddedBody(Object collectorName, Object artworkTitle) {
    return '$collectorName: v zbirki je zdaj tudi »$artworkTitle«.';
  }

  @override
  String get pushCollectionMilestoneTitle => 'Mejnik zbirke';

  @override
  String pushCollectionMilestoneBody(Object collectionCount) {
    return 'Umetnine v tvoji zbirki: $collectionCount.';
  }

  @override
  String get pushCollectionMilestoneWithoutCountBody =>
      'Tvoja zbirka je dosegla nov mejnik.';

  @override
  String get pushAuctionUpdateTitle => 'Obvestilo o dražbi';

  @override
  String pushAuctionStartedBody(Object artworkTitle) {
    return 'Dražba za »$artworkTitle« se je začela.';
  }

  @override
  String pushAuctionBidPlacedBody(Object bidderName, Object currentBid) {
    return '$bidderName: nova ponudba v višini $currentBid.';
  }

  @override
  String pushAuctionBidPlacedWithoutAmountBody(Object bidderName) {
    return '$bidderName: nova ponudba.';
  }

  @override
  String pushAuctionOutbidBody(Object artworkTitle) {
    return 'Za »$artworkTitle« je na dražbi višja ponudba od tvoje.';
  }

  @override
  String pushAuctionEndedBody(Object artworkTitle) {
    return 'Dražba za »$artworkTitle« se je končala.';
  }

  @override
  String get pushCollaborationTitle => 'Sodelovanje';

  @override
  String pushCollaborationInvitedBody(
      Object collaboratorName, Object projectTitle) {
    return '$collaboratorName te vabi k sodelovanju pri projektu »$projectTitle«.';
  }

  @override
  String pushCollaborationContributionBody(
      Object collaboratorName, Object projectTitle) {
    return '$collaboratorName: nov prispevek k projektu »$projectTitle«.';
  }

  @override
  String pushCollaborationCompletedBody(Object projectTitle) {
    return 'Tvoj projekt »$projectTitle« je končan.';
  }

  @override
  String get pushCollabInviteTitle => 'Novo povabilo';

  @override
  String pushCollabInviteNamedEventBody(
      Object inviterName, Object entityTitle) {
    return '$inviterName te vabi, da pomagaš upravljati dogodek »$entityTitle«.';
  }

  @override
  String pushCollabInviteNamedExhibitionBody(
      Object inviterName, Object entityTitle) {
    return '$inviterName te vabi, da pomagaš upravljati razstavo »$entityTitle«.';
  }

  @override
  String pushCollabInviteNamedItemBody(Object inviterName, Object entityTitle) {
    return '$inviterName te vabi, da pomagaš upravljati vnos »$entityTitle«.';
  }

  @override
  String pushCollabInviteEventBody(Object inviterName) {
    return '$inviterName te vabi, da pomagaš upravljati dogodek.';
  }

  @override
  String pushCollabInviteExhibitionBody(Object inviterName) {
    return '$inviterName te vabi, da pomagaš upravljati razstavo.';
  }

  @override
  String pushCollabInviteItemBody(Object inviterName) {
    return '$inviterName te vabi, da pomagaš upravljati vnos.';
  }

  @override
  String get pushArEventTitle => 'Dogodek AR';

  @override
  String pushArEventStartingSoonBody(Object eventTitle) {
    return 'Kmalu se začne: $eventTitle';
  }

  @override
  String pushArEventLiveBody(Object eventTitle) {
    return 'Trenutno poteka: $eventTitle';
  }

  @override
  String pushArEventReminderBody(Object eventTitle) {
    return 'Opomnik: $eventTitle';
  }

  @override
  String pushArEventEndedBody(Object eventTitle) {
    return 'Dogodek se je končal: $eventTitle';
  }

  @override
  String get pushChallengeTitle => 'Izziv';

  @override
  String pushChallengeAvailableBody(Object challengeTitle) {
    return 'Nov izziv: $challengeTitle';
  }

  @override
  String pushChallengeProgressBody(Object progress, Object total) {
    return 'Napredek: $progress od $total.';
  }

  @override
  String get pushChallengeProgressWithoutCountsBody =>
      'Oglej si svoj napredek pri izzivu.';

  @override
  String pushChallengeCompletedBody(Object challengeTitle) {
    return 'Izziv je zaključen: $challengeTitle';
  }

  @override
  String get pushStakingUpdateTitle => 'Obvestilo o zastavljanju';

  @override
  String pushStakingRewardBody(Object rewardAmount, Object poolName) {
    return 'Nagrada za zastavljanje v skladu »$poolName«: $rewardAmount.';
  }

  @override
  String pushStakingRewardWithoutPoolBody(Object rewardAmount) {
    return 'Nagrada za zastavljanje: $rewardAmount.';
  }

  @override
  String pushStakingRewardWithoutAmountBody(Object poolName) {
    return 'Nagrada za zastavljanje v skladu »$poolName«.';
  }

  @override
  String get pushStakingRewardWithoutDetailsBody =>
      'Tvoja nagrada za zastavljanje.';

  @override
  String pushStakingPoolUpdatedBody(Object poolName) {
    return 'Novosti v skladu »$poolName«.';
  }

  @override
  String get pushStakingPoolUpdatedWithoutNameBody =>
      'Novosti v skladu za zastavljanje.';

  @override
  String get pushCommunityNewPostWithoutPreviewBody =>
      'Na voljo je nova objava.';

  @override
  String get pushTradeSaleCompletedWithoutAmountBody =>
      'Prodaja je zaključena.';

  @override
  String get recentActivitySavedWithoutTitleTitle => 'Shranjen vnos';

  @override
  String get recentActivitySavedWithoutTitleDescription =>
      'Nov vnos je shranjen.';

  @override
  String pushTradeOfferReceivedWithoutAmountBody(Object artworkTitle) {
    return 'Za »$artworkTitle« je prispela nova ponudba.';
  }

  @override
  String pushAchievementUnlockedKnownBody(Object title, Object rewardTokens) {
    return 'Značka: $title (+$rewardTokens KUB8)';
  }

  @override
  String pushAchievementUnlockedUnknownBody(Object rewardTokens) {
    return 'Nova značka (+$rewardTokens KUB8)';
  }

  @override
  String pushAchievementUnlockedKnownWithoutRewardBody(Object title) {
    return 'Značka: $title';
  }

  @override
  String get pushAchievementUnlockedUnknownWithoutRewardBody =>
      'Odklenjena je nova značka.';

  @override
  String pushRecognitionRewardWithReasonBody(Object amount, Object reason) {
    return '+$amount KUB8: $reason';
  }

  @override
  String pushRecognitionRewardWithoutReasonBody(Object amount) {
    return '+$amount KUB8';
  }

  @override
  String get pushAchievementFirstDiscoveryTitle => 'Prva najdba';

  @override
  String get pushAchievementArtExplorerTitle => 'Raziskovalec umetnosti';

  @override
  String get pushAchievementArtMasterTitle => 'Mojster umetnosti';

  @override
  String get pushAchievementArtLegendTitle => 'Soba najdb';

  @override
  String get pushAchievementFirstArViewTitle => 'Prvi pogled';

  @override
  String get pushAchievementArEnthusiastTitle => 'Ljubitelj AR';

  @override
  String get pushAchievementArProTitle => 'Poznavalec AR';

  @override
  String get pushAchievementFirstNftMintTitle => 'Prva digitalna izdaja';

  @override
  String get pushAchievementNftCollectorTitle => 'Zbiratelj arhiva';

  @override
  String get pushAchievementNftTraderTitle => 'Podpora arhivu';

  @override
  String get pushAchievementFirstPostTitle => 'Prva objava';

  @override
  String get pushAchievementInfluencerTitle => 'Sto všečkov';

  @override
  String get pushAchievementCommunityBuilderTitle => 'Dolga miza';

  @override
  String get pushAchievementFirstLikeTitle => 'Prvi všeček';

  @override
  String get pushAchievementPopularCreatorTitle => 'Priljubljena objava';

  @override
  String get pushAchievementFirstCommentTitle => 'Prvi komentar';

  @override
  String get pushAchievementCommentatorTitle => 'Komentator';

  @override
  String get pushAchievementFirstTradeTitle => 'Prva menjava digitalne izdaje';

  @override
  String get pushAchievementSmartTraderTitle => 'Preudaren trgovec';

  @override
  String get pushAchievementMarketMasterTitle => 'Poznavalec trga';

  @override
  String get pushAchievementEarlyAdopterTitle => 'Zgodnji uporabnik';

  @override
  String get pushAchievementBetaTesterTitle => 'Preizkuševalec beta različice';

  @override
  String get pushAchievementArtSupporterTitle => 'Podpora umetnosti';

  @override
  String get pushAchievementEventAttendeeTitle => 'Dogodek';

  @override
  String get pushAchievementGalleryVisitorTitle => 'Obisk galerije';

  @override
  String get pushAchievementWorkshopParticipantTitle => 'Delavnica';

  @override
  String get pushAchievementStreetArtSpotterTitle => 'Opazovalec';

  @override
  String get pushAchievementStreetArtScoutTitle => 'Izvidnik';

  @override
  String get pushAchievementStreetArtCuratorTitle => 'Kustos';

  @override
  String get pushAchievementStreetArtPatronTitle => 'Mecen';

  @override
  String get mapSearchFieldHint => 'Išči umetnine in umetnike';

  @override
  String get mapSearchFieldLabel => 'Išči umetnine, umetnike, kraje in dogodke';

  @override
  String get mapComingBack => 'Zemljevid se vrača.';

  @override
  String get mapCredits => 'Viri zemljevida';

  @override
  String get mapViewPlace => 'Poglej kraj';

  @override
  String mapCardNearbyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count v bližini',
      few: '$count v bližini',
      two: '$count v bližini',
      one: '$count v bližini',
    );
    return '$_temp0';
  }

  @override
  String get mapSearchPeople => 'Ljudje';

  @override
  String get mapSearchArtworks => 'Umetnine';

  @override
  String mapSearchResultSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rezultatov',
      few: '$count rezultati',
      two: '$count rezultata',
      one: '$count rezultat',
    );
    return '$_temp0 · Vnesi vsaj 2 znaka';
  }

  @override
  String get mapSearchLoadFailed => 'Iskanje ni uspelo.';

  @override
  String get mapFilterLoadFailed => 'Za te filtre ne moremo prikazati krajev.';

  @override
  String mapFilterOnMapCount(int count) {
    return '$count na zemljevidu';
  }

  @override
  String mapFilterShowPlaces(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Prikaži $count krajev',
      few: 'Prikaži $count kraje',
      two: 'Prikaži $count kraja',
      one: 'Prikaži $count kraj',
    );
    return '$_temp0';
  }

  @override
  String get mapFilterWhere => 'Kje';

  @override
  String get mapFilterAreaChoice => 'Vidno območje';

  @override
  String get mapFilterFoundByYou => 'Tvoja odkritja';

  @override
  String get mapFilterNotYet => 'Še ne';

  @override
  String get mapFilterFound => 'Odkrito';

  @override
  String get mapFilterWhatToShow => 'Kaj naj prikažem';

  @override
  String get mapFilterAlso => 'Dodatno';

  @override
  String get mapFilterReadyForAr => 'Na voljo v AR';

  @override
  String get mapFilterSavedByMe => 'Shranjeno';

  @override
  String mapFilterHiddenKinds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count skritih vrst',
      few: '$count skrite vrste',
      two: '$count skriti vrsti',
      one: '$count skrita vrsta',
    );
    return '$_temp0';
  }

  @override
  String get mapFilterInstitution => 'Ustanova';

  @override
  String get mapFilterDrop => 'Izdaja';

  @override
  String get mapFilterArExperience => 'Izkušnja v AR';

  @override
  String get mapNearTitle => 'V bližini';

  @override
  String get mapNearArea => 'Vidno območje';

  @override
  String mapNearAreaCount(int count) {
    return '$count na zemljevidu';
  }

  @override
  String mapNearRadiusCount(int count, String distance) {
    return '$count v polmeru $distance';
  }

  @override
  String mapNearProgress(String summary, int percent) {
    return '$summary · odkritja: $percent %';
  }

  @override
  String get mapViewModeFlat => '2D';

  @override
  String get mapViewModeTilted => '3D';

  @override
  String get mapRouteFrom => 'Od tu do cilja';

  @override
  String get mapRouteWalk => 'Peš';

  @override
  String get mapRouteBike => 'Kolo';

  @override
  String get mapRouteCar => 'Avto';

  @override
  String get mapRouteStart => 'Začni';

  @override
  String mapRouteArrival(String distance, String time) {
    return '$distance · prihod ob $time';
  }

  @override
  String get mapRouteOnTheWay => 'Na poti';

  @override
  String get mapRouteExternalModes => 'Kolo in avto · Google Zemljevidi';

  @override
  String get mapRouteExternalNotice => 'Pot se odpre v Google Zemljevidih.';

  @override
  String get mapRouteOpenGoogleMaps => 'Odpri v Google Zemljevidih';

  @override
  String get mapMarkerHere => 'Kaj je tukaj';

  @override
  String get mapMarkerPinned => 'Pripeto na tvoji lokaciji · lahko premakneš';

  @override
  String get mapMarkerPinPosition => 'Pripeto tukaj · lahko premakneš';

  @override
  String get mapMarkerGroupOther => 'Skupina ali drugo';

  @override
  String get mapMarkerLinkExisting =>
      'Poveži obstoječe delo, kraj ali prizor AR';

  @override
  String get mapMarkerCoverNeeded =>
      'Naslovna fotografija, obvezna za ulično umetnost';

  @override
  String get mapMarkerLayer => 'Sloj';

  @override
  String mapMarkerDrag(String coordinates) {
    return '$coordinates · premakni zemljevid za spremembo položaja';
  }

  @override
  String get mapMarkerRange => 'Prikaže se v razdalji';

  @override
  String get mapMarkerPublishedHint => 'Zdaj vidno na zemljevidu';

  @override
  String get mapMarkerPublicHint => 'Vsakdo ga lahko najde';

  @override
  String get mapMarkerCommunityAdd => 'Skupnost lahko prispeva';

  @override
  String get mapMarkerNeedsYou => 'Moraš biti v bližini';

  @override
  String get mapMarkerRadiusHint => 'Odpre se le znotraj polmera';

  @override
  String get mapMarkerAdd => 'Dodaj označevalec';

  @override
  String get mapGlobeOpen => 'Približaj zemljevid in poglej, kaj je v bližini.';

  @override
  String get mapMarkerPlace => 'Kraj';

  @override
  String get workUnavailable => 'Ta umetnina ni na voljo.';

  @override
  String get workShareUnavailable =>
      'To delo ni javno, zato nima povezave za deljenje.';

  @override
  String get workEditionUnavailable => 'Ta digitalna izdaja ni na voljo.';

  @override
  String get workArtistUnknown => 'Avtorstvo ni znano';

  @override
  String get workAdded => 'Dodano';

  @override
  String workAddedOn(String date) {
    return 'Dodano $date';
  }

  @override
  String get workRating => 'Ocena';

  @override
  String workRatingSpoken(String average, int count) {
    return 'Povprečna ocena $average · število ocen $count';
  }

  @override
  String get workTags => 'Oznake';

  @override
  String get workNoPhoto => 'Fotografije še ni';

  @override
  String get workPhoto => 'Fotografija';

  @override
  String get workPhotoFailed => 'Fotografije ni bilo mogoče naložiti.';

  @override
  String workPhotoOf(String title) {
    return 'Fotografija dela »$title«';
  }

  @override
  String workPhotoPosition(String photo, int index, int total) {
    return '$photo, $index od $total';
  }

  @override
  String get workPhotoOpen => 'Odpri fotografijo';

  @override
  String workPhotoOpenAt(int index, int total) {
    return 'Odpri fotografijo $index od $total';
  }

  @override
  String workPhotoViewing(String photo) {
    return '$photo čez ves zaslon';
  }

  @override
  String get workPhotoPrevious => 'Prejšnja fotografija';

  @override
  String get workPhotoNext => 'Naslednja fotografija';

  @override
  String get workPhotoZoomIn => 'Povečaj';

  @override
  String get workPhotoZoomOut => 'Pomanjšaj';

  @override
  String get workPhotoFit => 'Prikaži celo fotografijo';

  @override
  String workPhotoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fotografij',
      few: '$count fotografije',
      two: '$count fotografiji',
      one: '$count fotografija',
    );
    return '$_temp0';
  }

  @override
  String workPhotoBy(String name) {
    return 'Foto $name';
  }

  @override
  String workPhotoVia(String name, String source) {
    return 'Foto $name, $source';
  }

  @override
  String get workPhotoLicence => 'Licenca';

  @override
  String get workPhotoCredit => 'Navedba avtorstva';

  @override
  String get workPhotoSource => 'Vir';

  @override
  String workOpenExternal(String label) {
    return 'Odpri povezavo »$label« v drugi aplikaciji';
  }

  @override
  String get workOpenFailed => 'Povezave ni bilo mogoče odpreti.';

  @override
  String get workUnlike => 'Odstrani všeček';

  @override
  String get workUnsave => 'Odstrani iz shranjenih';

  @override
  String get workTalk => 'Pogovor';

  @override
  String get workJoin => 'Prijavi se za komentiranje';

  @override
  String get workPrompt => 'Kaj ti je padlo v oči?';

  @override
  String workReplyTo(String author) {
    return 'Odgovori na komentar osebe $author';
  }

  @override
  String workReplying(String author) {
    return 'Odgovarjaš na komentar osebe $author';
  }

  @override
  String get workCancelReply => 'Prekliči odgovor';

  @override
  String get workAddComment => 'Dodaj komentar';

  @override
  String get workWriteComment => 'Napiši komentar';

  @override
  String workShowAllComments(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pokaži vseh $count komentarjev',
      few: 'Pokaži vse $count komentarje',
      two: 'Pokaži $count komentarja',
      one: 'Pokaži vseh $count komentar',
    );
    return '$_temp0';
  }

  @override
  String get workCoordinates => 'Koordinate';

  @override
  String get workPostComment => 'Objavi komentar';

  @override
  String get workPosted => 'Komentar je objavljen.';

  @override
  String get workSignInForLike => 'Za všečkanje komentarja se prijavi.';

  @override
  String get workARReady => 'AR je pripravljen';

  @override
  String get workARDraft => 'Osnutek za AR';

  @override
  String get workARAttention => 'Preveriti je treba nastavitve AR';

  @override
  String get workARNone => 'AR še ni nastavljen';

  @override
  String get workARHint => 'Skeniraj oznako in si delo oglej v AR.';

  @override
  String get workScan => 'Skeniraj v AR';

  @override
  String get workScanner => 'Odpri skener';

  @override
  String get workARSetup => 'Dokončaj nastavitev AR';

  @override
  String get workVisit => 'Potrdi obisk';

  @override
  String get workVisitBusy => 'Potrjujem obisk …';

  @override
  String get workVisitAlready => 'Obisk je že zabeležen';

  @override
  String get workVisitConfirmed => 'Obisk je zabeležen.';

  @override
  String get workVisitCloser => 'Za potrditev obiska se približaj umetnini.';

  @override
  String get workVisitFailed =>
      'Obiska ni bilo mogoče potrditi. Poskusi znova.';

  @override
  String get workVisitSignIn => 'Za potrditev obiska se prijavi.';

  @override
  String get workRecordHint => 'Ta zapis prisotnosti je povezan z umetnino.';

  @override
  String workRecordFrom(String date) {
    return 'Na voljo od $date';
  }

  @override
  String workRecordTo(String date) {
    return 'Na voljo do $date';
  }

  @override
  String workRecordRange(String start, String end) {
    return 'Na voljo od $start do $end';
  }

  @override
  String get workRecordEvent => 'ID dogodka';

  @override
  String get workRecordOpen => 'Odpri zapis prisotnosti';

  @override
  String get workClaim => 'Zahtevki za ulično umetnost';

  @override
  String get workCollaborators => 'Sodelavci';

  @override
  String get workCollaborator => 'Sodelujoča oseba';

  @override
  String get workRemoveUnnamed => 'Ta oseba ne bo več imela dostopa.';

  @override
  String get workEditionTest =>
      'Ta izdaja uporablja preizkusno omrežje devnet.';

  @override
  String get workEditionNumber => 'Preveri število v tem polju.';

  @override
  String get workEditionFailed => 'Digitalne izdaje ni bilo mogoče ustvariti.';

  @override
  String get workVisitHint => 'Ko potrdiš obisk, shranimo zapis o njem.';

  @override
  String get workPhotoScope => 'Ti podatki se nanašajo na fotografijo.';

  @override
  String workDirectionsTitle(String title) {
    return 'Pot do dela »$title«';
  }

  @override
  String get settingsPageSearch => 'Poišči nastavitev';

  @override
  String get settingsPageMe => 'Moj račun';

  @override
  String get settingsPageSecurity => 'Prijava in varnost';

  @override
  String get settingsPagePasskeys => 'Ključi za dostop';

  @override
  String get settingsPagePrivacy => 'Zasebnost in lokacija';

  @override
  String get settingsPagePrivate => 'Zaseben';

  @override
  String settingsPageProgress(int count, int total) {
    return '$count od $total';
  }

  @override
  String get settingsPageLooks => 'Jezik in videz';

  @override
  String get settingsPageData => 'Podatki in shramba';

  @override
  String get settingsPageAbout => 'O aplikaciji in pomoč';

  @override
  String get settingsPageExit => 'Odjava, ponastavitev ali izbris';

  @override
  String get settingsPageWorks => 'Dela';

  @override
  String get settingsPageVerified => 'E-naslov je potrjen';

  @override
  String get settingsPageGuest => 'Gost';

  @override
  String get settingsPageDevice => 'Na tej napravi';

  @override
  String get settingsPageIntro =>
      'Izberi videz aplikacije in določi, katere podatke deliš na tej napravi.';

  @override
  String get settingsPageEn => 'English';

  @override
  String get settingsPageSl => 'Slovenščina';

  @override
  String get settingsPageTheme => 'Tema';

  @override
  String get settingsPageAccent => 'Barva poudarkov';

  @override
  String get settingsPageBlue => 'Modra';

  @override
  String get settingsPageChoose => 'Izberi jezik aplikacije v tej napravi.';

  @override
  String get settingsPageInvite =>
      'Prijavi se, da lahko urediš profil in izbereš, katera obvestila prejemaš.';

  @override
  String get settingsPageSignin => 'Prijavi se';

  @override
  String get settingsPagePrivacyTitle => 'Zasebnost';

  @override
  String get settingsPageSave => 'Spremembe se shranjujejo sproti.';

  @override
  String get settingsPageOnProfile => 'Na profilu';

  @override
  String get settingsPagePrivateHelp => 'Če to izklopiš, bo tvoj profil javen.';

  @override
  String get settingsPageLastHelp =>
      'Če skriješ, kdaj si na spletu, se izklopi tudi ta možnost.';

  @override
  String get settingsPageAllowHelp => 'Nastavitve obvestil ostanejo enake.';

  @override
  String get settingsPageConfirmIntro => 'Vsako dejanje najprej potrdiš.';

  @override
  String get settingsPageReview => 'Zahtevaj trajno zaprtje računa.';

  @override
  String get settingsPageCacheQ => 'Želiš počistiti predpomnilnik?';

  @override
  String get settingsPageCacheA => 'Odstranili bomo le začasne datoteke.';

  @override
  String get settingsPageClear => 'Počisti predpomnilnik';

  @override
  String get settingsPagePublic => 'Javen';

  @override
  String get settingsPageDeepBlue => 'Temno modra';

  @override
  String get settingsPageSteel => 'Jekleno modra';

  @override
  String get settingsPageForest => 'Gozdno zelena';

  @override
  String get settingsPageOxblood => 'Vinsko rdeča';

  @override
  String get settingsPageAmber => 'Jantarno zlata';

  @override
  String get settingsPageTerra => 'Terakota';

  @override
  String get settingsPageSlate => 'Skrilasto siva';

  @override
  String get settingsPageIndigo => 'Indigo';

  @override
  String get twoStepChallengeBody =>
      'Še en korak: 6-⁠mestna koda iz aplikacije za preverjanje.';

  @override
  String get twoStepChallengeRecoveryBody =>
      'Še en korak: ena od obnovitvenih kod.';

  @override
  String get twoStepChallengeUseRecoveryCode => 'Uporabi obnovitveno kodo';

  @override
  String get twoStepChallengeUseApp => 'Uporabi kodo iz aplikacije';

  @override
  String get twoStepAuthenticatorUnavailable =>
      'Kode iz aplikacije trenutno ne delujejo. Uporabi obnovitveno kodo.';

  @override
  String twoStepCodeInvalid(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ostane še $count poskusov',
      few: 'Ostanejo še $count poskusi',
      two: 'Ostaneta še 2 poskusa',
      one: 'Ostane še 1 poskus',
    );
    return 'Koda se ne ujema. $_temp0.';
  }

  @override
  String twoStepLockedMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minut',
      few: '$minutes minute',
      two: '2 minuti',
      one: '1 minuto',
    );
    return 'Preveč poskusov. Poskusi znova čez $_temp0.';
  }

  @override
  String twoStepLockedHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours ur',
      few: '$hours ure',
      two: '2 uri',
      one: '1 uro',
    );
    return 'Preveč poskusov. Poskusi znova čez $_temp0.';
  }

  @override
  String get twoStepLockedUseRecoveryCode =>
      'V tej napravi lahko še vedno uporabiš obnovitveno kodo.';

  @override
  String get twoStepPendingExpired => 'Predolgo je trajalo. Prijavi se znova.';

  @override
  String get twoStepUnavailable =>
      'Prijava v dveh korakih trenutno ni na voljo. Poskusi znova pozneje.';

  @override
  String get twoStepChallengeHeading => 'Koda';

  @override
  String get securityHubTwoStepTitle => 'Prijava v dveh korakih';

  @override
  String get securityHubTwoStepDescriptionOff =>
      'Po prijavi te vprašamo še za 6-⁠mestno kodo iz aplikacije za preverjanje pristnosti.';

  @override
  String securityHubTwoStepDescriptionOn(int count, String date) {
    return 'Vklopljeno od $date. Preostale obnovitvene kode: $count.';
  }

  @override
  String get securityHubTwoStepOn => 'Vklopljeno.';

  @override
  String securityHubTwoStepOnSince(String date) {
    return 'Vklopljeno od $date.';
  }

  @override
  String securityHubTwoStepCodesLeft(int count) {
    return 'Preostale obnovitvene kode: $count.';
  }

  @override
  String get securityHubTwoStepNeedsEmail =>
      'Najprej dodaj in potrdi e-naslov.';

  @override
  String get securityHubTwoStepNeedsPassword => 'Najprej dodaj geslo.';

  @override
  String securityHubTwoStepPasswordTooNew(String date) {
    return 'Tvoje geslo je novo. To lahko vklopiš po $date.';
  }

  @override
  String securityHubTwoStepPasswordCooldown(String date) {
    return 'Po nedavni ponastavitvi gesla te spremembe ne moreš izvesti do $date.';
  }

  @override
  String securityHubTwoStepRecoveryResetDelay(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours ur',
      few: '$hours ure',
      two: '2 uri',
      one: '1 uro',
    );
    return 'Če ne moreš uporabiti aplikacije za kode ali obnovitvenih kod, obnovitev po e-pošti traja najmanj $_temp0.';
  }

  @override
  String get securityHubTwoStepSetUpAction => 'Nastavi';

  @override
  String get securityHubTwoStepRecoveryCodesAction => 'Obnovitvene kode';

  @override
  String get securityHubTwoStepTurnOffAction => 'Izklopi';

  @override
  String get twoStepProtectsNote =>
      'To te zaščiti, če kdo izve tvoje geslo. Ne pomaga, če kdo pride v tvojo e-pošto.';

  @override
  String get twoStepSetupOldAppsWarning =>
      'Starejše različice aplikacije se po vklopu ne morejo prijaviti. Najprej posodobi aplikacijo na drugih napravah.';

  @override
  String get twoStepSetupSessionsNote =>
      'Vklop odjavi tvoje druge naprave. Ta ostane prijavljena.';

  @override
  String get twoStepSetupScanTitle =>
      'Dodaj art.kubus v aplikacijo za preverjanje';

  @override
  String get twoStepSetupScanBody =>
      'Skeniraj kodo QR ali kopiraj ključ in ga dodaj ročno.';

  @override
  String get twoStepSetupKeyBody =>
      'Kopiraj ključ in ga ročno dodaj v aplikacijo za preverjanje.';

  @override
  String get twoStepSetupCopyKey => 'Kopiraj ključ';

  @override
  String get twoStepSetupOpenApp => 'Odpri aplikacijo za preverjanje';

  @override
  String get twoStepSetupNoAppFound =>
      'Aplikacija za preverjanje se ni odprla. Kopiraj ključ in ga dodaj ročno.';

  @override
  String get twoStepSetupShowQr => 'Pokaži kodo QR';

  @override
  String get twoStepSetupConfirmTitle => 'Vpiši 6-⁠mestno kodo';

  @override
  String get twoStepSetupTurnOn => 'Vklopi';

  @override
  String get twoStepRecoveryCodesTitle => 'Shrani obnovitvene kode';

  @override
  String get twoStepRecoveryCodesBody =>
      'Vsaka koda deluje enkrat, ko telefona nimaš pri roki. Shrani jih na varno. Pozneje jih ne moremo več pokazati.';

  @override
  String get twoStepRecoveryCodesCopyAll => 'Kopiraj vse';

  @override
  String get twoStepRecoveryCodesShare => 'Shrani ali deli';

  @override
  String get twoStepRecoveryCodesSaved => 'Kode so shranjene';

  @override
  String get twoStepRecoveryCodesLeaveTitle => 'Zapustim brez shranjevanja?';

  @override
  String get twoStepRecoveryCodesLeaveBody =>
      'Te kode se ne bodo več prikazale.';

  @override
  String get twoStepChallengeNoPhone => 'Nimam telefona';

  @override
  String get twoStepRecoveryTitle => 'Si brez telefona in brez kod?';

  @override
  String get twoStepRecoveryBodyDays =>
      'Prijavo v dveh korakih lahko izklopimo namesto tebe. Zaradi varnosti to traja nekaj dni, e-pošto pa ti pošljemo zdaj. Če telefon najdeš, se prijavi s kodo in zahteva se prekliče.';

  @override
  String get twoStepRecoveryLimit =>
      'Preveč zahtev za ponastavitev. Poskusi pozneje ali uporabi obnovitveno kodo.';

  @override
  String twoStepRecoveryLimitUntil(String date) {
    return 'Preveč zahtev za ponastavitev. Znova lahko poskusiš po $date ali uporabiš obnovitveno kodo.';
  }

  @override
  String get twoStepRecoveryBusy => 'To ni uspelo. Poskusi znova čez trenutek.';

  @override
  String twoStepRecoveryBody(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours ur',
      few: '$hours ure',
      two: '2 uri',
      one: '1 uro',
    );
    return 'Prijavo v dveh korakih lahko izklopimo namesto tebe. Zaradi varnosti to traja $_temp0, e-pošto pa ti pošljemo zdaj. Če telefon najdeš, se prijavi s kodo in zahteva se prekliče.';
  }

  @override
  String get twoStepRecoveryStartAction => 'Začni ponastavitev';

  @override
  String twoStepRecoveryPending(String from, String until) {
    return 'Ponastavitev lahko dokončaš od $from do $until.';
  }

  @override
  String get twoStepRecoveryCompleteAction => 'Dokončaj in se prijavi';

  @override
  String twoStepRecoveryBanner(String date) {
    return 'Nekdo je zahteval izklop prijave v dveh korakih. Dokončati ga je mogoče od $date.';
  }

  @override
  String get twoStepRecoveryCancelAction => 'Prekliči zahtevo';

  @override
  String get twoStepTurnOffTitle => 'Izklopim prijavo v dveh korakih?';

  @override
  String get twoStepTurnOffBody => 'Vpiši geslo in trenutno kodo.';

  @override
  String get twoStepCodesHeading => 'Kode';

  @override
  String get twoStepRecoveryHowToCancel =>
      'Za preklic se prijavi s kodo ali spremeni geslo.';

  @override
  String get twoStepRecoveryCodesLeaveAction => 'Zapusti';

  @override
  String get twoStepWrongPassword => 'Geslo se ne ujema.';

  @override
  String get twoStepSetupExpired =>
      'Predolgo je trajalo. Vpiši geslo še enkrat.';

  @override
  String get twoStepSetupKeyLabel => 'Ključ';

  @override
  String get twoStepKeyCopied => 'Kopirano';

  @override
  String get twoStepRecoveryCodeLabel => 'Obnovitvena koda';

  @override
  String get twoStepNewCodesBody =>
      'Vpiši trenutno kodo. Nove kode nadomestijo stare.';

  @override
  String get twoStepAddPasswordAction => 'Dodaj geslo';

  @override
  String get reauthSheetBody =>
      'Za to je potrebna prijava iz zadnjih 10 minut.';

  @override
  String get reauthSheetPasswordAction => 'Potrdi z geslom';

  @override
  String get reauthSheetWalletAction => 'Podpiši z denarnico';

  @override
  String get reauthSheetOtherAction => 'Prijavi se drugače';

  @override
  String get reauthSheetWrongAccount =>
      'To je drug račun. Prijavi se s tem, ki ga zdaj uporabljaš.';

  @override
  String get reauthSheetNoPassword =>
      'Ta račun nima gesla. Izberi »Prijavi se drugače«.';

  @override
  String get twoStepResetGone =>
      'Ta ponastavitev ne čaka več. Lahko začneš novo.';

  @override
  String get reauthSheetFailed =>
      'Nismo mogli potrditi, da si to ti. Poskusi znova.';

  @override
  String get authSignInFirstForEmail =>
      'Ta račun že obstaja. Najprej se prijavi, nato v nastavitvah dodaj e-naslov in geslo.';

  @override
  String get twoStepNewCodeAfterSignIn =>
      'Prijava je potrjena. Vnesi novo kodo iz aplikacije. Če je bila koda pravkar uporabljena, počakaj na naslednjo.';

  @override
  String twoStepRecoveryNotReady(String date) {
    return 'To lahko dokončaš od $date.';
  }

  @override
  String get twoStepClipboardNote => 'Odložišče se po 60 sekundah izprazni.';

  @override
  String get twoStepClipboardNoteWhileOpen =>
      'Dokler si v aplikaciji, odložišče po 60 sekundah izpraznimo.';

  @override
  String get twoStepClipboardNoteWeb => 'Po lepljenju izprazni odložišče.';

  @override
  String get twoStepClipboardUnavailable =>
      'Ni kopirano. Ta iPhone tega v odložišču ne more zaščititi. Zapiši si to ali vnesi ročno.';

  @override
  String get twoStepTooMany =>
      'Preveč poskusov. Počakaj malo in poskusi znova.';

  @override
  String get viewHistoryHeading => 'Zgodovina';

  @override
  String get searchRecentHeading => 'Nazadnje ogledano';

  @override
  String get viewHistoryEmptyBody =>
      'Tu se prikažejo umetnine, ki jih odpreš v tej napravi.';

  @override
  String viewHistoryElapsed(String elapsed) {
    return 'Ogled $elapsed';
  }

  @override
  String get viewHistoryYesterday => 'Včeraj';

  @override
  String get mapTaskNameDiscoverLocalArt => 'Odkrij lokalno umetnost';

  @override
  String get mapTaskNameVisitMuseums => 'Obišči muzeje';

  @override
  String get mapTaskNameArExperiences => 'AR doživetja';

  @override
  String get mapTaskNameArtistInteractions => 'Stiki z umetniki';

  @override
  String get mapTaskNameBuildCollection => 'Sestavi zbirko';

  @override
  String get mapTaskNameBecomeArMaster => 'Postani mojster AR';

  @override
  String get mapTaskNameBecomeArtMaster => 'Postani mojster umetnosti';

  @override
  String get mapTaskNameCommunityLeader => 'Vodja skupnosti';

  @override
  String get mapTaskNameArchiveSupporter => 'Podpornik arhiva';

  @override
  String get mapTaskNameWeb3Patron => 'Mecen umetnosti Web3';

  @override
  String get mapCardKindMural => 'Poslikava';

  @override
  String get mapCardKindPublicArt => 'Javno delo';

  @override
  String get mapCardKindStreetArt => 'Ulično delo';

  @override
  String get mapNearbyLooking => 'Gledamo naokoli …';

  @override
  String get mapNearbyLoadFailed => 'Mesta se niso naložila.';

  @override
  String get mapNearbyNothingTitle => 'Na tem delu zemljevida ni ničesar.';

  @override
  String get mapNearbyNothingHint => 'Premakni zemljevid ali spremeni filtre.';

  @override
  String get mapNearbyNothingNearMeTitle => 'V tem radiju ni ničesar.';

  @override
  String get mapNearbyNothingNearMeHint =>
      'Poskusi z večjim radijem ali preklopi na območje zemljevida.';

  @override
  String creatorStepNumber(int step, int total) {
    return '$step od $total';
  }

  @override
  String get creatorInstitutionsReadFailed =>
      'Tvoje ustanove se niso naložile.';

  @override
  String get artworkCreatorAttendanceShortNone => 'Brez';

  @override
  String get artworkCreatorAttendanceShortExisting => 'Obstoječa značka';

  @override
  String get artworkCreatorAttendanceShortNew => 'Nova, z art.kubus';

  @override
  String get artworkCreatorCoverStandIn =>
      'Dokler ne dodaš fotografije, tu stoji risba.';

  @override
  String get artworkCreatorOpenArtwork => 'Odpri delo';

  @override
  String get artworkCreatorOptionalExtensionsPlain =>
      'Umetnino najprej objavi, nato pa po potrebi dodaj AR- ali prostorske plasti in značke prisotnosti.';

  @override
  String get userProfileLoadFailedBody => 'Preveri povezavo in poskusi znova.';

  @override
  String get creatorLeaveTitle => 'Zapreš brez shranjevanja?';

  @override
  String get creatorLeaveBody => 'Vneseno besedilo se bo izgubilo.';

  @override
  String get communityComposerLeaveBody =>
      'Priponke in kraj bodo odstranjeni. Tvoje besedilo ostane.';

  @override
  String get creatorKeepEditing => 'Nadaljuj z urejanjem';

  @override
  String get creatorLeave => 'Zapusti';

  @override
  String get creatorStillSaving => 'Še objavljam. Počakaj trenutek.';

  @override
  String get eventCreatorWord => 'Dogodek';

  @override
  String get eventCreatorStepBasicsHint =>
      'Ustanova, naslov, opis, vrsta, kategorija';

  @override
  String get eventCreatorStepScheduleHint => 'Začetek, konec, kraj';

  @override
  String get eventCreatorStepDetailsHint =>
      'Število mest, cena, povezava za prijavo, razstave, značka prisotnosti';

  @override
  String get eventCreatorStepReviewHint => 'Še enkrat vse, nato shrani';

  @override
  String get eventCreatorNextSchedule => 'Naprej: datum in ura';

  @override
  String get eventCreatorNextDetails => 'Naprej: podrobnosti';

  @override
  String get eventCreatorNextReview => 'Naprej: pregled';

  @override
  String get eventCreatorStarts => 'Začetek';

  @override
  String get eventCreatorEnds => 'Konec';

  @override
  String get eventCreatorWhere => 'Kje';

  @override
  String get eventCreatorCapacityHelp => 'Po želji. Koliko ljudi lahko pride.';

  @override
  String get eventCreatorCapacityInvalid => 'Vpiši celo število, večje od nič.';

  @override
  String get eventCreatorPriceHelp => 'Če cene še ne veš, pusti prazno.';

  @override
  String get eventCreatorPriceInvalid =>
      'Vpiši znesek, na primer 12 ali 12,50.';

  @override
  String get eventCreatorCurrency => 'Valuta';

  @override
  String get eventCreatorFreeEntry => 'Prost vstop';

  @override
  String get eventCreatorLinkLabel => 'Povezava za prijavo';

  @override
  String get eventCreatorLinkHelp =>
      'Po želji. Tam se ljudje prijavijo. Začne se s https://.';

  @override
  String get eventCreatorLinkInvalid =>
      'Uporabi javno povezavo, ki se začne s https://.';

  @override
  String get eventCreatorSoFar => 'Doslej';

  @override
  String get artworkCreatorStepBasics => 'Osnove';

  @override
  String get artworkCreatorStepBasicsHint =>
      'Naslovnica, fotografije, naslov, opis, vrsta';

  @override
  String get artworkCreatorStepPlace => 'Kraj';

  @override
  String get artworkCreatorStepPlaceHint => 'Kje stoji na zemljevidu';

  @override
  String get artworkCreatorStepPublishHint =>
      'Ključne besede, dodatki, pregled';

  @override
  String get artworkCreatorNextPlace => 'Naprej: kraj';

  @override
  String get artworkCreatorNextPublish => 'Naprej: objava';

  @override
  String get artworkCreatorDiscard => 'Zavrzi';

  @override
  String get artworkCreatorCover => 'Naslovnica';

  @override
  String get artworkCreatorChangeCover => 'Zamenjaj naslovnico';

  @override
  String get artworkCreatorMorePhotos => 'Več fotografij';

  @override
  String get artworkCreatorMoveUp => 'Premakni gor';

  @override
  String get artworkCreatorMoveDown => 'Premakni dol';

  @override
  String get artworkCreatorCoverTooSmall =>
      'Naslovnica je premajhna. Krajša stranica naj meri vsaj 512 px.';

  @override
  String get artworkCreatorCoverRatio =>
      'Tega razmerja stranic ne podpiramo. Izberi ležečo sliko (npr. 16:9 ali 4:3).';

  @override
  String get artworkCreatorTitleHint => 'npr. Poslikava ob nabrežju';

  @override
  String get artworkCreatorTitleRequired => 'Dodaj naslov.';

  @override
  String get artworkCreatorAboutLabel => 'Opis';

  @override
  String get artworkCreatorAboutHint =>
      'Kaj naj ljudje opazijo, začutijo ali izvejo?';

  @override
  String get artworkCreatorAboutRequired => 'Dodaj opis.';

  @override
  String get artworkCreatorKindLabel => 'Vrsta';

  @override
  String get artworkCreatorKindDigital => 'Digitalna umetnost';

  @override
  String get artworkCreatorKindStreet => 'Ulična umetnost';

  @override
  String get artworkCreatorKindSculpture => 'Kip';

  @override
  String get artworkCreatorKindPhotography => 'Fotografija';

  @override
  String get artworkCreatorKindGeneral => 'Splošno';

  @override
  String get artworkCreatorKeepDraft => 'Shrani kot osnutek';

  @override
  String get artworkCreatorKeepDraftHelp =>
      'Dokler ne objaviš, ga vidiš samo ti.';

  @override
  String get artworkCreatorDraftOnlyDao => 'Do potrditve DAO ostane osnutek.';

  @override
  String get artworkCreatorInvite => 'Povabi sodelavce';

  @override
  String get artworkCreatorInviteHelp => 'Lahko urejajo s tabo.';

  @override
  String artworkCreatorInvitesPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count čakajočih vabil',
      few: '$count čakajoča vabila',
      two: '$count čakajoči vabili',
      one: '$count čakajoče vabilo',
      zero: 'Ni čakajočih',
    );
    return '$_temp0';
  }

  @override
  String get artworkCreatorAfterPublishing =>
      'Po objavi: oznaka za AR in prostorski arhiv.';

  @override
  String get artworkCreatorAfterPublishingWeb3 =>
      'Po objavi: oznaka za AR, prostorski arhiv in digitalna izdaja (devnet).';

  @override
  String get artworkCreatorAfterTitle => 'Po objavi';

  @override
  String get artworkCreatorAfterLead =>
      'Najprej objavi delo, nato dodaj, kar ga dopolnjuje.';

  @override
  String get artworkCreatorAfterAr => 'Oznaka za AR';

  @override
  String get artworkCreatorAfterArHelp => 'Ustvari ali naloži jo';

  @override
  String get artworkCreatorAfterSpatial => 'Prostorski arhiv';

  @override
  String get artworkCreatorAfterSpatialHelp => 'Plasti, narejene na kraju';

  @override
  String get artworkCreatorAfterEdition => 'Digitalna izdaja';

  @override
  String get artworkCreatorAfterEditionHelp =>
      'Samo na devnetu · potrebuje denarnico';

  @override
  String get artworkCreatorAddLocation => 'Dodaj kraj zdaj';

  @override
  String get artworkCreatorAddLocationHelp =>
      'Kraj lahko dodaš tudi pozneje in delo pripneš na zemljevid.';

  @override
  String get artworkCreatorMapHint => 'Dotakni se zemljevida in postavi točko.';

  @override
  String get artworkCreatorPlaceName => 'Ime kraja';

  @override
  String get artworkCreatorPlaceNameHint => 'npr. nabrežje v središču';

  @override
  String get artworkCreatorLatitude => 'Zemljepisna širina';

  @override
  String get artworkCreatorLongitude => 'Zemljepisna dolžina';

  @override
  String get artworkCreatorReview => 'Pregled';

  @override
  String get artworkCreatorUntitled => 'Brez naslova';

  @override
  String get artworkCreatorNotSet => 'Ni določeno';

  @override
  String get artworkCreatorPhotos => 'Fotografije';

  @override
  String artworkCreatorPhotoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fotografij',
      few: '$count fotografije',
      two: '$count fotografiji',
      one: '$count fotografija',
      zero: 'Brez',
    );
    return '$_temp0';
  }

  @override
  String get artworkCreatorOn => 'Vključeno';

  @override
  String get artworkCreatorOff => 'Izključeno';

  @override
  String get artworkCreatorTags => 'Ključne besede';

  @override
  String get artworkCreatorTagsHint =>
      'ločene z vejico (npr. skupnost, poslikava, reka)';

  @override
  String artworkCreatorPublishing(int percent) {
    return 'Objavljam… $percent %';
  }

  @override
  String get artworkCreatorSaveDraft => 'Shrani osnutek';

  @override
  String get artworkCreatorSignInToPublish =>
      'Za objavo se prijavi. Kar je vneseno, ostane tukaj.';

  @override
  String get artworkCreatorLive => 'Tvoje delo je objavljeno.';

  @override
  String get artworkCreatorSavedDraft =>
      'Shranjeno kot osnutek. Vidiš ga samo ti.';

  @override
  String get artworkCreatorArtworkId => 'ID dela';

  @override
  String get artworkCreatorClaimLink => 'Povezava za prevzem';

  @override
  String get walkAroundAction => 'Sprehodi se okoli';

  @override
  String walkProgress(String loaded, String total) {
    return '$loaded od $total MB';
  }

  @override
  String walkProgressUnknown(String loaded) {
    return '$loaded MB';
  }

  @override
  String get walkStartAgain => 'Začni znova';

  @override
  String get walkDragHint => 'Povleci in se sprehodi';

  @override
  String walkFinestWithSize(String size) {
    return 'Naloži najboljšo različico, $size';
  }

  @override
  String get walkFinest => 'Naloži najboljšo različico';

  @override
  String get walkFinestQuestionTitle => 'Naložim najboljšo različico?';

  @override
  String walkFinestQuestionBody(String size) {
    return 'Velika je približno $size. Najbolje prek Wi-Fi.';
  }

  @override
  String get walkFinestQuestionLoad => 'Naloži';

  @override
  String walkScannedOn(String date) {
    return 'Posneto $date';
  }

  @override
  String get walkFailed => '3D pogleda ni bilo mogoče odpreti.';

  @override
  String get walkFinestFailed => 'Najboljše različice ni bilo mogoče naložiti.';

  @override
  String walkStageLabel(String title) {
    return '3D pogled: $title';
  }

  @override
  String get walkPlaceLeft => 'Levo od dela';

  @override
  String get walkPlaceFront => 'Pred delom';

  @override
  String get walkPlaceRight => 'Desno od dela';

  @override
  String get scanAnswerLine => '3D pogled tega dela čaka na tvoj da';

  @override
  String get scanAnswerWord => 'Tvoj da';

  @override
  String get scanAnswerIntroOwn =>
      'To je 3D pogled, ki smo ga naredili iz tvojih fotografij. Sprehodi se okoli. Če je prav, reci da.';

  @override
  String get scanAnswerIntroOther =>
      'To je 3D pogled tega dela, ki smo ga naredili. Sprehodi se okoli. Če je prav, reci da.';

  @override
  String get scanAnswerScannedOn => 'Posneto';

  @override
  String get scanAnswerBy => 'Avtor posnetkov';

  @override
  String scanAnswerFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Datoteke',
      two: 'Datoteki',
      one: 'Datoteka',
    );
    return '$_temp0';
  }

  @override
  String get scanAnswerMeansTitle => 'Kaj pomeni tvoj da';

  @override
  String get scanAnswerMeansSee =>
      'Ljudje ga lahko vidijo in se sprehodijo okoli njega na kubusu in njegovih spletnih straneh.';

  @override
  String get scanAnswerMeansDownload => 'Ljudje lahko prenesejo datoteko.';

  @override
  String get scanAnswerMeansCopies =>
      'Kopije so v javnem datotečnem omrežju in jih od tam ni mogoče odpoklicati.';

  @override
  String get scanAnswerMeansCheck =>
      'Preden ga kdo vidi, ga pri kubusu še enkrat pregleda človek.';

  @override
  String get scanAnswerTerms => 'Pogoji';

  @override
  String scanAnswerFinest(String size) {
    return 'Odpri še najboljšo različico, $size';
  }

  @override
  String get scanAnswerComputer => 'Najboljšo različico odpri na računalniku.';

  @override
  String get scanAnswerTick => 'Fotografije so moj posnetek.';

  @override
  String get scanAnswerYes => 'Da, pokaži';

  @override
  String get scanAnswerNotYet => 'Še ne';

  @override
  String get scanAnswerNoteLabel => 'Kaj naj spremenimo?';

  @override
  String get scanAnswerNeedView => 'Najprej odpri 3D pogled.';

  @override
  String get scanAnswerNeedFinest => 'Najprej odpri najboljšo različico.';

  @override
  String get scanAnswerNeedTick => 'Najprej potrdi vrstico o fotografijah.';

  @override
  String get scanAnswerThanksYes =>
      'Hvala. Zdaj ga pregledamo, potem bo objavljen.';

  @override
  String get scanAnswerThanksNo => 'Hvala. Spremenimo ga in te znova vprašamo.';

  @override
  String get scanAnswerLive => 'Objavljeno je.';

  @override
  String get scanAnswerSeeWork => 'Poglej delo';

  @override
  String get scanAnswerChanged =>
      'Od takrat se je spremenil. Poglej še enkrat.';

  @override
  String get scanAnswerUnavailable => 'Ta stran ni na voljo.';

  @override
  String get scanAnswerCannot => 'Trenutno ga ni mogoče objaviti.';

  @override
  String get scanAnswerNotSent => 'Ni bilo mogoče poslati. Poskusi znova.';

  @override
  String get scanAnswerTooMany => 'Preveč poskusov. Počakaj trenutek.';

  @override
  String get scanAnswerLost => 'Povezava se je prekinila.';

  @override
  String get scanAnswerSignIn => 'Prijavi se, da vidiš 3D pogled svojega dela.';

  @override
  String get pushOfferAcceptedTitle => 'Tvoja ponudba je sprejeta';

  @override
  String pushOfferAcceptedBody(String title) {
    return 'Tvoja ponudba za »$title« je sprejeta';
  }

  @override
  String get pushSaleTitle => 'Prodano';

  @override
  String pushSaleBody(String title, String amount) {
    return 'Prodano: »$title«, $amount SOL';
  }

  @override
  String get downloadViewInArWord => 'Poglej v AR';

  @override
  String get downloadViewInArHeading => 'Poglej tam, kjer stojiš.';

  @override
  String get downloadViewInArSentence =>
      'Za AR potrebuješ kamero telefona. Prenesi aplikacijo ali brskaj naprej tukaj.';

  @override
  String get downloadTestBuildButton => 'Prenesi preizkusno različico';

  @override
  String get downloadTestBuildNote =>
      'Za Android. Odpre stran z različicami na GitHubu.';

  @override
  String get pushChannelArNearbyName => 'Umetnost v bližini';

  @override
  String get pushChannelArNearbyDescription =>
      'Dela v bližini, ki jih vidiš v AR.';

  @override
  String get pushChannelCommunityName => 'Skupnost';

  @override
  String get pushChannelCommunityDescription => 'Objave, komentarji in všečki.';

  @override
  String get pushChannelFindsName => 'Najdbe';

  @override
  String get pushChannelFindsDescription => 'Tvoje najdbe.';

  @override
  String get pushChannelFollowersName => 'Sledilci';

  @override
  String get pushChannelFollowersDescription => 'Novi ljudje, ki ti sledijo.';

  @override
  String get pushChannelInvitesName => 'Povabila';

  @override
  String get pushChannelInvitesDescription => 'Vabila k sodelovanju.';

  @override
  String get pushChannelTradingName => 'Ponudbe in prodaje';

  @override
  String get pushChannelTradingDescription =>
      'Ponudbe za tvoja dela in opravljene prodaje.';

  @override
  String get pushChannelAchievementsName => 'Tvoje značke';

  @override
  String get pushChannelAchievementsDescription => 'Značke, ki jih odkleneš.';

  @override
  String get pushChannelReactionsName => 'Všečki in komentarji';

  @override
  String get pushChannelReactionsDescription =>
      'Všečki, komentarji in delitve tvojih objav.';

  @override
  String get pushChannelCollectionsName => 'Tvoje zbirke';

  @override
  String get pushChannelCollectionsDescription =>
      'Novice o zbirkah in tvojih delih v njih.';

  @override
  String get pushChannelSystemName => 'Obvestila aplikacije';

  @override
  String get pushChannelSystemDescription =>
      'Pomembna obvestila o tvojem računu in aplikaciji.';

  @override
  String get pushChannelAuctionsName => 'Novice z dražb';

  @override
  String get pushChannelAuctionsDescription => 'Ponudbe in izidi dražb.';

  @override
  String get pushChannelSharedWorkName => 'Skupno delo';

  @override
  String get pushChannelSharedWorkDescription =>
      'Spremembe pri projektih, pri katerih sodeluješ.';

  @override
  String get pushChannelArEventsName => 'Dogodki v AR';

  @override
  String get pushChannelArEventsDescription =>
      'Dogodki, ki se jim lahko pridružiš v AR.';

  @override
  String get pushChannelChallengesName => 'Novi izzivi';

  @override
  String get pushChannelChallengesDescription => 'Izzivi in njihovi izidi.';

  @override
  String get pushChannelStakingName => 'Novice o stakingu';

  @override
  String get pushChannelStakingDescription =>
      'Spremembe pri tvojih zastavljenih žetonih.';

  @override
  String get helpTitle => 'Pomoč';

  @override
  String get helpWriteTitle => 'Piši';

  @override
  String get helpFixTitle => 'Popravi';

  @override
  String get helpRepliesTitle => 'Odgovori';

  @override
  String get helpAddDetails => 'Dodaj podrobnosti';

  @override
  String get reportsTitle => 'Prijave';

  @override
  String get reportsNothing =>
      'Nobena odločitev se te ne tiče in nobene tvoje prijave še ni.';

  @override
  String get reportsSent => 'Poslano';

  @override
  String get reportsDiscardTitle => 'Zapustiš brez pošiljanja?';

  @override
  String get reportsDiscardBody => 'Vneseno besedilo se bo izgubilo.';

  @override
  String get reportsDiscardLeave => 'Zapusti';

  @override
  String reportsCharactersLeft(int count) {
    return 'Preostali znaki: $count';
  }

  @override
  String get accountClosureCheckReceipt => 'Preveri to potrdilo';

  @override
  String get closureTitle => 'Zaprtje';

  @override
  String get badgesTitle => 'Značke';

  @override
  String badgesOfTotal(int total) {
    return 'od $total';
  }

  @override
  String badgesOnTheWay(String done, String needed) {
    return '$done od $needed';
  }

  @override
  String badgesEarnedOn(String date) {
    return 'Pridobljena $date';
  }

  @override
  String get badgesLoadFailed => 'To se ni naložilo.';

  @override
  String get badgesSignedOutTitle => 'Značka za to, kar vidiš in narediš.';

  @override
  String get badgesSignedOutBody => 'Prijavi se in poglej svoje.';

  @override
  String promotionBuilderStepSpoken(int step, int total) {
    return 'Korak $step od $total';
  }

  @override
  String get pushAchievementFirstArtworkTitle => 'Prva umetnina';

  @override
  String get achievementDescriptionFirstDiscovery => 'Odkrij prvo umetnino';

  @override
  String achievementDescriptionArtExplorer(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Odkrij $count umetnin',
      few: 'Odkrij $count umetnine',
      two: 'Odkrij $count umetnini',
      one: 'Odkrij $count umetnino',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionArtMaster(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Odkrij $count umetnin',
      few: 'Odkrij $count umetnine',
      two: 'Odkrij $count umetnini',
      one: 'Odkrij $count umetnino',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionArtLegend(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Odkrij $count umetnin',
      few: 'Odkrij $count umetnine',
      two: 'Odkrij $count umetnini',
      one: 'Odkrij $count umetnino',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstArView => 'Oglej si prvo umetnino v AR';

  @override
  String achievementDescriptionArEnthusiast(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Oglej si $count umetnin v AR',
      few: 'Oglej si $count umetnine v AR',
      two: 'Oglej si $count umetnini v AR',
      one: 'Oglej si $count umetnino v AR',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionArPro(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Oglej si $count umetnin v AR',
      few: 'Oglej si $count umetnine v AR',
      two: 'Oglej si $count umetnini v AR',
      one: 'Oglej si $count umetnino v AR',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstNftMint =>
      'Ustvari prvo digitalno izdajo';

  @override
  String achievementDescriptionNftCollector(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Imej $count digitalnih izdaj',
      few: 'Imej $count digitalne izdaje',
      two: 'Imej $count digitalni izdaji',
      one: 'Imej $count digitalno izdajo',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionNftTrader(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Opravi $count dejanj z digitalnimi izdajami',
      few: 'Opravi $count dejanja z digitalnimi izdajami',
      two: 'Opravi $count dejanji z digitalnimi izdajami',
      one: 'Opravi $count dejanje z digitalnimi izdajami',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstPost =>
      'Napiši prvo objavo v skupnosti';

  @override
  String achievementDescriptionInfluencer(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zberi $count všečkov na svojih objavah',
      few: 'Zberi $count všečke na svojih objavah',
      two: 'Zberi $count všečka na svojih objavah',
      one: 'Zberi $count všeček na svojih objavah',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionCommunityBuilder(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zberi $count sledilcev',
      few: 'Zberi $count sledilce',
      two: 'Zberi $count sledilca',
      one: 'Zberi $count sledilca',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstLike => 'Všečkaj prvo objavo';

  @override
  String achievementDescriptionPopularCreator(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zberi $count všečkov na eni objavi',
      few: 'Zberi $count všečke na eni objavi',
      two: 'Zberi $count všečka na eni objavi',
      one: 'Zberi $count všeček na eni objavi',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstComment => 'Napiši prvi komentar';

  @override
  String achievementDescriptionCommentator(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Napiši $count komentarjev',
      few: 'Napiši $count komentarje',
      two: 'Napiši $count komentarja',
      one: 'Napiši $count komentar',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstTrade =>
      'Opravi prvo menjavo digitalne izdaje';

  @override
  String achievementDescriptionSmartTrader(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ustvari dobiček pri $count menjavah',
      few: 'Ustvari dobiček pri $count menjavah',
      two: 'Ustvari dobiček pri $count menjavah',
      one: 'Ustvari dobiček pri $count menjavi',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionMarketMaster(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Opravi $count menjav',
      few: 'Opravi $count menjave',
      two: 'Opravi $count menjavi',
      one: 'Opravi $count menjavo',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionEarlyAdopter =>
      'Pridruži se v času beta različice';

  @override
  String get achievementDescriptionBetaTester =>
      'Pomagaj preizkusiti aplikacijo';

  @override
  String achievementDescriptionArtSupporter(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Podpri $count umetnikov',
      few: 'Podpri $count umetnike',
      two: 'Podpri $count umetnika',
      one: 'Podpri $count umetnika',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionEventAttendee => 'Obišči poseben dogodek';

  @override
  String get achievementDescriptionGalleryVisitor =>
      'Obišči partnersko galerijo';

  @override
  String get achievementDescriptionWorkshopParticipant =>
      'Sodeluj na delavnici AR';

  @override
  String get achievementDescriptionStreetArtSpotter =>
      'Dodaj prvo ulično umetnino na zemljevid';

  @override
  String achievementDescriptionStreetArtScout(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Dodaj $count uličnih umetnin na zemljevid',
      few: 'Dodaj $count ulične umetnine na zemljevid',
      two: 'Dodaj $count ulični umetnini na zemljevid',
      one: 'Dodaj $count ulično umetnino na zemljevid',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionStreetArtCurator(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Dodaj $count uličnih umetnin na zemljevid',
      few: 'Dodaj $count ulične umetnine na zemljevid',
      two: 'Dodaj $count ulični umetnini na zemljevid',
      one: 'Dodaj $count ulično umetnino na zemljevid',
    );
    return '$_temp0';
  }

  @override
  String achievementDescriptionStreetArtPatron(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Dodaj $count uličnih umetnin na zemljevid',
      few: 'Dodaj $count ulične umetnine na zemljevid',
      two: 'Dodaj $count ulični umetnini na zemljevid',
      one: 'Dodaj $count ulično umetnino na zemljevid',
    );
    return '$_temp0';
  }

  @override
  String get achievementDescriptionFirstArtwork => 'Ustvari prvo umetnino';

  @override
  String get pushAchievementGoodEyeTitle => 'Dobro oko';

  @override
  String get pushAchievementArtMuseumTitle => 'Tvoj muzej';

  @override
  String get badgesEarned => 'Pridobljena';

  @override
  String badgesNotEarned(String progress) {
    return 'Še ni pridobljena, $progress';
  }

  @override
  String get badgesStartHere => 'Začni tukaj';

  @override
  String badgesNewest(String name) {
    return 'Najnovejša: $name';
  }

  @override
  String badgesNextIn(String series) {
    return 'Naslednja v nizu $series';
  }

  @override
  String badgesStandsOnSteps(String steps) {
    String _temp0 = intl.Intl.selectLogic(
      steps,
      {
        'one': 'stoji na eni stopnici od petih',
        'two': 'stoji na dveh stopnicah od petih',
        'three': 'stoji na treh stopnicah od petih',
        'four': 'stoji na štirih stopnicah od petih',
        'other': 'stoji na petih stopnicah od petih',
      },
    );
    return '$_temp0';
  }

  @override
  String get badgeRarityCommon => 'Pogosta';

  @override
  String get badgeRarityUncommon => 'Manj pogosta';

  @override
  String get badgeRarityRare => 'Redka';

  @override
  String get badgeRarityExceptional => 'Izjemna';

  @override
  String get badgeRarityLegendary => 'Legendarna';

  @override
  String get badgeSeriesFound => 'Najdeno';

  @override
  String get badgeSeriesMapped => 'Dodano na zemljevid';

  @override
  String get badgeSeriesSeenInAr => 'Videno v AR';

  @override
  String get badgeSeriesTogether => 'Skupaj';

  @override
  String get badgeSeriesAttended => 'Obiskano';

  @override
  String get badgeSeriesMade => 'Tvoja dela';

  @override
  String badgeEarnedFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Najdenih imaš $count umetnin.',
      few: 'Najdene imaš $count umetnine.',
      two: 'Najdeni imaš $count umetnini.',
      one: 'Najdeno imaš $count umetnino.',
    );
    return '$_temp0';
  }

  @override
  String badgeEarnedMapped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Dodanih imaš $count uličnih umetnin.',
      few: 'Dodane imaš $count ulične umetnine.',
      two: 'Dodani imaš $count ulični umetnini.',
      one: 'Dodano imaš $count ulično umetnino.',
    );
    return '$_temp0';
  }

  @override
  String badgeEarnedSeenInAr(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'V AR imaš ogledanih $count umetnin.',
      few: 'V AR imaš ogledane $count umetnine.',
      two: 'V AR imaš ogledani $count umetnini.',
      one: 'V AR imaš ogledano $count umetnino.',
    );
    return '$_temp0';
  }

  @override
  String get badgeEarnedFirstLike => 'Prvi všeček je za tabo.';

  @override
  String get badgeEarnedFirstComment => 'Prvi komentar je za tabo.';

  @override
  String get badgeEarnedFirstPost => 'Prva objava je za tabo.';

  @override
  String badgeEarnedComments(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Za tabo je $count komentarjev.',
      few: 'Za tabo so $count komentarji.',
      two: 'Za tabo sta $count komentarja.',
      one: 'Za tabo je $count komentar.',
    );
    return '$_temp0';
  }

  @override
  String badgeEarnedPostLikes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ena od tvojih objav je zbrala $count všečkov.',
      few: 'Ena od tvojih objav je zbrala $count všečke.',
      two: 'Ena od tvojih objav je zbrala $count všečka.',
      one: 'Ena od tvojih objav je zbrala $count všeček.',
    );
    return '$_temp0';
  }

  @override
  String badgeEarnedLikes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tvoje objave so zbrale $count všečkov.',
      few: 'Tvoje objave so zbrale $count všečke.',
      two: 'Tvoje objave so zbrale $count všečka.',
      one: 'Tvoje objave so zbrale $count všeček.',
    );
    return '$_temp0';
  }

  @override
  String badgeEarnedFollowers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nabralo se je $count sledilcev.',
      few: 'Nabrali so se $count sledilci.',
      two: 'Nabrala sta se $count sledilca.',
      one: 'Nabral se je $count sledilec.',
    );
    return '$_temp0';
  }

  @override
  String get badgeEarnedEvent => 'Obisk dogodka je za tabo.';

  @override
  String get badgeEarnedGallery => 'Obisk galerije je za tabo.';

  @override
  String get badgeEarnedWorkshop => 'Delavnica je za tabo.';

  @override
  String badgeUnlockedToast(String title, String extra) {
    return 'Nova značka\n$title$extra';
  }

  @override
  String get foundTitle => 'Najdeno';

  @override
  String foundCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'najdenih del',
      few: 'najdena dela',
      two: 'najdeni deli',
      one: 'najdeno delo',
    );
    return '$_temp0';
  }

  @override
  String foundRecorded(String date) {
    return 'Obisk zabeležen, $date';
  }

  @override
  String get foundNewBadge => 'Nova značka';

  @override
  String foundStep(String step) {
    String _temp0 = intl.Intl.selectLogic(
      step,
      {
        's1': 'Tvoja prva najdba',
        's5': 'Tvoja peta najdba',
        's10': 'Tvoja deseta najdba',
        's50': 'Tvoja petdeseta najdba',
        's100': 'Tvoja stota najdba',
        's1000': 'Tvoja tisoča najdba',
        'other': '',
      },
    );
    return '$_temp0';
  }

  @override
  String get foundBackToWork => 'Nazaj k umetnini';

  @override
  String get foundBackToMap => 'Nazaj na zemljevid';

  @override
  String get hubTitle => 'Središče';

  @override
  String get hubApprovedInstitution => 'Potrjena ustanova';

  @override
  String get hubCubeEvents => 'Dogodki';

  @override
  String get hubCubeReach => 'Doseg';

  @override
  String get reachWhose => 'Dogodki in razstave, ki jih gosti tvoj račun';

  @override
  String get reachInAll => 'Skupaj';

  @override
  String get reachViewsProgramme => 'ogledi dogodkov in razstav';

  @override
  String get reachViewsAll => 'ogledi tvojih javnih vsebin';

  @override
  String get reachOverTime => 'Skozi čas';

  @override
  String get reachThisPeriod => 'To obdobje';

  @override
  String get reachBefore => 'Prej';

  @override
  String get reachChange => 'Sprememba';

  @override
  String get reachAverage => 'Povprečje';

  @override
  String get reachBusiest => 'Največ';

  @override
  String get reachActive => 'Obdobja z ogledi';

  @override
  String get reachWhere => 'Kje so ogledi';

  @override
  String get reachShareNumbers => 'Deli številke';

  @override
  String get reachExportCsv => 'Izvozi CSV';

  @override
  String get reachNothing => 'Nič še ni prešteto.';

  @override
  String get reachNeedsAccount => 'Številke za ta račun še niso na voljo.';

  @override
  String get reachNoSeries => 'Časovni podatki še niso na voljo.';

  @override
  String reachActiveCount(int active, int total) {
    return '$active od $total';
  }

  @override
  String get reachExhibitionWorks => 'dela na razstavah';

  @override
  String get reachNotAvailable => 'Ni na voljo';

  @override
  String reachDateRange(Object start, Object end) {
    return 'Od $start do $end';
  }

  @override
  String reachColumnSemantics(Object period, int count) {
    return '$period: $count';
  }

  @override
  String get reachPeriod24h => '24 ur';

  @override
  String get reachPeriod7d => '7 dni';

  @override
  String get reachPeriod30d => '30 dni';

  @override
  String get reachPeriod90d => '90 dni';

  @override
  String get reachPeriod1y => '1 leto';

  @override
  String get reachEventsLabel => 'Dogodki';

  @override
  String get reachExhibitionsLabel => 'Razstave';

  @override
  String get reachWorksLabel => 'Dela';

  @override
  String get reachPostsLabel => 'Objave';

  @override
  String get hubCubeNew => 'Novo';

  @override
  String get hubNewEvent => 'Nov dogodek';

  @override
  String get hubNewExhibition => 'Nova razstava';

  @override
  String get hubMarkers => 'Oznake na zemljevidu';

  @override
  String hubPromote(String name) {
    return 'Promoviraj: $name';
  }

  @override
  String hubNewCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count novih',
      few: '$count nova',
      two: '$count novi',
      one: '$count novo',
    );
    return '$_temp0';
  }

  @override
  String hubExhibitionWorks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Razstava · $count del',
      few: 'Razstava · $count dela',
      two: 'Razstava · $count deli',
      one: 'Razstava · $count delo',
    );
    return '$_temp0';
  }

  @override
  String hubUntil(String date) {
    return 'do $date';
  }

  @override
  String get hubLoadFailed => 'To se ni naložilo.';

  @override
  String get hubOpenTitle => 'Vodiš prostor za umetnost?';

  @override
  String get hubOpenText =>
      'Prevzemi njegovo stran ali zaprosi za novo. Potem dodajaj razstave in dogodke ter spremljaj, kolikokrat si jih kdo ogleda.';

  @override
  String get hubFindPlace => 'Poišči svoj prostor';

  @override
  String get hubAskPage => 'Zaprosi za novo stran';

  @override
  String get hubEditorChecks =>
      'Vsako zahtevo pregleda urednik. Denarnice ne potrebuješ.';

  @override
  String get hubWaiting => 'Čaka na pregled';

  @override
  String get hubWithdraw => 'Umakni zahtevo';

  @override
  String get hubRequestsWaiting => 'Tvoje zahteve čakajo na pregled.';

  @override
  String get introHelloTitle => 'Zdravo';

  @override
  String get introNewAccountTitle => 'Nov račun';

  @override
  String get introAlmostTitle => 'Skoraj';

  @override
  String get introHelloHeadline =>
      'Umetnost je povsod. Najdi jo, shrani jo, dodaj, kar vidiš.';

  @override
  String get introHelloBenefitMap =>
      'Javna umetnost, prostori in dogodki okrog tebe, na enem zemljevidu.';

  @override
  String get introHelloBenefitWorks =>
      'Dela, ki živijo v AR, tam, kamor so postavljena.';

  @override
  String get introHelloBenefitFeed =>
      'Umetniki in prostori, ki jim slediš, na enem mestu.';

  @override
  String get introHelloMakeAccount => 'Ustvari račun';

  @override
  String get introHelloExistingAccount => 'Račun že imam';

  @override
  String get introHelloLookAround => 'Najprej se razglej';

  @override
  String get introHelloCloseAccount => 'Zapiraš račun? Poglej, kako daleč je';

  @override
  String introHelloActionSaved(Object work) {
    return 'Shranjeno: $work.';
  }

  @override
  String introHelloActionLiked(Object work) {
    return 'Všeč ti je: $work.';
  }

  @override
  String introHelloActionFollowed(Object work) {
    return 'Slediš: $work.';
  }

  @override
  String get introHelloActionCommented => 'Zdaj lahko pošlješ svoj komentar.';

  @override
  String get introHelloActionContributed =>
      'Zdaj lahko dokončaš svoj prispevek.';

  @override
  String introHelloActionSupported(Object work) {
    return 'Podpiraš: $work.';
  }

  @override
  String get introHelloActionContact => 'Zdaj lahko pošlješ svoje sporočilo.';

  @override
  String get introHelloActionBug => 'Zdaj lahko pošlješ svojo prijavo.';

  @override
  String get introHelloActionReply => 'Zdaj lahko pošlješ svoj odgovor.';

  @override
  String get introHelloActionClaimInstitution =>
      'Obrazec za prevzem profila institucije je pripravljen.';

  @override
  String get introHelloActionClaimMarker =>
      'Obrazec za zahtevek glede označevalca je pripravljen.';

  @override
  String get introHelloActionAddMarker =>
      'Obrazec za nov označevalec je pripravljen.';

  @override
  String get introHelloWaitHeadline => 'Samo še potrdi svoj e‑naslov.';

  @override
  String get introActionWaitComment =>
      'Ko potrdiš e‑pošto, lahko pošlješ svoj komentar.';

  @override
  String get introActionWaitContribute =>
      'Ko potrdiš e‑pošto, lahko dokončaš svoj prispevek.';

  @override
  String get introActionWaitSupportContact =>
      'Ko potrdiš e‑pošto, lahko pošlješ svoje sporočilo.';

  @override
  String get introActionWaitSupportBug =>
      'Ko potrdiš e‑pošto, lahko pošlješ svojo prijavo.';

  @override
  String get introActionWaitSupportReply =>
      'Ko potrdiš e‑pošto, lahko pošlješ svoj odgovor.';

  @override
  String get introActionWaitClaimInstitution =>
      'Ko potrdiš e‑pošto, se odpre obrazec za prevzem.';

  @override
  String get introActionWaitClaimMarker =>
      'Ko potrdiš e‑pošto, se odpre obrazec za prevzem.';

  @override
  String get introActionWaitAddMarker =>
      'Ko potrdiš e‑pošto, se odpre obrazec za novo oznako.';

  @override
  String introHelloWaitSaved(Object work) {
    return 'Potem shranimo: $work.';
  }

  @override
  String get introHelloSavedDetail => 'Čaka te pod Shranjeno.';

  @override
  String get introContinue => 'Naprej';

  @override
  String get introYouTitle => 'Ti';

  @override
  String get introYouGroup => 'Izberi, kako sodeluješ';

  @override
  String get introYouLook => 'Gledam';

  @override
  String get introYouLookSubtitle => 'Ljubitelj umetnosti';

  @override
  String get introYouLookDescription =>
      'Najdi umetnost v bližini, shrani jo in sledi ljudem, ki jo ustvarjajo.';

  @override
  String get introYouMake => 'Ustvarjam';

  @override
  String get introYouMakeSubtitle => 'Umetnik ali kolektiv';

  @override
  String get introYouMakeDescription =>
      'Postavi svoja dela na zemljevid, s svojim imenom ob njih.';

  @override
  String get introYouShow => 'Razstavljam';

  @override
  String get introYouShowSubtitle => 'Muzej, galerija, prostor';

  @override
  String get introYouShowDescription =>
      'Tvoj program na zemljevidu, tvoja ekipa na enem mestu.';

  @override
  String get introYouSettings => 'To lahko spremeniš v nastavitvah.';

  @override
  String get introYouRequired => 'Izberi možnost za nadaljevanje.';

  @override
  String introStepAnnouncement(Object step, Object count) {
    return 'Korak $step od $count';
  }

  @override
  String get introProfileTitle => 'Profil';

  @override
  String get introProfilePhoto => 'Fotografija profila';

  @override
  String get introProfileAddPhoto => 'Dodaj fotografijo';

  @override
  String get introProfileName => 'Ime';

  @override
  String get introProfileUsername => 'Uporabniško ime';

  @override
  String get introProfileAbout => 'O tebi';

  @override
  String get introProfileAboutHint => 'Dva stavka sta čisto dovolj.';

  @override
  String get introProfilePractice => 'S čim ustvarjaš?';

  @override
  String get introProfileYears => 'Leta delovanja';

  @override
  String get introProfileWebsite => 'Spletna stran';

  @override
  String get introProfileSave => 'Shrani in nadaljuj';

  @override
  String get introProfileLater => 'Pozneje';

  @override
  String get introApprovalTitle => 'Odobritev';

  @override
  String get introApprovalBody =>
      'Povej urednikom o svojem delu. Prebere ga človek. Ko je odobreno, tvoj profil pokaže, da ustvarjaš.';

  @override
  String get introApprovalPortfolio => 'Spletna stran ali portfelj';

  @override
  String get introApprovalFocus => 'S čim ustvarjaš?';

  @override
  String get introApprovalFocusHint => 'Stenske poslikave, zvok, kamen …';

  @override
  String get introApprovalStatement => 'O tvojem delu';

  @override
  String get introApprovalPending => 'Zahteva je pri urednikih.';

  @override
  String get introApprovalApproved => 'Tvoj umetniški profil je odobren.';

  @override
  String get introApprovalSend => 'Pošlji';

  @override
  String get introApprovalLater => 'Pozneje, iz studia';

  @override
  String get introAllowTitle => 'Dovoli';

  @override
  String get introAllowLocation => 'Lokacija';

  @override
  String get introAllowLocationDescription =>
      'Da vidiš umetnost v svoji bližini.';

  @override
  String get introAllowNotifications => 'Obvestila';

  @override
  String get introAllowNotificationsDescription =>
      'Ko nekdo, ki mu slediš, kaj odpre.';

  @override
  String get introAllowNotNeeded =>
      'Nič od tega ni nujno. Oboje lahko spremeniš v nastavitvah.';

  @override
  String get introAllowStateNotAsked => 'Ni vprašano';

  @override
  String get introAllowStateAllowed => 'Dovoljeno';

  @override
  String get introAllowStateRefused => 'Ni dovoljeno';

  @override
  String get introAllowStateUnavailable => 'Ni na voljo';

  @override
  String get introAllowAsk => 'Dovoli';

  @override
  String get introAllowOpenMap => 'Odpri zemljevid';

  @override
  String get introAllowContinue => 'Nadaljuj';

  @override
  String introAllowBackToWork(Object work) {
    return 'Nazaj: $work';
  }

  @override
  String get introNotLoaded => 'Tega ni bilo mogoče naložiti.';

  @override
  String introActionWaitLine(Object action, Object work) {
    return 'Ko potrdiš e‑naslov, dokončamo $action: $work.';
  }

  @override
  String get introActionSaving => 'shranjevanje';

  @override
  String get introActionLiking => 'všečkanje';

  @override
  String get introActionFollowing => 'sledenje';

  @override
  String accountTermsSentence(String terms, String privacy) {
    return 'Z ustvarjanjem računa sprejmeš $terms in $privacy.';
  }

  @override
  String get accountTermsTerms => 'Pogoje uporabe';

  @override
  String get accountTermsPrivacy => 'Politiko zasebnosti';

  @override
  String get introActionTargetFallback => 'ta predmet';

  @override
  String get introActionPostFallback => 'ta objava';

  @override
  String introHelloBackToWork(Object work) {
    return 'Nazaj: $work';
  }

  @override
  String get introWalletTitle => 'Denarnica';

  @override
  String get introWalletCreate => 'Ustvari denarnico';

  @override
  String get introWalletConnect => 'Poveži denarnico';

  @override
  String get introWalletLater => 'Nadaljuj brez denarnice';

  @override
  String get introWalletBackupTitle => 'Varnostna kopija denarnice';

  @override
  String get introWalletPhrase => 'Obnovitvena fraza';

  @override
  String get introWalletStorePhrase =>
      'Obnovitveno frazo shrani na varno mesto brez povezave.';

  @override
  String get introWalletBackupDone => 'Kopija je pripravljena';

  @override
  String get introWalletBackupLater => 'To uredim pozneje';

  @override
  String get introActionFailed => 'To ni uspelo.';

  @override
  String get introYouSaveFailed => 'Te izbire ni bilo mogoče shraniti.';

  @override
  String get introProfileSaveFailed => 'Profila ni bilo mogoče shraniti.';

  @override
  String get introApprovalSendFailed => 'Vloge ni bilo mogoče poslati.';

  @override
  String get introAllowLocationFailed => 'Lokacije ni bilo mogoče omogočiti.';

  @override
  String get introAllowNotificationsFailed =>
      'Obvestil ni bilo mogoče omogočiti.';

  @override
  String get introAllowMapFailed => 'Zemljevida ni bilo mogoče odpreti.';

  @override
  String get introWalletFailed => 'Nastavitev denarnice ni uspela.';

  @override
  String get introWalletBackupFailed => 'Kopiranje ni uspelo.';

  @override
  String get introApprovalInstitutionLater => 'Pozneje, iz središča';

  @override
  String get introWalletBackupShow => 'Prikaži';

  @override
  String get introWalletBackupNotDone => 'Ni zaključeno';

  @override
  String eventDetailEntryPrice(String price) {
    return 'Vstopnina $price';
  }

  @override
  String eventDetailCapacity(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# oseb',
      few: '# osebe',
      two: '# osebi',
      one: '# oseba',
    );
    return 'Največ $_temp0';
  }

  @override
  String get eventDetailRegister => 'Prijavi se';

  @override
  String eventDetailRegisterOpens(String host) {
    return 'Odpre $host';
  }

  @override
  String get introActionBeforeMethod =>
      'Tvoje dejanje te počaka. Nadaljuje se, ko imaš račun.';

  @override
  String get profileCoverPlacementTitle => 'Naslovna slika';

  @override
  String get profileCoverPlacementInstruction =>
      'Povečaj sliko in premakni enega od izrezov.';

  @override
  String get profileCoverPlacementDesktop => 'Računalnik';

  @override
  String get profileCoverPlacementPhone => 'Telefon';

  @override
  String get profileCoverPlacementZoom => 'Povečava';

  @override
  String get profileCoverPlacementShowSafeArea => 'Pokaži varno območje';

  @override
  String get profileCoverPlacementSharedHelp =>
      'Za oba izreza uporabi eno sliko. Poskusi z 1920 × 1080.';

  @override
  String get profileCoverPlacementReset => 'Ponastavi';

  @override
  String get profileCoverPlacementUseCover => 'Uporabi sliko';

  @override
  String get profileCoverPlacementMoving =>
      'Gibljive slike ohranijo svoj izrez.';

  @override
  String get profileCoverPlacementSmall =>
      'Slika je majhna in bo morda videti mehka.';

  @override
  String get gangTipBillyClosedMonday => '';

  @override
  String get gangTipBillyHasLift => '';

  @override
  String get gangTipBillyOpen => '';

  @override
  String get gangTipBillyNoHours => '';

  @override
  String get gangTipRolliOpenMonday => '';

  @override
  String get gangTipRolliClosed => '';

  @override
  String get gangTipRolliFreeEntry => '';

  @override
  String get gangTipRolliNoHours => '';

  @override
  String get gangTipBothLastEntrySoon => '';

  @override
  String get gangTipBothJustOpened => '';

  @override
  String savedItemsFactUntil(String date) {
    return 'Do $date';
  }
}
