import 'dart:async';

import 'package:art_kubus/core/place_navigation.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_registry.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/widgets/creator/flat/unsaved_guard.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('after Leave, the pages under the asking one go too',
      (tester) async {
    final opened = <KubusPlace>[];
    late BuildContext shell;
    late BuildContext top;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: DesktopShellScope(
        pushScreen: (_) {},
        popScreen: () {},
        navigateToRoute: (_) {},
        openPlace: opened.add,
        openNotifications: () {},
        openFunctionsPanel: (_, {content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: false,
        child: Builder(builder: (context) {
          shell = context;
          DesktopShellRegistry.instance.register(context);
          return const Scaffold(body: Text('shell'));
        }),
      ),
    ));
    addTearDown(() => DesktopShellRegistry.instance.unregister(shell));

    Future<void> push(Widget page) async {
      unawaited(Navigator.of(shell)
          .push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: page))));
      await tester.pumpAndSettle();
    }

    await push(const Text('upload'));
    await push(CreatorUnsavedGuard(
      dirty: true,
      child: Builder(builder: (context) {
        top = context;
        return const Text('review');
      }),
    ));

    unawaited(openPlaceOverShell(top, KubusPlace.map));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();

    expect(opened, <KubusPlace>[KubusPlace.map]);
    expect(find.text('upload', skipOffstage: false), findsNothing);
    expect(find.text('shell'), findsOneWidget);
  });
}
