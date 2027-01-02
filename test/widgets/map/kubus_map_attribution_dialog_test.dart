import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/map/dialogs/kubus_map_attribution_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('map credits use the Slovene descriptions and keep source names',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('sl'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(extensions: const [KubusColorRoles.light]),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showKubusMapAttributionDialog(context),
            child: const Text('Open credits'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Open credits'));
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(find.text('MapLibre')))!;

    for (final name in [
      'MapLibre',
      'OpenFreeMap',
      'OpenMapTiles',
      'OpenStreetMap',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
    for (final description in [
      l10n.mapCreditsMapLibreDescription,
      l10n.mapCreditsOpenFreeMapDescription,
      l10n.mapCreditsOpenMapTilesDescription,
      l10n.mapCreditsOpenStreetMapDescription,
    ]) {
      expect(find.text(description), findsOneWidget);
    }
  });
}
