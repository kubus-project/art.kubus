import 'package:art_kubus/features/analytics/analytics_entity_registry.dart';
import 'package:art_kubus/features/analytics/analytics_metric_registry.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('registry exposes canonical user metrics with grouping metadata', () {
    final viewsReceived = AnalyticsMetricRegistry.byId('viewsReceived')!;

    expect(
        viewsReceived.localizedLabel(AppLocalizationsEn()), 'Views received');
    expect(viewsReceived.supportsEntity(AnalyticsEntityType.user), isTrue);
    expect(viewsReceived.supportsScope(AnalyticsScope.public), isTrue);
    expect(viewsReceived.supportsScope(AnalyticsScope.private), isTrue);
    expect(
      viewsReceived.supportedGroupBys,
      containsAll(<AnalyticsGroupBy>[
        AnalyticsGroupBy.source,
        AnalyticsGroupBy.targetType,
      ]),
    );
  });

  test('snapshot-only metrics do not advertise series support', () {
    expect(AnalyticsMetricRegistry.byId('comments')!.seriesSupported, isFalse);
    expect(
      AnalyticsMetricRegistry.byId('arEnabledArtworks')!.seriesSupported,
      isFalse,
    );
    expect(
      AnalyticsMetricRegistry.byId('exhibitionArtworks')!.seriesSupported,
      isFalse,
    );
  });

  test('series support follows backend entity and scope contract', () {
    expect(
      AnalyticsMetricRegistry.supportsSeriesFor(
        metric: AnalyticsMetricRegistry.byId('views')!,
        entityType: AnalyticsEntityType.platform,
        scope: AnalyticsScope.public,
      ),
      isFalse,
    );
    expect(
      AnalyticsMetricRegistry.supportsSeriesFor(
        metric: AnalyticsMetricRegistry.byId('views')!,
        entityType: AnalyticsEntityType.platform,
        scope: AnalyticsScope.private,
      ),
      isTrue,
    );
    expect(
      AnalyticsMetricRegistry.supportsSeriesFor(
        metric: AnalyticsMetricRegistry.byId('viewsReceived')!,
        entityType: AnalyticsEntityType.user,
        scope: AnalyticsScope.public,
      ),
      isTrue,
    );
    expect(
      AnalyticsMetricRegistry.supportsSeriesFor(
        metric: AnalyticsMetricRegistry.byId('daoTotalProposals')!,
        entityType: AnalyticsEntityType.dao,
        scope: AnalyticsScope.public,
      ),
      isTrue,
    );
    expect(
      AnalyticsMetricRegistry.byId('daoTotalProposals')!.defaultGroupBy,
      AnalyticsGroupBy.targetType,
    );
    expect(
      AnalyticsMetricRegistry.byId('daoTreasuryAmount')!.seriesSupported,
      isFalse,
    );
  });

  test('private-only metrics are filtered from public profile capabilities',
      () {
    bool offeredInPublic(String id) =>
        AnalyticsMetricRegistry.byId(id)!.supportsScope(AnalyticsScope.public);

    expect(offeredInPublic('viewsReceived'), isTrue);
    expect(offeredInPublic('engagement'), isFalse);
    expect(offeredInPublic('artworksDiscovered'), isFalse);
  });

  test('every metric resolves localized copy in EN and SL', () {
    final en = AppLocalizationsEn();
    final sl = AppLocalizationsSl();
    for (final metric in AnalyticsMetricRegistry.metrics) {
      for (final l10n in [en, sl]) {
        final label = metric.localizedLabel(l10n);
        final description = metric.localizedDescription(l10n);
        expect(label, isNotEmpty,
            reason: '${metric.id} label ${l10n.localeName}');
        expect(label, isNot(metric.id),
            reason: '${metric.id} label must not fall back to the id');
        expect(description, isNotEmpty,
            reason: '${metric.id} description ${l10n.localeName}');
        expect(description, isNot(metric.id),
            reason: '${metric.id} description must not fall back to the id');
      }
    }
  });

  test('compact formatting remains stable for large analytics counters', () {
    expect(AnalyticsMetricRegistry.formatCompact(999, locale: 'en'), '999');
    expect(AnalyticsMetricRegistry.formatCompact(1200, locale: 'en'), '1.2K');
    expect(
        AnalyticsMetricRegistry.formatCompact(2500000, locale: 'en'), '2.5M');
  });
}
