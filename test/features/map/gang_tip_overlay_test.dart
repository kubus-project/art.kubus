import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/map/gang_tip_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('tip has a spoken 44 px close and stays closed for the day',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    final anchor = ValueNotifier<Offset?>(const Offset(195, 590));
    final cardLayout = ValueNotifier<GangTipOverlayCardLayout?>(
      const GangTipOverlayCardLayout(
        selectionToken: 1,
        rect: Rect.fromLTWH(16, 650, 358, 160),
      ),
    );
    final showGang = ValueNotifier<bool>(true);
    final localDay = DateTime(2026, 12, 25);

    Widget frame(Key key) => MaterialApp(
          key: key,
          theme: theme.lightTheme,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                GangTipOverlay(
                  key: const ValueKey<String>('gang_tip:venue-1:1'),
                  venueId: 'venue-1',
                  selectionToken: 1,
                  text: 'No opening hours yet. I\'m closed most days myself.',
                  localDay: localDay,
                  buildingHeightPx: 160,
                  anchor: anchor,
                  cardLayout: cardLayout,
                  showGang: showGang,
                ),
              ],
            ),
          ),
        );

    await tester.pumpWidget(frame(const ValueKey<String>('first_open')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No opening hours yet.'), findsOneWidget);

    final close = find.byTooltip('Close');
    expect(close, findsOneWidget);
    expect(tester.getSize(close), const Size(44, 44));
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.textContaining('No opening hours yet.'), findsNothing);

    await tester.pumpWidget(frame(const ValueKey<String>('same_day_reopen')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No opening hours yet.'), findsNothing);

    anchor.dispose();
    cardLayout.dispose();
    showGang.dispose();
  });

  testWidgets('tip is a ground plate on the offset with 13px padding',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    final anchor = ValueNotifier<Offset?>(const Offset(195, 590));
    final cardLayout = ValueNotifier<GangTipOverlayCardLayout?>(
      const GangTipOverlayCardLayout(
        selectionToken: 1,
        rect: Rect.fromLTWH(16, 650, 358, 160),
      ),
    );
    final showGang = ValueNotifier<bool>(true);
    addTearDown(anchor.dispose);
    addTearDown(cardLayout.dispose);
    addTearDown(showGang.dispose);

    await tester.pumpWidget(MaterialApp(
      theme: theme.lightTheme,
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            GangTipOverlay(
              venueId: 'venue-1',
              selectionToken: 1,
              text: 'Tip',
              localDay: DateTime(2026, 12, 25),
              buildingHeightPx: 160,
              anchor: anchor,
              cardLayout: cardLayout,
              showGang: showGang,
            ),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final block = find.byType(KubusOffsetBlock);
    expect(block, findsOneWidget);
    final plate = find.descendant(of: block, matching: find.byType(ColoredBox));
    expect(plate, findsOneWidget);
    expect(
      tester.widget<ColoredBox>(plate).color,
      KubusFamilyColors.of(tester.element(plate)).ground,
    );
    expect(
      find.descendant(of: block, matching: find.byType(DecoratedBox)),
      findsNothing,
    );
    expect(
        tester.getRect(find.text('Tip')).left - tester.getRect(block).left, 13);
    final close = find.byTooltip('Close');
    expect(tester.getSize(close), const Size(44, 44));
    expect(tester.getRect(close).right, tester.getRect(block).right - 13);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.close,
      ),
      findsOneWidget,
    );
  });

  testWidgets('tip is omitted when its card occupies the clear space',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    final anchor = ValueNotifier<Offset?>(const Offset(195, 590));
    final cardLayout = ValueNotifier<GangTipOverlayCardLayout?>(
      const GangTipOverlayCardLayout(
        selectionToken: 2,
        rect: Rect.fromLTWH(16, 320, 358, 360),
      ),
    );
    final showGang = ValueNotifier<bool>(true);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme.lightTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              GangTipOverlay(
                venueId: 'venue-2',
                selectionToken: 2,
                text: 'No opening hours yet. I\'m closed most days myself.',
                localDay: DateTime(2026, 12, 25),
                buildingHeightPx: 160,
                anchor: anchor,
                cardLayout: cardLayout,
                showGang: showGang,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('No opening hours yet.'), findsNothing);
    anchor.dispose();
    cardLayout.dispose();
    showGang.dispose();
  });

  testWidgets('tip is omitted after the selected venue changes',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    final anchor = ValueNotifier<Offset?>(const Offset(195, 590));
    final cardLayout = ValueNotifier<GangTipOverlayCardLayout?>(
      const GangTipOverlayCardLayout(
        selectionToken: 1,
        rect: Rect.fromLTWH(16, 650, 358, 160),
      ),
    );
    final showGang = ValueNotifier<bool>(true);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme.lightTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              GangTipOverlay(
                venueId: 'venue-3',
                selectionToken: 2,
                text: 'No opening hours yet. I\'m closed most days myself.',
                localDay: DateTime(2026, 12, 25),
                buildingHeightPx: 160,
                anchor: anchor,
                cardLayout: cardLayout,
                showGang: showGang,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('No opening hours yet.'), findsNothing);
    anchor.dispose();
    cardLayout.dispose();
    showGang.dispose();
  });
}
