import 'dart:async';
import 'dart:io';

import 'package:arcore_flutter_plugin/arcore_flutter_plugin.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/spatial_capture_target.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/providers/spatial_library_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/art/ar_chrome.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/screens/spatial/spatial_capture_launch.dart';
import 'package:art_kubus/core/app_route_observer.dart';
import 'package:art_kubus/services/ar_manager.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/services/spatial_library_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../spatial/spatial_test_fixtures.dart';
import '../support/spatial_page_test_harness.dart';

/// The AR screen while a recording is left, or cannot be saved.
void main() {
  final l10n = AppLocalizationsEn();
  late Directory root;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    root = await Directory.systemTemp.createTemp('kubus_ar_leave_');
    signInSpatialAccount('account-a', 'wallet-a');
  });

  tearDown(() async {
    ARManager().isTracking.value = false;
    signOutSpatialAccount();
    if (await root.exists()) await root.delete(recursive: true);
  });

  /// A desktop host has no AR: the camera is allowed and draws nothing, and
  /// the screen is told it is ready.
  void mockHost(WidgetTester tester) {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => call.method == 'checkPermissionStatus' ? 1 : null,
    );
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
  }

  /// A recording with enough views, made and saved once, in real time.
  Future<(SpatialCaptureProvider, SpatialLibraryProvider, SpatialLibraryRecord)>
      saved(WidgetTester tester,
          {_FullDisk? disk, bool gateChecks = false}) async {
    final store = disk ?? _FullDisk(Directory('${root.path}/library'));
    final library = SpatialLibraryProvider(store: store);
    addTearDown(library.dispose);
    late final SpatialCaptureProvider capture;
    final record = (await tester.runAsync(() async {
      capture = gateChecks
          ? _GateableCapture(
              storageRoot: Directory('${root.path}/captures'),
              libraryStore: store,
            )
          : SpatialCaptureProvider(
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
    return (capture, library, record);
  }

  ProfileProvider artist() => ProfileProvider()
    ..setCurrentUser(UserProfile(
      id: 'account-a',
      walletAddress: 'wallet-a',
      username: 'maja',
      displayName: 'Maja',
      bio: '',
      avatar: '',
      isArtist: true,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ));

  Widget app(
    SpatialCaptureProvider capture,
    SpatialLibraryProvider library, {
    Widget? home,
    RouteFactory? onGenerateRoute,
    ProfileProvider? profile,
    bool observeRoutes = false,
  }) =>
      // The island of a family page reads the shell's providers.
      spatialPageTestHarness(
        accountId: 'account-a',
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<SpatialCaptureProvider>.value(
                value: capture),
            ChangeNotifierProvider<SpatialLibraryProvider>.value(
                value: library),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider<PlatformProvider>.value(
                value: PlatformProvider()),
            ChangeNotifierProvider(create: (_) => ArtworkProvider()),
            ChangeNotifierProvider(create: (_) => profile ?? ProfileProvider()),
            ChangeNotifierProvider(
                create: (_) => WalletProvider(deferInit: true)),
            ChangeNotifierProvider(
              create: (_) =>
                  KubusNodeProvider(service: KubusNodeService(isWeb: false)),
            ),
          ],
          child: MaterialApp(
            navigatorObservers: observeRoutes
                ? <NavigatorObserver>[appRouteObserver]
                : const <NavigatorObserver>[],
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: home,
            onGenerateRoute: onGenerateRoute,
          ),
        ),
      );

  /// Lets work on real files and the screen's own futures finish. Each file
  /// step begun by the screen needs a round of its own.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 25; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump(const Duration(milliseconds: 40));
    }
  }

  /// Waits for [work] begun on the screen. Its file steps end in real time and
  /// go on in the test's, so both have to run until it is done.
  Future<void> through(WidgetTester tester, Future<void> work) async {
    var done = false;
    unawaited(work.whenComplete(() => done = true));
    for (var i = 0; i < 1200 && !done; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
    }
    expect(done, isTrue, reason: 'the request never ended');
  }

  /// Taps Resume and lets it look at the kept files first. No timed pump: a
  /// sampler with no interval would never let it end.
  Future<void> resume(WidgetTester tester, SpatialCaptureProvider capture,
      {Finder? control}) async {
    await tester.tap(control ?? find.text(l10n.spatialCaptureResume));
    for (var i = 0;
        i < 40 && capture.state != SpatialCaptureState.capturing;
        i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump();
    }
    expect(capture.state, SpatialCaptureState.capturing);
    await tester.pump();
  }

  /// The screen is shown in capture mode, past the "no AR here" notice.
  Future<dynamic> ready(WidgetTester tester) async {
    await settle(tester);
    final ok = find.text(l10n.commonOk);
    if (ok.evaluate().isNotEmpty) await tester.tap(ok);
    await settle(tester);
    final dynamic screen = tester.state(find.byType(ARScreen));
    screen.debugShowChrome();
    await tester.pump();
    // The dock writes out only the mode in use; the others carry their names.
    await tester.tap(find.byTooltip(l10n.arModeCreateName));
    await settle(tester);
    return screen;
  }

  /// Opens the AR screen and asks it to go on with [record].
  Future<void> openOn(WidgetTester tester, SpatialCaptureProvider capture,
      SpatialLibraryProvider library, SpatialLibraryRecord record,
      {bool observeRoutes = false}) async {
    await tester.pumpWidget(app(
      capture,
      library,
      home: ARScreen(key: UniqueKey()),
      profile: artist(),
      observeRoutes: observeRoutes,
    ));
    final screen = await ready(tester);
    await through(
      tester,
      screen.applyLaunchRequest(
        SpatialCaptureLaunchRequest.continueCapture(
          target: const SpatialCaptureTarget(artworkId: 'art-1'),
          localSpatialId: record.localSpatialId,
        ),
      ) as Future<void>,
    );
    await settle(tester);
  }

  Future<void> leave(
    WidgetTester tester,
    SpatialCaptureProvider capture,
    SpatialLibraryProvider library,
  ) async {
    await tester
        .pumpWidget(app(capture, library, home: const SizedBox.shrink()));
    await tester.pump(const Duration(seconds: 1));
    // Nothing may still be reading when the next step takes the files.
    await settle(tester);
  }

  testWidgets('a recording left with Back is paused and can be resumed',
      (tester) async {
    mockHost(tester);
    final (capture, library, record) = await saved(tester);

    await openOn(tester, capture, library, record);
    await resume(tester, capture);

    await leave(tester, capture, library);
    expect(capture.state, SpatialCaptureState.paused);
    expect(tester.takeException(), isNull);

    await openOn(tester, capture, library, record);
    await resume(tester, capture);
    final dynamic screen = tester.state(find.byType(ARScreen));
    expect(screen.isSampling, isTrue);

    await leave(tester, capture, library);
    debugDefaultTargetPlatformOverride = null;
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('Resume waits for the record check before starting the sampler',
      (tester) async {
    mockHost(tester);
    final (baseCapture, library, record) =
        await saved(tester, gateChecks: true);
    final capture = baseCapture as _GateableCapture;
    await openOn(tester, capture, library, record);

    final gate = Completer<void>();
    final checksBefore = capture.checkCount;
    capture.nextCheck = gate;
    capture.nextResult = SpatialLostRecord.none;
    final dynamic screen = tester.state(find.byType(ARScreen));
    await tester.tap(find.text(l10n.spatialCaptureResume));
    await tester.pump();
    expect(capture.checkCount, checksBefore + 1);
    expect(capture.state, SpatialCaptureState.paused);
    expect(screen.isSampling, isFalse);
    final resumeAction = tester
        .widget<ArControlsRegion>(find.byType(ArControlsRegion))
        .primaryAction!;
    expect(resumeAction.label, l10n.spatialCaptureResume);
    expect(resumeAction.onPressed, isNull);
    await tester.tap(find.text(l10n.spatialCaptureResume), warnIfMissed: false);
    expect(capture.checkCount, checksBefore + 1);

    final frameCount = capture.frameCount;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    expect(capture.frameCount, frameCount);
    expect(screen.isSampling, isFalse);

    gate.complete();
    await tester.pump();
    expect(capture.state, SpatialCaptureState.capturing);
    expect(screen.isSampling, isTrue);
    await leave(tester, capture, library);
    debugDefaultTargetPlatformOverride = null;
  }, timeout: const Timeout(Duration(seconds: 60)));

  /// Saved, opened again and recording.
  Future<(SpatialCaptureProvider, SpatialLibraryProvider, SpatialLibraryRecord)>
      recording(WidgetTester tester) async {
    mockHost(tester);
    final (capture, library, record) = await saved(tester);
    await openOn(tester, capture, library, record);
    await resume(tester, capture);
    return (capture, library, record);
  }

  /// The session finds or loses its position. No timed pump follows: a sampler
  /// with no interval would never let it end.
  Future<void> track(WidgetTester tester, bool tracking) async {
    ARManager().isTracking.value = tracking;
    await tester.pump();
  }

  Future<void> loseTracking(
    WidgetTester tester,
    SpatialCaptureProvider capture,
  ) async {
    await track(tester, true);
    await track(tester, false);
    expect(capture.pauseReason, SpatialCapturePauseReason.trackingLost);
  }

  Future<void> lifecycle(WidgetTester tester, AppLifecycleState state) async {
    tester.binding.handleAppLifecycleStateChanged(state);
    await tester.pump();
  }

  VoidCallback? primaryAction(WidgetTester tester) => tester
      .widget<ArControlsRegion>(find.byType(ArControlsRegion))
      .primaryAction!
      .onPressed;

  Future<void> done(
    WidgetTester tester,
    SpatialCaptureProvider capture,
    SpatialLibraryProvider library,
  ) async {
    await leave(tester, capture, library);
    debugDefaultTargetPlatformOverride = null;
  }

  testWidgets('tracking lost and back, on the screen: recording goes on',
      (tester) async {
    final (capture, library, _) = await recording(tester);
    await loseTracking(tester, capture);

    await track(tester, true);
    expect(capture.state, SpatialCaptureState.capturing);
    final dynamic screen = tester.state(find.byType(ARScreen));
    expect(screen.isSampling, isTrue);

    await done(tester, capture, library);
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('tracking lost, then another mode: nothing starts by itself',
      (tester) async {
    final (capture, library, _) = await recording(tester);
    await loseTracking(tester, capture);

    await tester.tap(find.byTooltip(l10n.arModePlaceName));
    await settle(tester);
    await track(tester, true);

    expect(capture.state, SpatialCaptureState.paused);
    expect(capture.pauseReason, SpatialCapturePauseReason.modeChanged);
    await done(tester, capture, library);
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('tracking lost, then the background: nothing starts by itself',
      (tester) async {
    final (capture, library, _) = await recording(tester);
    await loseTracking(tester, capture);

    await lifecycle(tester, AppLifecycleState.inactive);
    await settle(tester);
    await lifecycle(tester, AppLifecycleState.resumed);
    await settle(tester);
    await track(tester, true);

    expect(capture.state, SpatialCaptureState.paused);
    expect(capture.pauseReason, SpatialCapturePauseReason.appBackgrounded);
    await done(tester, capture, library);
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('tracking lost, then Back and in again: nothing starts by itself',
      (tester) async {
    final (capture, library, record) = await recording(tester);
    await loseTracking(tester, capture);

    await leave(tester, capture, library);
    await openOn(tester, capture, library, record);
    // Opening the record again must not have been what paused it.
    expect(capture.state, SpatialCaptureState.paused);
    await track(tester, true);

    expect(capture.state, SpatialCaptureState.paused);
    await done(tester, capture, library);
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('another page over the screen pauses the recording',
      (tester) async {
    final (capture, library, _) = await recording(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));

    unawaited(navigator.push(MaterialPageRoute<void>(
      builder: (_) => const SizedBox.shrink(),
    )));
    await tester.pump();
    expect(capture.state, SpatialCaptureState.paused);

    await settle(tester);
    navigator.pop();
    await settle(tester);
    await track(tester, true);
    expect(capture.state, SpatialCaptureState.paused);
    await done(tester, capture, library);
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('after an AR session error and Retry the recording waits',
      (tester) async {
    final (capture, library, _) = await recording(tester);

    ARManager().onSessionError!(const ArCoreSessionError(
      code: 'camera_unavailable',
      message: 'gone',
    ));
    await tester.pump();
    expect(capture.state, SpatialCaptureState.paused);
    // No camera, so nothing offers to record: the stopped page stands in the
    // place of the camera and its controls.
    expect(find.byType(ArControlsRegion), findsNothing);
    expect(find.text(l10n.spatialCaptureResume), findsNothing);
    expect(find.text(l10n.spatialCaptureStart), findsNothing);
    expect(find.text(l10n.spatialCaptureFinish), findsNothing);

    // However it came to be running, Retry leaves it waiting.
    capture.resume();
    await tester.pump();
    await tapSpatialControl(tester, find.text(l10n.commonRetry));
    await settle(tester);

    expect(capture.state, SpatialCaptureState.paused);
    expect(find.text(l10n.spatialCaptureResume), findsOneWidget);
    expect(primaryAction(tester), isNotNull);
    await done(tester, capture, library);
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('without the camera permission nothing offers to record',
      (tester) async {
    final (capture, library, _) = await recording(tester);
    await lifecycle(tester, AppLifecycleState.inactive);
    await settle(tester);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => call.method == 'checkPermissionStatus' ? 0 : null,
    );
    await lifecycle(tester, AppLifecycleState.resumed);
    await settle(tester);

    expect(capture.state, SpatialCaptureState.paused);
    // The page asks for the camera in the place of the camera and its controls.
    expect(find.text(l10n.arPermissionHeading), findsOneWidget);
    expect(find.byType(ArControlsRegion), findsNothing);
    expect(find.text(l10n.spatialCaptureResume), findsNothing);
    expect(find.text(l10n.spatialCaptureStart), findsNothing);
    await done(tester, capture, library);
  }, timeout: const Timeout(Duration(seconds: 60)));

  /// Start is tapped, and [away] happens before the recording is open.
  Future<void> awayWhileOpening(
    WidgetTester tester,
    Future<void> Function() away,
  ) async {
    mockHost(tester);
    final (capture, library, _) = await saved(tester);
    await tester.runAsync(capture.reset);
    final profile = artist();
    await tester.pumpWidget(app(
      capture,
      library,
      profile: profile,
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: RouteSettings(
          name: settings.name,
          arguments: const SpatialCaptureLaunchRequest.newCapture(
            target: SpatialCaptureTarget(artworkId: 'art-1'),
          ),
        ),
        builder: (_) => const ARScreen(),
      ),
    ));
    await ready(tester);
    await tester.tap(find.text(l10n.spatialCaptureStart));
    await away();
    // The recording opens with real file work: on a busy machine that takes
    // more than one round.
    for (var i = 0; i < 8 && capture.state != SpatialCaptureState.paused; i++) {
      await settle(tester);
    }

    expect(capture.state, SpatialCaptureState.paused);
    await done(tester, capture, library);
  }

  testWidgets('another mode while the recording is opened leaves it paused',
      (tester) async {
    await awayWhileOpening(
      tester,
      () => tester.tap(find.byTooltip(l10n.arModePlaceName)),
    );
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('the background while the recording is opened leaves it paused',
      (tester) async {
    await awayWhileOpening(tester, () async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    });
    await lifecycle(tester, AppLifecycleState.resumed);
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('leaving while the recording is being opened leaves it paused',
      (tester) async {
    mockHost(tester);
    final (capture, library, _) = await saved(tester);
    await tester.runAsync(capture.reset);
    final profile = artist();

    await tester.pumpWidget(app(
      capture,
      library,
      profile: profile,
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: RouteSettings(
          name: settings.name,
          arguments: const SpatialCaptureLaunchRequest.newCapture(
            target: SpatialCaptureTarget(artworkId: 'art-1'),
          ),
        ),
        builder: (_) => const ARScreen(),
      ),
    ));
    await ready(tester);
    await tester.tap(find.text(l10n.spatialCaptureStart));
    // The whole tree goes, so the screen on this route goes with it.
    await tester.pumpWidget(const SizedBox.shrink());
    // As above: opening the recording takes more than one round on a busy
    // machine.
    for (var i = 0; i < 8 && capture.state != SpatialCaptureState.paused; i++) {
      await settle(tester);
    }

    expect(capture.state, SpatialCaptureState.paused);
    expect(tester.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('after a failed Finish, Finish and Resume stay offered',
      (tester) async {
    mockHost(tester);
    final disk = _FullDisk(Directory('${root.path}/library'));
    final (capture, library, record) = await saved(tester, disk: disk);

    await openOn(tester, capture, library, record);
    await resume(tester, capture);
    await tester.runAsync(() => pushOrbit(capture, count: 4, from: 26));
    disk.failures = 1;
    await tester.pump();
    await tester.tap(find.text(l10n.spatialCaptureFinish));
    // Looking for the record, then writing: each file step is a round.
    for (var i = 0; i < 200 && disk.failures > 0; i++) {
      await settle(tester);
    }
    await settle(tester);
    // The notice of the failure leaves before the controls are used again.
    await tester.pump(const Duration(seconds: 8));
    await settle(tester);
    expect(disk.failures, 0);

    expect(find.text(l10n.spatialCaptureStart), findsNothing);
    expect(find.text(l10n.spatialCaptureFinish), findsOneWidget);
    // Beside Finish, Resume is a square that carries its name.
    final goOn = find.byTooltip(l10n.spatialCaptureResume);
    expect(goOn, findsOneWidget);
    expect(find.text(l10n.spatialCaptureFinishFailed), findsOneWidget);

    await resume(tester, capture, control: goOn);
    expect(capture.frameCount, 30);

    await leave(tester, capture, library);
    debugDefaultTargetPlatformOverride = null;
  }, timeout: const Timeout(Duration(seconds: 60)));

  /// Saved, opened again, recording, and then the screen is put away.
  Future<(SpatialCaptureProvider, SpatialLibraryProvider, SpatialLibraryRecord)>
      lost(WidgetTester tester, {required bool picturesToo}) async {
    final (capture, library, record) = await recording(tester);
    await tester.tap(find.byTooltip(l10n.arModePlaceName));
    await settle(tester);
    await tester.runAsync(() async {
      final folder = await library.store.recordDirectory(record.localSpatialId);
      if (picturesToo) {
        await folder.delete(recursive: true);
        return;
      }
      await for (final entry in folder.list()) {
        if (entry is File) await entry.delete();
      }
    });
    // The dock writes out only the mode in use; the others carry their names.
    await tester.tap(find.byTooltip(l10n.arModeCreateName));
    // Moving the pictures to their own folder is many file steps.
    final notice = picturesToo
        ? l10n.spatialCaptureRecordGoneRestart
        : l10n.spatialCaptureRecordGoneSave;
    for (var i = 0; i < 10 && find.text(notice).evaluate().isEmpty; i++) {
      await settle(tester);
    }
    return (capture, library, record);
  }

  testWidgets('the record gone: the screen says so and saves it as new',
      (tester) async {
    final (capture, library, record) = await lost(tester, picturesToo: false);
    expect(find.text(l10n.spatialCaptureRecordGoneSave), findsOneWidget);

    await tester.tap(find.text(l10n.spatialCaptureSaveAsNew));
    // Saving copies every picture, one file step a round.
    for (var i = 0;
        i < 800 && capture.state != SpatialCaptureState.complete;
        i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2)));
      await tester.pump();
    }
    expect(capture.state, SpatialCaptureState.complete);
    final records = (await tester.runAsync(library.store.list))!;
    expect(records.single.localSpatialId, isNot(record.localSpatialId));

    await done(tester, capture, library);
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('the record gone dialog closes when the account changes',
      (tester) async {
    final (capture, library, record) = await lost(tester, picturesToo: false);
    expect(find.text(l10n.spatialCaptureRecordGoneSave), findsOneWidget);

    signInSpatialAccount('account-b', 'wallet-b');
    tester
        .element(find.byType(ARScreen))
        .read<ProfileProvider>()
        .setCurrentUser(spatialProfile('account-b', 'wallet-b'));
    await settle(tester);

    expect(find.text(l10n.spatialCaptureRecordGoneSave), findsNothing);
    final records = (await tester.runAsync(library.store.list))!;
    expect(
      records.where((item) => item.localSpatialId != record.localSpatialId),
      isEmpty,
    );
    expect(capture.state, isNot(SpatialCaptureState.complete));

    // The other account's screen reads the record folder again; let those
    // file steps end before the folder is removed.
    await settle(tester);
    await settle(tester);
    await done(tester, capture, library);
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('the pictures gone: no Finish, and a way to start again',
      (tester) async {
    final (capture, library, _) = await lost(tester, picturesToo: true);
    expect(find.text(l10n.spatialCaptureRecordGoneRestart), findsOneWidget);
    expect(capture.state, SpatialCaptureState.idle);

    await tester.tap(find.text(l10n.commonNotNow));
    await settle(tester);
    expect(find.text(l10n.spatialCaptureFinish), findsNothing);
    expect(find.text(l10n.spatialCaptureStart), findsOneWidget);
    // Said once.
    await tester.tap(find.byTooltip(l10n.arModePlaceName));
    await settle(tester);
    // The dock writes out only the mode in use; the others carry their names.
    await tester.tap(find.byTooltip(l10n.arModeCreateName));
    await settle(tester);
    expect(find.text(l10n.spatialCaptureRecordGoneRestart), findsNothing);

    await done(tester, capture, library);
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('a lost record notice waits until AR is on top again',
      (tester) async {
    mockHost(tester);
    final (baseCapture, library, record) =
        await saved(tester, gateChecks: true);
    final capture = baseCapture as _GateableCapture;
    await openOn(tester, capture, library, record, observeRoutes: true);

    await tester.runAsync(() async {
      final folder = await library.store.recordDirectory(record.localSpatialId);
      await File('${folder.path}/record.json').delete();
    });
    final gate = Completer<void>();
    capture.nextCheck = gate;
    await tester.tap(find.text(l10n.spatialCaptureResume));
    await tester.pump();

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(navigator.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('Cover page')),
    )));
    await tester.pump();
    gate.complete();
    // Moving the pictures to their own folder is many file steps.
    for (var i = 0; i < 60 && capture.isContinuingExistingCapture; i++) {
      await settle(tester);
    }
    await settle(tester);
    expect(capture.isContinuingExistingCapture, isFalse);
    expect(find.text(l10n.spatialCaptureRecordGoneSave), findsNothing);

    navigator.pop();
    await settle(tester);
    expect(find.text(l10n.spatialCaptureRecordGoneSave), findsOneWidget);
    await tester.tap(find.text(l10n.commonNotNow));
    await settle(tester);
    expect(find.text(l10n.spatialCaptureRecordGoneSave), findsNothing);

    await done(tester, capture, library);
  }, timeout: const Timeout(Duration(seconds: 60)));
}

class _GateableCapture extends SpatialCaptureProvider {
  _GateableCapture({
    required Directory storageRoot,
    required SpatialLibraryStore libraryStore,
  }) : super(
          policy: eagerPolicy,
          storageRoot: storageRoot,
          libraryStore: libraryStore,
        );

  Completer<void>? nextCheck;
  SpatialLostRecord? nextResult;
  int checkCount = 0;

  @override
  Future<SpatialLostRecord> checkContinuedRecord() async {
    checkCount++;
    final gate = nextCheck;
    nextCheck = null;
    if (gate != null) await gate.future;
    final result = nextResult;
    nextResult = null;
    if (result != null) return result;
    return super.checkContinuedRecord();
  }
}

/// A record store whose next [failures] saves fail.
class _FullDisk extends SpatialLibraryStore {
  _FullDisk(Directory root) : super(root: root);

  int failures = 0;

  @override
  Future<SpatialLibraryRecord> applyContinuedCapture(
    String localSpatialId, {
    required int sampleCount,
    required int sourceBytes,
    required bool hasDepth,
    Map<String, dynamic> coverageMetadata = const <String, dynamic>{},
    Map<String, dynamic> qualityMetadata = const <String, dynamic>{},
  }) {
    if (failures > 0) {
      failures--;
      throw const FileSystemException('disk full');
    }
    return super.applyContinuedCapture(
      localSpatialId,
      sampleCount: sampleCount,
      sourceBytes: sourceBytes,
      hasDepth: hasDepth,
      coverageMetadata: coverageMetadata,
      qualityMetadata: qualityMetadata,
    );
  }
}
