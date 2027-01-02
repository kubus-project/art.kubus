import '../../l10n/app_localizations.dart';

enum AnalyticsEntityType {
  user,
  artwork,
  collection,
  post,
  event,
  exhibition,
  dao,
  platform,
}

enum AnalyticsScope {
  public,
  private,
}

enum AnalyticsGroupBy {
  source,
  targetType,
}

extension AnalyticsEntityTypeX on AnalyticsEntityType {
  String get apiValue => name;
}

extension AnalyticsScopeX on AnalyticsScope {
  String get apiValue => name;

  String localizedLabel(AppLocalizations l10n) {
    switch (this) {
      case AnalyticsScope.public:
        return l10n.analyticsScopePublicLabel;
      case AnalyticsScope.private:
        return l10n.analyticsScopePrivateLabel;
    }
  }
}

extension AnalyticsGroupByX on AnalyticsGroupBy {
  String get apiValue => name;
}
