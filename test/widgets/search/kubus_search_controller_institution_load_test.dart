import 'dart:async';

import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/institution.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/search_service.dart';
import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:art_kubus/widgets/search/kubus_search_controller.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _DeferredEvents extends EventsProvider {
  _DeferredEvents({List<KubusEvent> events = const []}) : _events = events;

  final Completer<void> load = Completer<void>();
  List<KubusEvent> _events;
  int ensureLoadedCalls = 0;

  @override
  List<KubusEvent> get searchableEvents =>
      List<KubusEvent>.unmodifiable(_events);

  @override
  Future<void> ensureSearchableLoaded() {
    ensureLoadedCalls++;
    return load.future;
  }

  void finishLoad({List<KubusEvent>? events}) {
    if (events != null) _events = events;
    if (!load.isCompleted) load.complete();
    notifyListeners();
  }
}

class _DeferredPlaces extends InstitutionProvider {
  var loading = false;
  var _places = const <Institution>[];

  @override
  bool get isLoading => loading;

  @override
  List<Institution> get institutions => _places;

  @override
  Future<void> ensureLoaded() async => loading = true;

  void finishLoad(List<Institution> places) {
    loading = false;
    _places = places;
    notifyListeners();
  }
}

class _SnapshotSearch implements SearchService {
  _SnapshotSearch({this.holdSecondAnswer = false, this.firstAnswer});

  final bool holdSecondAnswer;
  final Future<void>? firstAnswer;
  final snapshots = <SearchContextSnapshot>[];
  Completer<List<KubusSearchResult>>? secondAnswer;

  @override
  Future<List<KubusSearchResult>> fetchResults({
    required SearchContextSnapshot snapshot,
    required String query,
    required KubusSearchConfig config,
  }) async {
    snapshots.add(snapshot);
    if (snapshots.length == 1) {
      await firstAnswer;
      return const [
        KubusSearchResult(
          label: 'First answer',
          kind: KubusSearchResultKind.event,
          id: 'first-answer',
        ),
      ];
    }
    final results = snapshot.events
        .map((event) => KubusSearchResult(
              label: event.title,
              kind: KubusSearchResultKind.event,
              id: event.id,
            ))
        .toList(growable: false);
    if (holdSecondAnswer) {
      secondAnswer ??= Completer<List<KubusSearchResult>>();
      return secondAnswer!.future;
    }
    return results;
  }
}

KubusEvent _event(String id, String title, {int? revision}) => KubusEvent(
      id: id,
      title: title,
      startsAt: DateTime(2026, 12, 27, 18),
      locationName: 'Ljubljana',
      updatedAt: revision == null ? null : DateTime.utc(2026, 12, revision),
    );

Future<BuildContext> _mount(
  WidgetTester tester,
  _DeferredEvents provider, {
  InstitutionProvider? places,
}) async {
  late BuildContext context;
  await tester.pumpWidget(MaterialApp(
    home: MultiProvider(
      providers: [
        ChangeNotifierProvider<EventsProvider>.value(value: provider),
        if (places != null)
          ChangeNotifierProvider<InstitutionProvider>.value(value: places),
      ],
      child: Builder(builder: (value) {
        context = value;
        return const SizedBox.shrink();
      }),
    ),
  ));
  return context;
}

Future<void> _ask(
  WidgetTester tester,
  KubusSearchController controller,
  BuildContext context,
) async {
  controller.updateFieldFocus(LayerLink(), true);
  controller.setQuery(context, 'gallery');
  await tester.pump(const Duration(milliseconds: 1));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    AccountIdentity.resetForTesting();
  });

  tearDown(AccountIdentity.resetForTesting);

  testWidgets(
    'a late event load repeats the open query after its first answer',
    (tester) async {
      final provider = _DeferredEvents();
      addTearDown(provider.dispose);
      final search = _SnapshotSearch(holdSecondAnswer: true);
      final controller = KubusSearchController(
        config: const KubusSearchConfig(
          scope: KubusSearchScope.map,
          debounceDuration: Duration.zero,
        ),
        searchService: search,
      );
      addTearDown(controller.dispose);
      final context = await _mount(tester, provider);

      await _ask(tester, controller, context);
      expect(controller.state.results.single.label, 'First answer');
      expect(search.snapshots, hasLength(1));
      expect(provider.ensureLoadedCalls, 1);

      provider.finishLoad(events: [_event('event-1', 'Gallery opening')]);
      await tester.pump();

      expect(search.snapshots, hasLength(2));
      expect(search.snapshots.last.events.single.title, 'Gallery opening');
      expect(controller.state.results.single.label, 'First answer');
      expect(controller.state.isFetching, isTrue);

      search.secondAnswer!.complete([
        const KubusSearchResult(
          label: 'Gallery opening',
          kind: KubusSearchResultKind.event,
          id: 'event-1',
        ),
      ]);
      await tester.pump();
      await tester.pump();

      expect(controller.state.results.single.label, 'Gallery opening');
    },
  );

  testWidgets('after a change of account the lists held now are asked with',
      (tester) async {
    AccountIdentity.setAccountKey('account-a');
    final provider = _DeferredEvents();
    addTearDown(provider.dispose);
    final search = _SnapshotSearch();
    final controller = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.map,
        debounceDuration: Duration.zero,
      ),
      searchService: search,
    );
    addTearDown(controller.dispose);
    final context = await _mount(tester, provider);

    await _ask(tester, controller, context);
    expect(search.snapshots, hasLength(1));

    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    await tester.pump();
    expect(search.snapshots, hasLength(2));

    provider.finishLoad(events: [_event('event-b', 'Account B event')]);
    await tester.pump();
    await tester.pump();

    expect(search.snapshots, hasLength(3));
    expect(search.snapshots.last.events.single.id, 'event-b');

    // The lists are cleared and read once more for the next account.
    provider.finishLoad(events: const []);
    await tester.pump();
    await tester.pump();
    provider.finishLoad(events: [_event('event-c', 'Account C event')]);
    await tester.pump();
    await tester.pump();
    expect(search.snapshots.last.events.single.id, 'event-c');
    expect(provider.ensureLoadedCalls, 1);

    // As many as before, but another one.
    provider.finishLoad(events: [_event('event-d', 'Another event')]);
    await tester.pump();
    await tester.pump();
    expect(search.snapshots.last.events.single.id, 'event-d');
  });

  testWidgets('an unchanged event list does not repeat the query',
      (tester) async {
    final existing = _event('event-1', 'Gallery opening');
    final provider = _DeferredEvents(events: [existing]);
    addTearDown(provider.dispose);
    final search = _SnapshotSearch();
    final controller = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.map,
        debounceDuration: Duration.zero,
      ),
      searchService: search,
    );
    addTearDown(controller.dispose);
    final context = await _mount(tester, provider);

    await _ask(tester, controller, context);
    expect(search.snapshots, hasLength(1));

    provider.finishLoad();
    await tester.pump();
    await tester.pump();

    expect(search.snapshots, hasLength(1));
    expect(controller.state.results.single.label, 'First answer');
  });

  testWidgets('an edited and a deleted event repeat the open query',
      (tester) async {
    final provider =
        _DeferredEvents(events: [_event('event-1', 'Gallery', revision: 1)]);
    addTearDown(provider.dispose);
    final search = _SnapshotSearch();
    final controller = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.map,
        debounceDuration: Duration.zero,
      ),
      searchService: search,
    );
    addTearDown(controller.dispose);
    final context = await _mount(tester, provider);
    await _ask(tester, controller, context);

    provider.finishLoad(events: [_event('event-1', 'Renamed', revision: 2)]);
    await tester.pump();
    await tester.pump();
    expect(controller.state.results.single.label, 'Renamed');

    provider.finishLoad(events: const []);
    await tester.pump();
    await tester.pump();
    expect(controller.state.results, isEmpty);
  });

  testWidgets('places and events still on their way are asked with once',
      (tester) async {
    final provider = _DeferredEvents();
    final places = _DeferredPlaces();
    addTearDown(provider.dispose);
    addTearDown(places.dispose);
    final search = _SnapshotSearch();
    final controller = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.map,
        debounceDuration: Duration.zero,
      ),
      searchService: search,
    );
    addTearDown(controller.dispose);
    final context = await _mount(tester, provider, places: places);
    await _ask(tester, controller, context);

    provider.finishLoad(events: [_event('event-1', 'Gallery opening')]);
    await tester.pump();
    expect(search.snapshots, hasLength(1));

    places.finishLoad([
      Institution(
        id: 'place-1',
        name: 'Gallery',
        description: '',
        type: 'gallery',
        address: '',
        latitude: 46.05,
        longitude: 14.5,
        contactEmail: '',
        website: '',
        stats: InstitutionStats(
          totalVisitors: 0,
          activeEvents: 0,
          artworkViews: 0,
          revenue: 0,
          visitorGrowth: 0,
          revenueGrowth: 0,
        ),
        createdAt: DateTime(2026),
      ),
    ]);
    await tester.pump();
    await tester.pump();
    expect(search.snapshots, hasLength(2));
    expect(search.snapshots.last.events.single.id, 'event-1');
    expect(search.snapshots.last.institutions.single.id, 'place-1');
  });

  testWidgets('a dismissed search is not asked again', (tester) async {
    final provider = _DeferredEvents();
    addTearDown(provider.dispose);
    final search = _SnapshotSearch();
    final controller = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.map,
        debounceDuration: Duration.zero,
      ),
      searchService: search,
    );
    addTearDown(controller.dispose);
    final context = await _mount(tester, provider);
    // Dismissed with the field still in focus.
    await _ask(tester, controller, context);
    controller.dismissOverlay();

    provider.finishLoad(events: [_event('event-1', 'Gallery opening')]);
    await tester.pump();
    await tester.pump();
    expect(search.snapshots, hasLength(1));
    expect(controller.state.isOverlayVisible, isFalse);
  });

  testWidgets('lists that come in during the first read wait for its answer',
      (tester) async {
    final provider = _DeferredEvents();
    addTearDown(provider.dispose);
    final first = Completer<void>();
    final search =
        _SnapshotSearch(holdSecondAnswer: true, firstAnswer: first.future);
    final controller = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.map,
        debounceDuration: Duration.zero,
      ),
      searchService: search,
    );
    addTearDown(controller.dispose);
    final context = await _mount(tester, provider);
    await _ask(tester, controller, context);

    provider.finishLoad(events: [_event('event-1', 'Gallery opening')]);
    await tester.pump();
    expect(search.snapshots, hasLength(1));

    first.complete();
    await tester.pump();
    expect(controller.state.results.single.label, 'First answer');
    expect(search.snapshots, hasLength(2));
    expect(search.snapshots.last.events.single.id, 'event-1');
    search.secondAnswer!.complete(const []);
    await tester.pump();
  });
}
