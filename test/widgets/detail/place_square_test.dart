import 'package:art_kubus/core/app_route_observer.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/widgets/detail/place_square.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('R77: iPhone and iPad browsers use the marker drawing fallback', () {
    expect(
      PlaceSquare.shouldUseStaticFallback(
        isWeb: true,
        platform: TargetPlatform.iOS,
      ),
      isTrue,
    );
    expect(
      PlaceSquare.shouldUseStaticFallback(
        isWeb: true,
        platform: TargetPlatform.android,
      ),
      isFalse,
    );
  });

  testWidgets('R77: one map starts after the first frame and opens once',
      (tester) async {
    // On the current head there is no place square or lazy map lifecycle.
    final liveMaps = ValueNotifier<int>(0);
    var opens = 0;
    await tester.pumpWidget(_app(
      PlaceSquare(
        marker: _marker(),
        size: 167.5,
        onOpenMap: () => opens++,
        mapBuilder: (_, {required onStyleLoaded, required onStyleFailure}) =>
            _FakeMap(
          liveMaps: liveMaps,
          onStyleLoaded: onStyleLoaded,
          onStyleFailure: onStyleFailure,
        ),
      ),
    ));

    expect(liveMaps.value, 0);
    expect(find.byKey(const Key('place-square-ground')), findsOneWidget);

    await tester.pump();
    await tester.pump();
    expect(liveMaps.value, 1);

    final l10n = AppLocalizations.of(tester.element(find.byType(PlaceSquare)))!;
    expect(find.bySemanticsLabel(l10n.commonOpenOnMap), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(l10n.commonOpenOnMap));
    expect(opens, 1);
    expect(
      tester
          .widgetList<MouseRegion>(find.descendant(
              of: find.byType(PlaceSquare), matching: find.byType(MouseRegion)))
          .where((region) => region.cursor == SystemMouseCursors.click),
      isNotEmpty,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    expect(liveMaps.value, 0);
    liveMaps.dispose();
  });

  testWidgets('R77: a failed map start leaves the marker drawing and press',
      (tester) async {
    final liveMaps = ValueNotifier<int>(0);
    var opens = 0;
    await tester.pumpWidget(_app(
      PlaceSquare(
        marker: _marker(),
        size: 254,
        onOpenMap: () => opens++,
        mapBuilder: (_, {required onStyleLoaded, required onStyleFailure}) =>
            _FakeMap(
          liveMaps: liveMaps,
          onStyleLoaded: onStyleLoaded,
          onStyleFailure: onStyleFailure,
          fail: true,
        ),
      ),
    ));

    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(liveMaps.value, 0);
    // The marker stands on drawn ground, never on nothing.
    final drawn = tester
        .widget<CustomPaint>(find.byKey(const Key('place-square-ground')))
        .painter as PlaceGroundPainter;
    expect(drawn.ground, isNot(drawn.line));
    final l10n = AppLocalizations.of(tester.element(find.byType(PlaceSquare)))!;
    await tester.tap(find.bySemanticsLabel(l10n.commonOpenOnMap));
    expect(opens, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    liveMaps.dispose();
  });

  testWidgets('R77: only one square map is alive at a time', (tester) async {
    final liveMaps = ValueNotifier<int>(0);
    Widget builder(_, {required onStyleLoaded, required onStyleFailure}) =>
        _FakeMap(
          liveMaps: liveMaps,
          onStyleLoaded: onStyleLoaded,
          onStyleFailure: onStyleFailure,
        );
    await tester.pumpWidget(_app(
      Column(
        children: [
          PlaceSquare(
            marker: _marker(),
            size: 167.5,
            onOpenMap: () {},
            mapBuilder: builder,
          ),
          PlaceSquare(
            marker: _marker(id: 'marker-2'),
            size: 167.5,
            onOpenMap: () {},
            mapBuilder: builder,
          ),
        ],
      ),
    ));

    await tester.pump();
    await tester.pump();
    expect(liveMaps.value, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(liveMaps.value, 0);
    liveMaps.dispose();
  });

  testWidgets('R77: route cover disposes the small map and pop resumes it',
      (tester) async {
    final liveMaps = ValueNotifier<int>(0);
    Widget builder(_, {required onStyleLoaded, required onStyleFailure}) =>
        _FakeMap(
          liveMaps: liveMaps,
          onStyleLoaded: onStyleLoaded,
          onStyleFailure: onStyleFailure,
        );
    await tester.pumpWidget(_app(
      PlaceSquare(
        marker: _marker(),
        size: 167.5,
        onOpenMap: () {},
        mapBuilder: builder,
      ),
      withNavigator: true,
    ));
    await tester.pump();
    await tester.pump();
    expect(liveMaps.value, 1);

    final context = tester.element(find.byType(PlaceSquare));
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const Scaffold()),
    );
    await tester.pumpAndSettle();
    expect(liveMaps.value, 0);

    Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
    await tester.pumpAndSettle();
    await tester.pump();
    expect(liveMaps.value, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(liveMaps.value, 0);
    liveMaps.dispose();
  });

  testWidgets('R77: scrolling the square far away disposes its map',
      (tester) async {
    final liveMaps = ValueNotifier<int>(0);
    final scroll = ScrollController();
    await tester.pumpWidget(_app(
      ListView(
        controller: scroll,
        children: [
          PlaceSquare(
            marker: _marker(),
            size: 167.5,
            onOpenMap: () {},
            mapBuilder: (_,
                    {required onStyleLoaded, required onStyleFailure}) =>
                _FakeMap(
              liveMaps: liveMaps,
              onStyleLoaded: onStyleLoaded,
              onStyleFailure: onStyleFailure,
            ),
          ),
          const SizedBox(height: 1100),
        ],
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(liveMaps.value, 1);

    scroll.jumpTo(250);
    await tester.pump();
    await tester.pump();
    expect(liveMaps.value, 0);

    await tester.pumpWidget(const SizedBox.shrink());
    scroll.dispose();
    liveMaps.dispose();
  });

  testWidgets('R77: a square below the viewport does not start a map',
      (tester) async {
    final liveMaps = ValueNotifier<int>(0);
    final scroll = ScrollController();
    await tester.pumpWidget(_app(
      ListView(
        controller: scroll,
        children: [
          const SizedBox(height: 1000),
          PlaceSquare(
            marker: _marker(),
            size: 167.5,
            onOpenMap: () {},
            mapBuilder: (_,
                    {required onStyleLoaded, required onStyleFailure}) =>
                _FakeMap(
              liveMaps: liveMaps,
              onStyleLoaded: onStyleLoaded,
              onStyleFailure: onStyleFailure,
            ),
          ),
        ],
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(liveMaps.value, 0);

    scroll.jumpTo(500);
    await tester.pump();
    await tester.pump();
    expect(liveMaps.value, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    scroll.dispose();
    liveMaps.dispose();
  });
}

Widget _app(Widget child, {bool withNavigator = false}) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      navigatorObservers: withNavigator ? [appRouteObserver] : const [],
      home: Scaffold(body: Center(child: child)),
    );

ArtMarker _marker({String id = 'marker-1'}) => ArtMarker(
      id: id,
      name: 'Blue eye',
      description: '',
      position: const LatLng(46.0569, 14.5058),
      type: ArtMarkerType.artwork,
      artworkId: id,
      category: 'Sculpture',
      createdAt: DateTime.utc(2026),
      createdBy: 'creator-1',
    );

class _FakeMap extends StatefulWidget {
  const _FakeMap({
    required this.liveMaps,
    required this.onStyleLoaded,
    required this.onStyleFailure,
    this.fail = false,
  });

  final ValueNotifier<int> liveMaps;
  final VoidCallback onStyleLoaded;
  final ValueChanged<String> onStyleFailure;
  final bool fail;

  @override
  State<_FakeMap> createState() => _FakeMapState();
}

class _FakeMapState extends State<_FakeMap> {
  @override
  void initState() {
    super.initState();
    widget.liveMaps.value++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.fail) {
        widget.onStyleFailure('test failure');
      } else {
        widget.onStyleLoaded();
      }
    });
  }

  @override
  void dispose() {
    widget.liveMaps.value--;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
