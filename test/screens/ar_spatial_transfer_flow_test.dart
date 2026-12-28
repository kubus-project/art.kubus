import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';

void main() {
  testWidgets('retrySpatialTransfer reaches the remote privacy decision',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final capture = _ProcessingCapture();
    final node = _PairedComputeNode();
    addTearDown(capture.dispose);
    addTearDown(node.dispose);

    await pumpProductSurface(
      tester,
      child: const ARScreen(platformOverride: PlatformType.web),
      extraProviders: [
        ChangeNotifierProvider<PlatformProvider>.value(
          value: PlatformProvider(),
        ),
        ChangeNotifierProvider<SpatialCaptureProvider>.value(value: capture),
        ChangeNotifierProvider<KubusNodeProvider>.value(value: node),
      ],
    );
    final l10n = AppLocalizations.of(tester.element(find.byType(ARScreen)))!;
    final dynamic screen = tester.state(find.byType(ARScreen));
    final transfer = screen.retrySpatialTransfer() as Future<void>;
    await tester.pump();
    await tester.pumpAndSettle();

    expect(capture.retryCalls, 1);
    expect(find.text(l10n.spatialProcessNetworkAction), findsOneWidget);
    await tester.tap(find.text(l10n.spatialProcessNetworkAction));
    await tester.pumpAndSettle();

    expect(find.text(l10n.spatialRemotePrivacyTitle), findsOneWidget);
    expect(find.byType(KubusSquareButton), findsOneWidget);
    expect(find.widgetWithText(TextButton, l10n.commonCancel), findsOneWidget);
    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    await transfer;

    expect(capture.networkProcessingCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('retrySpatialTransfer reaches failure and offers a safe cancel',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final capture = _ProcessingCapture(failNetworkProcessing: true);
    final node = _PairedComputeNode();
    addTearDown(capture.dispose);
    addTearDown(node.dispose);

    final originalOnError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const ARScreen(platformOverride: PlatformType.web),
      extraProviders: [
        ChangeNotifierProvider<PlatformProvider>.value(
          value: PlatformProvider(),
        ),
        ChangeNotifierProvider<SpatialCaptureProvider>.value(value: capture),
        ChangeNotifierProvider<KubusNodeProvider>.value(value: node),
      ],
    );
    FlutterError.onError = originalOnError;
    await tester.pump();

    final l10n = AppLocalizations.of(tester.element(find.byType(ARScreen)))!;
    final dynamic screen = tester.state(find.byType(ARScreen));
    final transfer = screen.retrySpatialTransfer() as Future<void>;
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.spatialProcessNetworkAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.spatialRemotePrivacyConfirm));

    for (var index = 0;
        index < 12 && find.text(l10n.spatialFailedTitle).evaluate().isEmpty;
        index++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // The question before it is still leaving when the failure arrives.
    await tester.pumpAndSettle();
    expect(capture.networkProcessingCalls, 1);
    expect(find.text(l10n.spatialFailedTitle), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(Dialog), matching: find.byType(KubusSquareButton)),
        findsOneWidget,
        reason: 'one ink action in the dialog; the page keeps its own');
    expect(find.text(l10n.commonCancel), findsOneWidget);
    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    await transfer;

    expect(tester.takeException(), isNull);
  });
}

class _ProcessingCapture extends SpatialCaptureProvider {
  _ProcessingCapture({this.failNetworkProcessing = false});

  final bool failNetworkProcessing;
  int retryCalls = 0;
  int networkProcessingCalls = 0;

  @override
  Future<void> retryTransfer(KubusNodeProvider node) async {
    retryCalls++;
  }

  @override
  Future<void> processOnNetwork(
    KubusNodeProvider node,
    KubusComputeCandidate provider,
  ) async {
    networkProcessingCalls++;
    if (failNetworkProcessing) throw StateError('fake processing failure');
  }
}

class _PairedComputeNode extends KubusNodeProvider {
  _PairedComputeNode() : super(service: KubusNodeService(isWeb: false));

  @override
  bool get isPaired => true;

  @override
  Future<List<KubusComputeCandidate>> loadComputeCandidates({
    required int inputBytes,
    int minimumVramBytes = 0,
  }) async =>
      const [
        KubusComputeCandidate(
          nodeId: 'node-test',
          label: 'Test compute',
          encryptionPublicKey: 'fake-encryption-key',
          signingPublicKey: 'fake-signing-key',
          gpu: <String, dynamic>{},
          worker: <String, dynamic>{},
          reliability: <String, dynamic>{},
          queue: <String, dynamic>{},
          rankScore: 1,
        ),
      ];
}
