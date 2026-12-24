import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/product_surface_harness.dart';

void main() {
  testWidgets('Discover Choose a work opens the available AR list',
      (tester) async {
    final screenKey = GlobalKey();
    final artworks = ArtworkProvider();
    addTearDown(artworks.dispose);
    final originalOnError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: ARScreen(
        key: screenKey,
        platformOverride: PlatformType.android,
        supportsArOverride: false,
      ),
      extraProviders: [
        ChangeNotifierProvider<ArtworkProvider>.value(value: artworks),
        ChangeNotifierProvider<SpatialCaptureProvider>(
          create: (_) => SpatialCaptureProvider(),
        ),
      ],
    );
    FlutterError.onError = originalOnError;
    await tester.pump();

    (screenKey.currentState as dynamic).debugShowChrome();
    await tester.pump();
    final l10n = AppLocalizations.of(tester.element(find.byType(ARScreen)))!;
    expect(find.text(l10n.arChooseWorkAction), findsOneWidget);

    await tester.tap(find.text(l10n.arChooseWorkAction));
    await tester.pumpAndSettle();

    expect(find.text(l10n.arWorksTitle), findsOneWidget);
    expect(find.text(l10n.arNoWorksInAr), findsNothing);

    artworks.debugSetArtworkReadStateForTesting(hasLoaded: true);
    await tester.pump();
    expect(find.text(l10n.arNoWorksInAr), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
