import 'dart:async';
import 'dart:ui' as ui;

import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/user_profile_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop;
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/isometric_pulse.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// The loading sign stands on the profile's own edge. What did not load or is
/// gone is the page every kind of record has, on the family's reading edge.
void main() {
  const id = 'ColumnProfileWallet11111111111111111111';

  Future<Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>> open(
    WidgetTester tester, {
    required bool wide,
    required Size size,
    Brightness brightness = Brightness.light,
    double textScale = 1,
    String locale = 'en',
    bool inShell = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = ThemeProvider();
    final load = Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>.value(
        value: theme,
        child: MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: brightness == Brightness.dark
              ? theme.darkTheme
              : theme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: wide
              ? KubusIslandScope(
                  uprightInset:
                      inShell ? KubusIslandMetrics.uprightInset(size.width) : 0,
                  openPlaces: () {},
                  child: desktop.UserProfileScreen(
                      userId: id, initialCriticalPackageFuture: load.future),
                )
              : mobile.UserProfileScreen(
                  userId: id, initialCriticalPackageFuture: load.future),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    return load;
  }

  /// A tablet's page has no column to give the shell's menu: its columns stand
  /// in the room beside it.
  double reading(double width, {bool inShell = false}) {
    final beside = inShell && width < KubusGrid.desktopFrom
        ? KubusIslandMetrics.uprightInset(width)
        : 0.0;
    return KubusGrid.outside(width) +
        beside +
        KubusGrid.forWidth(width - beside).readingX;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  for (final spec in <(bool, Size, double)>[
    (false, const Size(390, 844), 21),
    (true, const Size(768, 900), 138),
    (true, const Size(1440, 900), 419),
  ]) {
    final (wide, size, left) = spec;
    final name = wide ? 'desktop ${size.width.toInt()}' : 'phone';

    testWidgets('$name failure says what happened and offers Retry',
        (tester) async {
      final load = await open(tester, wide: wide, size: size);
      load.complete(const PublicEntityTransientFailure(reason: 'offline'));
      await settle(tester);

      final title = find.text('This did not load.');
      expect(title, findsOneWidget);
      expect(tester.getTopLeft(title).dx, closeTo(reading(size.width), 1));
      // The family's failed read is one sentence and Retry, with no second
      // line under it.
      expect(find.text('Check the connection and try again.'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byIcon(Icons.link_off_outlined), findsNothing);
      // One head (R11): no "Profile" above the sentence.
      expect(find.text('Profile'), findsNothing);
      expect(find.byTooltip('Back'), findsOneWidget);
      final style = tester.widget<Text>(title).textSpan!.style!;
      // The heading of every record that did not load.
      final heading = KubusFamilyType.of(tester.element(title)).heading;
      expect(style.fontSize, heading.fontSize);
      expect(style.fontWeight, heading.fontWeight);
    });

    // R60.2: gone, private or unknown is the "Oops." page; no Retry.
    testWidgets('$name not found is the Oops page with the map',
        (tester) async {
      final load = await open(tester, wide: wide, size: size);
      load.complete(const PublicEntityNotFound());
      await settle(tester);

      final title = find.textContaining('no longer on', findRichText: true);
      expect(title, findsOneWidget);
      expect(tester.getTopLeft(title).dx, closeTo(reading(size.width), 1));
      expect(find.text('Open the map'), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.text('Profile'), findsNothing);
      expect(find.text('Retry'), findsNothing);
      expect(find.byIcon(Icons.person_off_outlined), findsNothing);
    });

    testWidgets('$name pushed: the Back every page uses', (tester) async {
      final load = await open(tester, wide: wide, size: size);
      load.complete(const PublicEntityNotFound());
      await settle(tester);
      final context = tester.element(find.text('Open the map'));
      const back = Key('page_back');
      unawaited(Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => wide
              ? const desktop.UserProfileScreen(userId: 'second-profile-wallet')
              : const mobile.UserProfileScreen(
                  userId: 'second-profile-wallet'))));
      await tester.pump();
      await settle(tester);
      // Exactly one Back while the next profile is read.
      expect(find.byTooltip('Back'), findsOneWidget);
      if (wide) {
        final square = tester.getRect(find.byKey(back));
        // From the desktop width the square stands on the gutter line, below
        // it the arrow does: its target reaches out around it.
        final grid = KubusGrid.forWidth(size.width);
        expect(
            square.left, closeTo(grid.gutter - (grid.isDesktop ? 0 : 12), 1));
        // The head of a phone or tablet page is one height, with the menu at
        // the bottom or without it.
        expect(square.top,
            closeTo(grid.isDesktop ? KubusFamilySquare.top : 21, 0.5));
        expect(square.width, greaterThanOrEqualTo(44));
        expect(square.height, greaterThanOrEqualTo(44));
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('$name loading mark stands in the same column, full strength',
        (tester) async {
      await open(tester, wide: wide, size: size, brightness: Brightness.dark);
      expect(find.byType(KubusPageLoading), findsOneWidget);
      final mark = find.byType(IsometricPulse);
      expect(tester.getTopLeft(mark).dx, closeTo(left, 1));
      expect(tester.widget<IsometricPulse>(mark).fullStrength, isTrue);
      // One head (R60): no title and no texture above the squares.
      expect(find.text('Profile'), findsNothing);
      expect(find.byType(KubusGlassAppBarBackdrop), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  // The loaded profile's own edge: it runs under the rail, and is centred on a
  // very wide window.
  for (final spec in <(bool, double, double)>[
    // A tablet's margin, where the loaded profile stands too.
    (false, 768, 40),
    (true, 900, 204),
    (true, 1440, 419),
    (true, 2560, 979),
  ]) {
    final (wide, width, left) = spec;
    testWidgets(
        '${wide ? 'shell' : 'phone page'} $width: loading keeps the '
        "profile's edge, what did not come the family's", (tester) async {
      for (final gone in [false, true]) {
        final load = await open(tester,
            wide: wide, size: Size(width, 900), inShell: wide);
        expect(tester.getTopLeft(find.byType(IsometricPulse)).dx,
            closeTo(left, 1));
        load.complete(gone
            ? const PublicEntityNotFound()
            : const PublicEntityTransientFailure(reason: 'offline'));
        await settle(tester);
        final words = gone
            ? find.textContaining('no longer on', findRichText: true)
            : find.text('This did not load.');
        expect(tester.getTopLeft(words).dx,
            closeTo(reading(width, inShell: wide), 1));
        if (wide) {
          for (final part in [
            words,
            if (gone) find.byType(KubusSquareTitle),
          ]) {
            expect(
              tester.getTopLeft(part).dx,
              greaterThanOrEqualTo(KubusIslandMetrics.uprightInset(width) - .5),
            );
          }
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }

  testWidgets('320 at text 2.0 in Slovene has no overflow', (tester) async {
    final load = await open(tester,
        wide: false, size: const Size(320, 568), textScale: 2, locale: 'sl');
    load.complete(const PublicEntityTransientFailure(reason: 'offline'));
    await settle(tester);
    expect(find.text('To se ni naložilo.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('full-strength pulse line vertices stay in their square',
      (tester) async {
    tester.view.physicalSize = const Size(200, 200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: Center(
        child: SizedBox.square(
          dimension: 80,
          child: IsometricPulse(fullStrength: true, animate: false),
        ),
      ),
    ));

    final drawing = find.descendant(
      of: find.byType(IsometricPulse),
      matching: find.byType(CustomPaint),
    );
    final customPaint = tester.widget<CustomPaint>(drawing);
    final size = tester.getSize(drawing);
    final canvas = _RecordingCanvas();
    customPaint.painter!.paint(canvas, size);

    expect(canvas.points, isNotEmpty);
    for (final point in canvas.points) {
      expect(point.dx, inInclusiveRange(0.0, size.width));
      expect(point.dy, inInclusiveRange(0.0, size.height));
    }
  });
}

class _RecordingCanvas implements ui.Canvas {
  final List<Offset> points = <Offset>[];

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) {
    points
      ..add(p1)
      ..add(p2);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
