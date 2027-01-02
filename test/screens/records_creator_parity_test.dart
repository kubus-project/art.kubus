import 'package:art_kubus/core/record_page_memory.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/support_center_screen.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/services/spatial_result_importer.dart';
import 'package:art_kubus/utils/creator_shell_navigation.dart';
import 'package:art_kubus/utils/map_marker_subject_loader.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/common/kubus_glyph.dart';
import 'package:art_kubus/widgets/creator/creator_poap_section.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/widgets/detail/poap_detail_card.dart';
import 'package:art_kubus/widgets/forms/kubus_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:art_kubus/models/exhibition.dart';

import '../support/product_surface_harness.dart';

Widget _app(
  Widget child, {
  Size size = const Size(390, 844),
  double textScale = 1,
}) {
  final theme = ThemeProvider();
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: theme.lightTheme,
    darkTheme: theme.darkTheme,
    builder: (context, content) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        size: size,
        textScaler: TextScaler.linear(textScale),
      ),
      child: content!,
    ),
    home: Scaffold(body: child),
  );
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

Artwork _artwork(String id, {Map<String, dynamic>? metadata}) => Artwork(
      id: id,
      title: id,
      artist: 'Artist without wallet ownership',
      description: '',
      position: const LatLng(46.05, 14.5),
      rewards: 0,
      createdAt: DateTime.utc(2026),
      metadata: metadata,
    );

void main() {
  setUp(RecordPageMemory.resetForTest);
  tearDown(RecordPageMemory.resetForTest);

  testWidgets(
      'creator field pair keeps both validations across its scaled breakpoint',
      (tester) async {
    final first = TextEditingController();
    final second = TextEditingController();
    addTearDown(first.dispose);
    addTearDown(second.dispose);

    for (final (width, isStacked) in <(double, bool)>[
      (599, true),
      (600, false),
    ]) {
      _setViewport(tester, Size(width, 1200));
      final formKey = GlobalKey<FormState>();
      await tester.pumpWidget(_app(
        Form(
          key: formKey,
          child: CreatorFieldPair(
            CreatorTextBox(
              label: 'First value',
              controller: first,
              validator: (value) =>
                  (value ?? '').isEmpty ? 'First is required.' : null,
            ),
            CreatorTextBox(
              label: 'Second value',
              controller: second,
              validator: (value) =>
                  (value ?? '').isEmpty ? 'Second is required.' : null,
            ),
          ),
        ),
        size: Size(width, 1200),
        textScale: 2,
      ));

      final firstRect = tester.getRect(find.byType(TextFormField).at(0));
      final secondRect = tester.getRect(find.byType(TextFormField).at(1));
      if (isStacked) {
        expect(secondRect.top, greaterThan(firstRect.bottom));
      } else {
        expect(secondRect.left, greaterThan(firstRect.left));
        expect(secondRect.top, closeTo(firstRect.top, 1));
      }

      expect(formKey.currentState!.validate(), isFalse);
      await tester.pump();
      expect(find.text('First is required.'), findsOneWidget);
      expect(find.text('Second is required.'), findsOneWidget);
    }

    var pressed = false;
    final leading = CreatorLink.leading('Open', KubusGlyph.map, () {
      pressed = true;
    });
    expect(leading, isA<Align>());
    expect((leading as Align).alignment, AlignmentDirectional.centerStart);
    await tester.pumpWidget(_app(leading));
    await tester.tap(find.text('Open'));
    expect(pressed, isTrue);
  });

  test('the stored badge never takes what was written meanwhile', () async {
    const stored = ExhibitionPoap(
        id: 'b', code: 'c', title: 'Stored', rewardKub8: 0, rarity: 'rare');
    final states = <(bool, bool)>[];
    Future<CreatorPoapConfig> read(Future<ExhibitionPoap?> Function() fetch,
        {bool touched = false}) async {
      final config = CreatorPoapConfig()..touched = touched;
      addTearDown(config.dispose);
      states.clear();
      await config.readStored(fetch, update: (apply) {
        apply();
        states.add((config.readPending, config.readFailed));
      });
      return config;
    }

    final fresh = await read(() async => stored);
    expect(states, [(true, false), (false, false)]);
    expect(fresh.titleController.text, 'Stored');
    expect(fresh.previouslyConfigured, isTrue);

    final touched = await read(() async => stored, touched: true);
    expect(touched.titleController.text, isEmpty);
    expect(touched.previouslyConfigured, isFalse);

    final none = await read(() async => throw Exception('Request failed: 404'));
    expect(states.last, (false, false));
    expect(none.previouslyConfigured, isFalse);

    await read(() async => throw Exception('Request failed: 503'));
    expect(states.last, (false, true));
  });

  testWidgets('POAP preview assignment keeps the preview and payload in sync',
      (tester) async {
    final config = CreatorPoapConfig()..titleController.text = 'Local draft';
    addTearDown(config.dispose);
    Widget section() => _app(SingleChildScrollView(
          child: CreatorPoapSection(
            config: config,
            inlineTitle: 'Attendance badge',
            onChanged: () {},
            onPickIcon: () {},
          ),
        ));

    await tester.pumpWidget(section());
    expect(find.byType(PoapDetailCard), findsNothing);
    expect(config.toPayload()['enabled'], isFalse);

    config.applyPreview(
      title: 'Night walk badge',
      description: 'For the evening route.',
      rarity: 'unlisted-rarity',
      iconUrl: 'javascript:alert(1)',
      rewardKub8: 7,
    );
    await tester.pumpWidget(section());

    final preview = tester.widget<PoapDetailCard>(find.byType(PoapDetailCard));
    expect(preview.title, 'Night walk badge');
    expect(preview.description, 'For the evening route.');
    expect(preview.iconUrl, 'javascript:alert(1)');
    expect(config.rarity, 'common');
    expect(config.toPayload(), <String, dynamic>{
      'enabled': true,
      'title': 'Night walk badge',
      'description': 'For the evening route.',
      'iconUrl': 'javascript:alert(1)',
      'rarity': 'common',
      'rewardKub8': 7,
      'proofType': 'marker_attendance',
    });
  });

  test('owned artwork candidates retain wallet aliases and exclude authorship',
      () {
    const wallet = 'wallet-owner';
    final owned = _artwork('owned', metadata: const {'ownerWallet': wallet});
    final legacyAlias =
        _artwork('legacy', metadata: const {'created_by': wallet});
    final authorOnly = _artwork('author-only');
    final contributorOnly = _artwork(
      'contributor-only',
      metadata: const {'contributorWallet': wallet},
    );
    final caseDifferent = _artwork(
      'case-different',
      metadata: const {'ownerWallet': 'Wallet-owner'},
    );

    expect(
      MarkerSubjectLoader.filterOwnedArtworks(
        <Artwork>[
          owned,
          legacyAlias,
          authorOnly,
          contributorOnly,
          caseDifferent,
        ],
        wallet,
      ).map((artwork) => artwork.id),
      <String>['owned', 'legacy'],
    );
    expect(
      MarkerSubjectLoader.filterOwnedArtworks(<Artwork>[owned], '  '),
      isEmpty,
    );
  });

  testWidgets('saved institution records still render the fallback card',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final saved = _SavedInstitutionProvider();
    final institutions = _EmptyInstitutions();
    addTearDown(saved.dispose);
    addTearDown(institutions.dispose);

    final errors = await pumpProductSurface(
      tester,
      child: const SavedItemsScreen(),
      size: const Size(390, 1400),
      extraProviders: [
        ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
        ChangeNotifierProvider<InstitutionProvider>.value(value: institutions),
      ],
    );

    expect(errors, isEmpty);
    expect(find.text('Saved institution name'), findsOneWidget);
    expect(find.text('Saved address'), findsOneWidget);
  });

  testWidgets(
      'spatial review choice toggles once per tap and exposes checked state',
      (tester) async {
    final semantics = tester.ensureSemantics();
    var checked = false;

    await tester.pumpWidget(_app(StatefulBuilder(
      builder: (context, setState) => SpatialReviewChoice(
        label: 'I reviewed the source rights.',
        detail: const Text('The original creator keeps authorship.'),
        value: checked,
        onChanged: (value) => setState(() => checked = value),
      ),
    )));

    expect(
      tester.getSemantics(
        find.bySemanticsLabel('I reviewed the source rights.'),
      ),
      isSemantics(hasCheckedState: true, isChecked: false, isEnabled: true),
    );
    await tester.tap(find.text('I reviewed the source rights.'));
    await tester.pump();
    expect(checked, isTrue);
    expect(
      tester.widget<KubusCheckSquare>(find.byType(KubusCheckSquare)).value,
      isTrue,
    );
    await tester.tap(find.text('I reviewed the source rights.'));
    await tester.pump();
    expect(checked, isFalse);
    semantics.dispose();
  });

  testWidgets('record failure delivery is consumed once and rechecks its owner',
      (tester) async {
    final memory = RecordPageMemory.of(ShareEntityType.artwork, 'p6-record');
    memory.write(
      text: 'Comment draft',
      replyToCommentId: null,
      replyToAuthorName: null,
    );
    final sending = memory.beginSend()!;
    memory.endSend(
      sending,
      confirmed: false,
      unsaid: RecordPageUnsaidFailure.failed,
    );
    final delivered = <RecordPageUnsaidFailure>[];

    await tester.pumpWidget(_app(Builder(builder: (context) {
      memory.presentUnsaidFailure(() => true, delivered.add);
      memory.presentUnsaidFailure(() => true, delivered.add);
      return const Text('Record');
    })));
    expect(
      delivered,
      <RecordPageUnsaidFailure>[RecordPageUnsaidFailure.failed],
    );

    RecordPageMemory.resetForTest();
    final staleMemory =
        RecordPageMemory.of(ShareEntityType.artwork, 'p6-stale-record');
    staleMemory.write(
      text: 'Second draft',
      replyToCommentId: null,
      replyToAuthorName: null,
    );
    final staleSend = staleMemory.beginSend()!;
    staleMemory.endSend(
      staleSend,
      confirmed: false,
      unsaid: RecordPageUnsaidFailure.unconfirmed,
    );
    var current = true;
    final staleDeliveries = <RecordPageUnsaidFailure>[];
    WidgetsBinding.instance.addPostFrameCallback((_) => current = false);

    await tester.pumpWidget(_app(Builder(builder: (context) {
      staleMemory.presentUnsaidFailure(() => current, staleDeliveries.add);
      return const Text('Replaced record');
    })));
    expect(staleDeliveries, isEmpty);

    // The notice waits for the page that shows the record again.
    current = true;
    await tester.pumpWidget(_app(Builder(builder: (context) {
      staleMemory.presentUnsaidFailure(() => current, staleDeliveries.add);
      return const Text('Record again');
    })));
    expect(
      staleDeliveries,
      <RecordPageUnsaidFailure>[RecordPageUnsaidFailure.unconfirmed],
    );
    expect(staleMemory.takeUnsaidFailure(), isNull);
  });

  testWidgets('help owner opens in the shell and as a navigator destination',
      (tester) async {
    final support = SupportCenterProvider(supportEnabled: false);
    addTearDown(support.dispose);
    Widget? pushedShellPage;

    await tester.pumpWidget(
      _app(
        DesktopShellScope(
          pushScreen: (screen) => pushedShellPage = screen,
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {Widget? content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: false,
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => CreatorShellNavigation.openHelp(context),
              child: const Text('Open help in shell'),
            ),
          ),
        ),
      ),
    );
    // The support destination is captured by the shell and stays offstage.
    await tester.tap(find.text('Open help in shell'));
    expect(pushedShellPage, isA<SupportCenterScreen>());

    await pumpProductSurface(
      tester,
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => CreatorShellNavigation.openHelp(context),
          child: const Text('Open help as route'),
        ),
      ),
      extraProviders: [
        ChangeNotifierProvider<SupportCenterProvider>.value(value: support),
      ],
    );
    await tester.tap(find.text('Open help as route'));
    await tester.pumpAndSettle();
    expect(find.byType(SupportCenterScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Open help as route'), findsOneWidget);
  });

  test(
      'spatial JSON comparison ignores map insertion order but keeps array order',
      () {
    expect(
      spatialJsonEquals(
        <String, Object?>{
          'a': 1,
          'nested': <String, Object?>{'x': null}
        },
        <String, Object?>{
          'nested': <String, Object?>{'x': null},
          'a': 1
        },
      ),
      isTrue,
    );
    expect(spatialJsonEquals(<int>[1, 2], <int>[2, 1]), isFalse);
    expect(spatialJsonEquals(null, null), isTrue);
  });
}

class _SavedInstitutionProvider extends SavedItemsProvider {
  static final _record = SavedItemRecord(
    type: SavedItemType.institution,
    id: 'missing-institution',
    savedAt: DateTime.utc(2026, 12, 1),
    title: 'Saved institution name',
    subtitle: 'Saved address',
  );

  @override
  bool get isInitialized => true;

  @override
  List<SavedItemRecord> get savedInstitutionItems => <SavedItemRecord>[_record];

  @override
  int get savedInstitutionsCount => 1;

  @override
  int get totalSavedCount => 1;
}

class _EmptyInstitutions extends InstitutionProvider {
  @override
  Future<void> refreshData() async {}
}
