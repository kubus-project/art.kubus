import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Review 3 of the shared parts: each case presses the real control.
Widget _app(Widget home) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

Future<BuildContext> _page(WidgetTester tester) async {
  await tester.pumpWidget(_app(const Scaffold(body: Text('page'))));
  return tester.element(find.text('page'));
}

void main() {
  testWidgets('the gone page opens the map inside the desktop shell',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final places = <KubusPlace>[];
    var wentBack = 0;
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => MainTabProvider(),
      child: _app(Builder(
        builder: (context) => DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openPlace: places.add,
          openNotifications: () {},
          openFunctionsPanel: (_, {content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: true,
          child: const Scaffold(body: PublicEntityNotFoundBody()),
        ),
      )),
    ));
    // The shell's page stack: the gone page stands on a history entry.
    ModalRoute.of(tester.element(find.byType(PublicEntityNotFoundBody)))!
        .addLocalHistoryEntry(LocalHistoryEntry(onRemove: () => wentBack++));
    await tester.pumpAndSettle();
    final l10n = lookupAppLocalizations(const Locale('en'));
    await tester.tap(find.text(l10n.commonOpenMap));
    await tester.pumpAndSettle();
    expect(places, [KubusPlace.map]);
    expect(wentBack, 0, reason: 'the map button is not Back');
  });

  testWidgets('a tap outside a shared dialog keeps the typed text',
      (tester) async {
    final page = await _page(tester);
    final closed = <Object?>[];
    showKubusDialog<void>(
      context: page,
      builder: (_) => const KubusAlertDialog(
        title: Text('New conversation'),
        content: TextField(),
      ),
    ).then(closed.add);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Friday walk');
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('Friday walk'), findsOneWidget);
    expect(closed, isEmpty);
    // Escape still closes it, as before.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Friday walk'), findsNothing);
  });

  for (final covered in [false, true]) {
    testWidgets(
        'a standing notice that ended ${covered ? 'while covered' : 'in view'} '
        'does not return with the next sign-out', (tester) async {
      final page = await _page(tester);
      final signedOut = ValueNotifier(true);
      addTearDown(signedOut.dispose);
      final messenger = ScaffoldMessenger.of(page);
      messenger.showKubusSnackBar(
        const SnackBar(content: Text('not restored')),
        standing: KubusNoticeCondition(
            changes: signedOut, holds: () => signedOut.value),
      );
      await tester.pumpAndSettle();
      if (covered) {
        messenger.showKubusSnackBar(const SnackBar(content: Text('copied')));
        await tester.pumpAndSettle();
      }
      signedOut.value = false;
      await tester.pumpAndSettle();
      signedOut.value = true;
      await tester.pumpAndSettle();
      messenger.showKubusSnackBar(const SnackBar(content: Text('saved')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('not restored'), findsNothing);
    });
  }
}
