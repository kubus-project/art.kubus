import 'package:art_kubus/features/spatial/spatial_metadata_sheet.dart';
import 'package:art_kubus/features/spatial/spatial_process_sheet.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/providers/spatial_library_provider.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/spatial/spatial_viewer_native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The sheets and the viewer that open from the spatial library.
void main() {
  Widget app(Widget home) => MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: home),
      );

  Future<void> open(
      WidgetTester tester, void Function(BuildContext) show) async {
    await tester.pumpWidget(app(Builder(
      builder: (context) => TextButton(
        onPressed: () => show(context),
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('the details sheet saves what was typed, and Cancel nothing',
      (tester) async {
    for (final save in <bool>[true, false]) {
      SpatialMetadataEdit? edit;
      await open(tester, (context) async {
        edit = await SpatialMetadataSheet.show(
          context,
          initialNote: 'Old note',
          fallbackName: 'North wall',
        );
      });
      // One ink action; leaving is a link.
      expect(find.byType(KubusButton), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, '  Evening  ');
      await tester.tap(find.text(save ? 'Save' : 'Cancel'));
      await tester.pumpAndSettle();
      expect(edit?.displayName, save ? 'Evening' : null);
      expect(edit?.note, save ? 'Old note' : null);
    }
  });

  testWidgets('the processor sheet is flat', (tester) async {
    await open(
      tester,
      (context) => SpatialProcessSheet.show(
        context,
        ownNode: SpatialOwnNodeReachability.unpaired,
        providersAvailableNow: false,
      ),
    );
    expect(find.byType(LiquidGlassPanel), findsNothing);
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('a scene that cannot be shown says it did not load',
      (tester) async {
    await tester.pumpWidget(app(SizedBox(
      height: 420,
      child: debugNativeSpatialViewer(
        content: SpatialContent(
          id: 'none',
          type: 'gaussianSplat',
          artworkId: 'art-1',
          captureId: 'capture-1',
          capturedAt: DateTime.utc(2026, 8, 11),
          variants: const <SpatialVariant>[],
        ),
        nodeService: KubusNodeService(isWeb: false),
      ),
    )));
    await tester.pumpAndSettle();
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('This did not load.'), findsOneWidget);
  });
}
