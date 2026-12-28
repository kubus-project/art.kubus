import 'dart:async';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/spatial_capture_target.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/providers/spatial_library_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/spatial/spatial_library_detail_screen.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/services/spatial_library_store.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../spatial/spatial_test_fixtures.dart';

/// Deleting from the record page while a recording of it is still held.
void main() {
  final l10n = AppLocalizationsEn();
  late Directory root;
  late _SlowStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    root = await Directory.systemTemp.createTemp('kubus_delete_held_');
    store = _SlowStore(Directory('${root.path}/library'));
    signInSpatialAccount('account-a', 'wallet-a');
  });

  tearDown(() async {
    signOutSpatialAccount();
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump(const Duration(milliseconds: 40));
    }
  }

  /// The record page of a recording that was opened again and left paused.
  Future<(SpatialCaptureProvider, SpatialLibraryRecord)> open(
    WidgetTester tester, {
    bool processed = false,
  }) async {
    final library = SpatialLibraryProvider(
      store: store,
      legacyCaptureRoot: Directory('${root.path}/none'),
    );
    addTearDown(library.dispose);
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
      var saved = await capture.finish();
      if (processed) {
        // Raw pictures are only offered for deletion once a result stands in.
        saved = saved.copyWith(
          resultManifestPath: '${root.path}/manifest.json',
          resultVariantPaths: <String, String>{'mobile': '${root.path}/a.ply'},
        );
        await store.save(saved);
      }
      await capture.continueCapture(saved);
      await library.initialize();
      return saved;
    }))!;
    addTearDown(capture.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<SpatialCaptureProvider>.value(value: capture),
        ChangeNotifierProvider<SpatialLibraryProvider>.value(value: library),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => CollabProvider()),
        ChangeNotifierProvider(create: (_) => AppRefreshProvider()),
        ChangeNotifierProvider(create: (_) => RecentActivityProvider()),
        ChangeNotifierProvider(create: (_) => MainTabProvider()),
        ChangeNotifierProvider(create: (_) => ArtworkProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(
            create: (_) => ProfileProvider()
              ..setCurrentUser(spatialProfile('account-a', 'wallet-a'))),
        ChangeNotifierProvider(
          create: (_) =>
              KubusNodeProvider(service: KubusNodeService(isWeb: false)),
        ),
      ],
      child: MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: SpatialLibraryDetailScreen(
          localSpatialId: record.localSpatialId,
        ),
      ),
    ));
    await settle(tester);
    return (capture, record);
  }

  /// Reads the record while the page goes on: a file step begun on the page
  /// holds the record's lock until both kinds of time have moved.
  Future<SpatialLibraryRecord?> stored(WidgetTester tester, String id) async {
    SpatialLibraryRecord? found;
    var done = false;
    await tester.runAsync(() async {
      unawaited(store.get(id).then((record) {
        found = record;
        done = true;
      }));
    });
    for (var i = 0; i < 20 && !done; i++) {
      await settle(tester);
    }
    expect(done, isTrue, reason: 'the record was never read');
    return found;
  }

  Future<void> choose(WidgetTester tester, String action) async {
    await tester.tap(find.byTooltip(l10n.spatialLibraryMoreActions));
    await settle(tester);
    await tester.tap(find.widgetWithText(ListTile, action));
    await settle(tester);
  }

  Finder asked() => find.textContaining(l10n.spatialLibraryDeleteHeldWarning);

  Finder confirm(String label) =>
      find.descendant(of: find.byType(Dialog), matching: find.text(label)).last;

  for (final rawOnly in <bool>[false, true]) {
    final action = rawOnly
        ? l10n.spatialLibraryDeleteRaw
        : l10n.spatialLibraryDeleteRecord;

    testWidgets('$action says a recording is open; Cancel keeps both',
        (tester) async {
      final (capture, record) = await open(tester, processed: rawOnly);
      await choose(tester, action);
      expect(asked(), findsOneWidget);

      await tester.tap(confirm(l10n.commonCancel));
      await settle(tester);

      expect(capture.holdsRecord(record.localSpatialId), isTrue);
      final kept = await stored(tester, record.localSpatialId);
      expect(kept!.rawPresent, isTrue);
    });

    testWidgets('$action ends the recording, then deletes', (tester) async {
      final (capture, record) = await open(tester, processed: rawOnly);
      await choose(tester, action);

      await tester.tap(confirm(action));
      // Deleting and reading the library again are many file steps, and a
      // read below must not wait behind one of them.
      final pictures = Directory(record.sourcePath);
      for (var i = 0; i < 20 && pictures.existsSync(); i++) {
        await settle(tester);
      }
      await settle(tester);
      await settle(tester);
      await settle(tester);

      expect(capture.state, SpatialCaptureState.idle);
      expect(capture.holdsRecord(record.localSpatialId), isFalse);
      final kept = await stored(tester, record.localSpatialId);
      expect(rawOnly ? kept!.rawPresent : kept, rawOnly ? isFalse : isNull);
    });
  }

  testWidgets('held raw delete closes when the account changes',
      (tester) async {
    final (capture, record) = await open(tester, processed: true);
    await choose(tester, l10n.spatialLibraryDeleteRaw);
    expect(asked(), findsOneWidget);

    signInSpatialAccount('account-b', 'wallet-b');
    tester
        .element(find.byType(SpatialLibraryDetailScreen))
        .read<ProfileProvider>()
        .setCurrentUser(spatialProfile('account-b', 'wallet-b'));
    await settle(tester);

    expect(asked(), findsNothing);
    expect(find.byType(Dialog), findsNothing);
    final unchanged = await stored(tester, record.localSpatialId);
    expect(unchanged!.rawPresent, isTrue);
    expect(capture.holdsRecord(record.localSpatialId), isFalse);
  });

  testWidgets(
      'while the recording is saved nothing is deleted, and it says why',
      (tester) async {
    final (capture, record) = await open(tester);
    late Future<Object?> finishing;
    await tester.runAsync(() async {
      // Made here: a completer of the test's fake time would never finish.
      store.gate = Completer<void>();
      finishing = capture.finish();
      await store.reached.future;
    });

    await choose(tester, l10n.spatialLibraryDeleteRecord);
    await tester.tap(confirm(l10n.spatialLibraryDeleteRecord));
    await settle(tester);

    expect(find.text(l10n.spatialLibraryDeleteWhileSaving), findsOneWidget);
    expect(find.byType(SpatialLibraryDetailScreen), findsOneWidget);
    await tester.runAsync(() async {
      expect(await store.get(record.localSpatialId), isNotNull);
      store.gate!.complete();
      await finishing;
    });
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

/// A record store whose save of a continuation can be held open.
class _SlowStore extends SpatialLibraryStore {
  _SlowStore(Directory root) : super(root: root);

  Completer<void>? gate;
  final Completer<void> reached = Completer<void>();

  @override
  Future<SpatialLibraryRecord> applyContinuedCapture(
    String localSpatialId, {
    required int sampleCount,
    required int sourceBytes,
    required bool hasDepth,
    Map<String, dynamic> coverageMetadata = const <String, dynamic>{},
    Map<String, dynamic> qualityMetadata = const <String, dynamic>{},
  }) async {
    if (gate != null) {
      reached.complete();
      await gate!.future;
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
