import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/providers/availability_operator_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/screens/node/add_node_screen.dart';
import 'package:art_kubus/screens/node/kubus_node_screen.dart';
import 'package:art_kubus/screens/node/node_pairing_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/node_state_presentation.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/node/node_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/node_fixtures.dart';

class _CountingNode extends FakeNode {
  _CountingNode({super.snapshot, super.state});

  int loads = 0;
  int refreshes = 0;

  @override
  Future<void> refresh() async => refreshes++;

  @override
  Future<void> loadOwnedNodes() async => loads++;
}

/// Connects when the test says so.
class _SlowlyConnected extends FakeNode {
  _SlowlyConnected()
      : super(snapshot: fullSnapshot, owned: const [
          {'label': 'Studio laptop', 'remoteAttachAvailable': true},
        ]);

  final Completer<void> connected = Completer<void>();
  int refreshes = 0;

  @override
  Future<void> attachOwnedNode(Map<String, dynamic> node) => connected.future;

  @override
  Future<void> refresh() async => refreshes++;
}

class _ReadingAgain extends FakeNode {
  _ReadingAgain()
      : super(snapshot: fullSnapshot, owned: const [
          {'label': 'Studio laptop'},
        ]);

  @override
  bool get loadingOwnedNodes => true;
}

class _AnsweredOperator extends AvailabilityOperatorProvider {
  @override
  final AvailabilityNodeStatusSnapshot nodeStatus =
      AvailabilityNodeStatusSnapshot.fromJson(
    statusJson: const <String, dynamic>{'status': 'online'},
    rewardsJson: const <String, dynamic>{},
  );
}

Future<void> _pump(
  WidgetTester tester,
  KubusNodeProvider node, {
  AvailabilityOperatorProvider? operator,
  Size size = const Size(1440, 2400),
}) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  tester.view.physicalSize = size;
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

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

KubusNodeJob _job(String type, Object? progress) => KubusNodeJob.fromJson(
    {'id': type, 'type': type, 'state': 'running', 'progress': progress});

void main() {
  tearDown(AccountIdentity.resetForTesting);

  testWidgets('a job with no reported progress has no bar and no percentage',
      (tester) async {
    final job = _job('spatial.reconstruct', null);
    expect(job.progress, isNull);
    await _pump(tester, FakeNode(snapshot: fullSnapshot, jobs: [job]));
    expect(find.text('Running'), findsOneWidget);
    // Only the storage measure.
    expect(find.byType(NodeSquareBar), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('3D capture, ')), findsNothing);
  });

  testWidgets('partial storage omits unknown used and available figures',
      (tester) async {
    const snapshot = KubusNodeSnapshot(
      status: <String, dynamic>{},
      capabilities: <Map<String, dynamic>>[],
      storage: <String, dynamic>{
        'repoBytes': 524288000,
        'storageMaxBytes': 1073741824,
      },
    );
    await _pump(
      tester,
      FakeNode(snapshot: snapshot),
      size: const Size(390, 1900),
    );
    final archive = find.byKey(const ValueKey<String>('cube:Archive'));
    if (archive.evaluate().isNotEmpty) {
      await tester.tap(archive);
      await _settle(tester);
    }
    expect(find.text('Available'), findsNothing);
    expect(find.byType(NodeSquareBar), findsNothing);
    expect(find.textContaining('0 B'), findsNothing);
  });

  test('the capture dialog draws no percentage the node did not report', () {
    final step = NodeStatePresentation.localJob(
        lookupAppLocalizations(const Locale('en')), 'running', null);
    expect(step.determinate, isFalse);
    expect(step.fraction, isNull);
    expect(step.stageIndex, 1);
  });

  testWidgets('a job is named by its type', (tester) async {
    await _pump(
      tester,
      FakeNode(snapshot: fullSnapshot, jobs: [
        _job('spatial.reconstruct', 0.2),
        _job('spatial.optimize', 0.2),
        _job('spatial.generate_preview', 0.2),
      ]),
    );
    expect(find.text('3D capture'), findsOneWidget);
    expect(find.text('3D optimisation'), findsOneWidget);
    expect(find.text('3D preview'), findsOneWidget);
  });

  testWidgets('Refresh reads the account\'s nodes again', (tester) async {
    final node = _CountingNode(snapshot: fullSnapshot);
    await _pump(tester, node);
    expect(node.loads, 1);
    await tester.tap(find.byKey(const ValueKey<String>('node_refresh_action')));
    await _settle(tester);
    expect(node.loads, 2);
  });

  testWidgets('a list already read stays while it is read again',
      (tester) async {
    await _pump(tester, _ReadingAgain());
    expect(find.text('Studio laptop'), findsOneWidget);
  });

  testWidgets('a Node that connects after the page was left changes nothing',
      (tester) async {
    final node = _SlowlyConnected();
    await _pump(tester, node);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(KubusNodeScreen)))!;
    await tester.tap(find.text(l10n.kubusNodeConfirmAction).first);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    final before = node.refreshes;
    node.connected.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(node.refreshes, before);
  });

  testWidgets('another account gets its own list read', (tester) async {
    AccountIdentity.setAccountKey('first');
    final node = _CountingNode(snapshot: fullSnapshot);
    await _pump(tester, node);
    expect(node.loads, 1);
    AccountIdentity.setAccountKey('second');
    AccountIdentity.notifyListenersChanged();
    await _settle(tester);
    expect(node.loads, 2);
  });

  test('a node list never crosses from one account to the next', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final answers = <Completer<http.Response>>[];
    BackendApiService().setHttpClient(MockClient((request) {
      if (!request.url.path.endsWith('/account/nodes')) {
        return Future.value(http.Response('{}', 404));
      }
      answers.add(Completer<http.Response>());
      return answers.last.future;
    }));
    http.Response list(String label) => http.Response(
        jsonEncode({
          'data': {
            'nodes': [
              {'label': label}
            ]
          }
        }),
        200);
    Future<void> sent(int count) async {
      for (var i = 0; i < 50 && answers.length < count; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(answers, hasLength(count));
    }

    final node = KubusNodeProvider();
    addTearDown(node.dispose);
    final first = node.loadOwnedNodes();
    await sent(1);
    answers[0].complete(list('First account'));
    await first;
    expect(node.ownedNodes.single['label'], 'First account');

    final slow = node.loadOwnedNodes();
    await sent(2);
    AccountIdentity.notifyListenersChanged();
    expect(node.ownedNodes, isEmpty);
    expect(node.loadingOwnedNodes, isFalse);

    final next = node.loadOwnedNodes();
    await sent(3);
    answers[2].complete(list('Second account'));
    await next;
    answers[1].complete(list('First account'));
    await slow;
    expect(node.ownedNodes.single['label'], 'Second account');
  });

  for (final width in const [900.0, 1100.0]) {
    testWidgets('at ${width.toInt()} the pair link opens the code page',
        (tester) async {
      await _pump(tester, FakeNode(snapshot: fullSnapshot),
          size: Size(width, 1500));
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey<String>('node_pair_link')),
          matching: find.byType(TextButton)));
      await _settle(tester);
      expect(find.byType(AddNodeScreen), findsOneWidget);
      expect(find.byType(NodePairingScreen), findsNothing);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasFocus, isTrue);
    });
  }

  for (final width in const [1200.0, 1280.0]) {
    testWidgets('at ${width.toInt()} Pair goes to the page\'s own code field',
        (tester) async {
      await _pump(tester, FakeNode(snapshot: fullSnapshot),
          size: Size(width, 1500));
      await tester.tap(find.byKey(const ValueKey<String>('cube:Pair')));
      await _settle(tester);
      expect(find.byType(NodePairingScreen), findsNothing);
      expect(find.byType(AddNodeScreen), findsNothing);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasFocus, isTrue);
    });
  }

  testWidgets('the nodes block points to the right', (tester) async {
    await _pump(
      tester,
      FakeNode(snapshot: fullSnapshot, owned: const [
        {'label': 'Studio laptop'},
      ]),
      size: const Size(390, 2400),
    );
    final chevron = tester
        .widgetList<KubusIcon>(find.byType(KubusIcon))
        .singleWhere((icon) => icon.glyph == KubusGlyph.chevron);
    expect(chevron.quarterTurns, 3);
  });

  testWidgets('before the first answer the page only says it is checking',
      (tester) async {
    await _pump(tester, FakeNode(state: KubusNodeConnectionState.unpaired));
    expect(find.text('Checking your node…'), findsOneWidget);
    expect(find.text('Node unavailable'), findsNothing);
    expect(find.text('Setup required'), findsNothing);
    expect(find.byType(NodeStatusLabel), findsNothing);
  });

  for (final state in const [
    KubusNodeConnectionState.error,
    KubusNodeConnectionState.unavailable,
  ]) {
    testWidgets('nothing read (${state.name}): no empty sections, try again',
        (tester) async {
      final node = _CountingNode(state: state);
      await _pump(tester, node,
          size: const Size(390, 1900),
          operator: AvailabilityOperatorProvider());
      expect(find.text('Node unavailable'), findsOneWidget);
      for (final gone in const [
        'Spatial processing',
        'Archive',
        'Graphics card',
        'Contribution',
      ]) {
        expect(find.text(gone), findsNothing, reason: gone);
      }
      expect(find.byKey(const ValueKey<String>('cube:Jobs')), findsNothing);
      expect(find.byKey(const ValueKey<String>('cube:Archive')), findsNothing);
      expect(find.byKey(const ValueKey<String>('cube:Nodes')), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Try again'));
      await _settle(tester);
      expect(node.refreshes, 1);
    });
  }

  testWidgets('no contribution is claimed before the network has answered',
      (tester) async {
    await _pump(tester, FakeNode(snapshot: fullSnapshot));
    expect(find.text('No verified contribution yet'), findsNothing);
    expect(find.text('Contribution'), findsNothing);
  });

  testWidgets('an empty contribution answer is said', (tester) async {
    await _pump(tester, FakeNode(snapshot: fullSnapshot),
        operator: _AnsweredOperator());
    expect(find.text('No verified contribution yet'),
        AppConfig.web3Enabled ? findsOneWidget : findsNothing);
  });

  test('Slovene has one word for a job', () {
    final sl = lookupAppLocalizations(const Locale('sl'));
    for (final words in [
      sl.kubusNodePauseRemoteJobs,
      sl.kubusNodeMaxRemoteJobs,
      sl.kubusNodeEmptyContributionBody,
      sl.kubusNodeVerifiedComputeCopy,
      sl.kubusNodeComputeBody,
      sl.kubusNodeOfferGpuBody,
      sl.kubusNodeRemoteJobsCompleted,
    ]) {
      expect(words, isNot(matches(RegExp('[Nn]alog'))));
      expect(words, matches(RegExp('[Oo]pravil')));
    }
  });

  testWidgets('a paired node never read is unreachable, not unconfigured',
      (tester) async {
    await _pump(
      tester,
      FakeNode(
        state: KubusNodeConnectionState.error,
        detail: KubusNodeConnectionDetail.pairedOffline,
      ),
    );
    expect(find.text('Node unavailable'), findsOneWidget);
    expect(find.text('Setup required'), findsNothing);
  });
}
