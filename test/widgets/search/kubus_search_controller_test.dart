import 'dart:async';

import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/search_service.dart';
import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:art_kubus/widgets/search/kubus_search_controller.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FailOnce implements SearchService {
  final queries = <String>[];
  @override
  Future<List<KubusSearchResult>> fetchResults(
      {required SearchContextSnapshot snapshot,
      required String query,
      required KubusSearchConfig config}) async {
    queries.add(query);
    if (queries.length == 1) throw Exception('offline');
    return [];
  }
}

class _FailThenWait implements SearchService {
  int asked = 0;
  @override
  Future<List<KubusSearchResult>> fetchResults(
      {required SearchContextSnapshot snapshot,
      required String query,
      required KubusSearchConfig config}) {
    asked++;
    if (asked == 1) return Future.error(Exception('offline'));
    return Completer<List<KubusSearchResult>>().future;
  }
}

class _AccountSwitchSearch implements SearchService {
  String account = '';
  final calls =
      <({String account, String query, SearchContextSnapshot snapshot})>[];
  final pending = <Completer<List<KubusSearchResult>>>[];

  @override
  Future<List<KubusSearchResult>> fetchResults(
      {required SearchContextSnapshot snapshot,
      required String query,
      required KubusSearchConfig config}) {
    calls.add((
      account: account,
      query: query,
      snapshot: snapshot,
    ));
    if (calls.length == 1) {
      return Future.value([
        const KubusSearchResult(
          label: 'Account A private result',
          kind: KubusSearchResultKind.artwork,
          id: 'private-a',
        ),
      ]);
    }
    final request = Completer<List<KubusSearchResult>>();
    pending.add(request);
    return request.future;
  }
}

void main() {
  testWidgets('an account switch clears cached and pending search results',
      (tester) async {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('account-a');
    final service = _AccountSwitchSearch();
    service.account = 'account-a';
    final controller = KubusSearchController(
      config: const KubusSearchConfig(
          scope: KubusSearchScope.home, debounceDuration: Duration.zero),
      searchService: service,
    );
    addTearDown(() {
      controller.dispose();
      AccountIdentity.resetForTesting();
    });
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox).first);

    controller.setQuery(context, 'private');
    await tester.pump(Duration.zero);
    expect(controller.state.results.single.label, 'Account A private result');

    // Re-asking the same open query keeps its answer visible while the next
    // answer is pending, which is the cached-result case under review.
    controller.setQuery(context, 'private');
    await tester.pump(Duration.zero);
    expect(controller.state.results.single.label, 'Account A private result');
    expect(service.pending, hasLength(1));

    AccountIdentity.setAccountKey('account-b');
    service.account = 'account-b';
    AccountIdentity.notifyListenersChanged();
    await tester.pump();

    expect(controller.state.query, 'private');
    expect(controller.textController.text, 'private');
    expect(controller.state.results, isEmpty);
    expect(controller.state.isFetching, isTrue);
    expect(service.calls, hasLength(3));
    expect(service.calls.last.account, 'account-b');
    expect(service.calls.last.query, 'private');
    expect(
        service.calls.first.snapshot, isNot(same(service.calls.last.snapshot)));

    service.pending[0].complete([
      const KubusSearchResult(
        label: 'Stale account A answer',
        kind: KubusSearchResultKind.artwork,
        id: 'stale-a',
      ),
    ]);
    await tester.pump();
    expect(controller.state.results, isEmpty);
    expect(controller.state.isFetching, isTrue);

    service.pending[1].complete([
      const KubusSearchResult(
        label: 'Account B result',
        kind: KubusSearchResultKind.artwork,
        id: 'result-b',
      ),
    ]);
    await tester.pump();
    expect(controller.state.results.single.label, 'Account B result');
  });

  testWidgets('sign-out clears a cached result and re-asks the open query',
      (tester) async {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('account-a');
    final service = _AccountSwitchSearch();
    service.account = 'account-a';
    final controller = KubusSearchController(
      config: const KubusSearchConfig(
          scope: KubusSearchScope.map, debounceDuration: Duration.zero),
      searchService: service,
    );
    addTearDown(() {
      controller.dispose();
      AccountIdentity.resetForTesting();
    });
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox).first);
    controller.updateFieldFocus(LayerLink(), true);
    controller.setQuery(context, 'private');
    await tester.pump(Duration.zero);
    expect(controller.state.results.single.label, 'Account A private result');

    AccountIdentity.setAccountKey('');
    service.account = '';
    AccountIdentity.notifyListenersChanged();
    await tester.pump();

    expect(controller.state.query, 'private');
    expect(controller.state.results, isEmpty);
    expect(controller.state.isFetching, isTrue);
    expect(service.calls, hasLength(2));
    expect(service.calls.last.account, isEmpty);
    expect(service.calls.last.query, 'private');
  });

  testWidgets('map retry reuses the query and clears failure on empty success',
      (tester) async {
    final service = _FailOnce();
    final controller = KubusSearchController(
        config: const KubusSearchConfig(
            scope: KubusSearchScope.map, debounceDuration: Duration.zero),
        searchService: service);
    addTearDown(controller.dispose);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox).first);
    controller.setQuery(context, 'sample');
    await tester.pump(Duration.zero);
    expect(controller.state.failed, isTrue);
    controller.retry(context);
    expect(controller.state.failed, isFalse);
    expect(controller.state.isFetching, isTrue);
    await tester.pump(Duration.zero);
    expect(service.queries, ['sample', 'sample']);
    expect(controller.state.failed, isFalse);
    expect(controller.state.results, isEmpty);
    expect(controller.state.isFetching, isFalse);
  });
  testWidgets('a retry dismissed before its answer is asked again',
      (tester) async {
    final service = _FailThenWait();
    final controller = KubusSearchController(
        config: const KubusSearchConfig(
            scope: KubusSearchScope.map, debounceDuration: Duration.zero),
        searchService: service);
    addTearDown(controller.dispose);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox).first);
    final link = LayerLink();
    controller.updateFieldFocus(link, true);
    controller.setQuery(context, 'sample');
    await tester.pump(Duration.zero);
    expect(controller.state.failed, isTrue);
    controller.retry(context);
    controller.dismissOverlay();
    controller.updateFieldFocus(link, false);
    controller.updateFieldFocus(link, true);
    expect(service.asked, 3);
    expect(controller.state.isFetching, isTrue);
  });
  TestWidgetsFlutterBinding.ensureInitialized();

  test('updateFieldFocus notifies listeners when the active field link changes',
      () {
    final controller = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.home,
        showOverlayOnFocus: true,
      ),
    );
    addTearDown(controller.dispose);

    var notifications = 0;
    controller.addListener(() {
      notifications += 1;
    });

    final firstLink = LayerLink();
    final secondLink = LayerLink();

    controller.updateFieldFocus(firstLink, true);
    expect(controller.activeFieldLink, same(firstLink));
    expect(controller.state.isOverlayVisible, isTrue);

    notifications = 0;
    controller.updateFieldFocus(secondLink, true);

    expect(controller.activeFieldLink, same(secondLink));
    expect(controller.state.isOverlayVisible, isTrue);
    expect(notifications, 1);
  });

  testWidgets(
    'updateFieldFocus keeps activeFieldLink when focus is lost but overlay should remain visible',
    (tester) async {
      final controller = KubusSearchController(
        config: const KubusSearchConfig(
          scope: KubusSearchScope.home,
          // Keep minChars high so we do not trigger any remote fetch in this test.
          minChars: 99,
        ),
      );
      addTearDown(controller.dispose);

      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      final link = LayerLink();
      controller.updateFieldFocus(link, true);
      controller.onQueryChanged(ctx, 'hello');

      expect(controller.state.isOverlayVisible, isTrue);
      expect(controller.activeFieldLink, same(link));

      // Simulate the click/tap scenario: the field loses focus before the
      // result item resolves its tap gesture.
      controller.updateFieldFocus(link, false);

      expect(controller.state.isOverlayVisible, isTrue);
      expect(controller.activeFieldLink, same(link));

      controller.dismissOverlay();
      expect(controller.state.isOverlayVisible, isFalse);
      expect(controller.activeFieldLink, isNull);
    },
  );
}
