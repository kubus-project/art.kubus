import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/services/settings_service.dart';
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
      child: const SavedItemsScreen(),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
      ],
    );

    expect(errors, isEmpty);
    expect(_kiwi, findsOneWidget);
    expect(
      tester.widget<Image>(_kiwi).width,
      140,
    );
    final l10n =
        AppLocalizations.of(tester.element(find.byType(SavedItemsScreen)))!;
    expect(l10n.savedKiwiLine, 'Kiwi is keeping the place warm.');
    expect(
      tester.getTopLeft(find.text(l10n.savedItemsSummarySubtitleEmpty)).dy -
          tester.getBottomRight(find.text(l10n.savedKiwiLine)).dy,
      closeTo(34, 0.1),
    );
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
    expect(find.text('Kiwi is keeping the place warm.'), findsNothing);
    expect(find.text('Explore the map'), findsOneWidget);
  });

  testWidgets('Slovene Saved shows Kiwi without the unreviewed line',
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
    expect(find.text('Kiwi is keeping the place warm.'), findsNothing);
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
}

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
