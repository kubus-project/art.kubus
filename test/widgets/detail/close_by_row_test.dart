import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/widgets/common/kubus_shadow_safe_strip.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/detail/close_by_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderClipRect;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';

void main() {
  final opened = <String>[];
  setUp(() {
    opened.clear();
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('R77: reads once and shows the localized category and distance',
      (tester) async {
    for (final locale in const [Locale('en'), Locale('sl')]) {
      var requests = 0;
      await tester.pumpWidget(_app(
        CloseByRow(
          artworkId: 'current-work',
          place: const LatLng(0, 0),
          onOpenWork: opened.add,
          readNearby: (_) async {
            requests++;
            return [_marker(id: 'near-work', category: 'Mosaic')];
          },
          readBlockedAuthors: () async => <String>{},
        ),
        locale: locale,
      ));
      await tester.pump();
      await tester.pump();

      final expected =
          locale.languageCode == 'sl' ? 'Mozaik · 111 m' : 'Mosaic · 111 m';
      expect(find.text(expected), findsOneWidget);
      expect(requests, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a work on the fixed place says the same place in both languages',
      (tester) async {
    for (final locale in const [Locale('en'), Locale('sl')]) {
      await tester.pumpWidget(_app(
        CloseByRow(
          artworkId: 'current-work',
          place: const LatLng(46.05, 14.5),
          onOpenWork: opened.add,
          readNearby: (_) async => [
            _marker(
              id: 'same-place-work',
              position: const LatLng(46.05, 14.5),
            ),
          ],
          readBlockedAuthors: () async => <String>{},
        ),
        locale: locale,
      ));
      await tester.pump();
      await tester.pump();

      final expected = locale.languageCode == 'sl'
          ? 'Mozaik · Na istem mestu'
          : 'Mosaic · At the same place';
      expect(find.text(expected), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('R78: under a post the works are a wall of their own chapter',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final works in [
      [
        for (final id in ['a', 'b', 'c'])
          _marker(id: 'near-$id', category: 'Mosaic')
      ],
      const <ArtMarker>[],
    ]) {
      await tester.pumpWidget(_app(
        SingleChildScrollView(
          child: CloseByRow(
            wall: true,
            artworkId: '',
            place: const LatLng(0, 0),
            onOpenWork: opened.add,
            readNearby: (_) async => works,
            readBlockedAuthors: () async => <String>{},
          ),
        ),
      ));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final shown = works.isNotEmpty;
      expect(
          find.byType(KubusSquareTitle), shown ? findsOneWidget : findsNothing);
      expect(find.text('Mosaic \u00b7 111 m'),
          shown ? findsNWidgets(3) : findsNothing);
      if (shown) {
        double top(int column) => tester
            .getTopLeft(find
                .descendant(
                    of: find
                        .byKey(ValueKey<String>('artwork-wall-column-$column')),
                    matching: find.byType(Column))
                .first)
            .dy;
        expect(top(1) - top(0), 34);
        expect(top(2) - top(1), 34);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('R77: a work without a kind of its own is an Artwork',
      (tester) async {
    await tester.pumpWidget(_app(
      CloseByRow(
        artworkId: 'current-work',
        place: const LatLng(0, 0),
        onOpenWork: opened.add,
        readNearby: (_) async =>
            [_marker(id: 'near-work', category: 'artwork')],
        readBlockedAuthors: () async => <String>{},
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(find.text('Artwork · 111 m'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('R77: a successful empty read removes the whole part',
      (tester) async {
    await tester.pumpWidget(_app(
      CloseByRow(
        artworkId: 'current-work',
        place: const LatLng(0, 0),
        onOpenWork: opened.add,
        readNearby: (_) async => <ArtMarker>[],
        readBlockedAuthors: () async => <String>{},
      ),
    ));
    await tester.pump();
    await tester.pump();
    final l10n = AppLocalizations.of(tester.element(find.byType(CloseByRow)))!;
    expect(find.text(l10n.artworkCloseByTitle), findsNothing);
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
  });

  testWidgets('R81: a failure keeps the heading over Retry; retry reads again',
      (tester) async {
    var requests = 0;
    await tester.pumpWidget(_app(
      CloseByRow(
        artworkId: 'current-work',
        place: const LatLng(0, 0),
        onOpenWork: opened.add,
        readNearby: (_) async {
          requests++;
          if (requests == 1) throw StateError('not shown');
          return [_marker(id: 'near-work', category: 'Mosaic')];
        },
        readBlockedAuthors: () async => <String>{},
      ),
    ));
    await tester.pump();
    await tester.pump();
    final l10n = AppLocalizations.of(tester.element(find.byType(CloseByRow)))!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text(l10n.artworkCloseByTitle), findsOneWidget);

    await tester.tap(find.text(l10n.commonRetry));
    await tester.pump();
    await tester.pump();
    expect(requests, 2);
    expect(find.text('Mosaic · 111 m'), findsOneWidget);
  });

  testWidgets('R77: a block list that cannot be read shows no works',
      (tester) async {
    AccountSessionFixture.start(accountId: 'reader');
    var broken = true;
    BlockListService().setReadAccountSetOverrideForTesting((_) async {
      if (broken) throw StateError('not shown');
      return <String>{};
    });
    addTearDown(() {
      BlockListService().setReadAccountSetOverrideForTesting(null);
      BackendApiService().setAuthTokenForTesting(null);
    });
    await tester.pumpWidget(_app(
      CloseByRow(
        artworkId: 'current-work',
        place: const LatLng(0, 0),
        onOpenWork: opened.add,
        readNearby: (_) async => [_marker(id: 'near-work', category: 'Mosaic')],
      ),
    ));
    await tester.pump();
    await tester.pump();
    final l10n = AppLocalizations.of(tester.element(find.byType(CloseByRow)))!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text('Blocked work'), findsNothing);

    // Retry starts where the sentence starts.
    expect(tester.getTopLeft(find.text(l10n.commonRetry)).dx,
        tester.getTopLeft(find.text(l10n.commonDidNotLoad)).dx);

    broken = false;
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.artworkCloseByTitle), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('R77: excludes the current and blocked works', (tester) async {
    await tester.pumpWidget(_app(
      CloseByRow(
        artworkId: 'current-work',
        place: const LatLng(0, 0),
        onOpenWork: opened.add,
        readNearby: (_) async => [
          _marker(
            id: 'self-marker',
            artworkId: 'current-work',
            title: 'Current work',
          ),
          _marker(
            id: 'blocked-marker',
            artworkId: 'blocked-work',
            title: 'Blocked work',
            creator: 'blocked-owner',
          ),
          _marker(
            id: 'visible-marker',
            artworkId: 'visible-work',
            title: 'Visible work',
          ),
        ],
        readBlockedAuthors: () async => {'blocked-owner'},
      ),
    ));
    await tester.pump();
    await tester.pump();

    expect(find.text('Current work'), findsNothing);
    expect(find.text('Blocked work'), findsNothing);
    expect(find.text('Visible work'), findsOneWidget);
  });

  testWidgets('R77: shows at most three nearby works', (tester) async {
    await tester.pumpWidget(_app(
      CloseByRow(
        artworkId: 'current-work',
        place: const LatLng(0, 0),
        onOpenWork: opened.add,
        readNearby: (_) async => [
          _marker(id: 'work-1', title: 'Work one'),
          _marker(id: 'work-2', title: 'Work two'),
          _marker(id: 'work-3', title: 'Work three'),
          _marker(id: 'work-4', title: 'Work four'),
        ],
        readBlockedAuthors: () async => <String>{},
      ),
    ));
    await tester.pump();
    await tester.pump();

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text && (widget.data?.startsWith('Work ') ?? false),
      ),
      findsNWidgets(3),
    );
  });

  testWidgets('on a phone the row runs off the window, not off the margin',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 21),
        child: CloseByRow(
          artworkId: 'current-work',
          place: const LatLng(0, 0),
          onOpenWork: opened.add,
          readNearby: (_) async => [
            _marker(id: 'work-1', title: 'Work one'),
            _marker(id: 'work-2', title: 'Work two'),
          ],
          readBlockedAuthors: () async => <String>{},
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();

    final cut = find.byWidgetPredicate(
        (widget) => widget is ClipRect && widget.clipper is SideBleedClipper);
    final box = tester.renderObject<RenderClipRect>(cut);
    final seen = MatrixUtils.transformRect(
        box.getTransformTo(null), box.clipper!.getClip(box.size));
    expect(seen.left, 0);
    expect(seen.right, 390);
    expect(
        tester.getRect(find.byKey(const Key('close-by-work-work-1'))).left, 21,
        reason: 'the first work stands on the margin');
  });

  testWidgets('R77: no photo uses the artwork drawing', (tester) async {
    await tester.pumpWidget(_app(
      CloseByRow(
        artworkId: 'current-work',
        place: const LatLng(0, 0),
        onOpenWork: opened.add,
        readNearby: (_) async => [_marker(id: 'near-work')],
        readBlockedAuthors: () async => <String>{},
      ),
    ));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('close-by-artwork-drawing-near-work')),
        findsOneWidget);
  });

  testWidgets('R77: a work close by opens, and is one button when read aloud',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(
      CloseByRow(
        artworkId: 'current-work',
        place: const LatLng(0, 0),
        onOpenWork: opened.add,
        readNearby: (_) async => [_marker(id: 'near-work', title: 'Blue eye')],
        readBlockedAuthors: () async => <String>{},
      ),
    ));
    await tester.pump();
    await tester.pump();

    expect(find.bySemanticsLabel(RegExp('Blue eye')), findsOneWidget);
    await tester.tap(find.byKey(const Key('close-by-work-near-work')));
    expect(opened, ['near-work']);
    semantics.dispose();
  });
}

Widget _app(Widget child, {Locale locale = const Locale('en')}) => MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

ArtMarker _marker({
  required String id,
  String? artworkId,
  String title = 'Mosaic work',
  String category = 'Mosaic',
  String creator = 'creator-1',
  LatLng? position,
}) =>
    ArtMarker(
      id: id,
      name: title,
      description: '',
      position: position ?? const LatLng(0, 0.001),
      artworkId: artworkId ?? id,
      type: ArtMarkerType.artwork,
      category: category,
      createdAt: DateTime.utc(2026),
      createdBy: creator,
    );
