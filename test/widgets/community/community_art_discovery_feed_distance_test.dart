import 'package:art_kubus/community/art_discovery.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/profile_identity_data.dart';
import 'package:art_kubus/providers/community_art_discovery_provider.dart';
import 'package:art_kubus/widgets/community/community_art_discovery_feed.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/semantics_tree.dart';

final DateTime _now = DateTime.utc(2026, 10, 11, 12);

CommunityPost _post(double? distanceKm) => CommunityPost(
      id: 'nearby-post',
      authorIdentityData: ProfileIdentityData.fromCompactAuthor({
        'displayName': 'w1',
        'username': 'w1',
        'walletAddress': 'w1',
      }, fallbackLabel: 'x'),
      content: 'nearby post',
      timestamp: _now,
      distanceKm: distanceKm,
    );

ArtDiscoverySources _sources(double? distanceKm) {
  final post = _post(distanceKm);
  return ArtDiscoverySources(
    artFeed: (lat, lng, radius, {int limit = 30}) async => [post],
    publicPosts: ({int limit = 30}) async => const <CommunityPost>[],
    artworks: () async => const [],
    exhibitions: (location, radius) async => const [],
    signals: () async => ArtDiscoverySignals.none,
    selectedArea: () => null,
    mapCenter: () => const ArtDiscoveryLocation(
      latitude: 46.05,
      longitude: 14.51,
      source: ArtDiscoveryLocationSource.mapCenter,
    ),
    deviceLocation: ({required bool prompt}) async => null,
    savedLocation: () async => null,
    saveLocation: (location) async {},
    now: () => _now,
  );
}

Future<CommunityArtDiscoveryProvider> _pump(
  WidgetTester tester, {
  required Locale locale,
  required double? distanceKm,
}) async {
  final provider = CommunityArtDiscoveryProvider(pageSize: 12);
  await provider.refresh(_sources(distanceKm));
  addTearDown(provider.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider<CommunityArtDiscoveryProvider>.value(
      value: provider,
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CommunityArtDiscoveryFeed(
            flat: true,
            postBuilder: (context, post) => Text(post.content),
            onRefresh: () async {},
            onUseMyLocation: () async {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return provider;
}

void main() {
  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    for (final distanceKm in const <double>[0.28, 1.26]) {
      testWidgets(
        'nearby distance ${locale.languageCode}: localized units are spoken',
        (tester) async {
          final provider = await _pump(
            tester,
            locale: locale,
            distanceKm: distanceKm,
          );
          expect(provider.items.single.reason, ArtDiscoveryReason.nearby);

          final l10n =
              AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
          final localizedKilometers =
              locale.languageCode == 'sl' ? '1,3' : '1.3';
          final distanceLabel = distanceKm < 1
              ? l10n.commonDistanceM(280)
              : l10n.commonDistanceKm(localizedKilometers);
          final expectedDistance =
              '$distanceLabel${l10n.mapDistanceAwaySuffix}';
          final expected = '${l10n.communityArtDiscoveryReasonNearby} '
              '\u00b7 $expectedDistance';
          expect(find.text(expected), findsOneWidget);
          expect(spokenNode(tester, expected).label, expected);
        },
      );
    }

    testWidgets(
      'invalid nearby distance ${locale.languageCode} keeps the reason',
      (tester) async {
        final provider = await _pump(
          tester,
          locale: locale,
          distanceKm: -0.5,
        );
        expect(provider.items.single.reason, ArtDiscoveryReason.nearby);

        final reason =
            AppLocalizations.of(tester.element(find.byType(Scaffold)))!
                .communityArtDiscoveryReasonNearby;
        expect(find.text(reason), findsOneWidget);
        expect(spokenNode(tester, reason).label, reason);
        expect(find.textContaining('$reason \u00b7'), findsNothing);
      },
    );
  }
}
