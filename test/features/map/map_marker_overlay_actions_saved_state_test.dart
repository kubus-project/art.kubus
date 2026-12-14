import 'dart:async';

import '../../support/qa_font_loader.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/features/map/shared/map_marker_overlay_actions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:art_kubus/widgets/common/kubus_marker_overlay_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local-only repository: `saveItem` updates provider state optimistically, so
/// the test never needs a backend round trip.
class _LocalSavedItemsRepository extends SavedItemsRepository {
  _LocalSavedItemsRepository() : super(api: BackendApiService());

  int saveCalls = 0;
  int unsaveCalls = 0;
  bool failSave = false;
  Completer<void>? sessionGate;
  Completer<void>? saveGate;
  final Completer<void> saveReturned = Completer<void>();
  final Completer<void> sessionCheckStarted = Completer<void>();
  final Completer<void> saveStarted = Completer<void>();

  @override
  Future<bool> hasBackendSession() async {
    if (!sessionCheckStarted.isCompleted) sessionCheckStarted.complete();
    final gate = sessionGate;
    if (gate != null) await gate.future;
    return true;
  }

  @override
  Future<List<SavedItemRecord>> loadCachedItems() async =>
      const <SavedItemRecord>[];

  @override
  Future<void> cacheItems(List<SavedItemRecord> items) async {}

  @override
  Future<SavedItemRecord> save(SavedItemRecord item) async {
    saveCalls += 1;
    if (!saveStarted.isCompleted) saveStarted.complete();
    final gate = saveGate;
    if (gate != null) {
      await gate.future;
      if (!saveReturned.isCompleted) saveReturned.complete();
    }
    if (failSave) throw StateError('synthetic save failure');
    return item;
  }

  @override
  Future<void> unsave(SavedItemType type, String id) async {
    unsaveCalls += 1;
  }
}

class _CountingSavedItemsProvider extends SavedItemsProvider {
  _CountingSavedItemsProvider(_LocalSavedItemsRepository repository)
      : super(repository: repository);

  int institutionSetCalls = 0;
  final Completer<void> secondInstitutionSetStarted = Completer<void>();
  final List<Future<void>> institutionMutationRequests = <Future<void>>[];

  @override
  Future<void> setInstitutionSaved(
    String institutionId,
    bool isSaved, {
    DateTime? timestamp,
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) {
    institutionSetCalls += 1;
    if (institutionSetCalls == 2 && !secondInstitutionSetStarted.isCompleted) {
      secondInstitutionSetStarted.complete();
    }
    final request = super.setInstitutionSaved(
      institutionId,
      isSaved,
      timestamp: timestamp,
      title: title,
      subtitle: subtitle,
      imageUrl: imageUrl,
      authorId: authorId,
      authorName: authorName,
      metadata: metadata,
    );
    institutionMutationRequests.add(request);
    return request;
  }
}

ArtMarker _linkedMarker({
  required String subjectType,
  required String id,
  ArtMarkerType markerType = ArtMarkerType.artwork,
  String? subjectTitle,
  String? subjectSubtitle,
  String? coverImageUrl,
}) {
  return ArtMarker(
    id: 'marker-1',
    name: 'Marker',
    description: '',
    position: const LatLng(46.0569, 14.5058),
    type: markerType,
    createdAt: DateTime(2024),
    createdBy: 'tester',
    metadata: <String, dynamic>{
      'subjectType': subjectType,
      'subjectId': id,
      if (subjectTitle != null) 'subjectTitle': subjectTitle,
      if (subjectSubtitle != null) 'subjectSubtitle': subjectSubtitle,
      if (coverImageUrl != null) 'coverImageUrl': coverImageUrl,
    },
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
  const _InstitutionCardHost({
    required this.width,
    this.includeClaim = false,
    this.institutionId = 'fake-inst-1',
    this.institutionTitle,
    this.institutionSubtitle,
    this.imageUrl,
    this.onEngagementChanged,
  });

  final double width;
  final bool includeClaim;
  final String institutionId;
  final String? institutionTitle;
  final String? institutionSubtitle;
  final String? imageUrl;
  final VoidCallback? onEngagementChanged;

  @override
  Widget build(BuildContext context) {
    final marker = _linkedMarker(
      subjectType: 'institution',
      id: institutionId,
      markerType:
          includeClaim ? ArtMarkerType.streetArt : ArtMarkerType.artwork,
      subjectTitle: institutionTitle,
      subjectSubtitle: institutionSubtitle,
      coverImageUrl: imageUrl,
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
      onEngagementChanged: onEngagementChanged,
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
  PendingActionProvider? pendingActions,
}) {
  return tester.pumpWidget(
    MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<ArtworkProvider>(
          create: (_) => ArtworkProvider(),
        ),
        ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
        if (pendingActions != null)
          ChangeNotifierProvider<PendingActionProvider>.value(
            value: pendingActions,
          ),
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
  setUpAll(QaFontLoader.ensureLoaded);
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
    'institution icons keep save, share and directions in order '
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
        final save = find.byTooltip('Save institution');
        expect(navigation, findsOneWidget, reason: '${width.toInt()}px');
        expect(save, findsOneWidget, reason: '${width.toInt()}px');
        expect(
            find.byWidgetPredicate(
                (w) => w is KubusIcon && w.glyph == KubusGlyph.save),
            findsOneWidget);
        expect(find.bySemanticsLabel('Save institution'), findsOneWidget);
        expect(
            find.byWidgetPredicate(
                (w) => w is KubusIcon && w.glyph == KubusGlyph.nopicture),
            findsNothing);
        final navigationRect = tester.getRect(navigation);
        final saveRect = tester.getRect(save);
        expect(navigationRect.height, greaterThanOrEqualTo(48));
        expect(saveRect.height, navigationRect.height);
        final share = find.byTooltip('Share');
        expect(share, findsOneWidget);
        expect(saveRect.right, lessThanOrEqualTo(tester.getRect(share).left));
        expect(tester.getRect(share).right,
            lessThanOrEqualTo(navigationRect.left));
        expect(find.text('Navigate'), findsNothing);
        expect(find.text('Save'), findsNothing);

        await saved.setInstitutionSaved(
          'fake-inst-1',
          true,
          title: 'Synthetic Museum',
        );
        await tester.pump();
        final savedAction =
            find.byTooltip('Remove institution from saved items');
        expect(savedAction, findsOneWidget, reason: '${width.toInt()}px');
        expect(
            find.byWidgetPredicate(
                (w) => w is KubusIcon && w.glyph == KubusGlyph.save),
            findsOneWidget);
        expect(
          find.bySemanticsLabel('Remove institution from saved items'),
          findsOneWidget,
        );

        await saved.removeItem(SavedItemType.institution, 'fake-inst-1');
        await tester.pump();
        expect(find.byTooltip('Save institution'), findsOneWidget);
        expect(
            find.byWidgetPredicate(
                (w) => w is KubusIcon && w.glyph == KubusGlyph.save),
            findsOneWidget);
      }

      semantics.dispose();
    },
  );

  testWidgets(
    'claim follows save, share and directions on supported widths',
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
        final save = find.byTooltip('Save institution');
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
        final share = tester.getRect(find.byTooltip('Share'));
        expect(saveRect.right, lessThanOrEqualTo(share.left));
        expect(share.right, lessThanOrEqualTo(navigationRect.left));
        expect(navigationRect.right, lessThanOrEqualTo(claimRect.left));
        expect(find.text('Navigate'), findsNothing);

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

    final save = find.byTooltip('Save institution');
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(saved.isInstitutionSaved('fake-inst-1'), isTrue);
    expect(saved.institutionSetCalls, 1);
    expect(repository.saveCalls, 1);
  });

  testWidgets('cancelled institution map save emits no engagement', (
    tester,
  ) async {
    AccountIdentity.setAccountKey('account-A');
    final repository = _LocalSavedItemsRepository()
      ..saveGate = Completer<void>();
    final saved = SavedItemsProvider(repository: repository);
    addTearDown(saved.dispose);
    BackendApiService().setAuthTokenForTesting('fake.session.token');
    var engagementEvents = 0;
    await _pumpHost(
      tester,
      saved,
      host: Center(
        child: _InstitutionCardHost(
          width: 390,
          onEngagementChanged: () => engagementEvents++,
        ),
      ),
    );

    await tester.tap(find.byTooltip('Save institution'));
    await repository.saveStarted.future;
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    expect(engagementEvents, 0);

    repository.saveGate!.complete();
    await repository.saveReturned.future;
    await tester.pumpAndSettle();

    expect(engagementEvents, 0);
    expect(saved.isInstitutionSaved('fake-inst-1'), isFalse);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a second institution map tap applies the opposite state', (
    tester,
  ) async {
    final repository = _LocalSavedItemsRepository();
    repository
      ..sessionGate = Completer<void>()
      ..saveGate = Completer<void>();
    final saved = _CountingSavedItemsProvider(repository);
    addTearDown(saved.dispose);
    BackendApiService().setAuthTokenForTesting('fake.session.token');
    await _pumpHost(
      tester,
      saved,
      host: Center(child: _InstitutionCardHost(width: 390)),
    );

    await tester.tap(find.byTooltip('Save institution'));
    await repository.sessionCheckStarted.future;
    expect(saved.isInstitutionSaved('fake-inst-1'), isFalse);

    // Both taps reach the provider before the first account check and save are
    // released. The second request must represent the opposite desired state.
    await tester.tap(find.byTooltip('Save institution'));
    await saved.secondInstitutionSetStarted.future;
    repository.sessionGate!.complete();
    await repository.saveStarted.future;
    repository.saveGate!.complete();
    await Future.wait(saved.institutionMutationRequests);
    await tester.pumpAndSettle();

    expect(saved.isInstitutionSaved('fake-inst-1'), isFalse);
    expect(saved.institutionSetCalls, 2);
    expect(repository.saveCalls, 1);
    expect(repository.unsaveCalls, 1);
  });

  testWidgets('guest institution map save opens the existing sign-in gate', (
    tester,
  ) async {
    final repository = _LocalSavedItemsRepository();
    final saved = SavedItemsProvider(repository: repository);
    final pendingActions = PendingActionProvider();
    addTearDown(saved.dispose);
    addTearDown(pendingActions.dispose);
    await _pumpHost(
      tester,
      saved,
      pendingActions: pendingActions,
      host: Center(
        child: _InstitutionCardHost(
          width: 390,
          institutionId: 'fake-profile-wallet',
          institutionTitle: 'Synthetic Profile Museum',
          institutionSubtitle: 'Synthetic Place Road',
          imageUrl: 'https://fake.invalid/synthetic-profile.png',
        ),
      ),
    );

    await tester.tap(find.byTooltip('Save institution'));
    await tester.pumpAndSettle();

    expect(
      find.text('Save this institution to your collection'),
      findsOneWidget,
    );
    expect(saved.isInstitutionSaved('fake-profile-wallet'), isFalse);
    expect(repository.saveCalls, 0);
    expect(pendingActions.pending?.targetLabel, 'Synthetic Profile Museum');
    expect(pendingActions.pending?.targetSubtitle, 'Synthetic Place Road');
    expect(
      pendingActions.pending?.targetImageUrl,
      'https://fake.invalid/synthetic-profile.png',
    );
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

      await tester.tap(find.byTooltip('Save institution'));
      await tester.pumpAndSettle();

      expect(saved.isInstitutionSaved('fake-inst-1'), isFalse);
      expect(
        find.text('Something went wrong. Please try again.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Save institution'), findsOneWidget);
    },
  );

  testWidgets(
      'a profile-backed institution marker can be saved by its subject id', (
    tester,
  ) async {
    const institutionId = 'fake-profile-wallet';
    final repository = _LocalSavedItemsRepository();
    final saved = _CountingSavedItemsProvider(repository);
    addTearDown(saved.dispose);
    BackendApiService().setAuthTokenForTesting('fake.session.token');
    await _pumpHost(
      tester,
      saved,
      host: Center(
        child: _InstitutionCardHost(
          width: 320,
          institutionId: institutionId,
        ),
      ),
    );

    await tester.tap(find.byTooltip('Save institution'));
    await tester.pumpAndSettle();

    expect(saved.isInstitutionSaved(institutionId), isTrue);
    expect(repository.saveCalls, 1);
    expect(saved.savedInstitutionItems.single.id, institutionId);
  });
}
