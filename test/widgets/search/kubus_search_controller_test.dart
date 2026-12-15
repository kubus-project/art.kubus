import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:art_kubus/widgets/search/kubus_search_controller.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/services/search_service.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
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

void main() {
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
