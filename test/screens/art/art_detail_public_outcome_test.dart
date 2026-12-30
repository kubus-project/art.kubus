import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/art/art_detail_screen.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/public_entity_outcome_fakes.dart';

void main() {
  final navigation = PublicEntryNavigation.instance;

  setUp(() {
    navigation.resetForTest();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.start(accountId: 'user_1', wallet: '0xabc');
  });

  tearDown(() {
    AccountSessionFixture.end();
    navigation.resetForTest();
  });

  ArtDetailScreen screen(String artworkId) =>
      ArtDetailScreen(artworkId: artworkId);

  testWidgets(
      'a 404 on the artwork read is a not-found takeover, not a failed one',
      (tester) async {
    final takeover = await pumpPublicArtworkEntry(
      tester,
      screen: screen,
      error: publicArtworkNotFound,
    );
    addTearDown(takeover.dispose);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ArtDetailScreen)))!;

    expect(takeover.isResolvedNotFound, isTrue);
    expect(takeover.isFailed, isFalse);
    expect(find.byType(PublicEntityNotFoundWords), findsOneWidget);
    expect(find.byKey(const Key('work-share')), findsNothing);
    expect(find.text(l10n.stateReadFailedTitle), findsNothing);
  });

  testWidgets(
      'another failure of the artwork read is a failed takeover with Retry',
      (tester) async {
    final takeover = await pumpPublicArtworkEntry(
      tester,
      screen: screen,
      error: publicArtworkServerError,
    );
    addTearDown(takeover.dispose);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ArtDetailScreen)))!;

    expect(takeover.isFailed, isTrue);
    expect(takeover.isResolvedNotFound, isFalse);
    expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
  });

  testWidgets(
      'an account change during the artwork read is a failed takeover with Retry, not a missing artwork',
      (tester) async {
    final takeover = await pumpPublicArtworkEntryAccountChangedDuringRead(
      tester,
      screen: screen,
    );
    addTearDown(takeover.dispose);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ArtDetailScreen)))!;

    expect(takeover.isFailed, isTrue);
    expect(takeover.isResolvedNotFound, isFalse);
    expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.byType(PublicEntityNotFoundWords), findsNothing);
  });

  testWidgets('a 404 when refreshing a cached artwork is a not-found takeover',
      (tester) async {
    final takeover = await pumpPublicArtworkEntry(
      tester,
      screen: screen,
      error: publicArtworkNotFound,
      cached: true,
    );
    addTearDown(takeover.dispose);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ArtDetailScreen)))!;

    expect(takeover.isResolvedNotFound, isTrue);
    expect(takeover.isFailed, isFalse);
    expect(find.byType(PublicEntityNotFoundWords), findsOneWidget);
    expect(find.text(l10n.stateReadFailedTitle), findsNothing);
  });

  testWidgets('a failure to refresh a cached artwork keeps the failed takeover',
      (tester) async {
    final takeover = await pumpPublicArtworkEntry(
      tester,
      screen: screen,
      error: publicArtworkServerError,
      cached: true,
    );
    addTearDown(takeover.dispose);

    expect(takeover.isFailed, isTrue);
    expect(takeover.isResolvedNotFound, isFalse);
  });
}
