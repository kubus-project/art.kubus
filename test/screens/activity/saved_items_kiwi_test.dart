import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:art_kubus/widgets/common/kubus_empty_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SettingsService.showAnimals.value = true;
  });

  testWidgets(
      'successful empty Saved shows decorative Kiwi and its English line',
      (tester) async {
    await SettingsService.loadShowAnimals();
    final saved = _SavedRead();
    addTearDown(saved.dispose);
    final errors = await pumpProductSurface(
      tester,
      // Tall enough for the whole drawing: on a shorter phone it gives way to
      // the words and the button.
      size: const Size(390, 1000),
      child: const SavedItemsScreen(),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
      ],
    );

    expect(errors, isEmpty);
    expect(_kiwi, findsOneWidget);
    expect(tester.widget<Image>(_kiwi).width, 112);
    expect(
      tester.getSize(find.byKey(const ValueKey('kubus-empty-open-cube'))).width,
      254,
    );
    final l10n =
        AppLocalizations.of(tester.element(find.byType(SavedItemsScreen)))!;
    expect(l10n.savedItemsSummarySubtitleEmpty, 'Nothing saved yet.');
    expect(l10n.savedKiwiLine, 'Kiwi is keeping the place warm.');
    expect(find.text('Nothing saved yet. Kiwi is keeping the place warm.'),
        findsOneWidget);
    expect(find.text('Explore the map'), findsOneWidget);

    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel('Kiwi'), findsNothing);
    semantics.dispose();
  });

  testWidgets('Kiwi is absent while Saved is loading or has failed',
      (tester) async {
    final loading = _SavedRead(refreshing: true);
    addTearDown(loading.dispose);
    await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: loading),
      ],
    );
    expect(_kiwi, findsNothing);

    final failed = _SavedRead(failed: true);
    addTearDown(failed.dispose);
    await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: failed),
      ],
    );
    expect(_kiwi, findsNothing);
    expect(find.text('This did not load.'), findsOneWidget);
  });

  testWidgets('turning showAnimals off removes Kiwi while retaining map action',
      (tester) async {
    await SettingsService.loadShowAnimals();
    final saved = _SavedRead();
    addTearDown(saved.dispose);
    await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
      ],
    );
    expect(_kiwi, findsOneWidget);
    expect(find.text('Explore the map'), findsOneWidget);

    await SettingsService.setShowAnimals(false);
    await tester.pump();

    expect(_kiwi, findsNothing);
    expect(find.text('Nothing saved yet.'), findsOneWidget);
    expect(find.text('Explore the map'), findsOneWidget);
  });

  testWidgets('Slovene Saved says its line about the cat as well',
      (tester) async {
    await SettingsService.loadShowAnimals();
    final saved = _SavedRead();
    addTearDown(saved.dispose);
    await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      locale: const Locale('sl'),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
      ],
    );

    expect(_kiwi, findsOneWidget);
    expect(find.text('Nič še ni shranjeno. Kiwi ti medtem greje prostor.'),
        findsOneWidget);
  });

  testWidgets('reduced motion keeps Kiwi on the still pose', (tester) async {
    await SettingsService.loadShowAnimals();
    final saved = _SavedRead();
    addTearDown(saved.dispose);
    await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(_kiwi, findsOneWidget);
    expect(
      (tester.widget<Image>(_kiwi).image as AssetImage).assetName,
      'assets/gang/kiwi-sit.png',
    );
  });

  testWidgets('shared empty state keeps the desktop open cube at 437 px',
      (tester) async {
    final errors = await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      child: const KubusEmptyState(
        message: 'A sentence.',
        actionLabel: 'Open',
        onAction: _noop,
      ),
    );

    expect(errors, isEmpty);
    expect(
      tester.getSize(find.byKey(const ValueKey('kubus-empty-open-cube'))).width,
      437,
    );
  });

  testWidgets('shared empty state stacks at 1024 with large text',
      (tester) async {
    final prior = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: const Size(1024, 900),
      textScale: 2,
      child: const KubusEmptyState(
        message:
            'A longer sentence stays readable at large text without crossing the action.',
        actionLabel: 'Open settings',
        onAction: _noop,
      ),
    );
    await tester.pump();
    FlutterError.onError = FlutterError.presentError;
    await tester.pump();
    FlutterError.onError = prior;
    final cube =
        tester.getRect(find.byKey(const ValueKey('kubus-empty-open-cube')));
    final action = tester.getRect(find.text('Open settings'));

    expect(errors, isEmpty);
    expect(tester.takeException(), isNull);
    // V1 point 16: stacked, and no higher than leaves the action on screen.
    expect(cube.width, lessThanOrEqualTo(437));
    expect(action.top, greaterThan(cube.bottom));
    expect(action.bottom, lessThanOrEqualTo(900));
  });

  testWidgets('desktop Saved empty state uses the larger crisp Kiwi',
      (tester) async {
    await SettingsService.loadShowAnimals();
    final saved = _SavedRead();
    addTearDown(saved.dispose);
    final errors = await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      size: const Size(1440, 900),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
      ],
    );

    expect(errors, isEmpty);
    expect(
      tester.getSize(find.byKey(const ValueKey('kubus-empty-open-cube'))).width,
      437,
    );
    expect(tester.widget<Image>(_kiwi).width, 224);
    expect(find.text('Nothing saved yet. Kiwi is keeping the place warm.'),
        findsOneWidget);
  });
}

void _noop() {}

Finder get _kiwi => find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage)
              .assetName
              .startsWith('assets/gang/kiwi-'),
    );

class _SavedRead extends SavedItemsProvider {
  _SavedRead({this.refreshing = false, this.failed = false});

  final bool refreshing;
  final bool failed;

  @override
  bool get isInitialized => true;

  @override
  bool get isRefreshInFlight => refreshing;

  @override
  bool get syncFailed => failed;

  @override
  int get totalSavedCount => 0;
}
