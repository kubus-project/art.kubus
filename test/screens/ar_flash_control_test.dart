import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/providers/spatial_library_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/art/ar_chrome.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/services/camera_permission_coordinator.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/widgets/ar_marker_scanner.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_spatial_tracking_adapter.dart';
import '../support/spatial_page_test_harness.dart';

/// A scanner camera the test moves by hand.
class _Camera extends MobileScannerController {
  int toggles = 0;

  @override
  Future<void> toggleTorch() async => toggles++;

  void report(TorchState torch, {bool running = true}) => value = value
      .copyWith(isInitialized: true, isRunning: running, torchState: torch);
}

void main() {
  final l10n = AppLocalizationsEn();

  /// The AR screen in scan mode, with [camera] as the scanner's controller.
  Future<void> open(WidgetTester tester, _Camera camera) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (_) async => false,
    );
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
    // The scanner's own camera never finishes starting.
    for (final name in const ['method', 'event', 'deviceOrientation']) {
      final channel =
          MethodChannel('dev.steenbakker.mobile_scanner/scanner/$name');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => switch (call.method) {
          'state' => 1,
          'start' => Completer<Object?>().future,
          _ => null,
        },
      );
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null));
    }
    await tester.pumpWidget(spatialPageTestHarness(
      accountId: 'account-a',
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SpatialCaptureProvider()),
          ChangeNotifierProvider(create: (_) => SpatialLibraryProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider<PlatformProvider>.value(
              value: PlatformProvider()),
          ChangeNotifierProvider(create: (_) => ArtworkProvider()),
          ChangeNotifierProvider(
              create: (_) => WalletProvider(deferInit: true)),
          ChangeNotifierProvider(
            create: (_) =>
                KubusNodeProvider(service: KubusNodeService(isWeb: false)),
          ),
        ],
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: ARScreen(
            platformOverride: PlatformType.android,
            supportsArOverride: true,
            trackingAdapterForTesting: FakeSpatialTrackingAdapter(),
            permissionCoordinator: CameraPermissionCoordinator(
              checkStatus: () async => PermissionStatus.granted,
              request: () async => PermissionStatus.granted,
            ),
          ),
        ),
      ),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 25; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(milliseconds: 40));
      }
    }

    await settle();
    tester
        .widget<ARMarkerScanner>(find.byType(ARMarkerScanner))
        .onControllerReady!(camera);
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    debugDefaultTargetPlatformOverride = null;
  }

  ArStatusHeader header(WidgetTester tester) =>
      tester.widget<ArStatusHeader>(find.byType(ArStatusHeader));

  testWidgets('the bar offers flash only while the running camera has a light',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final camera = _Camera();
    await open(tester, camera);
    final button = find.descendant(
        of: find.byType(ArStatusHeader),
        matching: find.byTooltip(l10n.arToggleFlash));
    final icon = find.byWidgetPredicate(
        (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.flash);
    var toggles = 0;

    Future<void> expectControl({required bool? on}) async {
      await tester.pump();
      final there = on == null ? findsNothing : findsOneWidget;
      expect(button, there);
      expect(icon, there);
      expect(find.bySemanticsLabel(l10n.arToggleFlash), there);
      if (on == null) return;
      expect(header(tester).flashEnabled, on);
      expect(
        tester
            .getSemantics(find.bySemanticsLabel(l10n.arToggleFlash))
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      await tester.tap(button);
      expect(camera.toggles, ++toggles);
    }

    await expectControl(on: null);
    camera.report(TorchState.unavailable);
    await expectControl(on: null);
    camera.report(TorchState.off);
    await expectControl(on: false);
    camera.report(TorchState.on);
    await expectControl(on: true);
    camera.report(TorchState.off, running: false);
    await expectControl(on: null);

    semantics.dispose();
    await close(tester);
  });

  testWidgets('the open settings sheet follows the camera that has a light',
      (tester) async {
    final semantics = tester.ensureSemantics();
    // Already running when it is handed over: it reports nothing more.
    final camera = _Camera()..report(TorchState.off);
    await open(tester, camera);
    expect(header(tester).onToggleFlash, isNotNull);

    await tester.tap(find.byTooltip(l10n.arMoreActions));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.arOpenArSettings));
    await tester.pumpAndSettle();

    final row = find.text(l10n.arFlashControlTitle);
    var toggles = 0;

    Future<void> expectControl({required bool? on}) async {
      await tester.pump();
      final there = on == null ? findsNothing : findsOneWidget;
      expect(row, there);
      expect(find.byType(KubusCheckSquare), there);
      expect(find.bySemanticsLabel(l10n.arFlashControlTitle), there);
      expect(header(tester).onToggleFlash, on == null ? isNull : isNotNull);
      if (on == null) return;
      expect(header(tester).flashEnabled, on);
      expect(
          tester.widget<KubusCheckSquare>(find.byType(KubusCheckSquare)).value,
          on);
      expect(
        find.descendant(
            of: find.byType(KubusCheckSquare),
            matching: find.byType(KubusIcon)),
        on ? findsOneWidget : findsNothing,
      );
      expect(
        tester
            .getSemantics(find.bySemanticsLabel(l10n.arFlashControlTitle))
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      await tester.tap(row);
      expect(camera.toggles, ++toggles);
    }

    await expectControl(on: false);
    camera.report(TorchState.unavailable);
    await expectControl(on: null);
    camera.report(TorchState.off);
    await expectControl(on: false);
    camera.report(TorchState.on);
    await expectControl(on: true);
    camera.report(TorchState.off, running: false);
    await expectControl(on: null);

    semantics.dispose();
    await close(tester);
  });
}
