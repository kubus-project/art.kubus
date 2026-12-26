import 'dart:async';

import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  for (final width in <double>[320, 390]) {
    testWidgets(
        'an empty library shows one empty state and no empty sections '
        '(${width.toInt()}px)', (tester) async {
      final errors = await pumpProductSurface(
        tester,
        child: const SavedItemsScreen(),
        size: Size(width, 800),
      );

      expect(errors, isEmpty);
      // D: the word, one sentence on the reading column and one action.
      expect(find.byType(HomeMessage), findsOneWidget);
      expect(
          find.text(
              'Save artworks, institutions and other items to find them here later.'),
          findsOneWidget);
      expect(
          tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle)).title,
          'Saved');
      // No per-type sections are rendered while nothing is saved.
      expect(find.textContaining('Saved artworks'), findsNothing);
      expect(find.textContaining('Saved events'), findsNothing);
      expect(find.text('Explore the map'), findsOneWidget);
    });
  }

  testWidgets('only categories that hold items render a section',
      (tester) async {
    final errors = await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      size: const Size(390, 1600),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>(
          create: (_) => _OneArtworkSaved(),
        ),
      ],
    );

    expect(errors, isEmpty);
    // Closing D: a heading is only the kind.
    expect(find.text('Artworks'), findsOneWidget);
    for (final other in const <String>[
      'Events',
      'Collections',
      'Exhibitions',
      'Posts',
    ]) {
      expect(find.textContaining(other), findsNothing, reason: other);
    }
  });

  testWidgets(
      'an empty cache stays loading while account restoration is pending',
      (tester) async {
    final provider = _PendingEmptySaved();
    await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      size: const Size(390, 800),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );

    expect(find.byType(HomeMessage), findsNothing);
    expect(
      find.text(
          'Save artworks, institutions and other items to find them here later.'),
      findsNothing,
    );

    provider.completeRead();
    await tester.pump();

    expect(find.byType(HomeMessage), findsOneWidget);
    provider.dispose();
  });

  testWidgets('saved-item load more stays disabled during refresh',
      (tester) async {
    final provider = _ManyPostsSaved();
    final previousOnError = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      size: const Size(390, 1600),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    FlutterError.onError = previousOnError;
    expect(errors, isEmpty);
    expect(_savedItemTileFinder, findsNWidgets(50));

    final refreshIndicator =
        tester.widget<RefreshIndicator>(find.byType(RefreshIndicator));
    final refresh = refreshIndicator.onRefresh();
    await tester.pump();
    expect(provider.refreshing, isTrue);

    final buttonFinder = find.text('Load more');
    // Closing D: a text action with the chevron, no rounded button.
    expect(find.ancestor(of: buttonFinder, matching: find.byType(KubusButton)),
        findsNothing);
    final button = tester.widget<KubusPressable>(
      find.ancestor(of: buttonFinder, matching: find.byType(KubusPressable)),
    );
    expect(button.onPressed, isNull);
    await tester.ensureVisible(buttonFinder);
    await tester.pump();
    await tester.tap(buttonFinder);
    await tester.pump();

    expect(provider.loadMoreCalls, 0);
    expect(_savedItemTileFinder, findsNWidgets(50));

    provider.refreshGate.complete();
    await refresh;
    await tester.pump();
    provider.dispose();
  });

  testWidgets('the saved-item limit grows only when load more starts',
      (tester) async {
    final provider = _ManyPostsSaved();
    final previousOnError = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      size: const Size(390, 1600),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
      ],
    );
    FlutterError.onError = previousOnError;
    expect(errors, isEmpty);
    expect(_savedItemTileFinder, findsNWidgets(50));

    final buttonFinder = find.text('Load more');
    await tester.ensureVisible(buttonFinder);
    await tester.pump();
    await tester.tap(buttonFinder);
    await tester.pump();

    expect(provider.loadMoreCalls, 1);
    expect(_savedItemTileFinder, findsNWidgets(50));
    provider.dispose();
  });
}

/// A library holding a single saved artwork and nothing else.
class _OneArtworkSaved extends SavedItemsProvider {
  @override
  int get savedArtworksCount => 1;

  @override
  int get totalSavedCount => 1;
}

class _PendingEmptySaved extends SavedItemsProvider {
  bool _pendingRead = true;

  @override
  bool get isInitialized => true;

  @override
  bool get isInitializationInFlight => _pendingRead;

  void completeRead() {
    _pendingRead = false;
    notifyListeners();
  }
}

class _ManyPostsSaved extends SavedItemsProvider {
  final List<SavedItemRecord> _records = List<SavedItemRecord>.generate(
    60,
    (index) => SavedItemRecord(
      type: SavedItemType.communityPost,
      id: 'post-$index',
      savedAt: DateTime.utc(2026, 12, 1),
      title: 'Saved post $index',
    ),
  );
  final Completer<void> refreshGate = Completer<void>();
  bool refreshing = false;
  int loadMoreCalls = 0;

  @override
  List<SavedItemRecord> get savedPostItems => _records;

  @override
  int get savedPostsCount => _records.length;

  @override
  int get totalSavedCount => _records.length;

  @override
  bool get isRefreshInFlight => refreshing;

  @override
  bool hasMore(SavedItemType type) => true;

  @override
  Future<void> reloadFromDisk() async {
    refreshing = true;
    notifyListeners();
    await refreshGate.future;
    refreshing = false;
    notifyListeners();
  }

  @override
  Future<bool> loadMore(SavedItemType type) async {
    loadMoreCalls++;
    return false;
  }
}

Finder get _savedItemTileFinder => find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_SavedItemTile',
    );
