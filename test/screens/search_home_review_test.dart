/// Search and Home review 1: one test or group per finding.
library;

import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/collab_invite.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/activity/view_history_screen.dart';
import 'package:art_kubus/screens/collab/invites_inbox_screen.dart';
import 'package:art_kubus/screens/home_metrics.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/collab_api.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/search/kubus_search_result_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/product_surface_harness.dart';

const _didNotLoad = 'This did not load.';
const _gone = 'No longer available.';

Future<void> _pumps(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _pump(WidgetTester tester, Widget child,
    {List<ChangeNotifierProvider> providers = const [],
    UserProfile? signedIn}) async {
  final previous = FlutterError.onError;
  await pumpProductSurface(tester,
      child: child,
      size: const Size(390, 2400),
      signedInProfile: signedIn,
      extraProviders: providers);
  FlutterError.onError = previous;
  await _pumps(tester);
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(minutes: 5));
}

/// One saved record of a kind.
class _Saved extends SavedItemsProvider {
  _Saved(this.type, this.id);
  final SavedItemType type;
  final String id;
  List<SavedItemRecord> get _records => [
        SavedItemRecord(
            type: type,
            id: id,
            savedAt: DateTime(2026, 12, 18),
            title: 'Kept title')
      ];
  @override
  List<SavedItemRecord> get savedEventItems =>
      type == SavedItemType.event ? _records : const [];
  @override
  int get savedEventsCount => savedEventItems.length;
  @override
  List<SavedItemRecord> get savedExhibitionItems =>
      type == SavedItemType.exhibition ? _records : const [];
  @override
  int get savedExhibitionsCount => savedExhibitionItems.length;
  @override
  int get totalSavedCount => 1;
  @override
  bool get isInitialized => true;
  void touch() => notifyListeners();
}

/// A public snapshot that is configured and does not hold the asked record.
Future<void> _snapshotWithout() async {
  const cid = 'bafybeigdyrzt5bq2dp2i5m2h3x2p6g7c6f3s4n5m6p7q8r9s0t1u2v3w4';
  final registry = jsonEncode(<String, dynamic>{
    'version': '2026-12-01',
    'generatedAt': '2026-12-01T12:00:00Z',
    'datasets': <String, dynamic>{
      for (final key in PublicFallbackService.requiredDatasetKeys)
        key: <String, dynamic>{
          'cid': cid,
          'generatedAt': '2026-12-01T12:00:00Z'
        },
    },
  });
  final other = jsonEncode([
    {'id': 'another', 'title': 'Another'}
  ]);
  SharedPreferences.setMockInitialValues(<String, Object>{
    'public_snapshot_registry_cache_v1': registry,
    'public_snapshot_registry_raw_cache_v1': registry,
    for (final key in const ['events', 'exhibitions']) ...{
      'public_snapshot_dataset_raw_cache_v1_$key': other,
      'public_snapshot_dataset_cid_cache_v1_$key': cid,
    },
  });
  await PublicFallbackService().resetForTesting();
  PublicFallbackService()
      .bindHttpClient(MockClient((_) async => http.Response('down', 503)));
}

void _server(int status) {
  BackendApiService().setHttpClient(MockClient((request) async => http.Response(
      '{"success":false}', status,
      headers: const {'content-type': 'application/json'})));
  addTearDown(() => BackendApiService().setHttpClient(http.Client()));
}

class _Repo extends SavedItemsRepository {
  _Repo(this.load);
  final Future<SavedItemsPage> Function() load;
  @override
  Future<bool> hasBackendSession() async => true;
  @override
  Future<SavedItemsPage> loadBackendItems(
          {SavedItemType? type, int limit = 50, String? cursor}) =>
      load();
}

/// A pull to refresh that answers when the test says so.
class _HeldSaved extends _Saved {
  _HeldSaved() : super(SavedItemType.event, 'held');
  final answer = Completer<void>();
  int reloads = 0;
  @override
  Future<void> reloadFromDisk() {
    reloads++;
    return answer.future;
  }
}

class _PendingEvents extends EventsProvider {
  final asked = <Completer<KubusEvent?>>[];
  @override
  KubusEvent? eventById(String id) => null;
  @override
  Future<KubusEvent?> fetchEvent(String id, {bool force = false}) {
    asked.add(Completer<KubusEvent?>());
    return asked.last.future;
  }
}

class _Invites implements CollabApi {
  _Invites(this.failure);
  final Object failure;
  @override
  String? getAuthToken() => 'token';
  @override
  Future<List<CollabInvite>> listMyCollabInvites() async => throw failure;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Zero everywhere it answered; the exhibitions read failed.
class _ZeroStats extends StatsProvider {
  @override
  StatsSnapshot? getSnapshot(
          {required String entityType,
          required String entityId,
          List<String> metrics = const <String>[],
          String scope = 'public',
          String? groupBy}) =>
      StatsSnapshot(
          entityType: entityType,
          entityId: entityId,
          scope: scope,
          metrics: metrics,
          counters: {for (final metric in metrics) metric: 0},
          generatedAt: null);
}

class _FailedExhibitions extends ExhibitionsProvider {
  @override
  String? get error => 'Request failed: 503';
  @override
  String? get myExhibitionsError => 'Request failed: 503';
  @override
  bool get isMyExhibitionsLoading => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var sequence = 0;
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PublicFallbackService().resetForTesting();
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
    BackendApiService().setAuthTokenForTesting(null);
  });
  tearDown(() => PublicFallbackService().resetForTesting());

  group('1: saved events and exhibitions', () {
    for (final type in [SavedItemType.event, SavedItemType.exhibition]) {
      for (final (mode, status, fallback, gone) in const [
        ('failing live read', 503, false, false),
        ('already in snapshot mode', 503, true, false),
        ('the server answers 404', 404, false, true),
      ]) {
        testWidgets('${type.name}: $mode', (tester) async {
          await tester.runAsync(_snapshotWithout);
          _server(status);
          if (fallback) {
            for (var i = 0; i < AppConfig.backendOutageFailureThreshold; i++) {
              PublicFallbackService().recordBackendFailure();
            }
          }
          await _pump(tester, const SavedItemsScreen(), providers: [
            ChangeNotifierProvider<SavedItemsProvider>(
                create: (_) => _Saved(type, 'record-${++sequence}')),
            ChangeNotifierProvider<EventsProvider>(
                create: (_) => EventsProvider()),
            ChangeNotifierProvider<ExhibitionsProvider>(
                create: (_) => ExhibitionsProvider()),
          ]);
          for (var i = 0; i < 4; i++) {
            await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 50)));
            await _pumps(tester);
          }
          expect(find.text(_gone), gone ? findsOneWidget : findsNothing);
          expect(find.text(_didNotLoad), gone ? findsNothing : findsOneWidget);
          expect(find.text('Retry'), gone ? findsNothing : findsOneWidget);
          await _close(tester);
          await PublicFallbackService().resetForTesting();
        });
      }
    }
  });

  group('4: nothing saved is said only after a read', () {
    Future<void> open(
        WidgetTester tester, Future<SavedItemsPage> Function() load) async {
      final provider = SavedItemsProvider(repository: _Repo(load));
      await _pump(tester, const SavedItemsScreen(), providers: [
        ChangeNotifierProvider<SavedItemsProvider>(create: (_) => provider),
      ]);
    }

    const empty =
        'Save artworks, institutions and other items to find them here later.';

    testWidgets('while syncing', (tester) async {
      await open(tester, () => Completer<SavedItemsPage>().future);
      expect(find.text(empty), findsNothing);
      expect(find.byType(KubusSearchLoading), findsOneWidget);
      await _close(tester);
    });

    testWidgets('after the sync failed', (tester) async {
      var reads = 0;
      await open(tester, () async {
        reads += 1;
        throw const BackendApiRequestException(
            statusCode: 503, path: '/api/saved');
      });
      expect(find.text(empty), findsNothing);
      expect(find.text(_didNotLoad), findsOneWidget);
      final before = reads;
      await tester.tap(find.text('Retry'));
      await _pumps(tester);
      expect(reads, greaterThan(before));
      await _close(tester);
    });

    testWidgets('a successful empty sync says so', (tester) async {
      await open(
          tester, () async => const SavedItemsPage(items: <SavedItemRecord>[]));
      expect(find.text(empty), findsOneWidget);
      expect(find.text(_didNotLoad), findsNothing);
      await _close(tester);
    });
  });

  testWidgets('8: a lookup of the previous account is not kept',
      (tester) async {
    AccountSessionFixture.start(accountId: 'first-account');
    addTearDown(AccountSessionFixture.end);
    final events = _PendingEvents();
    final saved = _Saved(SavedItemType.event, 'e-8');
    await _pump(tester, const SavedItemsScreen(), providers: [
      ChangeNotifierProvider<SavedItemsProvider>(create: (_) => saved),
      ChangeNotifierProvider<EventsProvider>(create: (_) => events),
    ]);
    expect(events.asked, hasLength(1));
    AccountSessionFixture.start(accountId: 'second-account');
    saved.touch();
    await _pumps(tester);
    events.asked.first.completeError(const BackendApiRequestException(
        statusCode: 404, path: '/api/events/e-8'));
    await _pumps(tester);
    expect(find.text(_gone), findsNothing);
    expect(events.asked.length, greaterThan(1));
    await _close(tester);
  });

  testWidgets('a refresh that ends after Saved was left asks for nothing',
      (tester) async {
    final events = _PendingEvents();
    final saved = _HeldSaved();
    await _pump(tester, const SavedItemsScreen(), providers: [
      ChangeNotifierProvider<SavedItemsProvider>(create: (_) => saved),
      ChangeNotifierProvider<EventsProvider>(create: (_) => events),
    ]);
    final asked = events.asked.length;
    final refresh = tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator).first)
        .onRefresh();
    expect(saved.reloads, 1);
    await _close(tester);
    saved.answer.complete();
    await refresh;
    expect(tester.takeException(), isNull);
    expect(events.asked, hasLength(asked));
  });

  testWidgets('9: history is read again after the account changes',
      (tester) async {
    AccountSessionFixture.start(accountId: 'first-account');
    addTearDown(AccountSessionFixture.end);
    await _pump(tester, const ViewHistoryScreen());
    AccountSessionFixture.start(accountId: 'second-account');
    AccountIdentity.notifyListenersChanged();
    await _pumps(tester);
    await _pumps(tester);
    expect(find.byType(KubusSearchLoading), findsNothing);
    expect(find.text('Artworks you open on this device appear here.'),
        findsOneWidget);
    await _close(tester);
  });

  testWidgets('11: nothing counted is not said while a number is unknown',
      (tester) async {
    await _pump(tester, Scaffold(body: HomeMetrics(retry: () {})),
        signedIn: UserProfile(
          id: 'institution-account',
          userId: 'institution-account',
          walletAddress: 'institution-wallet',
          username: 'gallery',
          displayName: 'Gallery',
          bio: '',
          avatar: '',
          isInstitution: true,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
        providers: [
          ChangeNotifierProvider<StatsProvider>(create: (_) => _ZeroStats()),
          ChangeNotifierProvider<ExhibitionsProvider>(
              create: (_) => _FailedExhibitions()),
        ]);
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.homeNothingCounted), findsNothing);
    expect(find.text(_didNotLoad), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await _close(tester);
  });

  group('13: a failed invitations read', () {
    for (final (status, auth) in const [(503, false), (401, true)]) {
      testWidgets('$status', (tester) async {
        await _pump(tester, const InvitesInboxScreen(), providers: [
          ChangeNotifierProvider<CollabProvider>(
              create: (_) => CollabProvider(
                  api: _Invites(BackendApiRequestException(
                      statusCode: status, path: '/api/collab/invites')))),
        ]);
        expect(find.text(_didNotLoad), auth ? findsNothing : findsOneWidget);
        expect(find.byType(HomeMessage), auth ? findsNothing : findsOneWidget);
        expect(find.text('Retry'), auth ? findsNothing : findsOneWidget);
        expect(find.text('Sign in'), auth ? findsOneWidget : findsNothing);
        await _close(tester);
      });
    }
  });
}
