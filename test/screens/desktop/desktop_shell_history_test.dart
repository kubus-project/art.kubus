import 'dart:async';

import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_marketplace_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/widgets/common/kubus_personal_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

/// A page of the app whose rows come a moment after it opens, as from the
/// server.
class _LatePage extends StatefulWidget {
  const _LatePage();

  @override
  State<_LatePage> createState() => _LatePageState();
}

class _LatePageState extends State<_LatePage> {
  int _rows = 0;
  Timer? _answer;

  @override
  void initState() {
    super.initState();
    _answer = Timer(
        const Duration(milliseconds: 400), () => setState(() => _rows = 100));
  }

  @override
  void dispose() {
    _answer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => KubusPage(
        title: 'Late',
        place: KubusPlace.community,
        slivers: [
          SliverList.builder(
            itemCount: _rows,
            itemBuilder: (_, i) => SizedBox(height: 60, child: Text('row $i')),
          ),
        ],
      );
}

void main() {
  testWidgets('Back returns to the place the visitor came from, once',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
    final urls = PublicEntryNavigation.instance;
    addTearDown(urls.resetForTest);
    final route = ModalRoute.of(tester.element(find.byType(DesktopShell)))!;
    DesktopShellScope shell() =>
        tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    final first = urls.shellPlace!.name;
    expect(urls.openBackStepsOn(route), 0);

    for (final place in [KubusPlace.community, KubusPlace.home]) {
      if (place.name == first) continue;
      shell().openPlace!(place);
      await tester.pumpAndSettle();
      expect(urls.shellPlace, (name: place.name, first: first, below: null));
      expect(urls.openBackStepsOn(route), 1, reason: 'one step, not two');
    }
    shell().pushScreen(const Text('a pushed page'));
    await tester.pumpAndSettle();
    expect(urls.openBackStepsOn(route), 2);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('a pushed page'), findsNothing);
    expect(urls.shellPlace!.name, isNot(first));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(urls.shellPlace!.name, first);
    expect(urls.openBackStepsOn(route), 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('what stands on the place is asked before Back leaves it',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
    final urls = PublicEntryNavigation.instance;
    addTearDown(urls.resetForTest);
    DesktopShellScope shell() =>
        tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    final first = urls.shellPlace!.name;
    final other =
        first == KubusPlace.home.name ? KubusPlace.community : KubusPlace.home;
    shell().openPlace!(other);
    await tester.pumpAndSettle();
    var answer = Completer<bool>();
    final owner = Object();
    shell().holdDeparture!(owner, () => answer.future);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(urls.shellPlace!.name, other.name, reason: 'the question stands');
    answer.complete(false);
    await tester.pumpAndSettle();
    expect(urls.shellPlace!.name, other.name);

    answer = Completer<bool>();
    await tester.binding.handlePopRoute();
    answer.complete(true);
    await tester.pumpAndSettle();
    expect(urls.shellPlace!.name, first);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a reload opens only what a press would open', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final urls = PublicEntryNavigation.instance;
    addTearDown(urls.resetForTest);
    urls.rememberReloadedPlace(
        {'place': KubusPlace.studio.name, 'firstPlace': 'community'});
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
    await tester.pumpAndSettle();
    expect(urls.shellPlace!.name, isNot(KubusPlace.studio.name));
    urls.openShellPlace!(KubusPlace.community.name);
    await tester.pumpAndSettle();
    expect(urls.shellPlace!.name, KubusPlace.community.name);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final place in [KubusPlace.settings, KubusPlace.notifications]) {
    testWidgets('Forward opens ${place.name} again after Back', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final links = DeepLinkProvider();
      addTearDown(links.dispose);
      final prior = FlutterError.onError;
      await pumpProductSurface(
        tester,
        size: const Size(1440, 900),
        extraProviders: [ChangeNotifierProvider.value(value: links)],
        child: const DesktopShell(),
      );
      FlutterError.onError = prior;
      final urls = PublicEntryNavigation.instance;
      addTearDown(urls.resetForTest);
      final route = ModalRoute.of(tester.element(find.byType(DesktopShell)))!;
      final first = urls.shellPlace!.name;
      tester
          .widget<DesktopShellScope>(find.byType(DesktopShellScope))
          .openPlace!(place);
      await tester.pumpAndSettle();
      // The browser entry remembers it, over the place it lies on.
      expect(urls.shellPlace!.name, place.name);
      expect(urls.shellPlace!.below, first);
      expect(urls.openBackStepsOn(route), 1);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(urls.shellPlace!.name, first);
      expect(urls.openBackStepsOn(route), 0);

      urls.openShellPlace!(place.name);
      await tester.pumpAndSettle();
      expect(urls.shellPlace!.name, place.name);
      expect(urls.openBackStepsOn(route), 1);
      // Background reads each wait up to a second for their token.
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a reload keeps ${place.name} over the place below it',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final links = DeepLinkProvider();
      addTearDown(links.dispose);
      final urls = PublicEntryNavigation.instance;
      addTearDown(urls.resetForTest);
      urls.rememberReloadedPlace({
        'place': place.name,
        'firstPlace': 'community',
        'belowPlace': 'community',
      });
      final prior = FlutterError.onError;
      await pumpProductSurface(
        tester,
        size: const Size(1440, 900),
        extraProviders: [ChangeNotifierProvider.value(value: links)],
        child: const DesktopShell(),
      );
      FlutterError.onError = prior;
      await tester.pumpAndSettle();
      expect(urls.shellPlace,
          (name: place.name, first: 'community', below: 'community'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(urls.shellPlace!.name, 'community');
      // Background reads each wait up to a second for their token.
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('replace in shell keeps depth and Back reaches the prior page',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
    expect(errors, isEmpty);

    var scope =
        tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    scope.pushScreen(const DesktopSubScreen(
      title: 'Prior page',
      child: Text('Page beneath creator'),
    ));
    await tester.pumpAndSettle();
    scope = tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    scope.pushScreen(
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => openInShell(
                context,
                page: const Scaffold(
                  body: Center(child: Text('Saved exhibition detail')),
                ),
                title: 'Saved exhibition',
                replace: true,
              ),
              child: const Text('Save and view'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    scope = tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    final creatorIdentity = scope.currentScreenIdentity;

    await tester.tap(find.text('Save and view'));
    await tester.pumpAndSettle();

    scope = tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    expect(scope.currentScreenIdentity, same(creatorIdentity));
    expect(find.text('Saved exhibition detail'), findsOneWidget);
    expect(find.text('Save and view'), findsNothing);

    scope.popScreen();
    await tester.pumpAndSettle();
    expect(find.text('Page beneath creator'), findsOneWidget);
    expect(find.text('Saved exhibition detail'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Back keeps the scroll offset of the page beneath',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;

    DesktopShellScope scope() =>
        tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    Widget longPage() => DesktopSubScreen(
          title: 'Long page',
          child: ListView(
            key: const PageStorageKey<String>('long-page'),
            children: [
              for (var i = 0; i < 100; i++)
                SizedBox(height: 60, child: Text('row $i')),
            ],
          ),
        );
    double offset() => tester
        .state<ScrollableState>(find.descendant(
          of: find.byKey(const PageStorageKey<String>('long-page')),
          matching: find.byType(Scrollable),
        ))
        .position
        .pixels;

    scope().pushScreen(longPage());
    await tester.pumpAndSettle();
    await tester.drag(find.text('row 3'), const Offset(0, -600));
    await tester.pumpAndSettle();
    final before = offset();
    expect(before, greaterThan(400));

    scope().pushScreen(const Text('detail'));
    await tester.pumpAndSettle();
    scope().popScreen();
    await tester.pumpAndSettle();
    expect(offset(), before);

    // A page opened again is a new visit and starts at the top.
    scope().popScreen();
    await tester.pumpAndSettle();
    scope().pushScreen(longPage());
    await tester.pumpAndSettle();
    expect(offset(), 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Back keeps the place on a page whose rows are read again',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
    DesktopShellScope scope() =>
        tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    ScrollPosition page() => tester
        .state<ScrollableState>(find
            .descendant(
              of: find.byType(_LatePage),
              matching: find.byType(Scrollable),
            )
            .first)
        .position;
    Future<void> settle() async {
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
    }

    scope().pushScreen(const _LatePage());
    await settle();
    page().jumpTo(1200);
    await settle();

    scope().pushScreen(const Text('detail'));
    await settle();
    expect(find.byType(_LatePage), findsNothing);
    scope().popScreen();
    await settle();
    expect(page().pixels, 1200);

    // Opened again it is a new visit and starts at the top.
    scope().popScreen();
    await settle();
    scope().pushScreen(const _LatePage());
    await settle();
    expect(page().pixels, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a place left for Home begins a new visit', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: const DesktopShell(),
    );
    DesktopShellScope scope() =>
        tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    PageStorageBucket visit() =>
        PageStorage.of(tester.element(find.byType(DesktopMarketplaceScreen)));
    scope().navigateToRoute('/marketplace');
    await settle();
    final first = visit();
    scope().pushScreen(const Text('detail'));
    await settle();
    scope().popScreen();
    await settle();
    expect(visit(), same(first));
    scope().navigateToRoute('/home');
    await settle();
    expect(find.byType(DesktopMarketplaceScreen), findsNothing);
    scope().navigateToRoute('/marketplace');
    await settle();
    expect(visit(), isNot(same(first)));
    FlutterError.onError = prior;
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a page of its own frame keeps its place, and Settings its page',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
    DesktopShellScope scope() =>
        tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));

    // Saved and Invites stand in the shell's own frame like this.
    scope().pushScreen(DesktopSubScreen(
      title: 'Saved',
      child: KubusPersonalPage(
        title: 'Saved',
        place: KubusPlace.profile,
        embedded: true,
        children: [
          for (var i = 0; i < 100; i++)
            SizedBox(height: 60, child: Text('row $i')),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    ScrollPosition saved() => tester
        .state<ScrollableState>(find
            .descendant(
              of: find.byType(KubusPersonalPage),
              matching: find.byType(Scrollable),
            )
            .first)
        .position;
    saved().jumpTo(900);
    await tester.pumpAndSettle();
    scope().pushScreen(const Text('detail'));
    await tester.pumpAndSettle();
    expect(find.byType(KubusPersonalPage), findsNothing);
    scope().popScreen();
    await tester.pumpAndSettle();
    expect(saved().pixels, 900);
    scope().popScreen();
    await tester.pumpAndSettle();

    // Whoever leaves Settings from "About and support" returns to it.
    scope().pushScreen(const DesktopSettingsScreen(embeddedInShell: true));
    await tester.pumpAndSettle();
    final about = find.byKey(const ValueKey('settings_row_licenses'));
    expect(about, findsNothing);
    await tester
        .tap(find.byKey(const ValueKey('settings_category_about')).first);
    await tester.pumpAndSettle();
    expect(about, findsWidgets);
    scope().pushScreen(const Text('detail'));
    await tester.pumpAndSettle();
    expect(find.byType(DesktopSettingsScreen), findsNothing);
    scope().popScreen();
    await tester.pumpAndSettle();
    expect(find.byType(DesktopSettingsScreen), findsOneWidget);
    expect(about, findsWidgets);
    // Opened again it begins with its first page.
    scope().popScreen();
    await tester.pumpAndSettle();
    scope().pushScreen(const DesktopSettingsScreen(embeddedInShell: true));
    await tester.pumpAndSettle();
    expect(about, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Back to the record the app was entered with is no shell Back',
      (tester) async {
    // The browser entry of that record is its address, not a shell page: told
    // of a shell Back, the web router built the record again from its address.
    SharedPreferences.setMockInitialValues({});
    const venue = ShareDeepLinkTarget(
        type: ShareEntityType.institution,
        id: '98cd5f6f-7a0a-4306-a25e-08e292d647a1',
        localeCode: 'en');
    final links = DeepLinkProvider()..setPending(venue);
    addTearDown(links.dispose);
    final entry = PublicEntityTakeoverProvider()
      ..seed(
          initialUri: Uri.parse('/en/institutions/${venue.id}'), target: venue);
    addTearDown(entry.dispose);
    final navigation = PublicEntryNavigation.instance;
    addTearDown(navigation.resetForTest);
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [
        ChangeNotifierProvider.value(value: links),
        ChangeNotifierProvider.value(value: entry),
      ],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
    await tester.pump(const Duration(milliseconds: 500));
    DesktopShellScope scope() =>
        tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    expect(find.byType(InstitutionDetailScreen), findsOneWidget);
    expect(scope().isPublicEntityView, isTrue);

    scope().pushScreen(const Text('opened from it'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(scope().isPublicEntityView, isFalse);
    navigation.takeShellRouteNavigation();

    scope().popScreen();
    await tester.pump(const Duration(milliseconds: 500));
    expect(navigation.takeShellRouteNavigation(), isNull);
    expect(find.byType(InstitutionDetailScreen), findsOneWidget);
    expect(scope().isPublicEntityView, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('only a Back to another shell page is a shell Back in history',
      (tester) async {
    // The browser entry under the last shell page is the routed page, which was
    // not a shell page. Calling that a shell Back made the web router rebuild
    // the page from its address, losing its section and scroll.
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
    final navigation = PublicEntryNavigation.instance;
    DesktopShellScope scope() =>
        tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));

    scope().pushScreen(const Text('first'));
    await tester.pumpAndSettle();
    scope().pushScreen(const Text('second'));
    await tester.pumpAndSettle();
    navigation.takeShellRouteNavigation();

    scope().popScreen();
    await tester.pumpAndSettle();
    expect(navigation.takeShellRouteNavigation(), ShellRouteNavigation.back);

    scope().popScreen();
    await tester.pumpAndSettle();
    expect(navigation.takeShellRouteNavigation(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shell removes the exact screen entry below the current page',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
    expect(errors, isEmpty);

    var scope =
        tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    scope.pushScreen(const DesktopSubScreen(
      title: 'Following',
      child: Text('Following entry'),
    ));
    await tester.pumpAndSettle();
    final followingIdentity = tester
        .widget<DesktopShellScope>(find.byType(DesktopShellScope))
        .currentScreenIdentity!;

    scope = tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    scope.pushScreen(const DesktopSubScreen(
      title: 'Unrelated page',
      child: Text('Upper shell entry'),
    ));
    await tester.pumpAndSettle();
    scope = tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    final upperIdentity = scope.currentScreenIdentity!;

    expect(scope.removeScreen!(followingIdentity), isTrue);
    await tester.pumpAndSettle();

    scope = tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    expect(scope.removeScreen!(followingIdentity), isFalse);
    expect(scope.currentScreenIdentity, same(upperIdentity));
    expect(find.text('Upper shell entry'), findsOneWidget);
    expect(find.text('Following entry'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('outgoing desktop shell leaves restored venue for the new route',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    const venue = ShareDeepLinkTarget(
        type: ShareEntityType.institution,
        id: '98cd5f6f-7a0a-4306-a25e-08e292d647a1',
        localeCode: 'en');
    final prior = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
    expect(errors, isEmpty);
    final scope =
        tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
    scope.pushScreen(const Text('Exhibition'));
    await tester.pump();
    expect(find.text('Exhibition'), findsOneWidget);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    // Reproduce browser restoration while the outgoing route remains mounted.
    nav.pushAndRemoveUntil(MaterialPageRoute<void>(builder: (context) {
      links.setPending(venue);
      return const Text('Restoring venue');
    }), (_) => false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    expect(links.pending, same(venue));
    await tester.pump(const Duration(milliseconds: 500));
    nav.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const DesktopShell()));
    await tester.pump();
    await tester.pump();
    expect(links.pending, isNull);
    expect(
        tester
            .widget<InstitutionDetailScreen>(
                find.byType(InstitutionDetailScreen))
            .institutionId,
        venue.id);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
