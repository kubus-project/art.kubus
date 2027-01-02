import 'dart:async';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/spatial_capture_target.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/providers/spatial_library_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/screens/spatial/spatial_capture_launch.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/spatial_capture_store.dart';
import 'package:art_kubus/services/spatial_library_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../spatial/spatial_test_fixtures.dart';

/// Waits for [done] while the test's own clock and the real one both move.
Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 60 && !done(); i++) {
    await tester.pump(const Duration(milliseconds: 10));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
  }
  expect(done(), isTrue);
}

/// A desktop host gets an honest unsupported page with no camera dialog.
Future<void> _waitForNoArPage(WidgetTester tester) async {
  await tester.pumpAndSettle();
  final l10n = AppLocalizations.of(tester.element(find.byType(ARScreen)))!;
  expect(find.text(l10n.arUnsupportedHeading), findsOneWidget);
  expect(find.byType(Dialog), findsNothing);
}

/// "Continue capture" on the AR screen reaches only the reader's own record.
void main() {
  late Directory root;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    root = await Directory.systemTemp.createTemp('kubus_ar_continue_');
    signInSpatialAccount('account-a', 'wallet-a');
  });

  tearDown(() async {
    signOutSpatialAccount();
    if (await root.exists()) await root.delete(recursive: true);
  });

  testWidgets('Continue capture does nothing after the account changes',
      (tester) async {
    // A desktop host has no AR, so the screen stays off the camera.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    // The screen's plugins have no host here; they answer nothing.
    for (final name in <String>[
      'flutter.baseflow.com/permissions/methods',
    ]) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(name),
        (_) async => null,
      );
    }
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );

    final store = SpatialLibraryStore(root: Directory('${root.path}/library'));
    final library = SpatialLibraryProvider(store: store);
    addTearDown(library.dispose);
    // Built and used in real time: its saves wait on real files.
    late final SpatialCaptureProvider capture;
    final record = (await tester.runAsync(() async {
      capture = SpatialCaptureProvider(
        policy: eagerPolicy,
        storageRoot: Directory('${root.path}/captures'),
        libraryStore: store,
      );
      await capture.begin(
        target: const SpatialCaptureTarget(artworkId: 'art-1'),
        capturedBy: 'wallet-a',
      );
      await pushOrbit(capture, count: 26);
      return capture.finish();
    }))!;
    addTearDown(capture.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SpatialCaptureProvider>.value(value: capture),
          ChangeNotifierProvider<SpatialLibraryProvider>.value(value: library),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider<PlatformProvider>.value(
              value: PlatformProvider()),
          ChangeNotifierProvider(create: (_) => ArtworkProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
          ChangeNotifierProvider(create: (_) => CollabProvider()),
          ChangeNotifierProvider(
              create: (_) => WalletProvider(deferInit: true)),
          ChangeNotifierProvider(
            create: (_) =>
                KubusNodeProvider(service: KubusNodeService(isWeb: false)),
          ),
        ],
        child: const MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: ARScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    final dynamic screen = tester.state(find.byType(ARScreen));
    final request = SpatialCaptureLaunchRequest.continueCapture(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      localSpatialId: record.localSpatialId,
    );
    Future<void> apply() async {
      await tester.runAsync(() async {
        await screen.applyLaunchRequest(request);
      });
      await tester.pump();
    }

    signInSpatialAccount('account-b', 'wallet-b');
    await apply();
    expect(capture.state, isNot(SpatialCaptureState.paused));
    expect(capture.frameCount, 0);

    // The same request under its own account reaches the record.
    signInSpatialAccount('account-a', 'wallet-a');
    await apply();
    expect(capture.state, SpatialCaptureState.paused);
    expect(capture.frameCount, 26);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    debugDefaultTargetPlatformOverride = null;
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('recovery checks the new account after its dialog closes',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final store = SpatialLibraryStore(root: Directory('${root.path}/library'));
    final library = SpatialLibraryProvider(store: store);
    addTearDown(library.dispose);
    final capture = _AccountRecoveryCapture(
      candidates: <String, InterruptedSpatialCapture>{
        'account-a': InterruptedSpatialCapture(
          captureId: 'capture-a',
          directory: Directory('${root.path}/capture-a'),
          startedAt: DateTime.utc(2026, 12, 24),
          sampleCount: 1,
          transferred: false,
          state: SpatialCaptureDirectoryState.capturing,
          ownerAccountId: 'account-a',
        ),
        'account-b': InterruptedSpatialCapture(
          captureId: 'capture-b',
          directory: Directory('${root.path}/capture-b'),
          startedAt: DateTime.utc(2026, 12, 24),
          sampleCount: 2,
          transferred: false,
          state: SpatialCaptureDirectoryState.capturing,
          ownerAccountId: 'account-b',
        ),
      },
    );
    addTearDown(capture.dispose);

    for (final name in <String>['flutter.baseflow.com/permissions/methods']) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(name),
        (_) async => null,
      );
    }
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SpatialCaptureProvider>.value(value: capture),
          ChangeNotifierProvider<SpatialLibraryProvider>.value(value: library),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider<PlatformProvider>.value(
              value: PlatformProvider()),
          ChangeNotifierProvider(create: (_) => ArtworkProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
          ChangeNotifierProvider(create: (_) => CollabProvider()),
          ChangeNotifierProvider(
              create: (_) => WalletProvider(deferInit: true)),
          ChangeNotifierProvider(
            create: (_) =>
                KubusNodeProvider(service: KubusNodeService(isWeb: false)),
          ),
        ],
        child: const MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: ARScreen(),
        ),
      ),
    );
    await _waitForNoArPage(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ARScreen)),
    )!;
    final dynamic screen = tester.state(find.byType(ARScreen));
    final firstOffer =
        screen.checkInterruptedCaptureRecoveryForTesting() as Future<void>;
    await tester.pumpAndSettle();
    expect(find.text(l10n.spatialRecoveryBody(1)), findsOneWidget);

    signInSpatialAccount('account-b', 'wallet-b');
    await tester.pumpAndSettle();

    expect(find.text(l10n.spatialRecoveryTitle), findsOneWidget);
    expect(find.text(l10n.spatialRecoveryBody(2)), findsOneWidget);
    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    await firstOffer;

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    signOutSpatialAccount();
    debugDefaultTargetPlatformOverride = null;
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('an unreadable picture leaves the account recovery check open',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final store = SpatialLibraryStore(root: Directory('${root.path}/library'));
    final library = SpatialLibraryProvider(store: store);
    addTearDown(library.dispose);
    final capture = _AccountRecoveryCapture(
      candidates: <String, InterruptedSpatialCapture>{
        'account-a': InterruptedSpatialCapture(
          captureId: 'capture-a',
          directory: Directory('${root.path}/capture-a'),
          startedAt: DateTime.utc(2026, 12, 24),
          sampleCount: 0,
          picturesReadable: false,
          transferred: false,
          state: SpatialCaptureDirectoryState.capturing,
          ownerAccountId: 'account-a',
        ),
      },
    );
    addTearDown(capture.dispose);

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (_) async => null,
    );
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SpatialCaptureProvider>.value(value: capture),
          ChangeNotifierProvider<SpatialLibraryProvider>.value(value: library),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider<PlatformProvider>.value(
              value: PlatformProvider()),
          ChangeNotifierProvider(create: (_) => ArtworkProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
          ChangeNotifierProvider(create: (_) => CollabProvider()),
          ChangeNotifierProvider(
              create: (_) => WalletProvider(deferInit: true)),
          ChangeNotifierProvider(
            create: (_) => KubusNodeProvider(
              service: KubusNodeService(isWeb: false),
            ),
          ),
        ],
        child: const MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: ARScreen(),
        ),
      ),
    );
    await _waitForNoArPage(tester);

    final dynamic screen = tester.state(find.byType(ARScreen));
    if (capture.scanAttempts == 0) {
      await screen.checkInterruptedCaptureRecoveryForTesting();
    }
    await tester.pumpAndSettle();
    expect(capture.scanAttempts, 1);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ARScreen)),
    )!;
    expect(find.text(l10n.spatialRecoveryTitle), findsNothing);

    capture.candidates['account-a'] = InterruptedSpatialCapture(
      captureId: 'capture-a',
      directory: Directory('${root.path}/capture-a'),
      startedAt: DateTime.utc(2026, 12, 24),
      sampleCount: 1,
      transferred: false,
      state: SpatialCaptureDirectoryState.capturing,
      ownerAccountId: 'account-a',
    );
    unawaited(
      screen.checkInterruptedCaptureRecoveryForTesting() as Future<void>,
    );
    await tester.pumpAndSettle();
    expect(capture.scanAttempts, 2);
    expect(find.text(l10n.spatialRecoveryBody(1)), findsOneWidget);

    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    signOutSpatialAccount();
    debugDefaultTargetPlatformOverride = null;
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets(
      'a pending account switch leaves recovery armed for the new account',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final store = SpatialLibraryStore(root: Directory('${root.path}/library'));
    final library = SpatialLibraryProvider(store: store);
    addTearDown(library.dispose);
    final capture = _AccountRecoveryCapture(
      candidates: <String, InterruptedSpatialCapture>{
        'account-a': InterruptedSpatialCapture(
          captureId: 'capture-a',
          directory: Directory('${root.path}/capture-a'),
          startedAt: DateTime.utc(2026, 12, 24),
          sampleCount: 1,
          transferred: false,
          state: SpatialCaptureDirectoryState.capturing,
          ownerAccountId: 'account-a',
        ),
        'account-b': InterruptedSpatialCapture(
          captureId: 'capture-b',
          directory: Directory('${root.path}/capture-b'),
          startedAt: DateTime.utc(2026, 12, 24),
          sampleCount: 2,
          transferred: false,
          state: SpatialCaptureDirectoryState.capturing,
          ownerAccountId: 'account-b',
        ),
      },
    )
      ..firstScanStarted = Completer<void>()
      ..firstScanRelease = Completer<void>()
      ..firstScanCompleted = Completer<void>();
    addTearDown(capture.dispose);

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (_) async => null,
    );
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
    const secureChannel =
        MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final secure = <String, String>{};
    final pendingToken = spatialSessionToken('account-b', wallet: 'wallet-b');
    final secureWriteStarted = Completer<void>();
    final releaseSecureWrite = Completer<void>();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      secureChannel,
      (call) async {
        final arguments = call.arguments as Map;
        final key = arguments['key'] as String;
        switch (call.method) {
          case 'write':
            final value = arguments['value'] as String;
            if (value == pendingToken) {
              secureWriteStarted.complete();
              await releaseSecureWrite.future;
            }
            secure[key] = value;
            return null;
          case 'read':
            return secure[key];
          case 'delete':
            secure.remove(key);
            return null;
          default:
            return null;
        }
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(secureChannel, null),
    );
    BackendApiService().resetCredentialStoreForTesting();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SpatialCaptureProvider>.value(value: capture),
          ChangeNotifierProvider<SpatialLibraryProvider>.value(value: library),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider<PlatformProvider>.value(
              value: PlatformProvider()),
          ChangeNotifierProvider(create: (_) => ArtworkProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
          ChangeNotifierProvider(create: (_) => CollabProvider()),
          ChangeNotifierProvider(
              create: (_) => WalletProvider(deferInit: true)),
          ChangeNotifierProvider(
            create: (_) =>
                KubusNodeProvider(service: KubusNodeService(isWeb: false)),
          ),
        ],
        child: const MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: ARScreen(),
        ),
      ),
    );
    await _waitForNoArPage(tester);
    final dynamic screen = tester.state(find.byType(ARScreen));
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ARScreen)),
    )!;
    unawaited(
      screen.checkInterruptedCaptureRecoveryForTesting() as Future<void>,
    );
    await _until(tester, () => capture.firstScanStarted!.isCompleted);

    final api = BackendApiService();
    var signedIn = false;
    unawaited(api.setAuthToken(pendingToken).then((_) => signedIn = true));
    await _until(tester, () => secureWriteStarted.isCompleted);
    expect(api.hasPendingAccountSwitch, isTrue);

    capture.firstScanRelease!.complete();
    await _until(tester, () => capture.firstScanCompleted!.isCompleted);
    await screen.checkInterruptedCaptureRecoveryForTesting();
    expect(capture.scanAttempts, 1);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(l10n.spatialRecoveryTitle), findsNothing);

    releaseSecureWrite.complete();
    await _until(tester, () => signedIn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(capture.scanAttempts, 2);
    expect(find.text(l10n.spatialRecoveryBody(2)), findsOneWidget);

    await tester.tap(find.text(l10n.commonCancel));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await screen.checkInterruptedCaptureRecoveryForTesting();
    expect(capture.scanAttempts, 2);
    expect(find.text(l10n.spatialRecoveryTitle), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    signOutSpatialAccount();
    debugDefaultTargetPlatformOverride = null;
  }, timeout: const Timeout(Duration(seconds: 60)));

  for (final returns in [true, false]) {
    testWidgets(
        'a failed recovery scan is tried again '
        '${returns ? 'when AR becomes active' : 'while AR stays in view'}',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final store =
          SpatialLibraryStore(root: Directory('${root.path}/library'));
      final library = SpatialLibraryProvider(store: store);
      addTearDown(library.dispose);
      final capture = _AccountRecoveryCapture(
        candidates: <String, InterruptedSpatialCapture>{
          'account-a': InterruptedSpatialCapture(
            captureId: 'capture-a',
            directory: Directory('${root.path}/capture-a'),
            startedAt: DateTime.utc(2026, 12, 24),
            sampleCount: 1,
            transferred: false,
            state: SpatialCaptureDirectoryState.capturing,
            ownerAccountId: 'account-a',
          ),
        },
      )
        ..failFirstScan = true
        ..firstScanCompleted = Completer<void>();
      addTearDown(capture.dispose);

      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'),
        (_) async => null,
      );
      tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (_) async =>
            const StandardMessageCodec().encodeMessage(<Object?>[null]),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SpatialCaptureProvider>.value(
                value: capture),
            ChangeNotifierProvider<SpatialLibraryProvider>.value(
                value: library),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider<PlatformProvider>.value(
                value: PlatformProvider()),
            ChangeNotifierProvider(create: (_) => ArtworkProvider()),
            ChangeNotifierProvider(create: (_) => ProfileProvider()),
            ChangeNotifierProvider(create: (_) => NotificationProvider()),
            ChangeNotifierProvider(create: (_) => CollabProvider()),
            ChangeNotifierProvider(
                create: (_) => WalletProvider(deferInit: true)),
            ChangeNotifierProvider(
              create: (_) =>
                  KubusNodeProvider(service: KubusNodeService(isWeb: false)),
            ),
          ],
          child: const MaterialApp(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: ARScreen(),
          ),
        ),
      );
      await _waitForNoArPage(tester);
      final dynamic screen = tester.state(find.byType(ARScreen));
      if (capture.scanAttempts == 0) {
        unawaited(
          screen.checkInterruptedCaptureRecoveryForTesting() as Future<void>,
        );
      }
      await _until(tester, () => capture.firstScanCompleted!.isCompleted);
      await tester.pump();
      expect(capture.scanAttempts, 1);

      if (returns) {
        screen.didChangeAppLifecycleState(AppLifecycleState.resumed);
      } else {
        await tester.pump(const Duration(seconds: 5));
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ARScreen)),
      )!;
      expect(capture.scanAttempts, 2);
      expect(find.text(l10n.spatialRecoveryBody(1)), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      signOutSpatialAccount();
      debugDefaultTargetPlatformOverride = null;
    }, timeout: const Timeout(Duration(seconds: 60)));
  }

  for (final (midScan, fails) in [
    (false, false),
    (true, false),
    (true, true),
  ]) {
    testWidgets(
        'the offer waits until a sheet '
        '${midScan ? 'opened during ${fails ? 'a failed' : 'the'} look' : 'already open'} is closed',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final store =
          SpatialLibraryStore(root: Directory('${root.path}/library'));
      final library = SpatialLibraryProvider(store: store);
      addTearDown(library.dispose);
      final capture = _AccountRecoveryCapture(
        candidates: <String, InterruptedSpatialCapture>{
          'account-a': InterruptedSpatialCapture(
            captureId: 'capture-a',
            directory: Directory('${root.path}/capture-a'),
            startedAt: DateTime.utc(2026, 12, 24),
            sampleCount: 1,
            transferred: false,
            state: SpatialCaptureDirectoryState.capturing,
            ownerAccountId: 'account-a',
          ),
        },
      )
        ..failFirstScan = fails
        ..firstScanStarted = Completer<void>()
        ..firstScanRelease = Completer<void>()
        ..firstScanCompleted = Completer<void>();
      addTearDown(capture.dispose);

      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'),
        (_) async => null,
      );
      tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (_) async =>
            const StandardMessageCodec().encodeMessage(<Object?>[null]),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SpatialCaptureProvider>.value(
                value: capture),
            ChangeNotifierProvider<SpatialLibraryProvider>.value(
                value: library),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider<PlatformProvider>.value(
                value: PlatformProvider()),
            ChangeNotifierProvider(create: (_) => ArtworkProvider()),
            ChangeNotifierProvider(create: (_) => ProfileProvider()),
            ChangeNotifierProvider(create: (_) => NotificationProvider()),
            ChangeNotifierProvider(create: (_) => CollabProvider()),
            ChangeNotifierProvider(
                create: (_) => WalletProvider(deferInit: true)),
            ChangeNotifierProvider(
              create: (_) =>
                  KubusNodeProvider(service: KubusNodeService(isWeb: false)),
            ),
          ],
          child: const MaterialApp(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: ARScreen(),
          ),
        ),
      );
      await _waitForNoArPage(tester);
      final dynamic screen = tester.state(find.byType(ARScreen));
      final page = tester.element(find.byType(ARScreen));
      final l10n = AppLocalizations.of(page)!;
      Future<void> openSheet() async {
        unawaited(showModalBottomSheet<void>(
            context: page, builder: (_) => const Text('a sheet')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      if (!midScan) await openSheet();
      unawaited(
        screen.checkInterruptedCaptureRecoveryForTesting() as Future<void>,
      );
      await tester.pump();
      expect(capture.scanAttempts, midScan ? 1 : 0);
      if (midScan) await openSheet();
      capture.firstScanRelease!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(l10n.spatialRecoveryTitle), findsNothing);

      Navigator.of(page).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('a sheet'), findsNothing);
      expect(find.text(l10n.spatialRecoveryBody(1)), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      signOutSpatialAccount();
      debugDefaultTargetPlatformOverride = null;
    }, timeout: const Timeout(Duration(seconds: 60)));
  }
}

class _AccountRecoveryCapture extends SpatialCaptureProvider {
  _AccountRecoveryCapture({required this.candidates})
      : super(policy: eagerPolicy);

  final Map<String, InterruptedSpatialCapture> candidates;
  Completer<void>? firstScanStarted;
  Completer<void>? firstScanRelease;
  Completer<void>? firstScanCompleted;
  bool failFirstScan = false;
  int scanAttempts = 0;

  @override
  Future<List<InterruptedSpatialCapture>> findRecoverable({
    required String capturedBy,
    Set<String> alsoCapturedBy = const <String>{},
  }) async {
    scanAttempts++;
    try {
      if (scanAttempts == 1) {
        if (firstScanStarted != null && !firstScanStarted!.isCompleted) {
          firstScanStarted!.complete();
        }
        await firstScanRelease?.future;
        if (failFirstScan) throw StateError('synthetic recovery scan failure');
      }
      final candidate = candidates[AccountIdentity.accountKey];
      return candidate == null
          ? const <InterruptedSpatialCapture>[]
          : <InterruptedSpatialCapture>[candidate];
    } finally {
      if (scanAttempts == 1 &&
          firstScanCompleted != null &&
          !firstScanCompleted!.isCompleted) {
        firstScanCompleted!.complete();
      }
    }
  }
}
