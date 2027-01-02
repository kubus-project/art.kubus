import 'dart:ui' show PointerDeviceKind, Tristate;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_map_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/map/cards/kubus_discovery_card.dart';
import 'package:art_kubus/widgets/map/discovery/kubus_discovery_path_card.dart';
import 'package:art_kubus/widgets/map/kubus_map_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapCard({
  required bool expanded,
  double overallProgress = 0.5,
  KubusDiscoveryExpansionDirection direction =
      KubusDiscoveryExpansionDirection.downward,
  List<Widget> taskRows = const [Text('Task A')],
  VoidCallback? onToggleExpanded,
  bool compactWhenCollapsed = false,
  String? compactProgressLabel,
}) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: KubusDiscoveryCard(
        overallProgress: overallProgress,
        expanded: expanded,
        taskRows: taskRows,
        expansionDirection: direction,
        onToggleExpanded: onToggleExpanded ?? () {},
        titleStyle: const TextStyle(fontSize: 14),
        percentStyle: const TextStyle(fontSize: 12),
        compactWhenCollapsed: compactWhenCollapsed,
        compactProgressLabel: compactProgressLabel,
      ),
    ),
  );
}

void main() {
  testWidgets('closed discovery path keeps its count without repeating percent',
      (tester) async {
    await tester.pumpWidget(_wrapCard(
      expanded: false,
      overallProgress: 0,
      compactWhenCollapsed: true,
      compactProgressLabel: '0/52',
    ));
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
        tester.element(find.byType(KubusDiscoveryPathCard)))!;

    expect(find.textContaining('0/52'), findsOneWidget);
    expect(find.text(l10n.commonPercentComplete(0)), findsNothing);

    await tester.pumpWidget(_wrapCard(
      expanded: true,
      overallProgress: 0,
      compactWhenCollapsed: true,
      compactProgressLabel: '0/52',
    ));
    await tester.pumpAndSettle();
    expect(find.text(l10n.mapDiscoveryPathTitle), findsOneWidget);
    expect(find.text('0/52'), findsNothing);
    expect(find.text(l10n.commonPercentComplete(0)), findsNothing);
  });

  testWidgets('discovery tooltip stays on hover and its name is spoken once',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_wrapCard(
      expanded: false,
      compactWhenCollapsed: true,
      compactProgressLabel: '6/57',
    ));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(KubusDiscoveryPathCard)),
    )!;
    final label = '${l10n.mapDiscoveryPathTitle}, 6/57';
    final control = find.bySemanticsLabel(label);
    expect(control, findsOneWidget,
        reason: 'the tooltip is the control\'s only accessible name');
    final semantics = tester.getSemantics(control);
    expect(semantics.label, label);
    expect(semantics.tooltip, isEmpty,
        reason: 'the same words must not be announced as a tooltip too');

    final tooltip = find.byWidgetPredicate(
      (widget) => widget is Tooltip && widget.message == label,
    );
    expect(tooltip, findsOneWidget);
    expect(tester.widget<Tooltip>(tooltip).excludeFromSemantics, isTrue);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(control));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(label), findsOneWidget,
        reason: 'the visual hover tooltip remains available');
    await mouse.removePointer();
    await tester.pump(const Duration(seconds: 1));
    handle.dispose();
  });

  testWidgets('discovery toggle speaks one progress label and its state',
      (tester) async {
    final handle = tester.ensureSemantics();
    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      for (final width in <double>[320, 390]) {
        var toggles = 0;
        Future<void> pump(bool expanded) async {
          tester.view.physicalSize = Size(width, 640);
          tester.view.devicePixelRatio = 1;
          await tester.pumpWidget(
            MaterialApp(
              locale: locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: KubusDiscoveryCard(
                  overallProgress: 0.11,
                  expanded: expanded,
                  taskRows: const [Text('Open discovery task')],
                  expansionDirection: KubusDiscoveryExpansionDirection.downward,
                  compactWhenCollapsed: true,
                  compactProgressLabel: '6/57',
                  onToggleExpanded: () => toggles++,
                  titleStyle: const TextStyle(fontSize: 14),
                  percentStyle: const TextStyle(fontSize: 12),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        final l10n = lookupAppLocalizations(locale);
        final controlLabel = '${l10n.mapDiscoveryPathTitle}, 6/57';
        await pump(false);
        final control = find.bySemanticsLabel(controlLabel);
        expect(control, findsOneWidget, reason: '$locale, $width collapsed');
        var data = tester.getSemantics(control);
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.flagsCollection.isExpanded, Tristate.isFalse);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(
            tester.getSemantics(control).flagsCollection.isFocused ==
                Tristate.isTrue,
            isTrue,
            reason: '$locale, $width is keyboard reachable');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(toggles, 1, reason: '$locale, $width Enter toggles once');

        await pump(true);
        final expandedControl = find.bySemanticsLabel(controlLabel);
        expect(expandedControl, findsOneWidget,
            reason: '$locale, $width expanded');
        data = tester.getSemantics(expandedControl);
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.flagsCollection.isExpanded, Tristate.isTrue);
        expect(find.text('Open discovery task'), findsOneWidget,
            reason: 'open tasks remain readable');
      }
    }
    handle.dispose();
    tester.view.reset();
  });

  testWidgets('discovery sits on a square offset with solid progress tiles',
      (tester) async {
    for (final expanded in [false, true]) {
      await tester.pumpWidget(_wrapCard(expanded: expanded));
      await tester.pumpAndSettle();
      final path = find.byType(KubusDiscoveryPathCard);
      expect(tester.widget<KubusDiscoveryPathCard>(path).surfaceRadius, 0);
      expect(find.descendant(of: path, matching: find.byType(ShaderMask)),
          findsNothing);
      expect(find.descendant(of: path, matching: find.byType(KubusOffsetBlock)),
          findsOneWidget);
    }
  });
  // The spoken node covers the whole card, so a walk with a screen reader on
  // cannot see that only the arrow answers a finger. These taps are real ones.
  testWidgets('the words of the card open and close it, its rows do not',
      (tester) async {
    var toggles = 0;
    await tester.pumpWidget(
        _wrapCard(expanded: false, onToggleExpanded: () => toggles++));
    final card = tester.getRect(find.byType(KubusDiscoveryPathCard));
    await tester.tapAt(card.centerLeft + const Offset(4, 0));
    expect(toggles, 1, reason: 'closed, every part of the card opens it');
    await tester.tap(find.byType(KubusMapChromeIconButton));
    expect(toggles, 2, reason: 'the arrow answers once');

    await tester.pumpWidget(
        _wrapCard(expanded: true, onToggleExpanded: () => toggles++));
    await tester.pumpAndSettle();
    await tester.tapAt(
        tester.getTopLeft(find.byType(KubusMapChromeIconButton)) +
            const Offset(-24, 24));
    expect(toggles, 3, reason: 'the heading closes it');
    await tester.tap(find.text('Task A'), warnIfMissed: false);
    expect(toggles, 3);
  });
  testWidgets('KubusDiscoveryCard renders task rows and toggle chip callbacks',
      (tester) async {
    var toggleChanged = false;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: KubusDiscoveryCard(
            overallProgress: 0.5,
            expanded: true,
            taskRows: const [
              Text('Task A'),
            ],
            onToggleExpanded: () {},
            titleStyle: const TextStyle(fontSize: 14),
            percentStyle: const TextStyle(fontSize: 12),
            toggleConfigs: [
              KubusDiscoveryToggleConfig(
                label: 'Travel',
                icon: Icons.travel_explore,
                value: false,
                onChanged: (value) => toggleChanged = value,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Task A'), findsOneWidget);
    await tester.tap(find.text('Travel'));
    await tester.pump();
    expect(toggleChanged, isTrue);
  });

  testWidgets('KubusDiscoveryCard expand button triggers callback',
      (tester) async {
    var expandTapped = 0;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: KubusDiscoveryCard(
            overallProgress: 0.2,
            expanded: false,
            taskRows: const [],
            onToggleExpanded: () => expandTapped += 1,
            titleStyle: const TextStyle(fontSize: 14),
            percentStyle: const TextStyle(fontSize: 12),
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pump();
    expect(expandTapped, 1);
  });

  testWidgets('downward chevron points down when collapsed, up when expanded',
      (tester) async {
    await tester.pumpWidget(_wrapCard(expanded: false));
    expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_up), findsNothing);

    await tester.pumpWidget(_wrapCard(expanded: true));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.keyboard_arrow_up), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_down), findsNothing);
  });

  testWidgets('upward chevron points up when collapsed, down when expanded',
      (tester) async {
    await tester.pumpWidget(
      _wrapCard(
        expanded: false,
        direction: KubusDiscoveryExpansionDirection.upward,
      ),
    );
    expect(find.byIcon(Icons.keyboard_arrow_up), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_down), findsNothing);

    await tester.pumpWidget(
      _wrapCard(
        expanded: true,
        direction: KubusDiscoveryExpansionDirection.upward,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_up), findsNothing);
  });

  testWidgets('collapsed card keeps a stable header and hides task rows',
      (tester) async {
    await tester.pumpWidget(
      _wrapCard(expanded: false, taskRows: const [Text('Hidden task')]),
    );
    await tester.pumpAndSettle();

    // Header card is always present.
    expect(find.byType(KubusDiscoveryPathCard), findsOneWidget);
    // The collapsed task area is sized to zero, so task rows are not shown.
    expect(find.text('Hidden task'), findsNothing);
  });

  testWidgets('expanded task rows show without layout exceptions',
      (tester) async {
    await tester.pumpWidget(
      _wrapCard(
        expanded: true,
        taskRows: const [Text('Task A'), Text('Task B')],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Task A'), findsOneWidget);
    expect(find.text('Task B'), findsOneWidget);
    expect(tester.getSize(find.text('Task A')).height, greaterThan(0));
  });

  testWidgets('responsive surface radius reaches the shared path card',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: KubusDiscoveryCard(
            overallProgress: 0.5,
            expanded: false,
            taskRows: const <Widget>[],
            onToggleExpanded: () {},
            titleStyle: const TextStyle(fontSize: 14),
            percentStyle: const TextStyle(fontSize: 12),
            surfaceRadius: KubusRadius.md,
          ),
        ),
      ),
    );

    final pathCard = tester.widget<KubusDiscoveryPathCard>(
      find.byType(KubusDiscoveryPathCard),
    );
    expect(pathCard.surfaceRadius, KubusRadius.md);
    expect(pathCard.glassPadding, const EdgeInsets.all(KubusSpacing.md));
  });

  testWidgets('mobile map header radius paints a flat rectangular surface',
      (tester) async {
    // Regression guard: the collapsed discovery module previously used a
    // hardcoded 18 and then KubusRadius.md (12), both of which read as a
    // capsule under the map search field. It now shares the search field's
    // header token.
    expect(KubusMapMetrics.headerSurfaceRadius, KubusRadius.sm);
    expect(KubusRadius.sm, 0);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: KubusDiscoveryCard(
              overallProgress: 0.5,
              expanded: false,
              compactWhenCollapsed: true,
              compactProgressLabel: '0/52',
              taskRows: const <Widget>[Text('Task A')],
              onToggleExpanded: () {},
              titleStyle: const TextStyle(fontSize: 14),
              percentStyle: const TextStyle(fontSize: 12),
              expandButtonSize: KubusHeaderMetrics.actionHitArea,
              glassPadding: const EdgeInsets.symmetric(
                horizontal: KubusSpacing.md,
                vertical: KubusSpacing.xs,
              ),
              surfaceRadius: KubusMapMetrics.headerSurfaceRadius,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The card paints one flat chrome surface (solid fill).
    final surface = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(KubusDiscoveryPathCard),
            matching: find.byWidgetPredicate(
              (w) => w is Container && w.decoration is BoxDecoration,
            ),
          )
          .first,
    );
    final decoration = surface.decoration! as BoxDecoration;
    expect(decoration.borderRadius, BorderRadius.circular(KubusRadius.sm));
    expect(decoration.boxShadow, isNull);

    // Wide, short bar — never a capsule — and the toggle keeps its 44px target.
    final size = tester.getSize(find.byType(KubusDiscoveryPathCard));
    expect(size.height, lessThan(size.width));
    expect(size.height, lessThan(KubusHeaderMetrics.actionHitArea * 1.5));
    expect(
      tester.getSize(find.byType(KubusMapChromeIconButton)).height,
      KubusHeaderMetrics.actionHitArea,
    );
  });

  testWidgets('compact Slovenian discovery header remains overflow-safe',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('sl'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            width: 280,
            child: KubusDiscoveryCard(
              overallProgress: 0.73,
              expanded: false,
              compactWhenCollapsed: true,
              compactProgressLabel: '11/15',
              taskRows: const <Widget>[],
              onToggleExpanded: () {},
              titleStyle: const TextStyle(fontSize: 14),
              percentStyle: const TextStyle(fontSize: 12),
              surfaceRadius: KubusRadius.md,
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(KubusDiscoveryPathCard), findsOneWidget);
  });
}
