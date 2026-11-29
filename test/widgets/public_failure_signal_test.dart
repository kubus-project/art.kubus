import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/widgets/public_entity_takeover_ready.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  final navigation = PublicEntryNavigation.instance;
  setUp(navigation.resetForTest);
  tearDown(navigation.resetForTest);

  const cases = <(ShareEntityType, String)>[
    (ShareEntityType.artwork, 'artworks'),
    (ShareEntityType.institution, 'institutions'),
    (ShareEntityType.event, 'events'),
    (ShareEntityType.exhibition, 'exhibitions'),
    (ShareEntityType.collection, 'collections'),
    (ShareEntityType.post, 'posts'),
    (ShareEntityType.marker, 'map'),
    (ShareEntityType.profile, 'profiles'),
  ];

  PublicEntityTakeoverProvider seeded(ShareEntityType type, String segment) {
    final provider = PublicEntityTakeoverProvider();
    provider.seed(
      initialUri: Uri.parse('/en/$segment/entity-1'),
      target: ShareDeepLinkTarget(
        type: type,
        id: 'entity-1',
        localeCode: 'en',
      ),
    );
    return provider;
  }

  for (final (type, segment) in cases) {
    testWidgets('$type reports a load failure for its exact entity',
        (tester) async {
      final provider = seeded(type, segment);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            home: PublicEntityTakeoverOutcome(
              type: type,
              entityId: 'entity-1',
              outcome: PublicEntityOutcome.failed,
              child: const Text('failed view'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(provider.isFailed, isTrue);
      expect(provider.isResolvedNotFound, isFalse);
      expect(provider.isReady, isFalse);
    });

    testWidgets('$type reports a definitive not-found for its exact entity',
        (tester) async {
      final provider = seeded(type, segment);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            home: PublicEntityTakeoverOutcome(
              type: type,
              entityId: 'entity-1',
              outcome: PublicEntityOutcome.notFound,
              child: const Text('not found view'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(provider.isResolvedNotFound, isTrue);
      expect(provider.isFailed, isFalse);
      expect(provider.isReady, isFalse);
    });
  }

  testWidgets('a different entity cannot signal the pending takeover',
      (tester) async {
    final provider = seeded(ShareEntityType.artwork, 'artworks');
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(
          home: PublicEntityTakeoverOutcome(
            type: ShareEntityType.artwork,
            entityId: 'entity-2',
            outcome: PublicEntityOutcome.failed,
            child: Text('other artwork'),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(provider.isFailed, isFalse);
  });

  testWidgets('a view without a takeover provider renders and signals nothing',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PublicEntityTakeoverOutcome(
          type: ShareEntityType.event,
          entityId: 'entity-1',
          outcome: PublicEntityOutcome.notFound,
          child: Text('embedded view'),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('embedded view'), findsOneWidget);
  });
}
