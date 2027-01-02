import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/screens/art/collection_detail_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_community_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_home_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:art_kubus/screens/introduction/introduction_frame.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/profile/profile_opening.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/profile_screen_harness.dart';
import '../../support/qa_font_loader.dart';

/// A tablet and a foldable have their clock over the wide layout too. Nothing
/// of a page may stand under it, and nothing may be read through it once the
/// page has been scrolled.
void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const clock = 32.0;
  final ground = find.byKey(const Key('status_ground'));

  Future<void> open(WidgetTester tester, Widget page, Size size,
      {double bar = clock}) async {
    tester.view.padding = FakeViewPadding(top: bar);
    tester.view.viewPadding = FakeViewPadding(top: bar);
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: size,
      useLiveMediaQuery: true,
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: Material(child: page),
    );
    FlutterError.onError = prior;
  }

  /// The words, icons and slanted titles on show, where they stand.
  List<Rect> words(WidgetTester tester) => [
        for (final type in const [KubusIcon, KubusSquareTitle])
          for (final drawn
              in tester.renderObjectList<RenderBox>(find.byType(type)))
            if (drawn.hasSize) drawn.localToGlobal(Offset.zero) & drawn.size,
        for (final words
            in tester.renderObjectList<RenderParagraph>(find.byType(RichText)))
          if (words.hasSize && words.text.toPlainText().trim().isNotEmpty)
            words.localToGlobal(Offset.zero) & words.size,
      ];

  void expectClear(WidgetTester tester, Size size) {
    expect(
      words(tester).where((words) =>
          words.top < clock &&
          words.bottom > 0 &&
          words.right > 0 &&
          words.left < size.width),
      isEmpty,
    );
  }

  /// What was scrolled away is either under the ground or clipped below it.
  void expectCovered(WidgetTester tester, Size size) {
    if (ground.evaluate().isNotEmpty) {
      expect(
        ground.first,
        paints
          ..path(includes: [
            Offset(size.width * .2, 1),
            Offset(size.width * .6, clock - 1),
            Offset(size.width * .9, 1),
          ]),
      );
      return;
    }
    for (final scroll in tester.renderObjectList<RenderBox>(
        find.byWidgetPredicate((widget) =>
            widget is Scrollable && widget.axis == Axis.vertical))) {
      expect(scroll.localToGlobal(Offset.zero).dy, greaterThanOrEqualTo(clock));
    }
  }

  Widget rows() => ListView(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < 60; i++)
            SizedBox(height: 48, child: Text('Row $i')),
        ],
      );

  /// As beside the app's menu, whose rail has Back.
  Widget beside(Widget page) => KubusIslandScope(
        uprightInset: 117,
        railHasBack: true,
        openPlaces: () {},
        child: page,
      );

  final pages = <String, Widget Function()>{
    'Community': () => const DesktopCommunityScreen(),
    'Updates': () => beside(const HomeUpdatesScreen()),
    'a page with a rising title': () =>
        beside(DesktopSubScreen(title: 'Saved', child: rows())),
    'a page with a plain title': () =>
        DesktopSubScreen(title: 'Saved', child: rows()),
    'an introduction page': () => IntroductionFrame(
          title: 'Hello',
          onBack: () {},
          stepIndex: 2,
          stepCount: 4,
          stepAnnouncement: 'Step 2 of 4',
          child: Column(
            children: [
              for (var i = 0; i < 60; i++)
                SizedBox(height: 48, child: Text('Row $i')),
            ],
          ),
        ),
    if (AppConfig.web3Enabled) 'Wallet': () => const WalletHome(),
  };

  for (final size in const [Size(1194, 834), Size(1440, 900)]) {
    for (final MapEntry(key: name, value: page) in pages.entries) {
      testWidgets('$name keeps clear of the clock at ${size.width}',
          (tester) async {
        await open(tester, page(), size, bar: 0);
        final before = words(tester);
        await tester.pumpWidget(const SizedBox.shrink());

        await open(tester, page(), size);
        final after = words(tester);
        expect(after, isNotEmpty);
        // Nothing of the page keeps the place it has without a clock.
        expect(
          [
            // A shorter page builds fewer rows ahead.
            for (final (i, rect) in after.take(before.length).indexed)
              if (rect.top < before[i].top + clock - 1 &&
                  before[i].top < size.height / 2)
                (before[i], rect),
          ],
          isEmpty,
        );
        expectClear(tester, size);
        expectCovered(tester, size);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 30));
      });
    }

    testWidgets('a collection has the ground under the clock at ${size.width}',
        (tester) async {
      final answer = Completer<Response>();
      BackendApiService().setHttpClient(MockClient((_) => answer.future));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      await open(
        tester,
        beside(const CollectionDetailScreen(collectionId: 'collection-1')),
        size,
      );
      expectClear(tester, size);
      expect(ground, findsOneWidget);
      expectCovered(tester, size);
      answer.complete(Response('{}', 400));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30));
    });

    testWidgets("a profile's controls keep clear of the clock at ${size.width}",
        (tester) async {
      await open(
        tester,
        SingleChildScrollView(
          child: ProfileOpening(
            desktop: true,
            coverImageUrl: null,
            portraitBuilder: (side, {required onCover}) =>
                SizedBox.square(dimension: side),
            identity: const ProfileOpeningIdentity(name: 'Ana'),
            bio: const SizedBox.shrink(),
            figures: const SizedBox.shrink(),
            tools: ({required onCover}) => const KubusIcon(KubusGlyph.more),
          ),
        ),
        size,
      );
      expect(tester.getTopLeft(find.byType(KubusIcon)).dy, clock + 8);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets("one's own profile scrolls under the ground at ${size.width}",
        (tester) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopOwner,
        size: size,
        systemBars: const EdgeInsets.only(top: clock),
      );
      expect(ground, findsOneWidget);
      expectCovered(tester, size);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30));
    });

    testWidgets('Home runs its picture under the clock at ${size.width}',
        (tester) async {
      await open(tester, const DesktopHomeScreen(), size);
      expect(
        tester.getTopLeft(find.byKey(const Key('desktop-home-lead-photo'))).dy,
        0,
      );
      expect(
        tester
            .getTopLeft(find.byKey(const Key('desktop-home-search-field')))
            .dy,
        greaterThanOrEqualTo(clock + 8),
      );
      expectClear(tester, size);
      expect(ground, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30));
    });
  }
}
