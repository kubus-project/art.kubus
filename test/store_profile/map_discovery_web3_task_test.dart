import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/features/map/shared/map_screen_shared_helpers.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/models/task.dart';
import 'package:art_kubus/widgets/map/cards/kubus_discovery_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'store_profile_test_helpers.dart';

void main() {
  storeProfileTest(
      'store Discovery rows and count omit web3_patron in English and Slovene',
      () {
    expect(AppConfig.enableWeb3, isFalse,
        reason: 'run this test with KUBUS_WEB3_ENABLED=false');

    final visible = TaskProgress(
      taskId: 'discover_local_art',
      completed: 1,
      total: 2,
      isCompleted: false,
      lastUpdated: DateTime(2026),
    );
    final hidden = TaskProgress(
      taskId: 'web3_patron',
      completed: 5,
      total: 7,
      isCompleted: false,
      lastUpdated: DateTime(2026),
    );
    final visibleLong = TaskProgress(
      taskId: 'visit_museums',
      completed: 0,
      total: 50,
      isCompleted: false,
      lastUpdated: DateTime(2026),
    );

    for (final l10n in <AppLocalizations>[
      AppLocalizationsEn(),
      AppLocalizationsSl(),
    ]) {
      final builtLabels = <String>[];
      final widget = KubusMapDiscoveryCardHelpers.build(
        activeProgress: [visible, visibleLong, hidden],
        expanded: true,
        onToggleExpanded: () {},
        buildTaskRow: (progress) {
          final label = progress.taskId == 'web3_patron'
              ? l10n.mapTaskNameWeb3Patron
              : 'Visible task';
          builtLabels.add(label);
          return Text(label);
        },
        titleStyle: null,
        glassPadding: EdgeInsets.zero,
      );

      expect(widget, isA<KubusDiscoveryCard>());
      final card = widget as KubusDiscoveryCard;
      expect(card.taskRows, hasLength(2));
      expect(card.compactProgressLabel, '1/52');
      expect(card.overallProgress, closeTo(1 / 52, 0.0001));
      expect(builtLabels, ['Visible task', 'Visible task']);
      expect(builtLabels, isNot(contains(l10n.mapTaskNameWeb3Patron)));
    }
  });
}
