import 'package:intl/intl.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_count_format.dart';
import 'analytics_entity_registry.dart';

enum AnalyticsMetricFormat {
  count,
  compact,
  percent,
  kub8,
}

class AnalyticsMetricDefinition {
  const AnalyticsMetricDefinition({
    required this.id,
    required this.format,
    required this.supportedEntities,
    this.scopes = const <AnalyticsScope>{
      AnalyticsScope.public,
      AnalyticsScope.private,
    },
    this.supportedGroupBys = const <AnalyticsGroupBy>{},
    this.defaultGroupBy,
    this.seriesSupported = true,
  });

  final String id;
  final AnalyticsMetricFormat format;
  final Set<AnalyticsEntityType> supportedEntities;
  final Set<AnalyticsScope> scopes;
  final Set<AnalyticsGroupBy> supportedGroupBys;
  final AnalyticsGroupBy? defaultGroupBy;
  final bool seriesSupported;

  bool supportsEntity(AnalyticsEntityType entityType) {
    return supportedEntities.contains(entityType);
  }

  bool supportsScope(AnalyticsScope scope) {
    return scopes.contains(scope);
  }

  String formatValue(num value, {required String locale}) {
    switch (format) {
      case AnalyticsMetricFormat.count:
        return value.round().toString();
      case AnalyticsMetricFormat.compact:
        return AnalyticsMetricRegistry.formatCompact(value, locale: locale);
      case AnalyticsMetricFormat.percent:
        return NumberFormat.decimalPercentPattern(
          locale: locale,
          decimalDigits: value >= 10 ? 0 : 1,
        ).format(value / 100);
      case AnalyticsMetricFormat.kub8:
        return '${AnalyticsMetricRegistry.formatCompact(value, locale: locale)} KUB8';
    }
  }

  String localizedLabel(AppLocalizations l10n) {
    switch (id) {
      case 'followers':
        return l10n.analyticsMetricFollowersLabel;
      case 'following':
        return l10n.analyticsMetricFollowingLabel;
      case 'posts':
        return l10n.analyticsMetricPostsLabel;
      case 'comments':
        return l10n.analyticsMetricCommentsLabel;
      case 'artworks':
        return l10n.analyticsMetricArtworksLabel;
      case 'publicStreetArtAdded':
        return l10n.analyticsMetricPublicStreetArtAddedLabel;
      case 'arEnabledArtworks':
        return l10n.analyticsMetricArEnabledArtworksLabel;
      case 'collections':
        return l10n.analyticsMetricCollectionsLabel;
      case 'nftsMinted':
        return l10n.analyticsMetricArchiveObjectsCreatedLabel;
      case 'likesGiven':
        return l10n.analyticsMetricLikesGivenLabel;
      case 'achievementsUnlocked':
        return l10n.analyticsMetricAchievementsUnlockedLabel;
      case 'achievementTokensTotal':
        return l10n.analyticsMetricKub8RecognitionLabel;
      case 'likesReceived':
        return l10n.analyticsMetricLikesReceivedLabel;
      case 'viewsReceived':
        return l10n.analyticsMetricViewsReceivedLabel;
      case 'eventsHosted':
        return l10n.analyticsMetricEventsHostedLabel;
      case 'visitorsReceived':
        return l10n.analyticsMetricVisitorsReceivedLabel;
      case 'exhibitions':
        return l10n.analyticsMetricExhibitionsLabel;
      case 'exhibitionArtworks':
        return l10n.analyticsMetricExhibitionArtworksLabel;
      case 'artworksDiscovered':
        return l10n.analyticsMetricArtworksDiscoveredLabel;
      case 'arSessions':
        return l10n.analyticsMetricArSessionsLabel;
      case 'viewsGiven':
        return l10n.analyticsMetricViewsGivenLabel;
      case 'engagement':
        return l10n.analyticsMetricEngagementLabel;
      case 'views':
        return l10n.analyticsMetricViewsLabel;
      case 'likes':
        return l10n.analyticsMetricLikesLabel;
      case 'shares':
        return l10n.analyticsMetricSharesLabel;
      case 'saves':
        return l10n.analyticsMetricSavesLabel;
      case 'users':
        return l10n.analyticsMetricUsersLabel;
      case 'profiles':
        return l10n.analyticsMetricProfilesLabel;
      case 'groups':
        return l10n.analyticsMetricGroupsLabel;
      case 'follows':
        return l10n.analyticsMetricFollowsLabel;
      case 'daoTotalProposals':
        return l10n.analyticsMetricDaoTotalProposalsLabel;
      case 'daoActiveProposals':
        return l10n.analyticsMetricDaoActiveProposalsLabel;
      case 'daoVotesCast':
        return l10n.analyticsMetricDaoVotesCastLabel;
      case 'daoDelegates':
        return l10n.analyticsMetricDaoDelegatesLabel;
      case 'daoAverageVotingPower':
        return l10n.analyticsMetricDaoAverageVotingPowerLabel;
      case 'daoTreasuryAmount':
        return l10n.analyticsMetricDaoTreasuryAmountLabel;
      case 'daoTreasuryInflow':
        return l10n.analyticsMetricDaoTreasuryInflowLabel;
      case 'daoTreasuryOutflow':
        return l10n.analyticsMetricDaoTreasuryOutflowLabel;
      case 'daoRecentTransactions':
        return l10n.analyticsMetricDaoRecentTransactionsLabel;
    }
    return id;
  }

  String localizedDescription(AppLocalizations l10n) {
    switch (id) {
      case 'followers':
        return l10n.analyticsMetricFollowersDescription;
      case 'following':
        return l10n.analyticsMetricFollowingDescription;
      case 'posts':
        return l10n.analyticsMetricPostsDescription;
      case 'comments':
        return l10n.analyticsMetricCommentsDescription;
      case 'artworks':
        return l10n.analyticsMetricArtworksDescription;
      case 'publicStreetArtAdded':
        return l10n.analyticsMetricPublicStreetArtAddedDescription;
      case 'arEnabledArtworks':
        return l10n.analyticsMetricArEnabledArtworksDescription;
      case 'collections':
        return l10n.analyticsMetricCollectionsDescription;
      case 'nftsMinted':
        return l10n.analyticsMetricArchiveObjectsCreatedDescription;
      case 'likesGiven':
        return l10n.analyticsMetricLikesGivenDescription;
      case 'achievementsUnlocked':
        return l10n.analyticsMetricAchievementsUnlockedDescription;
      case 'achievementTokensTotal':
        return l10n.analyticsMetricKub8RecognitionDescription;
      case 'likesReceived':
        return l10n.analyticsMetricLikesReceivedDescription;
      case 'viewsReceived':
        return l10n.analyticsMetricViewsReceivedDescription;
      case 'eventsHosted':
        return l10n.analyticsMetricEventsHostedDescription;
      case 'visitorsReceived':
        return l10n.analyticsMetricVisitorsReceivedDescription;
      case 'exhibitions':
        return l10n.analyticsMetricExhibitionsDescription;
      case 'exhibitionArtworks':
        return l10n.analyticsMetricExhibitionArtworksDescription;
      case 'artworksDiscovered':
        return l10n.analyticsMetricArtworksDiscoveredDescription;
      case 'arSessions':
        return l10n.analyticsMetricArSessionsDescription;
      case 'viewsGiven':
        return l10n.analyticsMetricViewsGivenDescription;
      case 'engagement':
        return l10n.analyticsMetricEngagementDescription;
      case 'views':
        return l10n.analyticsMetricViewsDescription;
      case 'likes':
        return l10n.analyticsMetricLikesDescription;
      case 'shares':
        return l10n.analyticsMetricSharesDescription;
      case 'saves':
        return l10n.analyticsMetricSavesDescription;
      case 'users':
        return l10n.analyticsMetricUsersDescription;
      case 'profiles':
        return l10n.analyticsMetricProfilesDescription;
      case 'groups':
        return l10n.analyticsMetricGroupsDescription;
      case 'follows':
        return l10n.analyticsMetricFollowsDescription;
      case 'daoTotalProposals':
        return l10n.analyticsMetricDaoTotalProposalsDescription;
      case 'daoActiveProposals':
        return l10n.analyticsMetricDaoActiveProposalsDescription;
      case 'daoVotesCast':
        return l10n.analyticsMetricDaoVotesCastDescription;
      case 'daoDelegates':
        return l10n.analyticsMetricDaoDelegatesDescription;
      case 'daoAverageVotingPower':
        return l10n.analyticsMetricDaoAverageVotingPowerDescription;
      case 'daoTreasuryAmount':
        return l10n.analyticsMetricDaoTreasuryAmountDescription;
      case 'daoTreasuryInflow':
        return l10n.analyticsMetricDaoTreasuryInflowDescription;
      case 'daoTreasuryOutflow':
        return l10n.analyticsMetricDaoTreasuryOutflowDescription;
      case 'daoRecentTransactions':
        return l10n.analyticsMetricDaoRecentTransactionsDescription;
    }
    return id;
  }
}

class AnalyticsMetricRegistry {
  const AnalyticsMetricRegistry._();

  static const userEntity = <AnalyticsEntityType>{AnalyticsEntityType.user};
  static const contentEntities = <AnalyticsEntityType>{
    AnalyticsEntityType.artwork,
    AnalyticsEntityType.post,
  };
  static const platformEntity = <AnalyticsEntityType>{
    AnalyticsEntityType.platform,
  };
  static const daoEntity = <AnalyticsEntityType>{
    AnalyticsEntityType.dao,
  };

  static const privateOnly = <AnalyticsScope>{AnalyticsScope.private};

  static const List<AnalyticsMetricDefinition> metrics =
      <AnalyticsMetricDefinition>[
    AnalyticsMetricDefinition(
      id: 'followers',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
    ),
    AnalyticsMetricDefinition(
      id: 'following',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
    ),
    AnalyticsMetricDefinition(
      id: 'posts',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
    ),
    AnalyticsMetricDefinition(
      id: 'comments',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
      seriesSupported: false,
    ),
    AnalyticsMetricDefinition(
      id: 'artworks',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: {
        AnalyticsEntityType.user,
        AnalyticsEntityType.exhibition,
        AnalyticsEntityType.collection,
        AnalyticsEntityType.platform,
      },
    ),
    AnalyticsMetricDefinition(
      id: 'publicStreetArtAdded',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
      seriesSupported: false,
    ),
    AnalyticsMetricDefinition(
      id: 'arEnabledArtworks',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: {
        AnalyticsEntityType.user,
        AnalyticsEntityType.platform,
      },
      seriesSupported: false,
    ),
    AnalyticsMetricDefinition(
      id: 'collections',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: {
        AnalyticsEntityType.user,
        AnalyticsEntityType.platform,
      },
      seriesSupported: false,
    ),
    AnalyticsMetricDefinition(
      id: 'nftsMinted',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
      seriesSupported: false,
    ),
    AnalyticsMetricDefinition(
      id: 'likesGiven',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
    ),
    AnalyticsMetricDefinition(
      id: 'achievementsUnlocked',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
    ),
    AnalyticsMetricDefinition(
      id: 'achievementTokensTotal',
      format: AnalyticsMetricFormat.kub8,
      supportedEntities: userEntity,
    ),
    AnalyticsMetricDefinition(
      id: 'likesReceived',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
    ),
    AnalyticsMetricDefinition(
      id: 'viewsReceived',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
      supportedGroupBys: {
        AnalyticsGroupBy.source,
        AnalyticsGroupBy.targetType,
      },
    ),
    AnalyticsMetricDefinition(
      id: 'eventsHosted',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
    ),
    AnalyticsMetricDefinition(
      id: 'visitorsReceived',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
    ),
    AnalyticsMetricDefinition(
      id: 'exhibitions',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
    ),
    AnalyticsMetricDefinition(
      id: 'exhibitionArtworks',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
      seriesSupported: false,
    ),
    AnalyticsMetricDefinition(
      id: 'artworksDiscovered',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
      scopes: privateOnly,
    ),
    AnalyticsMetricDefinition(
      id: 'arSessions',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
      scopes: privateOnly,
    ),
    AnalyticsMetricDefinition(
      id: 'viewsGiven',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: userEntity,
      scopes: privateOnly,
      seriesSupported: false,
    ),
    AnalyticsMetricDefinition(
      id: 'engagement',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: {
        AnalyticsEntityType.user,
        AnalyticsEntityType.artwork,
        AnalyticsEntityType.post,
        AnalyticsEntityType.event,
        AnalyticsEntityType.exhibition,
      },
      scopes: privateOnly,
    ),
    AnalyticsMetricDefinition(
      id: 'views',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: {
        AnalyticsEntityType.artwork,
        AnalyticsEntityType.post,
        AnalyticsEntityType.event,
        AnalyticsEntityType.exhibition,
        AnalyticsEntityType.platform,
      },
      supportedGroupBys: {
        AnalyticsGroupBy.source,
        AnalyticsGroupBy.targetType,
      },
    ),
    AnalyticsMetricDefinition(
      id: 'likes',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: {
        AnalyticsEntityType.artwork,
        AnalyticsEntityType.post,
        AnalyticsEntityType.platform,
      },
    ),
    AnalyticsMetricDefinition(
      id: 'shares',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: {
        AnalyticsEntityType.artwork,
        AnalyticsEntityType.post,
        AnalyticsEntityType.event,
        AnalyticsEntityType.exhibition,
      },
      supportedGroupBys: {AnalyticsGroupBy.source},
    ),
    AnalyticsMetricDefinition(
      id: 'saves',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: contentEntities,
    ),
    AnalyticsMetricDefinition(
      id: 'users',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: platformEntity,
      seriesSupported: false,
    ),
    AnalyticsMetricDefinition(
      id: 'profiles',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: platformEntity,
      seriesSupported: false,
    ),
    AnalyticsMetricDefinition(
      id: 'groups',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: platformEntity,
      seriesSupported: false,
    ),
    AnalyticsMetricDefinition(
      id: 'follows',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: platformEntity,
    ),
    AnalyticsMetricDefinition(
      id: 'daoTotalProposals',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: daoEntity,
      supportedGroupBys: {AnalyticsGroupBy.targetType},
      defaultGroupBy: AnalyticsGroupBy.targetType,
    ),
    AnalyticsMetricDefinition(
      id: 'daoActiveProposals',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: daoEntity,
      supportedGroupBys: {AnalyticsGroupBy.targetType},
      defaultGroupBy: AnalyticsGroupBy.targetType,
    ),
    AnalyticsMetricDefinition(
      id: 'daoVotesCast',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: daoEntity,
      supportedGroupBys: {AnalyticsGroupBy.targetType},
      defaultGroupBy: AnalyticsGroupBy.targetType,
    ),
    AnalyticsMetricDefinition(
      id: 'daoDelegates',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: daoEntity,
    ),
    AnalyticsMetricDefinition(
      id: 'daoAverageVotingPower',
      format: AnalyticsMetricFormat.kub8,
      supportedEntities: daoEntity,
      seriesSupported: false,
    ),
    AnalyticsMetricDefinition(
      id: 'daoTreasuryAmount',
      format: AnalyticsMetricFormat.kub8,
      supportedEntities: daoEntity,
      seriesSupported: false,
    ),
    AnalyticsMetricDefinition(
      id: 'daoTreasuryInflow',
      format: AnalyticsMetricFormat.kub8,
      supportedEntities: daoEntity,
      supportedGroupBys: {AnalyticsGroupBy.targetType},
      defaultGroupBy: AnalyticsGroupBy.targetType,
    ),
    AnalyticsMetricDefinition(
      id: 'daoTreasuryOutflow',
      format: AnalyticsMetricFormat.kub8,
      supportedEntities: daoEntity,
      supportedGroupBys: {AnalyticsGroupBy.targetType},
      defaultGroupBy: AnalyticsGroupBy.targetType,
    ),
    AnalyticsMetricDefinition(
      id: 'daoRecentTransactions',
      format: AnalyticsMetricFormat.compact,
      supportedEntities: daoEntity,
      supportedGroupBys: {AnalyticsGroupBy.targetType},
      defaultGroupBy: AnalyticsGroupBy.targetType,
    ),
  ];

  /// A store build reports no token amounts on an account. The DAO's own
  /// metrics stay: every page that shows them is web3 only.
  static Iterable<AnalyticsMetricDefinition> get _offered =>
      metrics.where((metric) =>
          AppConfig.web3Enabled || metric.id != 'achievementTokensTotal');

  static final Map<String, AnalyticsMetricDefinition> _byId =
      Map<String, AnalyticsMetricDefinition>.unmodifiable(
    <String, AnalyticsMetricDefinition>{
      for (final metric in _offered) metric.id: metric,
    },
  );

  static AnalyticsMetricDefinition? byId(String id) {
    return _byId[id.trim()];
  }

  static bool supportsSeriesFor({
    required AnalyticsMetricDefinition metric,
    required AnalyticsEntityType entityType,
    required AnalyticsScope scope,
  }) {
    if (!metric.seriesSupported || !metric.supportsEntity(entityType)) {
      return false;
    }
    if (!metric.supportsScope(scope)) return false;

    switch (entityType) {
      case AnalyticsEntityType.user:
        if (scope == AnalyticsScope.public) {
          return const <String>{
            'followers',
            'following',
            'posts',
            'artworks',
            'achievementsUnlocked',
            'achievementTokensTotal',
            'likesReceived',
            'viewsReceived',
            'eventsHosted',
            'visitorsReceived',
            'exhibitions',
          }.contains(metric.id);
        }
        return const <String>{
          'followers',
          'following',
          'posts',
          'artworks',
          'likesGiven',
          'achievementsUnlocked',
          'achievementTokensTotal',
          'likesReceived',
          'viewsReceived',
          'eventsHosted',
          'visitorsReceived',
          'exhibitions',
          'artworksDiscovered',
          'arSessions',
          'engagement',
        }.contains(metric.id);
      case AnalyticsEntityType.artwork:
      case AnalyticsEntityType.post:
        return const <String>{
          'views',
          'likes',
          'comments',
          'shares',
          'saves',
          'engagement',
        }.contains(metric.id);
      case AnalyticsEntityType.event:
      case AnalyticsEntityType.exhibition:
        return const <String>{
          'views',
          'shares',
          'engagement',
        }.contains(metric.id);
      case AnalyticsEntityType.dao:
        return const <String>{
          'daoTotalProposals',
          'daoActiveProposals',
          'daoVotesCast',
          'daoDelegates',
          'daoTreasuryInflow',
          'daoTreasuryOutflow',
          'daoRecentTransactions',
        }.contains(metric.id);
      case AnalyticsEntityType.platform:
        return scope == AnalyticsScope.private &&
            const <String>{'views', 'likes', 'follows'}.contains(metric.id);
      case AnalyticsEntityType.collection:
        return false;
    }
  }

  static String formatCompact(num value, {required String locale}) =>
      formatCompactCount(value, locale: locale);
}
