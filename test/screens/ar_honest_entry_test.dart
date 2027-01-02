import 'dart:io';

import 'package:art_kubus/core/mobile_shell_registry.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/art/ar_blocked_page.dart';
import 'package:art_kubus/screens/art/ar_chrome.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/screens/art/ar_status_presentation.dart';
import 'package:art_kubus/services/camera_permission_coordinator.dart';
import 'package:art_kubus/screens/download_app_screen.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final themeProvider = ThemeProvider();

  test('AR likes use the authenticated artwork provider path', () {
    final source = File('lib/screens/art/ar_screen.dart').readAsStringSync();
    final start = source.indexOf('Future<void> _handleLike(');
    final end = source.indexOf('Future<void> _handleSave(', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final handler = source.substring(start, end);

    expect(handler, contains('ensureAuthenticated('));
    expect(handler, contains('PendingActionType.like'));
    expect(handler, contains('PendingActionTargetType.artwork'));
    expect(handler, contains('toggleLike(artworkId)'));
    expect(handler, contains('accountKey != AccountIdentity.accountKey'));
    expect(handler, isNot(contains('CommunityPost(')));
    expect(handler, isNot(contains('CommunityService.togglePostLike')));
    final write =
        handler.indexOf('await artworkProvider.toggleLike(artworkId)');
    final staleGuard =
        handler.indexOf('accountKey != AccountIdentity.accountKey', write);
    final notice = handler.indexOf('messenger.showKubusSnackBar', write);
    expect(write, greaterThanOrEqualTo(0));
    expect(staleGuard, greaterThan(write));
    expect(notice, greaterThan(staleGuard));
    expect(source, contains('artworkProvider.getArtworkById(artworkId)'));
    expect(source, contains('savedItemsProvider.isArtworkSaved(artworkId)'));
  });

  test('opening AR reads location without asking for permission', () {
    final source = File('lib/screens/art/ar_screen.dart').readAsStringSync();
    final start = source.indexOf('Future<void> _initializeAR()');
    final end =
        source.indexOf('Future<void> _requestCameraPermission()', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final initialization = source.substring(start, end);

    expect(
      initialization,
      matches(RegExp(r'acquireLiveFix\(\s*requestPermission:\s*false')),
    );
  });

  test('creating a location marker asks for a fix after the explicit action',
      () {
    final source = File('lib/screens/art/ar_screen.dart').readAsStringSync();
    final start = source.indexOf(' _createArtwork()');
    final end = source.indexOf('bool get _canCreateLocationMarker', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final createAction = source.substring(start, end);

    expect(
      createAction,
      matches(RegExp(r'acquireLiveFix\(\s*requestPermission:\s*true')),
    );
    expect(source, contains('l10n.arCreateMarkerHint'));
  });

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Locale locale = const Locale('en'),
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>.value(
        value: themeProvider,
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<PlatformProvider>.value(
              value: PlatformProvider(),
            ),
            ChangeNotifierProvider<ProfileProvider>(
              create: (_) => ProfileProvider(),
            ),
            ChangeNotifierProvider<NotificationProvider>(
              create: (_) => NotificationProvider(),
            ),
            ChangeNotifierProvider<CollabProvider>(
              create: (_) => CollabProvider(),
            ),
          ],
          child: MaterialApp(
            theme: themeProvider.lightTheme,
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: child,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('web keeps the download page and never opens an AR dialog',
      (tester) async {
    await pump(tester, const ARScreen(platformOverride: PlatformType.web));

    expect(find.byType(DownloadAppScreen), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('AR not supported'), findsNothing);
  });

  testWidgets('Discover status describes code scanning', (tester) async {
    await pump(
      tester,
      Builder(
        builder: (context) {
          final status = ArStatusPresentation.resolve(
            AppLocalizations.of(context)!,
            modeId: 'scan',
          );
          return Text(status.label, key: const Key('scan_status'));
        },
      ),
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byKey(const Key('scan_status'))),
    )!;

    expect(find.text(l10n.arStatusScanning), findsOneWidget);
  });

  testWidgets('unsupported devices get a page without live mode controls',
      (tester) async {
    await pump(
      tester,
      const ARScreen(
        platformOverride: PlatformType.android,
        supportsArOverride: false,
      ),
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ArBlockedPage)),
    )!;

    expect(find.text(l10n.arUnsupportedHeading), findsOneWidget);
    expect(find.text(l10n.arUnsupportedBody), findsOneWidget);
    expect(find.byType(ArModeDock), findsNothing);
    expect(find.byType(Dialog), findsNothing);
  });

  for (final (locale, title, body) in <(Locale, String, String)>[
    (
      const Locale('en'),
      'AR did not start.',
      'Check that art.kubus may use the camera, then try again.',
    ),
    (
      const Locale('sl'),
      'AR se ni zagnal.',
      'Preveri, ali sme art.kubus uporabljati kamero, in poskusi znova.',
    ),
  ]) {
    testWidgets('initialization failure uses plain $locale copy',
        (tester) async {
      await pump(
        tester,
        const ArBlockedPage(kind: ArBlockedKind.initializationFailure),
        locale: locale,
      );

      expect(find.text(title), findsOneWidget);
      expect(find.text(body), findsOneWidget);
      expect(find.textContaining(RegExp('exception', caseSensitive: false)),
          findsNothing);
      expect(find.textContaining(RegExp('stack', caseSensitive: false)),
          findsNothing);
    });
  }

  for (final (locale, title, body) in <(Locale, String, String)>[
    (const Locale('en'), 'AR stopped.', 'Try again.'),
    (const Locale('sl'), 'AR se je ustavil.', 'Poskusi znova.'),
  ]) {
    testWidgets('session failure uses plain $locale copy', (tester) async {
      await pump(
        tester,
        const ArBlockedPage(
          kind: ArBlockedKind.sessionError,
          sessionErrorCode: 'camera_unavailable',
          onRetry: _retry,
        ),
        locale: locale,
      );

      expect(find.text(title), findsOneWidget);
      expect(find.text(body), findsOneWidget);
      expect(find.textContaining('camera_unavailable'), findsNothing);
      expect(find.text(locale.languageCode == 'en' ? 'Retry' : 'Poskusi znova'),
          findsOneWidget);
    });
  }

  testWidgets('a refused camera shows its reason and asks again on Allow',
      (tester) async {
    var requests = 0;
    final permission = CameraPermissionCoordinator(
      checkStatus: () async => PermissionStatus.denied,
      request: () async {
        requests++;
        return PermissionStatus.denied;
      },
    );
    await pump(
      tester,
      ARScreen(
        platformOverride: PlatformType.android,
        supportsArOverride: true,
        permissionCoordinator: permission,
      ),
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ArBlockedPage)),
    )!;

    expect(find.text(l10n.arPermissionHeading), findsOneWidget);
    expect(find.text(l10n.arPermissionBody), findsOneWidget);
    expect(requests, 1);

    await tester.tap(find.text(l10n.arPermissionAllow));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(requests, 2);
    expect(find.text(l10n.arPermissionHeading), findsOneWidget);
    expect(find.byType(ArModeDock), findsNothing);
  });

  testWidgets('a permanent camera refusal opens phone settings',
      (tester) async {
    var opens = 0;
    final permission = CameraPermissionCoordinator(
      checkStatus: () async => PermissionStatus.permanentlyDenied,
      request: () async => fail('permanently denied permission is not asked'),
      openSettings: () async {
        opens++;
        return true;
      },
    );
    await pump(
      tester,
      ARScreen(
        platformOverride: PlatformType.android,
        supportsArOverride: true,
        permissionCoordinator: permission,
      ),
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ArBlockedPage)),
    )!;

    expect(find.text(l10n.arPermissionOpenSettings), findsOneWidget);
    await tester.tap(find.text(l10n.arPermissionOpenSettings));
    await tester.pump();
    expect(opens, 1);
  });

  testWidgets('a pushed blocked AR route has one working Back', (tester) async {
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => const ArBlockedPage(
                kind: ArBlockedKind.unsupported,
              ),
            ),
          ),
          child: const Text('Open AR'),
        ),
      ),
    );
    await tester.tap(find.text('Open AR'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('page_back')), findsOneWidget);
    await tester.tap(find.byKey(const Key('page_back')));
    await tester.pumpAndSettle();
    expect(find.text('Open AR'), findsOneWidget);
    expect(find.byType(ArBlockedPage), findsNothing);
  });

  // The shell leaves the island of the AR tab to the page in it.
  for (final (name, page) in <(String, Widget)>[
    ('without a camera', const ArBlockedPage(kind: ArBlockedKind.cameraDenied)),
    ('in a browser', const DownloadAppScreen()),
  ]) {
    testWidgets('the AR tab $name keeps the island', (tester) async {
      await pump(tester, page);

      expect(find.byKey(const Key('page_back')), findsNothing);
      expect(
        tester.widget<KubusPhoneIsland>(find.byType(KubusPhoneIsland)).current,
        KubusPlace.ar,
      );
    });
  }

  testWidgets('a pushed blocked AR page has one island', (tester) async {
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) =>
                  const ArBlockedPage(kind: ArBlockedKind.cameraDenied),
            ),
          ),
          child: const Text('Open AR'),
        ),
      ),
    );
    await tester.tap(find.text('Open AR'));
    await tester.pumpAndSettle();

    expect(find.byType(KubusPhoneIsland), findsOneWidget);
  });

  testWidgets('continuing from the blocked AR tab shows the map tab',
      (tester) async {
    final tabs = MainTabProvider()..setIndex(1);
    addTearDown(tabs.dispose);
    await pump(
      tester,
      ChangeNotifierProvider<MainTabProvider>.value(
        value: tabs,
        child: Builder(
          builder: (context) {
            MobileShellRegistry.instance.register(context);
            addTearDown(() => MobileShellRegistry.instance.unregister(context));
            return const ArBlockedPage(
              kind: ArBlockedKind.initializationFailure,
            );
          },
        ),
      ),
    );
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ArBlockedPage)))!;

    await tester.tap(find.text(l10n.downloadAppContinueBrowsingButton));
    await tester.pump();
    expect(tabs.index, KubusPlace.map.index);
    expect(find.byType(Dialog), findsNothing);
  });
}

void _retry() {}
