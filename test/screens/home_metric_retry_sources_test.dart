import 'package:art_kubus/screens/home_metrics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final failedSource in HomeMetricReadSource.values) {
    test('Home numbers retry only the failed $failedSource read', () {
      final requested = <HomeMetricReadSource>[];

      retryFailedHomeMetricReads(
        failed: <HomeMetricReadSource>{failedSource},
        refreshPublicSnapshot: () =>
            requested.add(HomeMetricReadSource.publicSnapshot),
        refreshPrivateSnapshot: () =>
            requested.add(HomeMetricReadSource.privateSnapshot),
        refreshProgramViews: () =>
            requested.add(HomeMetricReadSource.programViews),
        refreshExhibitions: () =>
            requested.add(HomeMetricReadSource.exhibitions),
      );

      expect(requested, <HomeMetricReadSource>[failedSource]);
    });
  }
}
