import 'package:art_kubus/screens/desktop/desktop_home_screen.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart' as qa;

class _PlatformStats extends StatsProvider {
  _PlatformStats(this.counters);

  final Map<String, int> counters;

  StatsSnapshot snapshot() => StatsSnapshot(
        entityType: 'platform',
        entityId: 'global',
        scope: 'public',
        metrics: const <String>[
          'artworks',
          'arEnabledArtworks',
          'posts',
          'groups',
        ],
        counters: counters,
        generatedAt: DateTime.utc(2026, 12, 29),
      );

  @override
  StatsSnapshot? getSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const <String>[],
    String scope = 'public',
    String? groupBy,
  }) =>
      snapshot();

  @override
  bool isSnapshotLoading({
    required String entityType,
    required String entityId,
    List<String> metrics = const <String>[],
    String scope = 'public',
    String? groupBy,
  }) =>
      false;

  @override
  Object? snapshotError({
    required String entityType,
    required String entityId,
    List<String> metrics = const <String>[],
    String scope = 'public',
    String? groupBy,
  }) =>
      null;

  @override
  Future<StatsSnapshot?> ensureSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const <String>[],
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) async =>
      snapshot();
}

void main() {
  group('resolveArtworksDiscoveredCount', () {
    test('prefers higher remote count (profile > stats)', () {
      expect(
        resolveArtworksDiscoveredCount(
          statsCounterValue: 4,
          profileCounterValue: 9,
          localFallbackValue: 100,
        ),
        9,
      );
    });

    test('prefers higher remote count (stats > profile)', () {
      expect(
        resolveArtworksDiscoveredCount(
          statsCounterValue: 12,
          profileCounterValue: 3,
          localFallbackValue: 100,
        ),
        12,
      );
    });

    test('uses local fallback only when both remotes are zero', () {
      expect(
        resolveArtworksDiscoveredCount(
          statsCounterValue: 0,
          profileCounterValue: 0,
          localFallbackValue: 7,
        ),
        7,
      );
    });

    test('does not override non-zero remote with local', () {
      expect(
        resolveArtworksDiscoveredCount(
          statsCounterValue: 2,
          profileCounterValue: 0,
          localFallbackValue: 9,
        ),
        2,
      );
    });
  });

  testWidgets('platform Home omits counters whose answer is zero',
      (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final numbers = desktopHomePlatformNumbers(
      counts: const <String, int>{
        'artworks': 12,
        'arEnabledArtworks': 0,
        'posts': 4,
        'groups': 0,
      },
      l10n: l10n,
      onOpen: () {},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HomeNumbers(numbers, platform: true)),
      ),
    );

    expect(find.text(l10n.homeBoardReady), findsNothing);
    expect(find.text(l10n.homeBoardGroups), findsNothing);
    expect(find.text(l10n.homeBoardArtworks), findsOneWidget);
    expect(find.text(l10n.homeBoardPosts), findsOneWidget);
  });

  testWidgets('mounted desktop Home omits a successful all-zero platform panel',
      (tester) async {
    final stats = _PlatformStats(const <String, int>{
      'artworks': 0,
      'arEnabledArtworks': 0,
      'posts': 0,
      'groups': 0,
    });
    addTearDown(stats.dispose);
    final errors = await pumpProductSurface(
      tester,
      child: const DesktopHomeScreen(),
      size: const Size(1440, 3000),
      signedInProfile: qa.qaOwner(),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<StatsProvider>.value(value: stats),
      ],
    );
    expect(errors, isEmpty);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DesktopHomeScreen)),
    )!;
    expect(find.text(l10n.homeBoardPlatform), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
