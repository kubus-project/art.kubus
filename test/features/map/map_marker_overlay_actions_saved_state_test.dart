import 'package:art_kubus/features/map/shared/map_marker_overlay_actions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:art_kubus/widgets/common/kubus_marker_overlay_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local-only repository: `saveItem` updates provider state optimistically, so
/// the test never needs a backend round trip.
class _LocalSavedItemsRepository extends SavedItemsRepository {
  _LocalSavedItemsRepository() : super(api: BackendApiService());

  int saveCalls = 0;
  bool failSave = false;

  @override
  Future<bool> hasBackendSession() async => true;

  @override
  Future<List<SavedItemRecord>> loadCachedItems() async =>
      const <SavedItemRecord>[];

  @override
  Future<void> cacheItems(List<SavedItemRecord> items) async {}

  @override
  Future<SavedItemRecord> save(SavedItemRecord item) async {
    saveCalls += 1;
    if (failSave) throw StateError('synthetic save failure');
    return item;
  }

  @override
  Future<void> unsave(SavedItemType type, String id) async {}
}

class _CountingSavedItemsProvider extends SavedItemsProvider {
  _CountingSavedItemsProvider(_LocalSavedItemsRepository repository)
      : super(repository: repository);

  int institutionToggleCalls = 0;

  @override
  Future<void> toggleInstitutionSaved(
    String institutionId, {
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) {
    institutionToggleCalls += 1;
    return super.toggleInstitutionSaved(
      institutionId,
      title: title,
      subtitle: subtitle,
      imageUrl: imageUrl,
      authorId: authorId,
      authorName: authorName,
      metadata: metadata,
    );
  }
}

ArtMarker _linkedMarker({
  required String subjectType,
  required String id,
  ArtMarkerType markerType = ArtMarkerType.artwork,
}) {
  return ArtMarker(
    id: 'marker-1',
    name: 'Marker',
    description: '',
    position: const LatLng(46.0569, 14.5058),
    type: markerType,
    createdAt: DateTime(2024),
    createdBy: 'tester',
    metadata: <String, dynamic>{'subjectType': subjectType, 'subjectId': id},
  );
}

/// Renders the action specs without holding any state of its own, so a repaint
/// can only come from a provider subscription established inside
/// `buildMarkerOverlayActions`.
class _ActionsHost extends StatelessWidget {
  const _ActionsHost({required this.marker, this.event, this.exhibition});

  final ArtMarker marker;
  final KubusEvent? event;
  final Exhibition? exhibition;

  @override
  Widget build(BuildContext context) {
    final actions = buildMarkerOverlayActions(
      context: context,
      marker: marker,
      artwork: null,
      event: event,
      exhibition: exhibition,
      canPresentExhibition: false,
      baseColor: Colors.blue,
      sourceScreen: 'test_marker',
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final action in actions)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(action.icon, key: Key('icon:${action.id}')),
              Text(action.label),
            ],
          ),
      ],
    );
  }
}

class _InstitutionCardHost extends StatelessWidget {
  const _InstitutionCardHost({required this.width, this.includeClaim = false});

  final double width;
  final bool includeClaim;

  @override
  Widget build(BuildContext context) {
    final marker = _linkedMarker(
      subjectType: 'institution',
      id: 'fake-inst-1',
      markerType:
          includeClaim ? ArtMarkerType.streetArt : ArtMarkerType.artwork,
    );
    final actions = buildMarkerOverlayActions(
      context: context,
      marker: marker,
      artwork: null,
      event: null,
      exhibition: null,
      canPresentExhibition: false,
      baseColor: Colors.blue,
      sourceScreen: 'test_marker',
      onClaimTap: includeClaim ? () {} : null,
    );
    return SizedBox(
      width: width,
      child: KubusMarkerOverlayCard(
        marker: marker,
        baseColor: Colors.blue,
        displayTitle: 'Synthetic Museum',
        canPresentExhibition: false,
        onClose: () {},
        onPrimaryAction: () {},
        primaryActionIcon: Icons.open_in_new,
        primaryActionLabel: 'Open institution',
        actions: actions,
        maxWidth: width,
        maxHeight: 700,
      ),
    );
  }
}

Future<void> _pumpHost(
  WidgetTester tester,
  SavedItemsProvider saved, {
  required Widget host,
}) {
  return tester.pumpWidget(
    MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<ArtworkProvider>(
          create: (_) => ArtworkProvider(),
        ),
        ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: host),
      ),
    ),
  );
}

IconData _iconFor(WidgetTester tester, String semanticsLabel) {
  final icon = tester.widget<Icon>(find.byKey(Key('icon:$semanticsLabel')));
  return icon.icon!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
  });

  testWidgets('event Save action follows SavedItemsProvider changes', (
    tester,
  ) async {
    final saved = SavedItemsProvider(repository: _LocalSavedItemsRepository());
    addTearDown(saved.dispose);

    await _pumpHost(
      tester,
      saved,
      host: _ActionsHost(
        marker: _linkedMarker(subjectType: 'event', id: 'event-1'),
        event: const KubusEvent(id: 'event-1', title: 'City Walk'),
      ),
    );

    expect(_iconFor(tester, 'marker_event_save'), Icons.bookmark_border);

    // No setState from the host: only a provider subscription can repaint this.
    await saved.setEventSaved('event-1', true);
    await tester.pump();

    expect(_iconFor(tester, 'marker_event_save'), Icons.bookmark);
  });

  testWidgets('exhibition Save action follows SavedItemsProvider changes', (
    tester,
  ) async {
    final saved = SavedItemsProvider(repository: _LocalSavedItemsRepository());
    addTearDown(saved.dispose);

    await _pumpHost(
      tester,
      saved,
      host: _ActionsHost(
        marker: _linkedMarker(subjectType: 'exhibition', id: 'exhibition-1'),
        exhibition: const Exhibition(id: 'exhibition-1', title: 'Group Show'),
      ),
    );

    expect(_iconFor(tester, 'marker_exhibition_save'), Icons.bookmark_border);

    await saved.setExhibitionSaved('exhibition-1', true);
    await tester.pump();

    expect(_iconFor(tester, 'marker_exhibition_save'), Icons.bookmark);
  });

  test(
    'institution marker without coordinates still reserves its save row',
    () {
      final marker = ArtMarker(
        id: 'marker-no-coordinate',
        name: 'Synthetic Museum',
        description: '',
        position: const LatLng(0, 0),
        type: ArtMarkerType.artwork,
        createdAt: DateTime(2024),
        createdBy: 'tester',
        metadata: const <String, dynamic>{
          'subjectType': 'institution',
          'subjectId': 'fake-inst-no-coordinate',
        },
      );

      expect(
        markerOverlayHasSecondaryActions(
          marker: marker,
          artwork: null,
          event: null,
          exhibition: null,
          canPresentExhibition: false,
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'institution map row keeps a two thirds navigation and one third save '
    'at 320, 390, and 1280 pixels',
    (tester) async {
      final saved = SavedItemsProvider(
        repository: _LocalSavedItemsRepository(),
      );
      addTearDown(saved.dispose);
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();

      for (final width in <double>[320, 390, 1280]) {
        if (saved.isInstitutionSaved('fake-inst-1')) {
          await saved.setInstitutionSaved('fake-inst-1', false);
        }
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        await _pumpHost(
          tester,
          saved,
          host: Center(child: _InstitutionCardHost(width: width)),
        );

        final navigation = find.byTooltip('Get directions');
        final save = find.byTooltip('Save');
        expect(navigation, findsOneWidget, reason: '${width.toInt()}px');
        expect(save, findsOneWidget, reason: '${width.toInt()}px');
        expect(find.byIcon(Icons.bookmark_border), findsOneWidget);
        expect(find.bySemanticsLabel('Save'), findsOneWidget);
        final navigationRect = tester.getRect(navigation);
        final saveRect = tester.getRect(save);
        expect(navigationRect.height, greaterThanOrEqualTo(48));
        expect(saveRect.height, navigationRect.height);
        expect(
          navigationRect.width / (navigationRect.width + saveRect.width),
          closeTo(2 / 3, 0.015),
          reason: '${width.toInt()}px',
        );
        if (width == 320) {
          expect(
            find.descendant(of: save, matching: find.text('Save')),
            findsNothing,
          );
        } else {
          expect(
            find.descendant(of: save, matching: find.text('Save')),
            findsOneWidget,
          );
        }

        await saved.setInstitutionSaved(
          'fake-inst-1',
          true,
          title: 'Synthetic Museum',
        );
        await tester.pump();
        final savedAction = find.byTooltip('Saved');
        expect(savedAction, findsOneWidget, reason: '${width.toInt()}px');
        expect(find.byIcon(Icons.bookmark), findsOneWidget);
        expect(find.bySemanticsLabel('Saved'), findsOneWidget);

        await saved.removeItem(SavedItemType.institution, 'fake-inst-1');
        await tester.pump();
        expect(find.byTooltip('Save'), findsOneWidget);
        expect(find.byIcon(Icons.bookmark_border), findsOneWidget);
      }

      semantics.dispose();
    },
  );

  testWidgets(
    'claim, navigation, and save retain 1:2:1 on supported widths',
    (tester) async {
      final saved = SavedItemsProvider(
        repository: _LocalSavedItemsRepository(),
      );
      addTearDown(saved.dispose);
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();

      for (final width in <double>[320, 390, 1280]) {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        await _pumpHost(
          tester,
          saved,
          host: Center(
            child: _InstitutionCardHost(width: width, includeClaim: true),
          ),
        );

        final claim = find.byTooltip('Claim');
        final navigation = find.byTooltip('Get directions');
        final save = find.byTooltip('Save');
        expect(claim, findsOneWidget, reason: '${width.toInt()}px');
        expect(navigation, findsOneWidget, reason: '${width.toInt()}px');
        expect(save, findsOneWidget, reason: '${width.toInt()}px');

        final claimRect = tester.getRect(claim);
        final navigationRect = tester.getRect(navigation);
        final saveRect = tester.getRect(save);
        expect(claimRect.height, greaterThanOrEqualTo(48));
        expect(navigationRect.height, claimRect.height);
        expect(saveRect.height, claimRect.height);
        expect(claimRect.width, greaterThanOrEqualTo(48));
        expect(saveRect.width, greaterThanOrEqualTo(48));
        expect(navigationRect.width, greaterThanOrEqualTo(48));
        expect(claimRect.top, closeTo(navigationRect.top, 0.1));
        expect(saveRect.top, closeTo(navigationRect.top, 0.1));
        expect(claimRect.width / saveRect.width, closeTo(1, 0.02));
        expect(navigationRect.width / saveRect.width, closeTo(2, 0.02));

        final navigationLabel = find.descendant(
          of: navigation,
          matching: find.text('Navigate'),
        );
        expect(navigationLabel, findsOneWidget);
        expect(
          tester
              .renderObject<RenderParagraph>(navigationLabel)
              .didExceedMaxLines,
          isFalse,
          reason: '${width.toInt()}px',
        );
        expect(
          find.descendant(of: claim, matching: find.text('Claim')),
          findsNothing,
        );
        expect(
          find.descendant(of: save, matching: find.text('Save')),
          findsNothing,
        );
      }

      semantics.dispose();
    },
  );

  testWidgets('institution map save tap updates state with one request', (
    tester,
  ) async {
    final repository = _LocalSavedItemsRepository();
    final saved = _CountingSavedItemsProvider(repository);
    addTearDown(saved.dispose);
    BackendApiService().setAuthTokenForTesting('fake.session.token');
    await _pumpHost(
      tester,
      saved,
      host: Center(child: _InstitutionCardHost(width: 390)),
    );

    final save = find.byTooltip('Save');
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(saved.isInstitutionSaved('fake-inst-1'), isTrue);
    expect(saved.institutionToggleCalls, 1);
    expect(repository.saveCalls, 1);
  });

  testWidgets('double tapping institution map save sends one request', (
    tester,
  ) async {
    final repository = _LocalSavedItemsRepository();
    final saved = _CountingSavedItemsProvider(repository);
    addTearDown(saved.dispose);
    BackendApiService().setAuthTokenForTesting('fake.session.token');
    await _pumpHost(
      tester,
      saved,
      host: Center(child: _InstitutionCardHost(width: 390)),
    );

    final save = find.byTooltip('Save');
    await tester.tap(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(saved.isInstitutionSaved('fake-inst-1'), isTrue);
    expect(saved.institutionToggleCalls, 2);
    expect(repository.saveCalls, 1);
  });

  testWidgets('guest institution map save opens the existing sign-in gate', (
    tester,
  ) async {
    final repository = _LocalSavedItemsRepository();
    final saved = SavedItemsProvider(repository: repository);
    addTearDown(saved.dispose);
    await _pumpHost(
      tester,
      saved,
      host: Center(child: _InstitutionCardHost(width: 390)),
    );

    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();

    expect(
      find.text('Save this institution to your collection'),
      findsOneWidget,
    );
    expect(saved.isInstitutionSaved('fake-inst-1'), isFalse);
    expect(repository.saveCalls, 0);
  });

  testWidgets(
    'institution map save failure rolls back and shows shared error',
    (tester) async {
      final repository = _LocalSavedItemsRepository()..failSave = true;
      final saved = SavedItemsProvider(repository: repository);
      addTearDown(saved.dispose);
      BackendApiService().setAuthTokenForTesting('fake.session.token');
      await _pumpHost(
        tester,
        saved,
        host: Center(child: _InstitutionCardHost(width: 390)),
      );

      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();

      expect(saved.isInstitutionSaved('fake-inst-1'), isFalse);
      expect(
        find.text('Something went wrong. Please try again.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Save'), findsOneWidget);
    },
  );
}
