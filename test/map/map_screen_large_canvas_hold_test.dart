// A 3D stage on a phone's browser takes the large canvas: the phone map takes
// its view down and mounts it again, once, where the visitor left it.
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/map_screen.dart';
import 'package:art_kubus/services/large_canvas_hold.dart';
import 'package:art_kubus/widgets/art_map_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:provider/provider.dart';

Widget _wrapWithProviders({
  required Widget child,
  required Size size,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ChangeNotifierProvider(create: (_) => ArtworkProvider()),
      ChangeNotifierProvider(create: (_) => TaskProvider()),
      ChangeNotifierProvider(create: (_) => WalletProvider()),
      ChangeNotifierProvider(create: (_) => MainTabProvider()),
      ChangeNotifierProvider(create: (_) => MapDeepLinkProvider()),
      ChangeNotifierProvider(create: (_) => NavigationProvider()),
      ChangeNotifierProvider(create: (_) => ExhibitionsProvider()),
      ChangeNotifierProvider(create: (_) => EventsProvider()),
      ChangeNotifierProvider(
        create: (_) => ActivationPromptProvider(),
      ),
      ChangeNotifierProvider(create: (_) => MarkerManagementProvider()),
      ChangeNotifierProvider(create: (_) => PresenceProvider()),
      ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
      Provider<TileProviders>(
        create: (context) => TileProviders(context.read<ThemeProvider>()),
        dispose: (_, value) => value.dispose(),
      ),
    ],
    child: MediaQuery(
      data: MediaQueryData(size: size),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
}

void main() {
  const size = Size(420, 820);
  const center = ll.LatLng(46.0569, 14.5058);

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> pumpMap(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(_wrapWithProviders(
      size: size,
      child: const MapScreen(
        initialCenter: center,
        initialZoom: 16,
        autoFollow: false,
      ),
    ));
    await settle(tester);
  }

  setUp(() => LargeCanvasHold.holders.value = 0);

  testWidgets('the map view leaves while held and returns once, in place',
      (tester) async {
    await pumpMap(tester);
    final view = find.byType(ArtMapView);
    expect(view, findsOneWidget);

    final first = LargeCanvasHold.acquire();
    final second = LargeCanvasHold.acquire();
    await settle(tester);
    expect(view, findsNothing);

    first();
    await settle(tester);
    expect(view, findsNothing, reason: 'the second stage still holds it');

    second();
    await settle(tester);
    expect(view, findsOneWidget);
    final map = tester.widget<ArtMapView>(view);
    expect(map.initialCenter, center);
    expect(map.initialZoom, 16);

    second();
    await settle(tester);
    expect(view, findsOneWidget);
    expect(LargeCanvasHold.held, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a map opened under a stage starts without its view',
      (tester) async {
    final release = LargeCanvasHold.acquire();
    await pumpMap(tester);
    expect(find.byType(ArtMapView), findsNothing);
    release();
    await settle(tester);
    expect(find.byType(ArtMapView), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
