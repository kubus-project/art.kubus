import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/features/spatial/spatial_marker_directory.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/spatial_library_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/spatial/spatial_library_detail_screen.dart';
import 'package:art_kubus/screens/spatial/spatial_library_screen.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/services/spatial_library_store.dart';
import 'package:art_kubus/widgets/kubus_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../spatial/spatial_test_fixtures.dart';
import '../support/qa_font_loader.dart';

/// A library that could not be read is not an empty library.
void main() {
  late Directory root;
  late _FailingStore store;

  setUpAll(QaFontLoader.ensureLoaded);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    root = await Directory.systemTemp.createTemp('kubus_library_truth_');
    store = _FailingStore(root);
    signInSpatialAccount('account-a', 'wallet-a');
  });

  tearDown(() async {
    signOutSpatialAccount();
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<SpatialLibraryProvider> load(WidgetTester tester) async {
    final library = SpatialLibraryProvider(
      store: store,
      legacyCaptureRoot: Directory('${root.path}_none'),
    );
    addTearDown(library.dispose);
    await tester.runAsync(library.initialize);
    return library;
  }

  Future<void> pump(
    WidgetTester tester,
    SpatialLibraryProvider library, {
    Widget? screen,
    Locale locale = const Locale('en'),
    Brightness brightness = Brightness.light,
  }) async {
    final theme = ThemeProvider();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SpatialLibraryProvider>.value(value: library),
          ChangeNotifierProvider(create: (_) => ArtworkProvider()),
          ChangeNotifierProvider<ThemeProvider>.value(value: theme),
          // The phone's island on these pages reads these.
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
          ChangeNotifierProvider(create: (_) => CollabProvider()),
          ChangeNotifierProvider(create: (_) => AppRefreshProvider()),
          ChangeNotifierProvider(create: (_) => RecentActivityProvider()),
          ChangeNotifierProvider(create: (_) => MainTabProvider()),
          ChangeNotifierProvider(
            create: (_) =>
                KubusNodeProvider(service: KubusNodeService(isWeb: false)),
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: locale,
          theme: theme.lightTheme,
          darkTheme: theme.darkTheme,
          themeMode:
              brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: screen ??
              SpatialLibraryScreen(markerDirectory: SpatialMarkerDirectory()),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> save(WidgetTester tester) => tester.runAsync(
        () => store.save(
          recordFixture(
            localSpatialId: 'rec-a',
            artworkId: 'art-1',
            displayName: 'North wall',
          ).copyWith(ownerId: 'wallet-a'),
        ),
      );

  const empty = 'Nothing recorded yet.';

  testWidgets('the web build says where recordings are kept', (tester) async {
    final library = await load(tester);
    await pump(tester, library, screen: const SpatialLibraryScreen(web: true));

    expect(
      find.text('3D recordings stay on the phone that made them.'),
      findsOneWidget,
    );
    expect(find.text(empty), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });

  const others = 'This phone also holds recordings of another account. '
      'Sign in with it to see them.';

  testWidgets('an empty library says when another account has recordings',
      (tester) async {
    await save(tester);
    signInSpatialAccount('account-b', 'wallet-b');
    final library = await load(tester);
    await pump(tester, library);

    expect(find.text(others), findsOneWidget);
    expect(find.text(empty), findsNothing);
    expect(find.text('North wall'), findsNothing);
    expect(find.textContaining('recorded,'), findsNothing);

    await pump(tester, library, locale: const Locale('sl'));
    await tester.pumpAndSettle();
    expect(
      find.text('Na tem telefonu so tudi posnetki drugega računa. '
          'Prijavi se z njim, da jih vidiš.'),
      findsOneWidget,
    );
  });

  testWidgets('a list says it too, and only when something is hidden',
      (tester) async {
    await save(tester);
    final library = await load(tester);
    await pump(tester, library);
    expect(find.text(others), findsNothing);

    await tester.runAsync(() async {
      await store.save(
        recordFixture(localSpatialId: 'rec-b', artworkId: 'art-1')
            .copyWith(ownerId: 'wallet-b'),
      );
      await library.reload();
    });
    await tester.pump();
    await tester.scrollUntilVisible(find.text(others), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.text(others), findsOneWidget);
  });

  // Opt-in frames of the states above, for the eye.
  testWidgets('frames', (tester) async {
    final path = Platform.environment['QA_LIBRARY_SHOTS']!;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await save(tester);

    Future<void> shot(
      String name,
      SpatialLibraryProvider library, {
      Widget? screen,
    }) async {
      for (final width in <double>[390, 1440]) {
        tester.view.physicalSize = Size(width, 844);
        for (final language in <String>['en', 'sl']) {
          for (final brightness in Brightness.values) {
            await tester.pumpWidget(const SizedBox.shrink());
            await pump(
              tester,
              library,
              screen: screen,
              locale: Locale(language),
              brightness: brightness,
            );
            await tester.pump(const Duration(milliseconds: 600));
            final root = tester.binding.rootElement!.renderObject!;
            final layer = root.debugLayer! as OffsetLayer;
            await tester.runAsync(() async {
              final image = await layer.toImage(root.paintBounds);
              final data =
                  await image.toByteData(format: ui.ImageByteFormat.png);
              image.dispose();
              final file = File(
                '$path/$name-${width.toInt()}-$language-${brightness.name}.png',
              );
              file.parent.createSync(recursive: true);
              file.writeAsBytesSync(data!.buffer.asUint8List());
            });
          }
        }
      }
    }

    store.fail = true;
    await shot('failed', await load(tester));
    store.fail = false;
    final library = await load(tester);
    store.fail = true;
    await tester.runAsync(library.reload);
    await shot('failed-later', library);
    store.fail = false;
    await tester.runAsync(library.reload);
    signOutSpatialAccount();
    await shot('signed-out', library);
    await shot('web', library, screen: const SpatialLibraryScreen(web: true));
  }, skip: Platform.environment['QA_LIBRARY_SHOTS'] == null);

  testWidgets('a failed read says so and Retry reads again', (tester) async {
    await save(tester);
    store.fail = true;
    final library = await load(tester);
    await pump(tester, library);

    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text(empty), findsNothing);
    expect(find.text('North wall'), findsNothing);
    expect(find.textContaining('0 B'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byType(EmptyStateCard), findsNothing);
    expect(find.byType(KubusGlassChip), findsNothing);

    store.fail = false;
    await tester.runAsync(() async {
      await tester.tap(find.text('Retry'));
      // Real files on a busy computer: as long as it takes, at most 5 s.
      for (var i = 0; i < 100 && library.records.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pump();

    expect(find.text('This did not load.'), findsNothing);
    expect(find.text('North wall'), findsOneWidget);
  });

  testWidgets('a later failed read hides earlier records and offers Retry',
      (tester) async {
    await save(tester);
    final library = await load(tester);
    await pump(tester, library);
    store.fail = true;
    await tester.runAsync(library.reload);
    await tester.pump();

    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('North wall'), findsNothing);
    expect(find.byType(EmptyStateCard), findsNothing);
    expect(find.textContaining('recorded,'), findsNothing);
    expect(find.byType(KubusGlassChip), findsNothing);
  });

  testWidgets('a record page whose record is hidden does not call it empty',
      (tester) async {
    await save(tester);
    final library = _Switching(
      store: store,
      legacyCaptureRoot: Directory('${root.path}_none'),
    );
    addTearDown(library.dispose);
    await tester.runAsync(library.initialize);
    await pump(
      tester,
      library,
      screen: const SpatialLibraryDetailScreen(localSpatialId: 'rec-a'),
    );

    library.change(true);
    await tester.pump();
    expect(find.byType(InlineLoading), findsOneWidget);
    expect(find.text(empty), findsNothing);
    library.change(false);

    signOutSpatialAccount();
    await tester.pump();
    expect(find.text('Sign in to see your recordings.'), findsOneWidget);
    expect(find.text(empty), findsNothing);

    signInSpatialAccount('account-b', 'wallet-b');
    await tester.pump();
    expect(find.text(others), findsOneWidget);
    expect(find.text(empty), findsNothing);
  });

  testWidgets('the start-up read shows loading, not an empty library',
      (tester) async {
    final library = SpatialLibraryProvider(
      store: _NeverRead(root),
      legacyCaptureRoot: Directory('${root.path}_none'),
    );
    addTearDown(library.dispose);
    await pump(tester, library);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(InlineLoading), findsOneWidget);
    expect(find.text(empty), findsNothing);
    expect(find.textContaining('recorded,'), findsNothing);
    expect(find.text('All'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('opening the screen reads the library, once', (tester) async {
    await save(tester);
    final counted = _Counted(root);
    final library = SpatialLibraryProvider(
      store: counted,
      legacyCaptureRoot: Directory('${root.path}_none'),
    );
    addTearDown(library.dispose);
    await tester.runAsync(() async {
      await pump(tester, library);
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(find.text('North wall'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await pump(tester, library);
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    expect(counted.passes, 1);
  });

  // Opt-in frames of the loading state and the hidden record page.
  testWidgets('frames of loading and the hidden record page', (tester) async {
    final path = Platform.environment['QA_LIBRARY_SHOTS2']!;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await save(tester);

    Future<void> shots(
      String name,
      SpatialLibraryProvider library, {
      Widget? screen,
    }) async {
      for (final (language, brightness) in <(String, Brightness)>[
        ('en', Brightness.light),
        ('sl', Brightness.dark),
      ]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await pump(
          tester,
          library,
          screen: screen,
          locale: Locale(language),
          brightness: brightness,
        );
        await tester.pump(const Duration(milliseconds: 600));
        final view = tester.binding.rootElement!.renderObject!;
        final layer = view.debugLayer! as OffsetLayer;
        await tester.runAsync(() async {
          final image = await layer.toImage(view.paintBounds);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final file = File('$path/$name-390-$language-${brightness.name}.png');
          file.parent.createSync(recursive: true);
          file.writeAsBytesSync(data!.buffer.asUint8List());
        });
      }
    }

    final waiting = SpatialLibraryProvider(
      store: _NeverRead(root),
      legacyCaptureRoot: Directory('${root.path}_none'),
    );
    addTearDown(waiting.dispose);
    await shots('loading', waiting);
    final library = await load(tester);
    signOutSpatialAccount();
    await shots(
      'record-signed-out',
      library,
      screen: const SpatialLibraryDetailScreen(localSpatialId: 'rec-a'),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: Platform.environment['QA_LIBRARY_SHOTS2'] == null);

  testWidgets('an account change takes the records off the open page',
      (tester) async {
    await save(tester);
    final library = await load(tester);
    await pump(tester, library);
    expect(find.text('North wall'), findsOneWidget);

    signInSpatialAccount('account-b', 'wallet-b');
    await tester.pump();
    expect(find.text('North wall'), findsNothing);
    // Lead ruling, 23 Dec (finding 2): hidden recordings are said, not denied.
    expect(find.text(others), findsOneWidget);
    expect(find.text(empty), findsNothing);

    signOutSpatialAccount();
    await tester.pump();
    expect(find.text('Sign in to see your recordings.'), findsOneWidget);
    expect(find.text(empty), findsNothing);

    signInSpatialAccount('account-a', 'wallet-a');
    await tester.pump();
    expect(find.text('North wall'), findsOneWidget);
  });
}

/// A start-up pass that is still running.
class _NeverRead extends SpatialLibraryStore {
  _NeverRead(Directory root) : super(root: root);

  @override
  Future<List<SpatialLibraryRecord>> recoverInterruptedProcessing() =>
      Completer<List<SpatialLibraryRecord>>().future;

  @override
  Future<List<SpatialLibraryRecord>> migrateLegacy(
          Directory captureRoot) async =>
      const <SpatialLibraryRecord>[];
}

class _Counted extends SpatialLibraryStore {
  _Counted(Directory root) : super(root: root);

  int passes = 0;

  @override
  Future<List<SpatialLibraryRecord>> migrateLegacy(Directory captureRoot) {
    passes++;
    return super.migrateLegacy(captureRoot);
  }
}

class _Switching extends SpatialLibraryProvider {
  _Switching({super.store, super.legacyCaptureRoot});

  bool switching = false;

  void change(bool value) {
    switching = value;
    notifyListeners();
  }

  @override
  bool get sessionChanging => switching;

  @override
  SpatialLibraryRecord? recordFor(String localSpatialId) =>
      switching ? null : super.recordFor(localSpatialId);
}

class _FailingStore extends SpatialLibraryStore {
  _FailingStore(Directory root) : super(root: root);

  bool fail = false;

  @override
  Future<List<SpatialLibraryRecord>> list() async {
    if (fail) throw const FileSystemException('unreadable');
    return super.list();
  }
}
