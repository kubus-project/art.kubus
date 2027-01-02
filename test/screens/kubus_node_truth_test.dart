import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/providers/availability_operator_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/screens/node/kubus_node_screen.dart';
import 'package:art_kubus/screens/node/node_pairing_screen.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/node_fixtures.dart';

Future<void> _pump(
  WidgetTester tester,
  KubusNodeProvider node, {
  AvailabilityOperatorProvider? operator,
}) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<KubusNodeProvider>.value(value: node),
        ChangeNotifierProvider<AvailabilityOperatorProvider>.value(
          value: operator ?? AvailabilityOperatorProvider(),
        ),
      ],
      child: const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: KubusNodeScreen(embedded: true),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('a figure the node did not report is left out, never zero',
      (tester) async {
    await _pump(
      tester,
      FakeNode(snapshot: const KubusNodeSnapshot(status: {}, capabilities: [])),
    );

    expect(find.text('0'), findsNothing);
    expect(find.text('0 B'), findsNothing);
    expect(find.textContaining('running'), findsNothing);
    expect(find.byType(LiquidGlassPanel), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a connection fault is a sentence, never the raw error',
      (tester) async {
    await _pump(
      tester,
      FakeNode(
        paired: false,
        state: KubusNodeConnectionState.error,
        error: 'SocketException: secret-host:4280 refused',
      ),
    );

    expect(find.textContaining('SocketException'), findsNothing);
    expect(find.textContaining('secret-host'), findsNothing);
  });

  testWidgets('a refused pairing is a plain sentence, never the raw error',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<KubusNodeProvider>.value(
        value: FakeNode(
          paired: false,
          pairFailure: StateError('refused for secret-pairing-key'),
        ),
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: NodePairingScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Enter code manually'));
    await tester.pump();
    await tester.enterText(
      find.byType(TextField),
      '{"endpoint":"http://node.local:4280","sessionId":"s","secret":"k"}',
    );
    await tester.tap(find.text('Pair kubus Node'));
    await tester.pump();
    await tester.tap(find.text('Connect'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text('We could not pair this node. Check the code and try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('secret-pairing-key'), findsNothing);
    expect(find.textContaining('StateError'), findsNothing);
  });

  testWidgets('before the node has answered, no standing is claimed',
      (tester) async {
    await _pump(
      tester,
      FakeNode(state: KubusNodeConnectionState.connecting),
    );

    expect(find.text('Setup required'), findsNothing);
    expect(find.textContaining('Connecting securely'), findsOneWidget);
  });

  testWidgets('the captures sentence names the one way they leave the node',
      (tester) async {
    await _pump(tester, FakeNode(snapshot: fullSnapshot));

    expect(find.textContaining('only if you choose network processing'),
        findsOneWidget);
    expect(find.textContaining('stay on this machine'), findsNothing);
  });

  testWidgets('a setting the node refuses says so without the raw error',
      (tester) async {
    await _pump(
      tester,
      FakeNode(snapshot: fullSnapshot, settings: fullSettings, failSave: true),
    );

    final offer = find.text('Offer your graphics card to others');
    await tester.ensureVisible(offer);
    await tester.tap(offer);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('StateError'), findsNothing);
    expect(find.textContaining('node-internal'), findsNothing);
    expect(find.text('The node did not save that setting. Try again.'),
        findsOneWidget);
  });

  testWidgets('a build without web3 shows no reward or settlement wording',
      (tester) async {
    await _pump(
      tester,
      FakeNode(snapshot: fullSnapshot, settings: fullSettings),
    );

    if (!AppConfig.web3Enabled) {
      for (final word in const [
        'KUB8',
        'Settlement',
        'reward',
        'Contribution'
      ]) {
        expect(find.textContaining(word), findsNothing, reason: word);
      }
    }
    expect(tester.takeException(), isNull);
  });
}
