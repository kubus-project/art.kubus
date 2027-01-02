import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/app_mode_unavailable_state.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:art_kubus/widgets/unavailable_entity_scaffold.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget home, {String language = 'en'}) => MaterialApp(
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

void main() {
  void view(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('limited mode says so in the reader\'s language (F10)',
      (tester) async {
    view(tester, const Size(390, 844));
    await tester.pumpWidget(_app(
        const Scaffold(
          body: AppModeUnavailableState(title: 'Sporočila'),
        ),
        language: 'sl'));
    expect(find.text('To trenutno ni na voljo.'), findsOneWidget);
    expect(find.textContaining('unavailable'), findsNothing);
  });

  testWidgets('its way to the map is the desktop shell\'s own', (tester) async {
    view(tester, const Size(1200, 900));
    final opened = <KubusPlace>[];
    await tester.pumpWidget(_app(DesktopShellScope(
      pushScreen: (_) {},
      popScreen: () {},
      navigateToRoute: (_) {},
      openPlace: opened.add,
      openNotifications: () {},
      openFunctionsPanel: (_, {content}) {},
      setFunctionsPanelContent: (_) {},
      closeFunctionsPanel: () {},
      canPop: false,
      child: const Scaffold(body: AppModeUnavailableState(title: 'Feed')),
    )));
    await tester.tap(find.text('Open the map'));
    await tester.pump();
    expect(opened, [KubusPlace.map]);
  });

  testWidgets(
      'a removed page: the word, the sentence and the map, and Back '
      'only where there is somewhere to go', (tester) async {
    view(tester, const Size(390, 844));
    var opened = 0;
    await tester.pumpWidget(_app(Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => Scaffold(
                body: PublicEntityNotFoundBody(onOpenMap: () => opened++)))),
        child: const Text('go'),
      ),
    )));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byType(KubusSquareTitle), findsOneWidget);
    await tester.tap(find.text('Open the map'));
    expect(opened, 1);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('go'), findsOneWidget);
  });

  // R65: under a rail that carries the page's Back the state draws none.
  for (final (name, state) in <(String, Widget)>[
    ('a removed page', const PublicEntityNotFoundBody()),
    ('limited mode', const AppModeUnavailableState(title: 'Feed')),
    (
      'a failed read',
      UnavailableEntityScaffold(
        reason: UnavailableEntityReason.loadFailed,
        place: KubusPlace.map,
        onRetry: () {},
      )
    ),
  ]) {
    for (final rail in [false, true]) {
      testWidgets('$name ${rail ? 'leaves Back to the rail' : 'has its Back'}',
          (tester) async {
        view(tester, rail ? const Size(1440, 900) : const Size(390, 844));
        await tester.pumpWidget(_app(Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => KubusIslandScope(
                    uprightInset: 0,
                    openPlaces: () {},
                    railHasBack: rail,
                    child: Scaffold(body: state)))),
            child: const Text('go'),
          ),
        )));
        await tester.tap(find.text('go'));
        await tester.pumpAndSettle();
        // The record's page has the arrow every page has.
        final back = state is UnavailableEntityScaffold
            ? find.byTooltip('Back')
            : find.text('Back');
        expect(back, rail ? findsNothing : findsOneWidget);
        if (rail && state is! UnavailableEntityScaffold) {
          expect(find.text('Open the map'), findsOneWidget);
        }
      });
    }
  }

  testWidgets('a gone record uses that page: no Retry, the map',
      (tester) async {
    view(tester, const Size(1440, 900));
    var opened = 0;
    await tester.pumpWidget(_app(UnavailableEntityScaffold(
      reason: UnavailableEntityReason.notFound,
      place: KubusPlace.map,
      onRetry: () {},
      onOpenMap: () => opened++,
    )));
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(UnavailableEntityScaffold)),
    )!;
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Event'), findsNothing);
    final sentence = find.text(l10n.publicEntityGoneReason);
    expect(sentence, findsOneWidget);
    expect(tester.getTopLeft(sentence).dx,
        closeTo(KubusGrid.forWidth(1440).readingX, 0.5));
    await tester.tap(find.text(l10n.commonOpenMap));
    expect(opened, 1);
  });

  testWidgets('a failed read keeps Retry, without a bare kind as heading',
      (tester) async {
    view(tester, const Size(390, 844));
    var retried = 0;
    await tester.pumpWidget(_app(UnavailableEntityScaffold(
      reason: UnavailableEntityReason.loadFailed,
      place: KubusPlace.map,
      onRetry: () => retried++,
    )));
    expect(find.text('Event'), findsNothing);
    expect(find.text('The page may be available in a moment.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(retried, 1);
  });

  testWidgets('an embedded failed record leaves Back and menu to its host',
      (tester) async {
    view(tester, const Size(800, 900));
    await tester.pumpWidget(_app(Scaffold(
      body: UnavailableEntityScaffold(
        reason: UnavailableEntityReason.loadFailed,
        place: KubusPlace.map,
        onRetry: () {},
        embedded: true,
      ),
    )));

    expect(find.byType(UnavailableEntityScaffold), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);
    expect(find.byType(KubusPhoneIsland), findsNothing);
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('The page may be available in a moment.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
