import 'dart:io';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/core/app_initializer.dart';
import 'package:art_kubus/core/app_navigator.dart';
import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/screens/onboarding/onboarding_flow_screen.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/main.dart' show ArtKubus;
import 'package:art_kubus/features/map/shared/map_entry_camera.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/screens/activity/advanced_analytics_screen.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/analytics/figures_support.dart';

void main() {
  test('the short institution address resolves to the institution detail', () {
    final destination = AppDestination.resolve(Uri.parse('/i/institution-1'));
    expect(destination.kind, AppDestination.institution);
    expect(destination.id, 'institution-1');
  });

  test(
    'public artwork and institution entries can defer the hidden initial map',
    () {
      expect(
        ShellRoutes.shouldDeferInitialMapForEntityEntry(
          const ShareDeepLinkTarget(type: ShareEntityType.artwork, id: 'art-1'),
        ),
        isTrue,
      );
      expect(
        ShellRoutes.shouldDeferInitialMapForEntityEntry(
          const ShareDeepLinkTarget(
            type: ShareEntityType.institution,
            id: 'place-1',
          ),
        ),
        isTrue,
      );
      expect(
        ShellRoutes.shouldDeferInitialMapForEntityEntry(
          const ShareDeepLinkTarget(
            type: ShareEntityType.marker,
            id: 'marker-1',
          ),
        ),
        isFalse,
      );
      expect(ShellRoutes.shouldDeferInitialMapForEntityEntry(null), isFalse);
    },
  );

  test(
    'a deferred map resumes after detail return only while tab 0 is selected',
    () {
      expect(
        ShellRoutes.shouldMountMapAfterEntityEntryReturn(
          wasDeferred: true,
          currentTab: 0,
        ),
        isTrue,
        reason: 'artwork detail returns to the still-selected map tab',
      );
      expect(
        ShellRoutes.shouldMountMapAfterEntityEntryReturn(
          wasDeferred: true,
          currentTab: 3,
        ),
        isFalse,
        reason: 'institution detail leaves the shell on Home',
      );
      expect(
        ShellRoutes.shouldMountMapAfterEntityEntryReturn(
          wasDeferred: false,
          currentTab: 0,
        ),
        isFalse,
      );
    },
  );

  test(
    'phone public entries hand off only when their own route stays on top',
    () {
      const records = <(String, String)>[
        ('event', '/en/events/event-1'),
        ('exhibition', '/en/exhibitions/exhibition-1'),
        ('artwork', '/en/artworks/artwork-1'),
        ('venue', '/en/institutions/venue-1'),
        ('profile', '/en/profiles/profile-1'),
        ('collection', '/en/collections/collection-1'),
      ];

      for (final (kind, path) in records) {
        expect(
          ShellRoutes.shouldHandoffPhonePublicEntryToDesktop(
            isWeb: true,
            wasDesktopLayout: false,
            isDesktopLayout: true,
            entryPath: path,
            browserPath: path,
            entryRouteIsTop: true,
          ),
          isTrue,
          reason: '$kind should transfer from its own top route',
        );
        expect(
          ShellRoutes.shouldHandoffPhonePublicEntryToDesktop(
            isWeb: true,
            wasDesktopLayout: false,
            isDesktopLayout: true,
            entryPath: path,
            browserPath: path,
            entryRouteIsTop: false,
          ),
          isFalse,
          reason: '$kind must stay put when another page is above it',
        );
      }

      expect(
        ShellRoutes.shouldHandoffPhonePublicEntryToDesktop(
          isWeb: false,
          wasDesktopLayout: false,
          isDesktopLayout: true,
          entryPath: '/en/events/event-1',
          browserPath: '/en/events/event-1',
          entryRouteIsTop: true,
        ),
        isFalse,
        reason: 'native phone and tablet navigation does not change',
      );
      expect(
        ShellRoutes.shouldHandoffPhonePublicEntryToDesktop(
          isWeb: true,
          wasDesktopLayout: false,
          isDesktopLayout: true,
          entryPath: '/en/events/event-1',
          browserPath: '/en/events/another-event',
          entryRouteIsTop: true,
        ),
        isFalse,
        reason: 'a different browser address does not own this entry',
      );
      expect(
        ShellRoutes.shouldHandoffPhonePublicEntryToDesktop(
          isWeb: true,
          wasDesktopLayout: true,
          isDesktopLayout: true,
          entryPath: '/en/events/event-1',
          browserPath: '/en/events/event-1',
          entryRouteIsTop: true,
        ),
        isFalse,
        reason: 'the initial desktop build is not a resize handoff',
      );
    },
  );

  test('shell cold starts accept only benign launch parameters', () {
    expect(ShellRoutes.shouldWrapInitialUri(Uri.parse('/map')), isTrue);
    expect(
      ShellRoutes.shouldWrapInitialUri(Uri.parse('/map?lang=en')),
      isTrue,
      reason: 'the direct public Open Art Map target must bootstrap the shell',
    );
    expect(
      ShellRoutes.shouldWrapInitialUri(
        Uri.parse('/map?utm_source=search&mode=guest&intent=discover'),
      ),
      isTrue,
    );
    expect(
      ShellRoutes.shouldWrapInitialUri(Uri.parse('/community?lang=sl')),
      isTrue,
    );
    expect(
      ShellRoutes.shouldWrapInitialUri(Uri.parse('/map?redirect=/admin')),
      isFalse,
    );
    expect(
      ShellRoutes.shouldWrapInitialUri(
        Uri.parse('/map?lat=46.05&lng=14.51&z=12'),
      ),
      isTrue,
      reason: 'a valid camera URL must pass through provider initialization',
    );
    expect(
      ShellRoutes.shouldWrapInitialUri(Uri.parse('/map?lat=91&lng=14.51&z=12')),
      isFalse,
      reason: 'invalid camera coordinates must not become an initial camera',
    );
    expect(ShellRoutes.shouldWrapInitialUri(Uri.parse('/analytics')), isTrue);
    expect(
      ShellRoutes.shouldWrapInitialUri(
        Uri.parse('/analytics?utm_source=campaign&lang=sl&locale=sl'),
      ),
      isTrue,
    );
    expect(
      ShellRoutes.shouldWrapInitialUri(
        Uri.parse(
          '/analytics?metric=adminOnly&entityId=other&preset=platform&scope=private',
        ),
      ),
      isTrue,
    );
    expect(ShellRoutes.builders.containsKey(ShellRoutes.analytics), isTrue);
    expect(ShellRoutes.isInternalShellAlias(ShellRoutes.analytics), isFalse);
    expect(
      ShellRoutes.resolvePreferredShellRoute(ShellRoutes.analytics),
      ShellRoutes.main,
    );
    expect(ShellRoutes.signInRedirectArguments(ShellRoutes.analytics), isNull);
    expect(
      ShellRoutes.shouldWrapInitialUri(Uri.parse('/unknown?utm_source=test')),
      isFalse,
    );
  });

  test('analytics figures keep the shell start across localized addresses', () {
    for (final address in <String>[
      '/analytics?metric=views&scope=private',
      '/sl/analytics?metric=views&scope=private',
      '/en/analytics?metric=views&scope=private',
    ]) {
      final uri = Uri.parse(address);
      expect(ShellRoutes.shouldWrapInitialUri(uri), isTrue, reason: address);
      expect(ShellRoutes.shellRouteOf(uri), ShellRoutes.analytics,
          reason: address);
    }
  });

  test('direct utility addresses wait for shell initialization', () {
    final destinations = <String, AppDestination>{
      '/saved': AppDestination.saved,
      '/achievements': AppDestination.achievement,
      '/badges': AppDestination.achievement,
      '/collab': AppDestination.invites,
      '/invites': AppDestination.invites,
      '/support': AppDestination.help,
      '/help': AppDestination.help,
      '/messages': AppDestination.messages,
      if (AppConfig.allowsDestination('wallet'))
        '/wallet': AppDestination.wallet,
      if (AppConfig.enableWeb3) ...{
        '/wallet/backup': AppDestination.walletBackup,
        '/connect-wallet': AppDestination.connectWallet,
      },
    };
    for (final MapEntry(key: address, value: kind) in destinations.entries) {
      final uri = Uri.parse(address);
      expect(ShellRoutes.shouldWrapInitialUri(uri), isTrue, reason: address);
      expect(
        ShellRoutes.coldShellDestination(uri)?.kind,
        kind,
        reason: address,
      );
    }
  });

  test('a page with a language in its address waits for the session too', () {
    // Help and the reports opened at once and left a signed-in person a guest
    // on every page after them.
    final pages = <String, String>{
      '/en/support': '/support',
      '/sl/support': '/support',
      '/en/reports': '/reports',
      '/en/saved': '/saved',
      '/sl/messages': '/messages',
      '/spatial-library': '/spatial-library',
      '/en/spatial-library': '/spatial-library',
      '/ar': '/ar',
      if (AppConfig.enableWeb3)
        '/settings/availability-node/advanced':
            '/settings/availability-node/advanced',
    };
    for (final MapEntry(key: address, value: path) in pages.entries) {
      final uri = Uri.parse(address);
      expect(ShellRoutes.shouldWrapInitialUri(uri), isTrue, reason: address);
      expect(ShellRoutes.coldShellDestination(uri)?.uri.path, path,
          reason: address);
    }
    expect(ShellRoutes.shouldWrapInitialUri(Uri.parse('/en/settings')), isTrue);
    // The account forms and a record in a language keep their own way.
    for (final address in [
      '/en/sign-in',
      '/sl/register',
      '/sign-in',
      '/reset-password',
      '/en/artworks/work-1',
      '/sl/umetnine',
    ]) {
      expect(ShellRoutes.shouldWrapInitialUri(Uri.parse(address)), isFalse,
          reason: address);
    }
  });

  test('a localized shell address starts through the initializer too', () {
    // Without it the stored browser session was never asked for: a signed-in
    // person who opened /en/map was shown as a guest.
    const entries = {
      '/en/map': ShellRoutes.map,
      '/en/map/': ShellRoutes.map,
      '/sl/zemljevid': ShellRoutes.map,
      '/sl/map': ShellRoutes.map,
      '/sl/map?lat=46.05&lng=14.51': ShellRoutes.map,
      '/en/main': ShellRoutes.main,
      '/sl/main?utm_source=search': ShellRoutes.main,
      '/sl/analytics': ShellRoutes.analytics,
      '/en/map?utm_source=search': ShellRoutes.map,
      '/en/map?lat=46.05&lng=14.51&z=12': ShellRoutes.map,
      '/sl/zemljevid?lat=46.05&lng=14.51': ShellRoutes.map,
      '/en/community': ShellRoutes.community,
      '/sl/objave': ShellRoutes.community,
      '/map': ShellRoutes.map,
      '/community?lang=sl': ShellRoutes.community,
    };
    for (final MapEntry(key: address, value: shell) in entries.entries) {
      final uri = Uri.parse(address);
      expect(ShellRoutes.shouldWrapInitialUri(uri), isTrue, reason: address);
      expect(ShellRoutes.shellRouteOf(uri), shell, reason: address);
    }
    // A named record, an unknown parameter and other lists keep their own way.
    for (final address in [
      '/en/map/marker-1',
      '/en/map?id=marker-1',
      '/sl/map?id=marker-1',
      '/sl/zemljevid/marker-1',
      '/en/map?redirect=/admin',
      '/en/map?lat=91&lng=14.51',
      '/en/artworks',
      '/en',
    ]) {
      expect(
        ShellRoutes.shouldWrapInitialUri(Uri.parse(address)),
        isFalse,
        reason: address,
      );
    }
    final camera = MapEntryCamera.fromUri(
      Uri.parse('/sl/zemljevid?lat=46.05&lng=14.51'),
    );
    expect(camera?.center.latitude, 46.05);
    expect(
      MapEntryCamera.fromUri(Uri.parse('/en/artworks?lat=46.05&lng=14.51')),
      isNull,
    );
  });

  testWidgets(
    'localized auth pages use one route lookup rule and retain the full URI',
    (tester) async {
      final paths = <String, String>{
        '/en/register': '/register',
        '/sl/register': '/register',
        '/en/onboarding': '/onboarding',
        '/sl/onboarding': '/onboarding',
        '/en/sign-in': '/sign-in',
        '/sl/sign-in': '/sign-in',
      };
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (value) {
              context = value;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      for (final MapEntry(key: localizedPath, value: plainPath)
          in paths.entries) {
        final uri = Uri.parse(
          '$localizedPath?utm_campaign=december&returnRoute=%2Fmap#continue',
        );
        final routeUri = ShellRoutes.routeLookupUri(uri);
        expect(routeUri.path, plainPath, reason: localizedPath);
        expect(
          routeUri.queryParameters,
          uri.queryParameters,
          reason: localizedPath,
        );
        expect(routeUri.fragment, 'continue', reason: localizedPath);

        final route = ArtKubus.buildRouteForTesting(
          RouteSettings(name: uri.toString()),
        );
        expect(route.settings.name, uri.toString(), reason: localizedPath);
        expect(route, isA<MaterialPageRoute<dynamic>>(), reason: localizedPath);
        final plain = ArtKubus.buildRouteForTesting(
          RouteSettings(name: uri.replace(path: plainPath).toString()),
        );
        final page = (route as MaterialPageRoute<dynamic>).builder(context);
        expect(
          page.runtimeType,
          (plain as MaterialPageRoute<dynamic>).builder(context).runtimeType,
          reason: localizedPath,
        );
        expect(
            page,
            switch (plainPath) {
              '/sign-in' => isA<SignInScreen>(),
              '/register' => isA<OnboardingFlowScreen>(),
              _ => isA<AppInitializer>(),
            },
            reason: localizedPath);
      }
    },
  );

  test('map camera parser validates coordinates and clamps supported zoom', () {
    final camera = MapEntryCamera.fromUri(
      Uri.parse('/map?lat=46.05&lng=14.51&z=12'),
    );
    expect(camera?.center.latitude, 46.05);
    expect(camera?.center.longitude, 14.51);
    expect(camera?.zoom, 12);

    expect(
      MapEntryCamera.fromUri(Uri.parse('/map?lat=NaN&lng=14.51&z=12')),
      isNull,
    );
    expect(
      MapEntryCamera.fromUri(Uri.parse('/map?lat=46&lng=181&z=12')),
      isNull,
    );
    expect(
      MapEntryCamera.fromUri(Uri.parse('/map?lat=46&lng=14&z=99'))?.zoom,
      MapEntryCamera.maxZoom,
    );
  });

  testWidgets('analytics named builder keeps its default profile experience', (
    tester,
  ) async {
    final errors = await pumpFigures(
      tester,
      api: FiguresApi(),
      child: Builder(
        builder: (context) =>
            ShellRoutes.builders[ShellRoutes.analytics]!(context),
      ),
    );
    await settleFigures(tester);

    final screen = tester.widget<AdvancedAnalyticsScreen>(
      find.byType(AdvancedAnalyticsScreen),
    );
    expect(screen.statType, 'views');
    expect(screen.initialContext, AnalyticsExperienceContext.profile);
    expect(screen.contexts, <AnalyticsExperienceContext>[
      AnalyticsExperienceContext.home,
    ]);
    expect(errors, isEmpty);
  });

  group('notification clicks that cold-load the browser', () {
    setUp(AppStartupGate.reset);
    tearDown(AppStartupGate.reset);

    test('go through AppInitializer, then open their destination', () {
      final opened = <ResolvedDestination>[];
      final conversation = Uri.parse(
        '/messages?conversationId=conversation+42',
      );
      final updates = Uri.parse('/notifications');
      for (final uri in [conversation, updates]) {
        expect(ShellRoutes.shouldWrapInitialUri(uri), isTrue, reason: '$uri');
        expect(ShellRoutes.scheduleColdShellRoute(uri, opened.add), isTrue);
      }
      // Nothing opens while providers are still hydrating.
      expect(opened, isEmpty);

      AppStartupGate.markShellEntered();
      AppStartupGate.markReady();
      // The gate completes through a microtask.
      return Future<void>.delayed(Duration.zero).then((_) {
        expect(opened, hasLength(2));
        expect(opened.first.kind, AppDestination.messages);
        expect(opened.first.id, 'conversation 42');
        expect(opened.last.uri.path, notificationUpdatesRoutePath);
        expect(opened.last.id, isNull);
      });
    });

    test('nothing opens over onboarding, sign-in or wallet setup', () {
      final opened = <ResolvedDestination>[];
      for (final uri in [
        Uri.parse('/messages?conversationId=conversation-42'),
        Uri.parse('/notifications'),
      ]) {
        expect(ShellRoutes.scheduleColdShellRoute(uri, opened.add), isTrue);
      }
      // AppInitializer ended on a step the person must finish: no shell.
      AppStartupGate.markReady();
      return Future<void>.delayed(Duration.zero).then((_) {
        expect(opened, isEmpty);
      });
    });

    test('the initializer records a shell entry on every shell exit', () {
      final source = File(
        'lib/core/app_initializer.dart',
      ).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
      expect(
        source,
        contains(
          'void _replaceWithShell(NavigatorState navigator, '
          'String route) { AppStartupGate.markShellEntered();',
        ),
      );
      // Each push of a shell widget (pending public target, public deep
      // link) is marked just before it.
      expect(
        source,
        contains(
          ': const MainApp(); _didNavigate = true; '
          'AppStartupGate.markShellEntered(); navigator.pushReplacement(',
        ),
      );
      expect(
        source,
        contains(
          "caller: 'AppInitializer', ); "
          'AppStartupGate.markShellEntered(); navigator.pushReplacement(',
        ),
      );
      // No shell widget is pushed without the mark.
      final shellPushes = RegExp(
        r'builder: \(_\) => destination,',
      ).allMatches(source).length;
      expect(shellPushes, 2);
      // Settings opened by its address enters the shell for a signed-in person.
      expect(
        source,
        contains(
          'unawaited(maybeStartWarmUp()); '
          'AppStartupGate.markShellEntered();',
        ),
      );
      // The four shell exits above are the only places that set the mark.
      expect(
        'AppStartupGate.markShellEntered()'.allMatches(source),
        hasLength(4),
      );
    });

    test('other cold routes and unsafe conversations are left alone', () {
      final opened = <ResolvedDestination>[];
      for (final uri in [
        Uri.parse('/map'),
        Uri.parse('/unknown'),
        Uri.parse('/messages-other'),
        Uri.parse('/rewards'),
        Uri.parse('/wallet/send'),
        Uri.parse('/messages?conversationId=${'c' * 129}'),
      ]) {
        expect(ShellRoutes.coldShellDestination(uri), isNull, reason: '$uri');
        expect(ShellRoutes.scheduleColdShellRoute(uri, opened.add), isFalse);
      }
      AppStartupGate.markReady();
      expect(opened, isEmpty);
    });

    test('the app wires the cold route behind the initializer', () {
      final main = File(
        'lib/main.dart',
      ).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
      final wrapped = main.indexOf(
        'if (ShellRoutes.shouldWrapInitialUri(uri))',
      );
      final scheduled = main.indexOf(
        'ShellRoutes.scheduleColdShellRoute(uri, _dispatchColdShellRoute)',
      );
      final initializer = main.indexOf(
        'AppInitializer( preferredShellRoute: ShellRoutes.shellRouteOf(uri), '
        'initialUri: uri)',
      );
      expect(wrapped, greaterThan(0));
      expect(scheduled, greaterThan(wrapped));
      expect(initializer, greaterThan(scheduled));
    });

    test('reports, marketplace, governance and Node open inside the shell', () {
      for (final (path, kind) in [
        ('/reports', AppDestination.ordinary),
        ('/marketplace', AppDestination.marketplace),
        ('/governance', AppDestination.governance),
      ]) {
        final destination = ShellRoutes.coldShellDestination(Uri.parse(path));
        expect(destination?.kind, kind, reason: path);
        expect(destination?.uri.path, path);
      }
      // Node has an older name for its page; the shell opens it by its kind.
      expect(ShellRoutes.coldShellDestination(Uri.parse('/kubus-node'))?.kind,
          AppDestination.node);
    });

    test('a bare /messages cold load is also initialised first', () {
      expect(
        ShellRoutes.coldShellDestination(Uri.parse('/messages'))?.kind,
        AppDestination.messages,
      );
    });
  });

  test('a prepared 3D view cold-loads through the initializer', () {
    final uri = Uri.parse('/prepared-scan/art-1');
    expect(ShellRoutes.shouldWrapInitialUri(uri), isTrue);
    expect(ShellRoutes.coldShellDestination(uri)?.id, 'art-1');
    expect(
      ShellRoutes.coldShellDestination(Uri.parse('/prepared-scan')),
      isNull,
    );
  });
}
