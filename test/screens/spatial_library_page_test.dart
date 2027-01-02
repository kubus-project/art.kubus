import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/features/spatial/spatial_marker_directory.dart';
import 'package:art_kubus/features/spatial/spatial_process_sheet.dart';
import 'package:art_kubus/features/spatial/spatial_record_actions.dart';
import 'package:art_kubus/features/spatial/spatial_record_card.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/providers/spatial_library_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/spatial/spatial_library_detail_screen.dart';
import 'package:art_kubus/screens/spatial/spatial_library_screen.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/services/spatial_library_store.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/spatial/spatial_library_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../spatial/spatial_test_fixtures.dart';
import '../support/qa_font_loader.dart';

/// Set to a folder to write the frames there as PNG.
final String? _frames = Platform.environment['QA_LIBRARY_PAGE_SHOTS'];

class _Memory extends SpatialLibraryStore {
  _Memory(this.records);

  final List<SpatialLibraryRecord> records;
  bool fail = false;

  /// The deletions asked of the store, in order.
  final List<String> deleted = <String>[];

  SpatialLibraryRecord _one(String id) =>
      records.firstWhere((record) => record.localSpatialId == id);

  @override
  Future<SpatialLibraryRecord?> get(String localSpatialId) async =>
      _one(localSpatialId);

  @override
  Future<SpatialLibraryRecord> deleteRaw(String localSpatialId) async {
    deleted.add('raw');
    return _one(localSpatialId);
  }

  @override
  Future<SpatialLibraryRecord> deleteProcessed(String localSpatialId) async {
    deleted.add('processed');
    return _one(localSpatialId);
  }

  @override
  Future<void> deleteRecord(String localSpatialId) async {
    deleted.add('record');
  }

  @override
  Future<List<SpatialLibraryRecord>> migrateLegacy(
          Directory captureRoot) async =>
      const <SpatialLibraryRecord>[];

  @override
  Future<List<SpatialLibraryRecord>> recoverInterruptedProcessing() async =>
      const <SpatialLibraryRecord>[];

  @override
  Future<List<SpatialLibraryRecord>> list() async {
    if (fail) throw const FileSystemException('unreadable');
    return records;
  }
}

class _NoAr implements PlatformProvider {
  @override
  bool get supportsARFeatures => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

SpatialLibraryRecord _record(
  int n, {
  SpatialLibraryProcessingState state =
      SpatialLibraryProcessingState.capturedPrivate,
  bool published = false,
  bool result = false,
  String owner = 'wallet-a',
}) {
  final base = recordFixture(
    localSpatialId: 'rec-$n',
    artworkId: 'art-$n',
    displayName: _names[(n - 1) % _names.length],
    artistNameSnapshot: 'Maja Novak',
    sourceBytes: 340 * 1000 * 1000,
    processingState: state,
    publicationState: published
        ? SpatialLibraryPublicationState.published
        : SpatialLibraryPublicationState.private,
    coverage: 0.82,
  );
  return base.copyWith(
    ownerId: owner,
    capturedAt: DateTime.utc(2026, 8, 30 - n),
    version: published ? 2 : null,
    uploadedBytes: state == SpatialLibraryProcessingState.uploading ? 4 : null,
    totalUploadBytes:
        state == SpatialLibraryProcessingState.uploading ? 10 : null,
    resultManifestPath: result || published ? 'result/manifest.json' : null,
    resultVariantPaths: result || published
        ? const <String, String>{'spatial_mobile': 'result/mobile.spz'}
        : null,
    resultBytes: result || published ? 90 * 1000 * 1000 : null,
    lastErrorCode: state == SpatialLibraryProcessingState.failedRetryable
        ? 'processing_failed'
        : null,
  );
}

const _names = <String>[
  'North wall',
  'Bridge piece by the old tannery',
  'Tunnel mural',
  'Courtyard relief',
  'Kiosk stencil',
  'Water tower',
];

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    signInSpatialAccount('account-a', 'wallet-a');
  });

  tearDown(signOutSpatialAccount);

  Future<SpatialLibraryProvider> load(
    WidgetTester tester,
    _Memory store,
  ) async {
    final library = SpatialLibraryProvider(
      store: store,
      legacyCaptureRoot: Directory('unused'),
    );
    addTearDown(library.dispose);
    await tester.runAsync(library.initialize);
    return library;
  }

  Future<void> pump(
    WidgetTester tester,
    SpatialLibraryProvider library, {
    Widget? screen,
    double width = 390,
    String language = 'en',
    double scale = 1,
    Brightness brightness = Brightness.light,
    PlatformProvider? platform,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, width >= 1024 ? 900 : 844);
    addTearDown(tester.view.reset);
    final theme = ThemeProvider();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SpatialLibraryProvider>.value(value: library),
          ChangeNotifierProvider(create: (_) => ArtworkProvider()),
          ChangeNotifierProvider<ThemeProvider>.value(value: theme),
          ChangeNotifierProvider<PlatformProvider>.value(
              value: platform ?? PlatformProvider()),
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
          locale: Locale(language),
          theme: theme.lightTheme,
          darkTheme: theme.darkTheme,
          themeMode:
              brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: screen ??
              SpatialLibraryScreen(markerDirectory: SpatialMarkerDirectory()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
  }

  List<SpatialLibraryRecord> six() => <SpatialLibraryRecord>[
        _record(1,
            state: SpatialLibraryProcessingState.readyPrivate, result: true),
        _record(2, state: SpatialLibraryProcessingState.uploading),
        _record(3),
        _record(4, state: SpatialLibraryProcessingState.failedRetryable),
        _record(5,
            state: SpatialLibraryProcessingState.published, published: true),
        _record(6, state: SpatialLibraryProcessingState.waitingForProcessor),
      ];

  const record = SpatialLibraryDetailScreen(localSpatialId: 'rec-1');

  testWidgets('list and record build at both widths, languages and 1.3 text',
      (tester) async {
    final library = await load(tester, _Memory(six()));
    for (final width in <double>[320, 390, 1440]) {
      for (final language in <String>['en', 'sl']) {
        for (final scale in <double>[1.3, 2]) {
          await pump(tester, library,
              width: width, language: language, scale: scale);
          expect(tester.takeException(), isNull);
          expect(find.byType(KubusSquareTitle), findsOneWidget);
          expect(find.byKey(const Key('page_back')).evaluate().length,
              lessThanOrEqualTo(1));
          await pump(tester, library,
              screen: record, width: width, language: language, scale: scale);
          expect(tester.takeException(), isNull);
          expect(find.byType(KubusSquareTitle), findsNothing);
          expect(find.byType(LiquidGlassCard), findsNothing);
          expect(find.byType(AppBar), findsNothing);
        }
      }
    }
  });

  testWidgets('the one at work leads, and every record is listed once',
      (tester) async {
    final library = await load(tester, _Memory(six()));
    await pump(tester, library, width: 1440);
    expect(
      tester
          .widget<SpatialLeadRecord>(find.byType(SpatialLeadRecord))
          .record
          .localSpatialId,
      'rec-2',
    );
    for (final name in _names) {
      await tester.scrollUntilVisible(find.text(name), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text(name), findsOneWidget);
    }
  });

  testWidgets('the next step is the same in the block and on the record',
      (tester) async {
    for (final state in SpatialLibraryProcessingState.values) {
      for (final result in <bool>[false, true]) {
        final one = _record(
          1,
          state: state,
          result: result,
          published: state == SpatialLibraryProcessingState.published,
        );
        final library = await load(tester, _Memory([one]));
        final expected = SpatialRecordActions.of(one).primary;

        await pump(tester, library);
        final inBlock = find
            .byType(KubusButton)
            .evaluate()
            .map((element) => (element.widget as KubusButton).label);
        final block = inBlock.toList();
        await pump(tester, library, screen: record);
        final onRecord = find
            .byType(KubusButton)
            .evaluate()
            .map((element) => (element.widget as KubusButton).label)
            .toList();

        expect(block, onRecord, reason: '$state result=$result');
        expect(block, hasLength(expected == null ? 0 : 1),
            reason: '$state result=$result');
      }
    }
  });

  testWidgets('the step pressed in the list is taken on the record page',
      (tester) async {
    final library = await load(tester, _Memory([_record(1)]));
    await pump(tester, library);
    await tester.tap(find.byType(KubusButton));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(SpatialLibraryDetailScreen), findsOneWidget);
    expect(find.byType(SpatialProcessSheet), findsOneWidget);
  });

  testWidgets('More holds every other action, the deletions last',
      (tester) async {
    final one = _record(1,
        state: SpatialLibraryProcessingState.readyPrivate, result: true);
    final library = await load(tester, _Memory([one]));
    await pump(tester, library, screen: record);
    await tester.tap(find.byTooltip('More'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final rows =
        tester.widgetList<KubusOptionRow>(find.byType(KubusOptionRow)).toList();
    final actions = SpatialRecordActions.of(one);
    final shown = actions.secondary
        .where((action) => action != SpatialLibraryAction.viewResult);
    expect(rows, hasLength(shown.length + actions.overflow.length));
    expect(
      rows.map((row) => row.destructive),
      <bool>[
        for (final _ in shown) false,
        for (final _ in actions.overflow) true,
      ],
    );
  });

  testWidgets('filters appear from four recordings and can be cleared',
      (tester) async {
    final three = await load(
        tester,
        _Memory(
            <SpatialLibraryRecord>[for (var n = 1; n < 4; n++) _record(n)]));
    await pump(tester, three);
    expect(find.byType(SpatialFilterLine), findsNothing);

    final four = await load(
        tester,
        _Memory(
            <SpatialLibraryRecord>[for (var n = 1; n < 5; n++) _record(n)]));
    await pump(tester, four);
    await tester.ensureVisible(find.text('Published'));
    await tester.tap(find.text('Published'));
    await tester.pump();
    expect(find.text('No recording fits this filter.'), findsOneWidget);
    expect(find.byType(SpatialLeadRecord), findsNothing);
    expect(find.byType(SpatialRecordCard), findsNothing);

    await tester.tap(find.text('Clear the filter'));
    await tester.pump();
    expect(find.byType(SpatialLeadRecord), findsOneWidget);
    expect(find.byType(SpatialRecordCard), findsNWidgets(3));
  });

  testWidgets('a failed read says so once and counts nothing', (tester) async {
    final store = _Memory(six())..fail = true;
    final library = await load(tester, store);
    for (final width in <double>[390, 1440]) {
      await pump(tester, library, width: width);
      expect(find.text('This did not load.'), findsOneWidget);
      expect(find.textContaining(' B'), findsNothing);
      expect(find.byType(SpatialFilterLine), findsNothing);
      expect(find.text('Refresh'), findsNothing);
    }
  });

  testWidgets('another account\'s recordings are neither named nor counted',
      (tester) async {
    final library = await load(
      tester,
      _Memory(<SpatialLibraryRecord>[
        _record(1),
        _record(2, owner: 'wallet-b'),
      ]),
    );
    await pump(tester, library);
    expect(find.text(_names[0]), findsOneWidget);
    expect(find.text(_names[1]), findsNothing);
    // A sum of only one's own reads as the phone's whole, so none is given.
    expect(find.textContaining(' in all.'), findsNothing);
    expect(find.textContaining(' recorded, '), findsNothing);
  });

  Future<void> wait(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> ask(WidgetTester tester, String action) async {
    await tester.tap(find.byTooltip('More'));
    await wait(tester);
    await tester.tap(find.widgetWithText(ListTile, action));
    await wait(tester);
  }

  testWidgets('every deletion asks, says what goes and stays, and may be left',
      (tester) async {
    for (final (action, name, words) in <(String, String, String)>[
      (
        'Delete raw capture',
        'raw',
        'Deletes the raw capture from this device. The processed result and '
            'the record stay. You cannot process or add to this capture again.'
      ),
      (
        'Delete local processed result',
        'processed',
        'Deletes the processed result from this device. The raw capture and '
            'the record stay, so you can process it again.'
      ),
      (
        'Delete local record',
        'record',
        'Deletes this record from this device: the raw capture, the processed '
            'result, the name and the note. Anything you published stays '
            'published.'
      ),
    ]) {
      final store = _Memory([
        _record(1,
            state: SpatialLibraryProcessingState.readyPrivate, result: true),
      ]);
      final library = await load(tester, store);
      await pump(tester, library, screen: record);

      await ask(tester, action);
      expect(find.textContaining(words), findsOneWidget, reason: name);
      final dialog = find.byType(Dialog);
      final cancel = find.descendant(of: dialog, matching: find.text('Cancel'));
      final destroy = find.descendant(of: dialog, matching: find.text(action));
      expect(cancel, findsOneWidget);
      // The deletion is the last thing in the question.
      expect(tester.getCenter(destroy.last).dy,
          greaterThanOrEqualTo(tester.getCenter(cancel).dy));
      await tester.tap(cancel);
      await wait(tester);
      expect(store.deleted, isEmpty, reason: name);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);

      await ask(tester, action);
      await tester.tap(find
          .descendant(of: find.byType(Dialog), matching: find.text(action))
          .last);
      await wait(tester);
      expect(store.deleted, <String>[name]);
    }
  });

  testWidgets('a result that cannot be made again says so', (tester) async {
    final one = _record(1,
            state: SpatialLibraryProcessingState.readyPrivate, result: true)
        .copyWith(rawPresent: false, sourcePath: '', sourceBytes: 0);
    final library = await load(tester, _Memory([one]));
    await pump(tester, library, screen: record);
    await ask(tester, 'Delete local processed result');
    expect(
      find.textContaining('The raw capture is already deleted, so it cannot '
          'be made again.'),
      findsOneWidget,
    );
  });

  testWidgets('an unreadable result says it did not load and offers Retry',
      (tester) async {
    final library = await load(
        tester,
        _Memory([
          _record(1,
              state: SpatialLibraryProcessingState.readyPrivate, result: true),
        ]));
    await pump(tester, library, screen: record);
    await wait(tester);
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.textContaining('could not be completed'), findsNothing);
    await tester.tap(find.text('Retry'));
    await wait(tester);
    expect(find.text('This did not load.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing scan stays missing beside other library records',
      (tester) async {
    final library = await load(tester, _Memory(six()));
    await pump(
      tester,
      library,
      screen: const SpatialLibraryDetailScreen(localSpatialId: 'rec-missing'),
      width: 1440,
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(SpatialLibraryDetailScreen)),
    )!;
    expect(find.text(l10n.publicEntityGoneSentence), findsOneWidget);
    expect(find.text(l10n.spatialLibraryEmptyNoAr), findsNothing);
    expect(find.text(l10n.commonRefresh), findsNothing);
    expect(find.byType(SpatialLibraryScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('each fact is one label and one value', (tester) async {
    final library = await load(tester, _Memory([_record(1)]));
    await pump(tester, library, screen: record, width: 1440);
    for (final text in <String>['Tracked views', 'Depth', 'Coverage', '82%']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('tracked view'), findsNothing);
    expect(find.textContaining('% coverage'), findsNothing);
  });

  testWidgets('empty offers the camera only where the device has AR',
      (tester) async {
    final library = await load(tester, _Memory(<SpatialLibraryRecord>[]));
    await pump(tester, library, width: 1440);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(SpatialLibraryScreen)),
    )!;
    expect(find.text(l10n.spatialLibraryEmpty), findsOneWidget);
    expect(find.text('Capture spatial data'), findsOneWidget);
    expect(find.textContaining(' B'), findsNothing);
    expect(find.text(l10n.commonRefresh), findsNothing);

    await pump(tester, library, platform: _NoAr());
    expect(find.text('Capture spatial data'), findsNothing);
    expect(find.text(l10n.spatialLibraryEmptyNoAr), findsOneWidget);
    expect(find.text(l10n.commonRefresh), findsNothing);
  });

  testWidgets('frames', (tester) async {
    Future<void> shot(
      String name,
      SpatialLibraryProvider library, {
      Widget? screen,
      Brightness brightness = Brightness.light,
      Future<void> Function()? open,
    }) async {
      for (final width in <double>[390, 1440]) {
        for (final (language, scale) in <(String, double)>[
          ('en', 1),
          ('sl', 1.3),
        ]) {
          if (open != null && language != 'en') continue;
          await pump(tester, library,
              screen: screen,
              width: width,
              language: language,
              scale: scale,
              brightness: brightness);
          await open?.call();
          // The drawings are read from the bundle.
          for (var i = 0; i < 6; i++) {
            await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 60)));
            await tester.pump(const Duration(milliseconds: 100));
          }
          final view = tester.binding.rootElement!.renderObject!;
          final layer = view.debugLayer! as OffsetLayer;
          await tester.runAsync(() async {
            final image = await layer.toImage(view.paintBounds);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            image.dispose();
            final file = File('$_frames/$name-${width.toInt()}-$language.png');
            file.parent.createSync(recursive: true);
            file.writeAsBytesSync(data!.buffer.asUint8List());
          });
        }
      }
    }

    await shot('list-one', await load(tester, _Memory([_record(1)])));
    await shot('list-six', await load(tester, _Memory(six())));
    await shot('empty', await load(tester, _Memory([])));
    await shot('failed', await load(tester, _Memory([])..fail = true));
    for (final (name, one) in <(String, SpatialLibraryRecord)>[
      (
        'record-ready',
        _record(1,
            state: SpatialLibraryProcessingState.readyPrivate, result: true)
      ),
      (
        'record-processing',
        _record(1, state: SpatialLibraryProcessingState.uploading)
      ),
      (
        'record-failed',
        _record(1, state: SpatialLibraryProcessingState.failedRetryable)
      ),
      (
        'record-published',
        _record(1,
            state: SpatialLibraryProcessingState.published, published: true)
      ),
    ]) {
      await shot(name, await load(tester, _Memory([one])), screen: record);
    }
    final ready = _record(1,
        state: SpatialLibraryProcessingState.readyPrivate, result: true);
    await shot('dark-record', await load(tester, _Memory([ready])),
        screen: record, brightness: Brightness.dark);
    await shot('dark-list', await load(tester, _Memory(six())),
        brightness: Brightness.dark);
    await shot(
      'sheet-process',
      await load(tester, _Memory([_record(1)])),
      screen: record,
      open: () async {
        await tester.tap(find.byType(KubusButton));
        await wait(tester);
      },
    );
    await shot(
      'sheet-metadata',
      await load(tester, _Memory([ready])),
      screen: record,
      open: () => ask(tester, 'Rename or add a note'),
    );
    await shot(
      'question-delete',
      await load(tester, _Memory([ready])),
      screen: record,
      open: () => ask(tester, 'Delete local record'),
    );
    final library = await load(tester, _Memory(six()));
    signOutSpatialAccount();
    await shot('sign-in', library);
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: _frames == null);
}
