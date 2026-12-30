import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/availability_operator_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/screens/events/exhibition_list_screen.dart';
import 'package:art_kubus/screens/settings/availability_node_operator_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/screens/spatial/spatial_library_web_page.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart';
import '../support/qa_font_loader.dart';
import '../support/verification_fixtures.dart';

/// Set to a folder to write the frames there as PNG.
final String? _frames = Platform.environment['QA_REST_FRAMES'];

class _Shows extends ExhibitionsProvider {
  _Shows({this.fails = false});

  final bool fails;
  int loads = 0;

  @override
  List<Exhibition> get myExhibitions => fails
      ? const []
      : [
          Exhibition(
            id: 'a',
            title: 'Rooms for listening',
            myRole: 'owner',
            status: 'published',
            locationName: 'Invented House of Prints',
            startsAt: DateTime(2020),
            endsAt: DateTime(2099),
          ),
          const Exhibition(id: 'b', title: 'Water studies', status: 'draft'),
        ];

  @override
  String? get error => fails ? 'down' : null;

  @override
  bool get isMyExhibitionsLoading => false;

  @override
  Future<void> loadExhibitions({
    bool refresh = false,
    bool mine = false,
    String? eventId,
    String? from,
    String? to,
    double? lat,
    double? lng,
    double? radiusKm,
    int limit = 20,
    int offset = 0,
  }) async {
    loads++;
  }
}

class _Operator extends AvailabilityOperatorProvider {
  _Operator({this.fails = false});

  final bool fails;

  @override
  Future<void> loadTokens({required String walletAddress}) async {
    if (fails) throw StateError('down');
  }
}

Future<List<String>> _pump(
  WidgetTester tester,
  Widget child, {
  required double width,
  String locale = 'en',
  double textScale = 1,
  List<SingleChildWidget> providers = const [],
  bool artist = false,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final verification = await readyVerificationProvider(
    verificationState(accountId: qaOwner().id, artist: artist),
  );
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: child,
    size: Size(width, width < 600 ? 844 : 900),
    locale: Locale(locale),
    textScale: textScale,
    signedInProfile: qaOwner(isArtist: artist),
    extraProviders: [
      ChangeNotifierProvider<AccountVerificationProvider>.value(
          value: verification),
      ChangeNotifierProvider(
        create: (_) =>
            KubusNodeProvider(service: KubusNodeService(isWeb: false)),
      ),
      ...providers,
    ],
  );
  // The harness collects what the first frames threw; after that a fault
  // fails the test in the ordinary way.
  FlutterError.onError = previous;
  return errors;
}

Future<void> _shot(WidgetTester tester, String name) async {
  final path = _frames;
  if (path == null) return;
  final view = tester.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(view.paintBounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('$path/$name.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 30));
}

/// Pumps a fixed number of frames: a loading square never settles.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Scrolls to it, lets the scroll land, then taps.
Future<void> _tapOn(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
}

void _noOldLook() {
  expect(find.byType(LiquidGlassCard), findsNothing);
  expect(find.byType(GlassSurface), findsNothing);
  expect(find.byType(TabBar), findsNothing);
  expect(find.byType(SegmentedButton<int>), findsNothing);
  expect(find.byType(Chip), findsNothing);
}

const List<double> _widths = [390, 1440];
const List<(String, double)> _variants = [('en', 1), ('sl', 1.3)];

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  for (final width in _widths) {
    for (final (locale, scale) in _variants) {
      final tag = '${width.toInt()}-$locale';

      testWidgets('Studio Exhibitions shows one slanted word, $tag',
          (tester) async {
        final shows = _Shows();
        final errors = await _pump(
          tester,
          const ArtistStudio(),
          width: width,
          locale: locale,
          textScale: scale,
          artist: true,
          providers: [
            ChangeNotifierProvider<ExhibitionsProvider>.value(value: shows),
          ],
        );
        final l10n =
            AppLocalizations.of(tester.element(find.byType(ArtistStudio)))!;
        await _tapOn(tester, find.byKey(const ValueKey('studio-tab-1')));
        await _settle(tester);

        expect(find.byType(KubusSquareTitle), findsOneWidget);
        expect(find.byType(ExhibitionListScreen), findsOneWidget);
        expect(find.byTooltip(l10n.exhibitionListCreateTitle), findsNothing);
        expect(find.byTooltip(l10n.commonRefresh), findsNothing);
        expect(find.text(l10n.commonRefresh),
            width > 1000 ? findsOneWidget : findsNothing);
        expect(find.textContaining('More:'), findsNothing);
        expect(find.text(l10n.exhibitionListCounts(2, 0)), findsOneWidget);
        expect(shows.loads, greaterThan(0));
        _noOldLook();
        await _shot(tester, 'studio-shows-$tag');

        await tester
            .ensureVisible(find.text(l10n.exhibitionListCollaboratingTab));
        await tester.tap(find.text(l10n.exhibitionListCollaboratingTab));
        await _settle(tester);
        expect(find.text(l10n.exhibitionListEmptyCollaboratingTitle),
            findsOneWidget);
        expect(errors, isEmpty);
        expect(tester.takeException(), isNull);
        await _end(tester);
      }, skip: !AppConfig.isFeatureEnabled('exhibitions'));

      testWidgets('Exhibitions as its own page keeps one head, $tag',
          (tester) async {
        final errors = await _pump(
          tester,
          const ExhibitionListScreen(),
          width: width,
          locale: locale,
          textScale: scale,
          providers: [
            ChangeNotifierProvider<ExhibitionsProvider>(
                create: (_) => _Shows()),
          ],
        );
        final l10n = AppLocalizations.of(
            tester.element(find.byType(ExhibitionListScreen)))!;
        expect(find.byType(KubusSquareTitle), findsOneWidget);
        expect(find.byTooltip(l10n.exhibitionListCreateTitle), findsOneWidget);
        expect(find.byTooltip(l10n.commonRefresh), findsNothing);
        await _shot(tester, 'shows-page-$tag');
        expect(errors, isEmpty);
        await _end(tester);
      }, skip: !AppConfig.isFeatureEnabled('exhibitions'));

      testWidgets('a list that did not load says so once, $tag',
          (tester) async {
        final shows = _Shows(fails: true);
        final errors = await _pump(
          tester,
          const Scaffold(
            body: SingleChildScrollView(
              child: ExhibitionListScreen(embedded: true, hosted: true),
            ),
          ),
          width: width,
          locale: locale,
          textScale: scale,
          providers: [
            ChangeNotifierProvider<ExhibitionsProvider>.value(value: shows),
          ],
        );
        final l10n = AppLocalizations.of(
            tester.element(find.byType(ExhibitionListScreen)))!;
        expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
        expect(find.text(l10n.commonRetry), findsOneWidget);
        expect(find.text(l10n.exhibitionListEmptyMineTitle), findsNothing);
        final before = shows.loads;
        await tester.tap(find.text(l10n.commonRetry));
        expect(shows.loads, before + 1);
        expect(errors, isEmpty);
        await _end(tester);
      }, skip: !AppConfig.isFeatureEnabled('exhibitions'));

      testWidgets('the operator page reaches every section, $tag',
          (tester) async {
        final errors = await _pump(
          tester,
          const AvailabilityNodeOperatorScreen(),
          width: width,
          locale: locale,
          textScale: scale,
          providers: [
            ChangeNotifierProvider<AvailabilityOperatorProvider>(
                create: (_) => _Operator()),
          ],
        );
        final l10n = AppLocalizations.of(
            tester.element(find.byType(AvailabilityNodeOperatorScreen)))!;
        expect(find.byType(KubusSquareTitle), findsOneWidget);
        expect(find.byTooltip(l10n.commonBack).evaluate().length,
            lessThanOrEqualTo(1));
        expect(find.text(l10n.kubusNodeHeroBody), findsNothing);
        _noOldLook();
        await _shot(tester, 'operator-$tag');

        final headings = <int, String>{
          1: l10n.kubusNodeArchiveTitle,
          2: l10n.kubusNodeSpatialTitle,
          3: l10n.kubusNodeComputeTitle,
          4: l10n.kubusNodeRewardsTitle,
          5: l10n.kubusNodePairTitle,
        };
        for (final entry in headings.entries) {
          final choice =
              find.byKey(ValueKey<String>('node-section-${entry.key}'));
          await _tapOn(tester, choice);
          await _settle(tester);
          expect(find.textContaining(entry.value, findRichText: true),
              findsWidgets,
              reason: entry.value);
          await _shot(tester, 'operator-${entry.key}-$tag');
        }
        // A figure nobody read is a dash, never a zero.
        final archive = find.byKey(const ValueKey<String>('node-section-1'));
        await _tapOn(tester, archive);
        await _settle(tester);
        expect(find.text('–'), findsWidgets);
        expect(find.text('0 B'), findsNothing);

        final setup = find.byKey(const ValueKey<String>('node-section-5'));
        await _tapOn(tester, setup);
        await _settle(tester);
        final advanced = find.text(l10n.kubusNodeAdvancedOperatorSetup);
        await _tapOn(tester, advanced);
        await _settle(tester);
        await tester.ensureVisible(find.text(l10n.commonCreate));
        await tester.pump();
        expect(find.text(l10n.availabilityNodeEmptyState), findsOneWidget);
        await _shot(tester, 'operator-setup-$tag');

        // The head scrolls with the page: back to the top for "About".
        await tester.drag(
            find.byType(CustomScrollView).first, const Offset(0, 5000));
        await _settle(tester);
        await _tapOn(tester, find.byTooltip(l10n.kubusNodeAbout));
        await _settle(tester);
        expect(
            find.textContaining(l10n.kubusNodeHardwareGuide,
                findRichText: true),
            findsOneWidget);
        expect(errors, isEmpty);
        expect(tester.takeException(), isNull);
        await _end(tester);
      });

      testWidgets('the operator page says a failed read once, $tag',
          (tester) async {
        final errors = await _pump(
          tester,
          const AvailabilityNodeOperatorScreen(),
          width: width,
          locale: locale,
          textScale: scale,
          providers: [
            ChangeNotifierProvider<AvailabilityOperatorProvider>(
                create: (_) => _Operator(fails: true)),
          ],
        );
        final l10n = AppLocalizations.of(
            tester.element(find.byType(AvailabilityNodeOperatorScreen)))!;
        expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
        expect(find.text(l10n.availabilityNodeNoNodeTitle), findsNothing);
        await _shot(tester, 'operator-failed-$tag');
        expect(errors, isEmpty);
        await _end(tester);
      });

      testWidgets('the browser library has one head, $tag', (tester) async {
        final errors = await _pump(
          tester,
          const SpatialLibraryWebPage(),
          width: width,
          locale: locale,
          textScale: scale,
        );
        final l10n = AppLocalizations.of(
            tester.element(find.byType(SpatialLibraryWebPage)))!;
        expect(find.byType(KubusSquareTitle), findsOneWidget);
        expect(find.byType(AppBar), findsNothing);
        expect(find.text(l10n.spatialLibraryOnPhone), findsOneWidget);
        await _shot(tester, 'library-web-$tag');
        expect(errors, isEmpty);
        await _end(tester);
      });

      testWidgets('Settings shows the account portrait, $tag', (tester) async {
        final semantics = tester.ensureSemantics();
        final errors = await _pump(
          tester,
          const SettingsScreen(),
          width: width,
          locale: locale,
          textScale: scale,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('settings_avatar')),
            matching: find.byType(KubusIdentityAvatar),
          ),
          findsOneWidget,
        );
        final identity = find.byKey(const Key('settings_identity_target'));
        final identityName = qaOwner().displayName;
        expect(tester.getSize(find.byKey(const Key('settings_avatar'))),
            const Size(44, 44));
        final identitySemantics = tester.getSemantics(identity);
        expect(identitySemantics.label, isNotEmpty);
        expect(
          RegExp(RegExp.escape(identityName))
              .allMatches(identitySemantics.label)
              .length,
          1,
        );
        expect(
          identitySemantics.getSemanticsData().hasAction(SemanticsAction.tap),
          isTrue,
        );
        await _shot(tester, 'settings-$tag');
        expect(errors, isEmpty);
        if (width < 600) {
          await tester.tap(identity);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          final l10n = AppLocalizations.of(
            tester.element(find.byType(SettingsScreen)),
          )!;
          final edit = find.ancestor(
            of: find.text(l10n.settingsEditProfileTileTitle,
                findRichText: true),
            matching: find.byType(TextButton),
          );
          await tester.ensureVisible(edit);
          await tester.pump();
          expect(edit.hitTestable(), findsOneWidget);
        }
        semantics.dispose();
        await _end(tester);
      });
    }
  }
}
